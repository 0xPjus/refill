#!/bin/bash
# Packs the app from build.sh into build/Refill.dmg. Needs dmgbuild (pip install dmgbuild).
set -euo pipefail
cd "$(dirname "$0")/.."
rm -f "build/Refill.dmg"
dmgbuild -s Scripts/dmg/settings.py "Refill" "build/Refill.dmg"
(cd build && shasum -a 256 "Refill.dmg" > "Refill.dmg.sha256")
