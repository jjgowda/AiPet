# 🐱 AI Pet

A cute pixel-art pet that walks back and forth on your macOS dock! Inspired by [lil-agents](https://github.com/ryanstephen/lil-agents).

## Features

- 🐱🐶🐰 Choose between **Cat**, **Dog**, or **Bunny**
- 🚶 Smooth walking animation across your dock area
- 😴 Idle state with blinking animation
- 💭 Random thought bubbles with cute messages
- 🖱️ Click to interact — the pet reacts!
- 📋 Menu bar controls for pet type, speed, and size
- 🖥️ Transparent, always-on-top window that floats above the dock
- 🍎 Pure native macOS app — no npm, no Electron, just Swift

## Building

### With Xcode

1. Open `AiPet.xcodeproj` in Xcode
2. Hit **⌘R** to build and run

### From the terminal

```bash
cd AiPet
xcodebuild -project AiPet.xcodeproj -scheme AiPet -configuration Debug build
```

Or compile directly with `swiftc`:

```bash
cd AiPet
swiftc -o AiPet AiPet/main.swift AiPet/AppDelegate.swift AiPet/PetController.swift AiPet/PetState.swift AiPet/PetView.swift -framework AppKit -framework CoreVideo
./AiPet
```

## Menu Bar Controls

Click the 🐱 icon in your menu bar:

| Option | Description |
|--------|------------|
| **Pet** | Switch between Cat, Dog, or Bunny |
| **Speed** | Slow / Normal / Fast |
| **Size** | Small (48px) / Medium (64px) / Large (80px) |
| **Quit** | Exit the app |

## How It Works

- **AppKit + CVDisplayLink** for smooth 60fps animation
- Transparent borderless `NSWindow` positioned above the macOS dock
- Pixel art drawn directly on a `CGContext` (16×16 grid scaled up)
- Reads `com.apple.dock` preferences to calculate dock width and position
- Runs as an **accessory app** (no dock icon, menu bar only)

## Requirements

- macOS 13.0+ (Ventura or later)
- Xcode 15+ (for building)

## License

MIT
