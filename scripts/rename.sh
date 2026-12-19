#!/usr/bin/env bash
# Shows the app as "LightCraft (mz)" so the patched build is easy to tell apart from the official one.
# Only names people see are changed (window title, menu, About, Dock/Finder, Start menu, installer).
# The bundle identifier, settings folder and catalog location stay the same, so this build opens
# the same photos, catalog and settings as the official LightCraft.
#
# Run from the LightCraft checkout root. Every edit must match, or the build stops, so a change
# upstream can't silently leave the old name in place.
set -euo pipefail

# About ▸ (mz) changes shows this build's CHANGELOG.md (crates/ui-egui/src/mz_changelog.rs)
cp "$(cd "$(dirname "$0")/.." && pwd)/CHANGELOG.md" crates/ui-egui/src/mz_changelog.md
NAME="${APP_SUFFIX_NAME:-LightCraft (mz)}"
export NAME

# edit FILE PERL-SUBSTITUTION: apply it and fail if it changed nothing
edit() {
  local file="$1" expr="$2" before
  before=$(cksum <"$file")
  perl -0pi -e "$expr" "$file"
  if [ "$(cksum <"$file")" = "$before" ]; then
    echo "::error title=Rename no longer applies::$file: nothing matched $expr" >&2
    exit 1
  fi
  echo "renamed in $file"
}

# edit_optional: the same, but a miss only warns (for cosmetic spots that may move)
edit_optional() {
  local file="$1" expr="$2" before
  [ -f "$file" ] || { echo "::warning::$file is gone; skipped"; return 0; }
  before=$(cksum <"$file")
  perl -0pi -e "$expr" "$file"
  if [ "$(cksum <"$file")" = "$before" ]; then echo "::warning::$file: nothing matched $expr"; else echo "renamed in $file"; fi
}

# --- in the app ----------------------------------------------------------------------------
# (up to 0.21 the name was written out as "LightCraft"; from 0.22 it comes from channel::name())
edit apps/lightcraft/src/main.rs           's/with_title\((?:"LightCraft"|lightcraft_ui_egui::channel::name\(\))\)/with_title("$ENV{NAME}")/'
edit apps/lightcraft/src/native_menu.rs    's/Submenu::new\("LightCraft", true\)/Submenu::new("$ENV{NAME}", true)/'
edit crates/ui-egui/src/dialogs.rs         's/RichText::new\((?:"LightCraft"|crate::channel::name\(\))\)\.font/RichText::new("$ENV{NAME}").font/'
edit_optional crates/ui-egui/src/app/frame.rs 's/(p\.file_name, )crate::channel::name\(\)\)/$1"$ENV{NAME}")/'

# --- the app's own "Check for Updates" -------------------------------------------------------------
# It would install the official LightCraft over this app (same bundle id), dropping our changes.
# Turn it off the way the app already does for its Nightly builds; updates come from our releases.
if [ -f crates/ui-egui/src/dialogs/updates_ui.rs ]; then
  edit crates/ui-egui/src/dialogs/updates_ui.rs 's/if crate::channel::is_nightly\(\) \{/if CUSTOM_BUILD || crate::channel::is_nightly() {/g'
  edit crates/ui-egui/src/dialogs/updates_ui.rs 's/"LightCraft Nightly is updated by the ArtCraft Launcher"/"$ENV{NAME} updates itself from github.com\/zneb076\/lightcraft-custom (see its README)"/'
  printf '\n/// LightCraft (mz): the official update feed would replace this build, so it is off.\nconst CUSTOM_BUILD: bool = true;\n' >>crates/ui-egui/src/dialogs/updates_ui.rs
else
  echo "::error title=Updater moved::crates/ui-egui/src/dialogs/updates_ui.rs is gone; the built-in updater must be turned off again" >&2
  exit 1
fi
# About also links to this repo's README (what's changed, how updates work), so it's easy to find later
edit crates/ui-egui/src/dialogs.rs         's/(ui\.label\(egui::RichText::new\("\Q$ENV{NAME}\E"\)[^\n]*\n)/$1            for (label, url) in [("Custom build: what changed and how updates work", "https:\/\/github.com\/zneb076\/lightcraft-custom#readme"), ("What (mz) changes", "https:\/\/github.com\/zneb076\/lightcraft-custom\/blob\/main\/CHANGELOG.md")] {\n                if ui.link(label).on_hover_text(url).clicked() {\n                    let _ = crate::links::open(app, url);\n                }\n            }\n/'

# --- macOS: Dock / menu bar name, the .app name in the DMG, the DMG volume name -------------------
edit packaging/macos/Info.plist.in 's|(<key>CFBundleDisplayName</key>\s*<string>)LightCraft(</string>)|$1$ENV{NAME}$2|'
edit packaging/macos/Info.plist.in 's|(<key>CFBundleName</key>\s*<string>)LightCraft(</string>)|$1$ENV{NAME}$2|'
edit packaging/macos/package.sh    's|/LightCraft\.app"|/$ENV{NAME}.app"|g'
edit packaging/macos/package.sh    's|-volname "LightCraft"|-volname "$ENV{NAME}"|'

# --- Windows: installer title, Start menu shortcut, Apps & features entry --------------------------
edit packaging/windows/lightcraft.wxs 's|<Package Name="LightCraft"|<Package Name="$ENV{NAME}"|'
edit packaging/windows/lightcraft.wxs 's|(<Shortcut Id="StartMenuShortcut" Directory="ProgramMenuFolder" Name=")LightCraft"|$1$ENV{NAME}"|'
edit packaging/windows/lightcraft.wxs 's|Value="Launch LightCraft"|Value="Launch $ENV{NAME}"|'
