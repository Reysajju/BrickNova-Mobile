# Block Crush 🧱

"Block Crush" style brick-smash game — **Flutter** me bani, ek hi codebase se **Android + iOS + Web** teeno bante hain. Koi image/audio asset nahi — wood texture, brick tiles, gold logo, sab kuch procedurally draw hota hai, isliye app offline chalti hai aur bohot chhoti hai.

## Gameplay

- Ek tetromino (I, O, T, S, Z, J, L) upar wood-sky me hover karta hai
- **Drag** = piece left/right move karo • **Tap** = rotate • **Swipe down** = turant drop
- Piece terracotta wall me drill karta hai aur stair-stepped tunnel chhodta hai
- Impact pe bricks **V-shape wings** me udte hain, do diagonal debris piles ban ke settle hote hain
- Har brick = 10 points × combo multiplier (1.5s ke andar back-to-back pieces = combo x5 tak)
- 10 pieces per run • drill depth limited hai • Score + Best (saved) + PLAY AGAIN

Desktop/web keyboard: ← → move • ↑ / X rotate • Space / ↓ drop • Enter = play

## Project structure

```
lib/
├── main.dart              # app entry, orientation lock
├── core/                  # pure Dart game engine (testable, no Flutter imports)
│   ├── config.dart        # SAB TUNING CONSTANTS yahan hain
│   ├── rng.dart           # seeded random
│   ├── shapes.dart        # tetromino definitions (7 shapes x 4 rotations)
│   ├── wall.dart          # 45-col brick grid, kill/scan logic
│   ├── piece.dart         # falling/drilling piece state
│   ├── particles.dart     # V-burst particles + debris piles
│   ├── pixel_font.dart    # 5x5 voxel font
│   └── engine.dart        # state machine, scoring, combo, fx timing
├── render/
│   ├── atlas.dart         # procedural wood/brick/AO textures
│   └── game_painter.dart  # CustomPainter: wall, piece, particles, HUD, end card
└── ui/
    └── game_screen.dart   # ticker, gestures, keyboard, SharedPreferences
```

## Requirements

- Flutter SDK 3.x stable (`flutter --version` >= 3.24; banaya gaya 3.50.2 pe)
- Android ke liye: Android Studio / SDK tools
- iOS ke liye: **Mac + Xcode zaroori hai** (Apple ka rule hai — iOS build sirf macOS pe hota hai)

## Commands

```bash
# dependencies
flutter pub get

# Android phone pe run (USB debugging on karo)
flutter run

# Android APK (release, phone pe install karne ke liye)
flutter build apk --release
# output: build/app/outputs/flutter-apk/app-release.apk

# iOS (sirf Mac pe)
open ios/Runner.xcworkspace   # Xcode me team/signing set karo
flutter run -d iphone         # ya simulator pe
flutter build ipa             # App Store upload ke liye

# Web (kisi bhi static host pe daal do)
flutter build web --release   # output: build/web
```

iOS pe pehli baar: Xcode me `Runner` > Signing & Capabilities me apni **Team** select karni hogi, phir `flutter run` ya App Store se deploy.

## Tuning

Sab game numbers `lib/core/config.dart` me hain — pieces per run, drill depth, burst sizes, speeds, colors, etc. Values badlo aur turant naya balance ready.

## Tech notes

- Rendering: single `CustomPaint` + pre-rendered texture tiles (fast on mobile)
- Koi third-party package sirf `shared_preferences` (best score save karne ke liye)
- Audio v1 me system click sounds + haptics hai; real sounds baad me assets se add kiye ja sakte hain
- `?autostart=1&fast=1&pieces=N` URL params (web) testing ke liye hain — release me ignore karo
