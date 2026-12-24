#!/usr/bin/env bash
# Would the Mac app that is out now install this build as its update?
#   check-mac-update-accepted.sh <release folder> <arm64|x64>
#
# macOS only installs an update that meets the signing rule of the app it
# replaces, which names the Apple account behind the signature. 1.3.14 was
# signed by another account, and every installed Mac app refused it after the
# release was out. DOWNLOAD_PUBLIC_BASE_URL is where the release is served.
set -euo pipefail

release="$1"
arch="$2"
base="${DOWNLOAD_PUBLIC_BASE_URL:?Missing DOWNLOAD_PUBLIC_BASE_URL}"
base="${base%/}/latest"

list="$(find "$release" -maxdepth 1 -name '*-mac.yml' -exec basename {} \;)"
if [[ -z "$list" ]]; then
  echo "This source writes no update list, so no installed app will be offered this build."
  exit 0
fi
app="$(find "$release" -maxdepth 2 -name '*.app' -type d | head -n 1)"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
status="$(curl -sS --retry 3 -o "$work/list.yml" -w '%{http_code}' "$base/$list")"
if [[ "$status" == 404 ]]; then
  echo "::notice::$list is not published yet, so no installed app reads it."
  exit 0
fi
[[ "$status" == 200 ]] || { echo "Could not read $base/$list: HTTP $status" >&2; exit 1; }

zip="$(sed -nE 's/^ +(- )?url: +//p' "$work/list.yml" | grep -E -- "$arch\.zip$" || true)"
[[ -n "$zip" ]] || { echo "$list names no $arch zip to compare with." >&2; exit 1; }
curl -fsS --retry 3 -o "$work/live.zip" "$base/$zip"
ditto -x -k "$work/live.zip" "$work/live"
live="$(find "$work/live" -maxdepth 1 -name '*.app' -type d | head -n 1)"
rule="$(codesign -d -r- "$live" 2>/dev/null | sed -n 's/^designated => //p')"
[[ -n "$rule" ]] || { echo "The published app has no signing rule to compare with." >&2; exit 1; }

if codesign --verify --strict --test-requirement="=$rule" "$app"; then
  echo "$(sed -nE 's/^version: *//p' "$work/list.yml") accepts this build as its update."
else
  echo "::error::Installed $arch apps would refuse this build: it does not meet the signing rule of the published one. If the Apple account changed on purpose, give the app a new update list first (docs/RELEASE.md in the source, Mac update lists)."
  exit 1
fi
