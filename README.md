# Fermium Kit

Shared release tooling for Fermium apps: the signing, notarisation, DMG, website publish and Homebrew scripts, and the reusable GitHub Actions workflows that call them. Each app keeps its own `scripts/build-app.sh` and a small `packaging/release.conf`, and takes everything else from here.

## What is in it

- `scripts/`: sign, notarise, verify, package, build the DMG and its background, render the icon, check the build number, publish to fermium.ltd.uk, bump the Homebrew cask
- `.github/workflows/mac-release.yml`: tag to signed, notarised release for a Mac app
- `.github/workflows/mac-ci.yml`: build, test, sign (never notarise) and upload for a Mac app
- `.github/workflows/ios-ci.yml`: package tests and a simulator build for an iOS app

## Planned products

- Mac apps: in use by the first apps moving over
- iOS apps: CI now, TestFlight upload later

## Releasing

See [docs/RELEASING.md](docs/RELEASING.md) for the release.conf keys, the secrets, caller workflows, dry runs and rollback.
