# AGENTS.md

Native macOS app (SwiftUI, macOS 14+), cloud-built and cloud-signed. This is
the template for personal Mac apps distributed via Alex's Homebrew tap —
menu-bar extras, utilities, WKWebView wrappers, anything needing native macOS
APIs. iPhone app → `ios-app`; TestFlight/App Store → `appstore-app`; could be
a website → `cf-site` (see the `infra` skill).

## Architecture: release by tag → cask → nix

There is NO deploy verb and no local signing. The release pipeline:

1. Push a tag `vX.Y.Z` → `.github/workflows/release.yml` runs on a macOS
   runner: unsigned Release build → Developer ID signing (cert pulled from
   the shared 1Password `Apple Signing` vault into a temp keychain, destroyed
   after) → notarization (`notarytool`) → staple → zip → GitHub release.
2. The same run rewrites `Casks/<app>.rb` in
   `github.com/alexjmiller5/homebrew-tap` (version, sha256, release-asset
   url) and pushes.
3. Alex's Macs consume it declaratively:
   `homebrew.casks = ["alexjmiller5/tap/<app>"]` in nix-config, then rebuild.
   ALWAYS fully qualify the token — a bare token resolves against
   homebrew/cask first and can collide (bare "gemini" is MacPaw's disk
   cleaner). Check with `brew info --cask <token>` before choosing it. The
   tap must be trusted once per machine (`brew trust alexjmiller5/tap` —
   in nix-config's MANUAL). Never install the app imperatively.

After pushing a tag, verify with `gh run watch <id> --exit-status` — never
assume the release succeeded.

The `.xcodeproj` is NOT committed: `project.yml` (XcodeGen) is the source of
truth; `just gen` regenerates it. Never hand-edit the pbxproj. New files
under `App/` are picked up on the next `just gen`.

## Stack

Swift + SwiftUI · XcodeGen (`brew install xcodegen`) · XCTest · just ·
GitHub Actions (macOS runner) · Developer ID + hardened runtime +
notarization · Homebrew cask distribution.

## Commands

Standard verb set (see global AGENTS.md):

| Command | Purpose |
|---|---|
| `just gen` | Regenerate xcodeproj from project.yml |
| `just dev` | gen + open Xcode |
| `just test` | Unit tests, no signing |
| `just check` | Unsigned macOS build — the CI gate |
| `just fmt` | swift-format in place (no-op if missing) |
| `just build` | Unsigned Release build into `build/` (CI signs this) |

No `deploy`: releasing = `git tag vX.Y.Z && git push origin vX.Y.Z`.

## Conventions

- **Analytics: PostHog, OPT-IN per project** (house standard when wanted -
  one shared PostHog Cloud project across ALL of Alex's apps, web + native,
  segmented by the `app` super property = the bundle id). The wiring ships
  in `App/App.swift`; at scaffold time ASK Alex whether this app gets
  analytics:
  - **Personal/internal apps default to NO** - an audience of one produces
    no data worth reading. Declined → delete the `PostHog` package + both
    targets' `- package: PostHog` dependencies from `project.yml`, and
    strip the import, `posthogAPIKey` constant, and `init()` from
    `App/App.swift`.
  - Adopted → fill the `posthogAPIKey` constant from the shared 1P item
    `op://4eeyrkqibibn7k4j6rz2fbzvxm/2o56i67jtrxwegu5oqof2ndppy/credential`
    ("PostHog Project API Key", AI Agent vault) - publishable key, not a
    secret, so it lives in source. Capture explicit named events with
    `PostHogSDK.shared.capture("event")`; no autocapture is enabled, keep
    it that way (free-tier event budget + narrow App Store privacy labels:
    Identifiers + Usage Data, not linked to identity, no ATT prompt).

## TDD

Write the test first (`Tests/`), then the code. Replace the scaffold test in
`Tests/AppTests.swift` with real tests for core logic; mutation-test them
(break the code, confirm the test fails).

## New-project checklist (delete this section after setup)

1. `grep -rn CHANGEME .` → replace every hit (project.yml, justfile,
   ContentView.swift, Tests, .env.tpl, release.yml — cask token + desc —
   README.md). App name is PascalCase; bundle id stays
   `com.alexmiller.<lowercase-app>`; cask token is the lowercase app name.
   Also ASK Alex whether this app gets analytics (personal/internal apps
   default no → delete the PostHog wiring per the Conventions bullet);
   adopted → fill `posthogAPIKey` in `App/App.swift` from the shared 1P
   item (ID ref in the Conventions bullet above).
2. `just gen && just check && just test` — must pass clean.
3. Add at least one project-vault ref to `.env.tpl` (see its comment block),
   then Alex runs `op-project-bootstrap .env.tpl --repo <owner/name>` —
   creates the project vault + `-ci` service account (granted read on the
   project vault AND `Apple Signing`) and sets the repo's
   `OP_SERVICE_ACCOUNT_TOKEN`.
4. Create the GH repo (description + topics per the repo-metadata skill),
   push main, confirm `check.yml` is green.
5. First release: `git tag v0.1.0 && git push origin v0.1.0`, then
   `gh run watch --exit-status`. Add `homebrew.casks = ["alexjmiller5/tap/<app>"]` to
   nix-config; Alex rebuilds.

## Hardcoded owner assumptions

The code is generic, but the pipeline is wired to Alex's setup:
`DEVELOPMENT_TEAM: 467A4PRB8F` + `bundleIdPrefix: com.alexmiller`
(project.yml), the shared 1Password `Apple Signing` vault (Developer ID
cert, ASC API key, tap push token — see `.env.tpl`), the tap repo
`alexjmiller5/homebrew-tap`, and his paid Apple Developer Program
membership (Developer ID certs require it).
