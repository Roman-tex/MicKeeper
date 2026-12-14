#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
./scripts/build.sh Release
app_path="$project_dir/.build/xcode/Build/Products/Release/MicKeeper.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app_path/Contents/Info.plist")"

# dmgbuild writes the Finder window layout without scripting Finder, so the
# result is identical locally and on headless CI. It is a build-time tool only,
# installed into a private virtual environment from hash-pinned requirements.
requirements="$project_dir/scripts/dmg/requirements.txt"
venv="$project_dir/.build/dmgbuild-venv"
python="${PYTHON:-python3}"
if ! "$python" -c 'import sys; sys.exit(sys.version_info < (3, 11))'; then
    echo "Packaging needs Python 3.11 or later; point PYTHON at one." >&2
    exit 1
fi
if ! "$venv/bin/dmgbuild" --help >/dev/null 2>&1 || ! cmp -s "$requirements" "$venv/requirements.txt"; then
    rm -rf "$venv"
    "$python" -m venv "$venv"
    "$venv/bin/python" -m pip install --quiet --disable-pip-version-check --require-hashes -r "$requirements"
    cp "$requirements" "$venv/requirements.txt"
fi

# Window background at 1x and 2x, combined so Finder picks the Retina variant.
art_dir="$project_dir/.build/dmg"
rm -rf "$art_dir" && mkdir -p "$art_dir"
swift scripts/dmg/make-background.swift "$art_dir"
tiffutil -cathidpicheck "$art_dir/background.png" "$art_dir/background@2x.png" -out "$art_dir/background.tiff"

mkdir -p dist
# A version-free file name keeps releases/latest/download/MicKeeper.dmg stable.
dmg="dist/MicKeeper.dmg"
# On hosted CI runners the freshly attached volume occasionally disappears
# while dmgbuild copies into it; a clean retry succeeds.
for attempt in 1 2 3; do
    rm -f "$dmg"
    if "$venv/bin/dmgbuild" -s scripts/dmg/settings.py \
        -D app="$app_path" -D background="$art_dir/background.tiff" "MicKeeper" "$dmg"; then
        break
    fi
    if [[ $attempt == 3 ]]; then
        echo "dmgbuild failed three times" >&2
        exit 1
    fi
    echo "dmgbuild failed (attempt $attempt), retrying" >&2
    sleep 5
done
hdiutil verify "$dmg"
(cd dist && shasum -a 256 MicKeeper.dmg > MicKeeper.dmg.sha256)
echo "Created: $project_dir/$dmg (MicKeeper $version, universal)"
