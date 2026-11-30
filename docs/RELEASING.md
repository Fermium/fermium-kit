# Releasing a Fermium Mac app

Push a tag `vX.Y.Z` on `main`. The app's `release.yml` calls `mac-release.yml` from this kit, which builds on an Apple silicon runner, signs with the Developer ID, notarises, creates a GitHub Release, publishes to fermium.ltd.uk and bumps the cask in Fermium/homebrew-tap.

## What an app provides

- `scripts/build-app.sh` (or the script named by `BUILD_SCRIPT`): builds `build/<NAME>.app`, run from the repo root
- `packaging/release.conf`: a shell file the kit sources
- `Resources/Info.plist` (or the path set in the workflow): carries the version and build number, stamped from the tag
- `packaging/homebrew/<slug>.rb`: the cask, copied to the tap with the version and hash filled in
- Optional: `Resources/dmg-background.tiff`, `docs/brand/dmg-background.svg`, `docs/brand/icon.svg`

### release.conf

| Key | Default | What |
| --- | --- | --- |
| `NAME` | CFBundleName of `PLIST` | app bundle name, as in `build/<NAME>.app`, for example `USB Atlas` |
| `STEM` | `NAME` without spaces | file stem of the artifacts, for example `USBAtlas` gives `USBAtlas-1.2.3.dmg` |
| `PLIST` | `Resources/Info.plist` | the Info.plist the version is stamped into |
| `ARTIFACT` | `dmg` | `dmg` builds a DMG and a zip, `zip` builds only the zip |
| `BUILD_SCRIPT` | `scripts/build-app.sh` | the script that builds `build/<NAME>.app`, run from the repo root with `VERSION`, `BUILD_NUMBER` and `UNIVERSAL` exported; `BUILD_NUMBER` is the workflow run number, or 1 locally |
| `APP_PATH` | `build/<NAME>.app` | where the build script leaves the app, for builds that write elsewhere, for example `build/release/Peel Good Inc.app` |
| `UNIVERSAL` | `0` | `1` is passed to `build-app.sh` to ask for a universal binary |

The DMG layout reads these optional keys, or the same names from the environment:

| Key | Default |
| --- | --- |
| `DMG_WIN_W`, `DMG_WIN_H` | `660`, `400` |
| `DMG_WIN_X`, `DMG_WIN_Y` | `200`, `120` |
| `DMG_ICON_SIZE` | `128` |
| `DMG_APP_POS` | `165, 190` |
| `DMG_APPS_POS` | `495, 190` |
| `VOLNAME` | `NAME` |
| `DMG_BACKGROUND` | `Resources/dmg-background.tiff` |

Example:

    NAME="USB Atlas"
    STEM=USBAtlas
    ARTIFACT=dmg
    UNIVERSAL=0

## Caller workflows

`.github/workflows/release.yml` in the app:

    name: release

    on:
      push:
        tags: ["v[0-9]+.[0-9]+.[0-9]+"]
      workflow_dispatch:

    permissions:
      contents: write

    jobs:
      release:
        uses: Fermium/fermium-kit/.github/workflows/mac-release.yml@v0.1.0
        with:
          kit-ref: v0.1.0
          dry-run: ${{ github.event_name == 'workflow_dispatch' }}
        secrets: inherit

`.github/workflows/ci.yml` in the app:

    name: ci

    on:
      push:
        branches: [main]
      pull_request:

    permissions:
      contents: read

    jobs:
      ci:
        uses: Fermium/fermium-kit/.github/workflows/mac-ci.yml@v0.1.0
        with:
          kit-ref: v0.1.0
          smoke: |
            "build/USB Atlas.app/Contents/MacOS/USBAtlas" --snapshots build/snapshots
        secrets: inherit

Pin `kit-ref` to the same tag as the `uses:` ref, so the workflow and the scripts it runs are one version.

### mac-release.yml inputs

| Input | Default | What |
| --- | --- | --- |
| `slug` | repository name | the app's name on fermium.ltd.uk and in the tap |
| `kit-ref` | `main` | the kit tag or branch whose scripts run |
| `xcode` | `26.6` | Xcode version |
| `runner` | `macos-26` | runner label |
| `run-tests` | `true` | run `swift test` before packaging |
| `publish` | `true` | publish to fermium.ltd.uk |
| `cask-source` | `fermium` | `fermium` bumps the tap after the website has the release, `github-release` after the GitHub Release exists |
| `tap-required` | `false` | fail instead of warning when `TAP_GITHUB_TOKEN` is missing |
| `formula` | empty | name of a formula in `packaging/homebrew/` to bump next to the cask, with the tag's source archive as its url |
| `plist` | `Resources/Info.plist` | the Info.plist to stamp |
| `stamp-plist` | `true` | stamp `CFBundleShortVersionString` and `CFBundleVersion` into `plist` before building; set `false` when the build script generates its own Info.plist from `VERSION` and `BUILD_NUMBER` |
| `swiftpm-cache` | `false` | cache the SwiftPM checkouts and artifacts between runs |
| `dry-run` | `false` | see below |
| `release-notes` | empty | plain text used first as the release notes; ignored when empty or when it starts with `http` |

### mac-ci.yml inputs

