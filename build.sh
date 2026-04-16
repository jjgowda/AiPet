#!/bin/bash
# Build and package Joni as a macOS app bundle
set -e

cd "$(dirname "$0")"

BUNDLE="Joni.app"
INSTALL_PATH="/Applications/Joni.app"
BUNDLE_ID="com.joni.app"

echo "🔨 Building Joni..."
swiftc -g -O -o Joni \
  AiPet/main.swift \
  AiPet/AppDelegate.swift \
  AiPet/PetController.swift \
  AiPet/PetState.swift \
  AiPet/PetView.swift \
  AiPet/ScreenReader.swift \
  AiPet/AppSearcher.swift \
  AiPet/ChatPopover.swift \
  AiPet/VoiceController.swift \
  AiPet/ScreenInteractor.swift \
  AiPet/AIService.swift \
  -framework AppKit \
  -framework CoreVideo \
  -framework Vision \
  -framework ScreenCaptureKit \
  -framework Speech \
  -framework AVFoundation \
  2>&1 | grep -v "warning:"

echo "📦 Packaging app bundle..."
mkdir -p "$BUNDLE/Contents/MacOS"
mkdir -p "$BUNDLE/Contents/Resources"
cp Joni "$BUNDLE/Contents/MacOS/Joni"
cp AppIcon.icns "$BUNDLE/Contents/Resources/AppIcon.icns"

# Copy Info.plist so bundle ID and executable name are correct
cp Info.plist "$BUNDLE/Contents/Info.plist"

echo "🔏 Signing with stable identity..."
# Use --identifier to keep the same identity across rebuilds
# This prevents macOS from treating each build as a new app
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$BUNDLE"

echo "📲 Installing to /Applications..."
# Kill existing instance before replacing
pkill -f "Joni.app" 2>/dev/null || true
sleep 1

rm -rf "$INSTALL_PATH"
cp -R "$BUNDLE" "$INSTALL_PATH"

echo ""
echo "✅ Done! Joni is installed."
echo "🚀 Launch from Spotlight: type 'Joni'"
echo "🚀 Or open from: $INSTALL_PATH"
echo ""

# Auto-launch
open "$INSTALL_PATH"
