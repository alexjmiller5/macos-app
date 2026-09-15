# macOS app — standard verbs (see global AGENTS.md).
# No deploy verb: releasing = pushing a tag (see AGENTS.md "Releasing").

set shell := ["bash", "-cu"]

app := "CHANGEME"

default:
    @just --list

# regenerate the xcodeproj from project.yml (run after editing project.yml or adding files)
gen:
    xcodegen generate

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
    @jq -e '[.images[] | select(.idiom == "mac") | .filename // empty] | length > 0' \
      App/Assets.xcassets/AppIcon.appiconset/Contents.json >/dev/null \
      || { echo "AppIcon.appiconset has no mac icon image - add a 1024px PNG and list it for the mac sizes"; exit 1; }
    xcodebuild -project {{app}}.xcodeproj -scheme {{app}} \
      -destination "platform=macOS" \
      CODE_SIGNING_ALLOWED=NO build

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

# --- project-specific ---