`slug`, `kit-ref`, `xcode`, `runner`, and `smoke`, extra shell that runs against the built app in `build/`. CI signs with the Developer ID when the secrets exist and never notarises, because notarising waits on Apple and belongs to releases.

### ios-ci.yml inputs

`xcode`, `runner`, `scheme` and `project`. It runs `swift test` on the package and, when `scheme` is set, builds that scheme for the iOS simulator.

## Release notes

Every release carries short plain text notes, never a URL. They go to the website as `releaseNotes` and are the GitHub Release body. `scripts/release-notes.sh <version>` picks the first usable source:

1. The `release-notes` input
2. `RELEASE_NOTES.md` in the app repo root; when it has a section headed `## <version>` only that section's body is used, otherwise the whole file
3. The annotated tag message
4. The subject of the tagged commit

A source that is empty or only a URL is skipped. The text is cut to 1500 characters, heading `#` markers are removed and bullets become `- `. A dry run prints the notes and publishes nothing. `publish-fermium.sh` refuses notes that start with `http://` or `https://`.

To write them, put them in `RELEASE_NOTES.md` or in the tag message (`git tag -a vX.Y.Z -m ...`):

- Use plain, active voice and keep it short
- Write one bullet per change, starting with a verb
- Leave the full stop off single-line items
- Do not use em or en dashes
- Do not link to a changelog

Example:

    ## 1.2.3

    - Fix the menu bar icon missing after sleep
    - Add a shortcut to copy the last result

`scripts/test-release-notes.sh` covers the four sources and the URL rejection, and runs in the kit's CI.

## Signing and notarisation

Every release is signed with Developer ID Application: Fermium LTD (26GT67Z7CV) with the hardened runtime and a secure timestamp, then notarised by Apple and stapled. macOS opens it without a warning and keeps its permissions across updates, because the signature stays the same.

`scripts/package-release.sh <version> [dist]` does it all, from the app's repo root:

1. The app's `scripts/build-app.sh` builds the app and `sign-app.sh` signs it inside out
2. `notarize.sh` sends the app to Apple's notary service and staples the ticket
3. `make-dmg.sh` packs the stapled app into the DMG, which is signed, notarised and stapled too (skipped for `ARTIFACT=zip`)
4. `verify-signature.sh` checks the result the way Gatekeeper does

## Secrets

| Secret | What |
| --- | --- |
| `DEVELOPER_ID_P12` | the Developer ID Application identity, a base64 .p12 |
| `DEVELOPER_ID_P12_PASSWORD` | its password |
| `NOTARY_KEY_P8` | App Store Connect API key for notarytool, base64 .p8 |
| `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` | that key's id and issuer |
| `SPARKLE_ED_KEY` | the app's own EdDSA private key; Sparkle installs an update only when its signature matches `SUPublicEDKey` |
| `FERMIUM_PUBLISH_TOKEN` | publishes this app only on fermium.ltd.uk, minted with `scripts/app-token.mjs` in Fermium/website |
| `TAP_GITHUB_TOKEN` | fine-grained token with Contents read and write on the tap only |

The first five are org secrets. On GitHub Free they reach only public repos, so private repos carry the same five as repo secrets. The other three are per app.

The signing keychain also holds the Developer ID G2 intermediate certificate, fetched from Apple, in case the .p12 was exported without its chain.

A release without the signing secrets fails rather than ship an unsigned build. Without `SPARKLE_ED_KEY` the release builds but is not offered as an update. Without `FERMIUM_PUBLISH_TOKEN` or `TAP_GITHUB_TOKEN` the job warns and skips.

## Build numbers

The build number is the run number of the release workflow, stamped as CFBundleVersion. `check-build-number.sh` reads the app's appcast on fermium.ltd.uk and fails the release when the number is not greater than the highest published `sparkle:version`, since Sparkle would not offer it.

## Dry runs

Run the release workflow by hand from the Actions tab (`workflow_dispatch`). With `dry-run` on, the version is `0.0.0-dry` and the run builds, signs and packages, then stops. It skips the build number check, the GitHub Release, the website and the tap. Without signing secrets it builds ad hoc. The artifact stays on the run for inspection.

## Rollback

Never move or re-push a tag. To roll back, fix the problem and push a new tag. Its run number is higher, so Sparkle offers it as an update over the bad one. Delete the bad GitHub Release by hand if it should not stay.

## Locally

The identity and a notarytool profile called `fermium-notary` are in the login keychain. From the app's repo root:

    SIGN_IDENTITY="Developer ID Application: Fermium LTD (26GT67Z7CV)" ../fermium-kit/scripts/package-release.sh 1.2.3

Add `NOTARIZE=0` to sign without notarising. Without `SIGN_IDENTITY`, builds are ad hoc signed.

## Renewing the certificate

The Developer ID certificate expires on 30 Dec 2027. Make a new one in the Apple Developer account, export it from Keychain Access as a .p12 with a new password, and set `DEVELOPER_ID_P12` and `DEVELOPER_ID_P12_PASSWORD` again, on the org with `gh secret set --org Fermium --visibility selected --repos ...` and on each private repo with `gh secret set -R Fermium/<repo>`.

## Homebrew

The cask is `packaging/homebrew/<slug>.rb` in the app. The release copies it to the tap with the version and sha256 filled in, so changes to it ship with the release.
