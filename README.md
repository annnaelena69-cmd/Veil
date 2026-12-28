# VEIL: Mobile Survival

VEIL is an original 3D mobile survival sandbox prototype built with Godot 4. It is designed for Android **64-bit ARM64 (arm64-v8a) only**; no 32-bit ARM build is targeted.

## Current features
- Procedural 3D forest world with a large walkable area
- Third-person character and touchscreen movement
- Five roaming survivor NPCs with names and simple autonomous wandering
- Talk interaction when a survivor is nearby
- Gather wood, stone and berries
- Craft planks from wood
- Free-placement building mode with shelters and walls
- Day/night lighting cycle
- Procedurally generated primitive art; no copyrighted game assets

## Open and run
1. Install Godot 4.3 or newer.
2. Import `project.godot`.
3. Open `scenes/main.tscn` and press Play.
4. For Android export, configure Godot's Android SDK/JDK and export templates, then create an Android preset with **arm64-v8a enabled** and **arm32-v7a disabled**.

## Mobile controls
- Drag on the lower-left portion of the screen to move.
- Tap GATHER near trees, rocks or berry bushes.
- CRAFT converts 3 wood into 2 planks (or uses 2 berries for a ration).
- BUILD toggles construction mode.
- PLACE alternates between a shelter and a wall; gather the required materials first.
- TALK speaks to the nearest survivor.

## Status
This is an expanded playable prototype foundation, not a finished production game and not yet a tested or signed APK. Android support is configured as an ARM64-only target in the project documentation; an actual APK still requires an Android export environment and device testing.
