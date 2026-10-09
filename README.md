# CHANGEME

One-sentence description of the app.

## Develop

```bash
brew install xcodegen just   # once per machine
just dev                     # generate xcodeproj + open Xcode
just test                    # unit tests (no signing)
just check                   # unsigned build (CI gate)
just run                     # Debug build launched from build/
just build                   # unsigned Release build into build/
just install                 # build/ copied to ~/Applications (MAC_INSTALL_HOST: another Mac)
```

## Releasing

```bash
git tag vX.Y.Z && git push origin vX.Y.Z
```

CI does the rest: builds, Developer-ID-signs, notarizes, staples, publishes
a GitHub release, and bumps `Casks/CHANGEME.rb` in
[alexjmiller5/homebrew-tap](https://github.com/alexjmiller5/homebrew-tap).

Consume declaratively via nix-config:

```nix
homebrew.taps = [ "alexjmiller5/tap" ];
homebrew.casks = [ "CHANGEME" ];
```

(Or imperatively elsewhere: `brew install --cask alexjmiller5/tap/CHANGEME`.)

## Manual steps

None beyond the shared signing setup: the 1Password `Apple Signing` vault
(Developer ID Application cert, App Store Connect API key, tap push token)
must exist, and this repo's `OP_SERVICE_ACCOUNT_TOKEN` secret must point at
a service account that can read it — both created once via
`op-project-bootstrap` (see AGENTS.md checklist).
