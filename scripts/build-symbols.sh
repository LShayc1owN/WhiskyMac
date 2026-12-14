#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYMBOL_OUTPUT="$(mktemp -d /private/tmp/whisky-symbols.XXXXXX)"
trap 'rm -rf "$SYMBOL_OUTPUT"' EXIT

# SwiftPM's CLI copies resources without compiling asset catalogs.
xcrun actool --compile "$SYMBOL_OUTPUT" --platform macosx \
  --minimum-deployment-target 15.0 --target-device mac \
  "$ROOT/Assets/Symbols/WhiskyMac.xcassets" \
  "$ROOT/Assets/Symbols/LemonSlice.xcassets" \
  "$ROOT/Assets/Symbols/LemonOpenSlice.xcassets" \
  "$ROOT/Assets/Symbols/CitrusLeaf.xcassets" \
  "$ROOT/Assets/Symbols/LemonLeaf.xcassets" \
  "$ROOT/Assets/Symbols/LemonFruit.xcassets" \
  "$ROOT/Assets/Symbols/AISuggestionEmpty.xcassets" \
  "$ROOT/Assets/Symbols/AISuggestionSingle.xcassets" \
  "$ROOT/Assets/Symbols/AISuggestionMultiple.xcassets" \
  "$ROOT/Assets/Symbols/AISuggestionLoading.xcassets"
cp "$SYMBOL_OUTPUT/Assets.car" "$ROOT/Sources/Whisk/WhiskyMacSymbols.bundle/Contents/Resources/Assets.car"
