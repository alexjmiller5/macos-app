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
| `just run` | Debug build launched from `build/`, never installed to /Applications |
| `just fmt` | swift-format in place (no-op if missing) |
| `just build` | Unsigned Release build into `build/` (CI signs this) |
| `just install` | Pre-release for Alex: `just build` copied to `~/Applications/<App>.app` (beside the cask in `/Applications`) and opened; `MAC_INSTALL_HOST` = ssh host of the Mac that gets it, unset = this Mac |

No `deploy`: releasing = `git tag vX.Y.Z && git push origin vX.Y.Z`.
A release happens only when Alex asks for one; ordinary changes never touch
the version. When to release and which number: the `semver` skill.

## Conventions

- **Analytics: PostHog, OPT-IN per project** (house standard when wanted -
  every adopting app gets its OWN PostHog Cloud project). The wiring ships
  in `App/App.swift`; at scaffold time ASK Alex whether this app gets
  analytics:
  - **Personal/internal apps default to NO** - an audience of one produces
    no data worth reading. Declined → delete the `PostHog` package + both
    targets' `- package: PostHog` dependencies from `project.yml`, and
    strip the import, `posthogAPIKey` constant, and `init()` from
    `App/App.swift`.
  - Adopted → the agent CREATES a PostHog project for this app and fills
    its publishable `phc_` token into the `posthogAPIKey` constant (it is
    not a secret, so it lives in source). Management key = "AI Agent
    PostHog Personal API Key"
    (`op://4eeyrkqibibn7k4j6rz2fbzvxm/mmwl3dsd7kbsfc62osuj43ovvm/credential`),
    org `01a06053-2eab-0000-6350-0004810c636e`, US Cloud:
    ```bash
    KEY=$(op read "op://4eeyrkqibibn7k4j6rz2fbzvxm/mmwl3dsd7kbsfc62osuj43ovvm/credential")
    curl -s -X POST -H "Authorization: Bearer $KEY" -H "Content-Type: application/json" \
      -d '{"name":"<project-slug>"}' \
      "https://us.posthog.com/api/organizations/01a06053-2eab-0000-6350-0004810c636e/projects/" \
      | jq -r .api_token   # → posthogAPIKey
    ```
    Free tier allows ONE project (the org's existing project - rename and
    reuse it for the first adopter instead of creating); more projects need
    Alex to add a card first - ask him, and remind him to SET BILLING
    LIMITS then (they default OFF once a card exists). Capture explicit
    named events with `PostHogSDK.shared.capture("event")`; no autocapture
    is enabled, keep it that way (event budget + narrow App Store privacy
    labels: Identifiers + Usage Data, not linked to identity, no ATT
    prompt).
- Version label: the Settings scene, or the main window's footer until there
  is one, shows `VersionLabel()` ("Version <short> (<build>)", small secondary
  text) from `App/VersionLabel.swift`. It reads `Bundle.main` at run time, so
  `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `project.yml` stay the
  single version source: no hardcoded copy, nothing beyond the public version.
  Keep it when restyling.

## Local prototype before CI

- Follow the `apple-dev` macOS prototype approval procedure before pushing
  or dispatching CI. Transfer the locally tested preview to the owner's Mac
  with `MAC_INSTALL_HOST=<testing-mac-ssh-host> just install` or the project's
  isolated preview recipe. Wait for the owner to test and approve the exact
  iteration before triggering CI.
- **CI hygiene.** Checks run on pushes to `main` and on pull requests and
  cancel superseded runs (`concurrency`, `cancel-in-progress`); cancelled
  runs send no failure mail. Slow UI or accessibility suites run on demand
  (`workflow_dispatch`) or before a release, never on every push, branch or
  tag. A workflow that needs secrets skips in the template repo itself.

## Verify

1. Logic: `just test` (write the test first).
2. The app on screen: `just run`, then look at and drive the window with the
   `mac-control` skill (screenshot, accessibility tree, clicks).
3. Alex tests and approves the local prototype. Then run CI on the approved
   change and follow the `semver` skill for release.
4. Users get it by tag (`vX.Y.Z` → signed, notarized cask); never hand-copy a
   build into /Applications.

Procedure and gotchas: the `apple-dev` skill.

## TDD

Write the test first (`Tests/`), then the code. Replace the scaffold test in
`Tests/AppTests.swift` with real tests for core logic; mutation-test them
(break the code, confirm the test fails).

## New-project checklist (delete this section after setup)

0. **App icon, non-negotiable.** Replace the grey placeholder
   `App/Assets.xcassets/AppIcon.appiconset/AppIcon.png` with a real
   1024×1024 icon, designed per the `icons` skill ("A project's own icon":
   macOS 26 rounded-square grid); `Contents.json` already
   lists it for every `mac` size (the same file for all is fine, Xcode
   downsamples). Once step 1 renames the app, `just check` fails while the placeholder
   is still there or the mac entries are missing. A
   multiplatform target that reuses an iOS icon set still needs the `mac`
   idiom entries - an `ios`-platform-only entry gives the Mac app no Dock
   icon (Offline Shazam shipped that way once).
1. `grep -rn CHANGEME .` → replace every hit (project.yml, justfile,
   ContentView.swift, Tests, .env.tpl, release.yml — cask token + desc —
   README.md). App name is PascalCase; bundle id stays
   `com.alexmiller.<lowercase-app>`; cask token is the lowercase app name.
   Also ASK Alex whether this app gets analytics (personal/internal apps
   default no → delete the PostHog wiring per the Conventions bullet);
   adopted → create this app's own PostHog project and fill `posthogAPIKey`
   in `App/App.swift` (API call in the Conventions bullet above).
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
