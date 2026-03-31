# SpatialAudio-AVP

A minimal visionOS proof of concept for spatial audio exploration on Apple Vision Pro.

## What it does
- Opens a mixed ImmersiveSpace from a standard SwiftUI window.
- Places three world-locked spheres around the user.
- Plays two looping mono layers per sphere: a **base** bed and a **detail** layer.
- Rebalances the mix as the listener moves, so the nearest sphere becomes more legible.
- Uses `WorldTrackingProvider.queryDeviceAnchor(atTimestamp:)` to read the headset pose.

## Running on device
1. Open `SpatialAudioFocusPOC.xcodeproj` in Xcode 26.2 or later.
2. Set your team and bundle identifier.
3. Build for Apple Vision Pro.
4. Tap **Open Demo** in the app window.
5. Walk toward each sphere to hear the detail layer bloom.

## Notes
- The project is intentionally lightweight: cached meshes/materials, six short preloaded mono loops, and a fixed-step runtime loop at ~45 Hz.
- If you want to scale this up to a larger scene, the next refactor would be moving the per-entity animation logic into a RealityKit `System` while keeping audio resource loading centralized.
