#!/bin/sh
# Redraws the app icon and launch artwork into Assets.xcassets. Needs only Xcode.
set -e
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
A=KashirWords
xcrun swiftc -swift-version 6 -parse-as-library -o "$OUT/brand" Tools/BrandArt.swift \
  $A/DesignSystem/ColourBlock.swift $A/DesignSystem/DesignSystem.swift $A/DesignSystem/Typography.swift $A/DesignSystem/Glyphs.swift \
  $A/Mascot/MascotView.swift $A/Mascot/MascotChoreography.swift \
  $A/Environments/*.swift
"$OUT/brand" "${1:-$A/Assets.xcassets}"
