#!/usr/bin/env bash
# Build, sign, notarize and package PrayerBar for a GitHub release and the Homebrew cask.
#
# Usage:  scripts/release.sh 2.0.0             build only
#         scripts/release.sh 2.0.0 --publish   also create the GitHub release and update the Homebrew cask
# Env:    NOTARY_PROFILE  notarytool keychain profile (default macmonitor-notary)
#         SIGN_IDENTITY   codesign identity (default "Developer ID Application")
#         GITHUB_REPO     release repo (default mohamadlawand087/Mac-prayer)
#         TAP_DIR         local clone of the tap (default ../homebrew-tap)
# Output: dist/PrayerBar-<version>.zip and its SHA-256.
set -euo pipefail

STEP="startup"
trap 'echo "release.sh FAILED during step: ${STEP}" >&2' ERR
die() { echo "error: $*" >&2; exit 1; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
VERSION="${1:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-macmonitor-notary}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
GITHUB_REPO="${GITHUB_REPO:-mohamadlawand087/Mac-prayer}"
TAP_DIR="${TAP_DIR:-$ROOT/../homebrew-tap}"
PUBLISH=0
[[ "${2:-}" == "--publish" ]] && PUBLISH=1
CASK="$TAP_DIR/Casks/prayerbar.rb"
# Push with the gh login, so it works whether or not an SSH key is loaded.
gitpush() { git -C "$1" -c credential.helper= -c credential.helper='!gh auth git-credential' push "${@:2}"; }

STEP="preflight"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.2.3. Usage: scripts/release.sh <version>"
# notarytool and stapler ship with full Xcode, not the Command Line Tools.
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun --find notarytool >/dev/null 2>&1 || die "xcrun notarytool not available (check DEVELOPER_DIR=${DEVELOPER_DIR})"
security find-identity -v -p codesigning | grep -q "$SIGN_IDENTITY" || die "no '${SIGN_IDENTITY}' certificate in the keychain"
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
  || die "notarytool profile '${NOTARY_PROFILE}' is missing. Run: xcrun notarytool store-credentials ${NOTARY_PROFILE}"

if (( PUBLISH )); then
  command -v gh >/dev/null || die "gh (GitHub CLI) is needed for --publish"
  [[ -f "$CASK" ]] || die "cask not found at $CASK (set TAP_DIR)"
  [[ -z "$(git status --porcelain)" ]] || die "commit your changes first: the release is tagged from the pushed main branch"
  [[ -z "$(git -C "$TAP_DIR" status --porcelain)" ]] || die "the tap clone at $TAP_DIR has uncommitted changes"
  gh release view "v${VERSION}" --repo "$GITHUB_REPO" >/dev/null 2>&1 && die "release v${VERSION} already exists"
fi

STEP="swift build (universal)"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/PrayerBar"

STEP="assemble bundle"
DIST="$ROOT/dist"
APP="$DIST/PrayerBar.app"
ZIP="$DIST/PrayerBar-${VERSION}.zip"
rm -rf "$APP" "$ZIP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/PrayerBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
IFS=. read -r MAJOR MINOR PATCH <<<"$VERSION"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" \
                        -c "Set :CFBundleVersion $((MAJOR * 10000 + MINOR * 100 + PATCH))" "$APP/Contents/Info.plist"

STEP="codesign"
codesign --force --options runtime --timestamp \
  --entitlements Resources/PrayerBar.entitlements --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

STEP="notarytool submit"
SUBMIT_ZIP="$DIST/PrayerBar-notarize.zip"
ditto -c -k --keepParent "$APP" "$SUBMIT_ZIP"
xcrun notarytool submit "$SUBMIT_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
rm -f "$SUBMIT_ZIP"

STEP="stapler staple"
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"

STEP="package"
ditto -c -k --keepParent "$APP" "$ZIP"
SHA256="$(shasum -a 256 "$ZIP" | awk '{print $1}')"

echo
echo "Built   $ZIP"
echo "SHA-256 $SHA256"

if (( ! PUBLISH )); then
  echo "Not published. Re-run with --publish to create the GitHub release and update the cask."
  exit 0
fi

STEP="push source"
gitpush "$ROOT" origin HEAD

STEP="gh release create"
gh release create "v${VERSION}" "$ZIP" --repo "$GITHUB_REPO" --title "PrayerBar ${VERSION}" --generate-notes

STEP="update cask"
git -C "$TAP_DIR" pull --quiet --ff-only
sed -i '' -E -e "s/^  version \"[^\"]+\"/  version \"${VERSION}\"/" \
             -e "s/^  sha256 \"[^\"]+\"/  sha256 \"${SHA256}\"/" "$CASK"
grep -q "sha256 \"${SHA256}\"" "$CASK" || die "could not update $CASK"
git -C "$TAP_DIR" commit --quiet -am "prayerbar ${VERSION}"
gitpush "$TAP_DIR"

echo "Published v${VERSION}. Users get it with: brew upgrade --cask prayerbar"
