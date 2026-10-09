# macOS app — standard verbs (see global AGENTS.md).
# No deploy verb: releasing = pushing a tag (see AGENTS.md "Releasing").

set shell := ["bash", "-cu"]

app := "CHANGEME"
# ssh host of the Mac that gets the pre-release build; empty = this Mac
mac_install_host := env_var_or_default("MAC_INSTALL_HOST", "")

default:
    @just --list

# regenerate the xcodeproj from project.yml (run after editing project.yml or adding files)
gen:
    XCODEGEN="$(realpath "$(command -v xcodegen)")"; "$XCODEGEN" generate

# open in Xcode for the normal edit/run loop
dev: gen
    open {{app}}.xcodeproj

# unit tests (no signing)
test: gen
    xcodebuild -project {{app}}.xcodeproj -scheme {{app}} \
      -destination "platform=macOS" \
      CODE_SIGNING_ALLOWED=NO test

# unsigned macOS build — the CI correctness gate. A Mac app without a Dock
# icon looks broken, so the icon is a gate too: the mac slots of
# AppIcon.appiconset must point at a real image (one 1024px PNG is enough;
# list it for every mac size, as Receptor does).
check: gen
    @[ "{{app}}" != "CHANGEME" ] || { echo "icon gate arms once the app is named"; exit 0; }; \
      f=$(jq -r '[.images[] | select(.idiom == "mac") | .filename // empty][0] // empty' \
      App/Assets.xcassets/AppIcon.appiconset/Contents.json); \
      [ -n "$f" ] && [ -f "App/Assets.xcassets/AppIcon.appiconset/$f" ] \
      || { echo "AppIcon.appiconset has no mac icon image - add a 1024px PNG and list it for the mac sizes"; exit 1; }; \
      [ "$(shasum -a 256 "App/Assets.xcassets/AppIcon.appiconset/$f" | cut -d' ' -f1)" != "08557638b0ed923eb8595052c88798e51fa6d7be240417ffd88048af73494cf2" ] \
      || { echo "AppIcon.png is still the template placeholder - design a real icon (see the icons skill)"; exit 1; }
    xcodebuild -project {{app}}.xcodeproj -scheme {{app}} \
      -destination "platform=macOS" \
      CODE_SIGNING_ALLOWED=NO build

# Debug build launched from build/ - never installed to /Applications
run: gen
    xcodebuild -project {{app}}.xcodeproj -scheme {{app}} \
      -destination "platform=macOS" -configuration Debug \
      -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
    open "build/DerivedData/Build/Products/Debug/{{app}}.app"
    @echo "running build/DerivedData/Build/Products/Debug/{{app}}.app"

# auto-fix formatting (swift-format ships with Xcode 16+; no-op if missing)
fmt:
    @command -v swift-format >/dev/null \
      && swift-format format --in-place --recursive App Tests \
      || echo "swift-format not found — skipping"

# unsigned Release build into build/ (local smoke + what CI signs/notarizes)
build: gen
    xcodebuild -project {{app}}.xcodeproj -scheme {{app}} \
      -destination "platform=macOS" \
      -configuration Release \
      -derivedDataPath build/DerivedData \
      CODE_SIGNING_ALLOWED=NO build
    rm -rf "build/{{app}}.app"
    ditto "build/DerivedData/Build/Products/Release/{{app}}.app" "build/{{app}}.app"
    @echo "built build/{{app}}.app (unsigned)"

# pre-release: Release build copied to ~/Applications on this Mac or MAC_INSTALL_HOST, then opened
install: build
    #!/usr/bin/env bash
    set -euo pipefail
    artifact="$PWD/build/{{app}}.app"
    dest="Applications/{{app}}.app"
    host="{{mac_install_host}}"
    if [ -z "$host" ]; then
      mkdir -p ~/Applications; pkill -x "{{app}}" || true
      rsync -a --delete "$artifact/" ~/"$dest/"
      open ~/"$dest"
    else
      ssh="ssh -o ConnectTimeout=5"
      $ssh "$host" "mkdir -p ~/Applications; pkill -x '{{app}}'; true" \
        && rsync -a --delete -e "$ssh" "$artifact/" "$host:$dest/" \
        && $ssh "$host" "open ~/'$dest'" \
        || { echo "install failed: $host is not reachable"; echo "artifact: $artifact"; \
             echo "install: MAC_INSTALL_HOST=$host just install"; exit 1; }
    fi
    echo "installed ~/$dest${host:+ on $host}"

# --- project-specific ---
