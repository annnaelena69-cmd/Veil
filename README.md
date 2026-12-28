# VEIL: Mobile Survival

VEIL is an original 3D isometric survival-colony prototype made with Godot 4.4. It targets Android **ARM64 (arm64-v8a) only**.

## Current gameplay systems
- Orthographic 3D isometric camera and touch movement
- Large procedural forest valley with seven distant supply outposts
- Recruitable survivors at marked outposts; recruitment costs 3 food and requires available housing
- Colony housing capacity starts at 5 and increases by 2 for each constructed house
- Survivors have names, roles, hunger, energy, health, and autonomous movement
- Survivor work simulation: gatherers add wood, foragers add food, builders gradually construct camp fences, and medics restore survivor health
- Player health and hunger, food consumption, and a day/night cycle
- Nighttime infected that approach the player and survivors
- Sound-based infected investigation: footsteps, gathering, attacks, and vehicles can attract nearby infected
- Escalating night horde events that grow with the in-game day, with wave progress saved
- Nearby attack action to fend off infected
- Settlement construction: House, Fence, Storage, Workshop, Farm, Watchtower, Well, Clinic, Barracks, Greenhouse, Gate, Wall, Kitchen, Radio Tower, Water Tank, Armory, Lumber Mill, and Animal Pen
- Four seasonal cycles with changing ground colors and snowfall in winter
- Four infected variants: Walker, Runner, Brute, and Frostbitten (the frost variant appears in winter)
- Main menu with New Game, Continue, Settings, and Quit
- Save/load for resources, player state, settlement buildings, survivor roster, and horde progression
- Graphics quality toggle and FPS cap choices (30, 45, 60, 90, 120), saved between sessions
- Building selection, 45-degree rotation, placement preview, and resource costs
- Farm plots periodically produce food; greenhouses keep producing in winter and animal pens add food
- Lumber Mills periodically generate wood, Kitchens slow player hunger loss, and Watchtowers reduce nearby incoming damage
- Scavenge action at marked outposts for wood, stone, food, and planks
- Procedural primitive art; no external copyrighted assets

## Controls
- Drag on the lower-left part of the screen to move.
- GATHER: collect nearby wood, stone, and food.
- EAT: consume food to restore hunger and a little health.
- BUILD: toggle construction mode.
- NEXT: choose the next building type.
- ROTATE: rotate the selected building.
- PLACE: construct at the preview location.
- ATTACK: fend off a nearby infected.
- SCAVENGE: search a marked outpost when close.
- JOB: cycle the first survivor's work role.
- RECRUIT: rescue a survivor at a marked outpost; requires 3 food and free housing.
- SAVE: save the settlement locally on the device.
- MENU: return to the title screen.
- Settings: choose graphics quality and FPS cap.

## Build
The GitHub Actions workflow `.github/workflows/android-arm64.yml` exports a debug APK for ARM64 only. It verifies Godot 4.4.1 export templates, Java 17, Android SDK/NDK, and uploads the APK artifact.

## Prototype status
This is a playable systems prototype, not a finished Resilient clone or production game. Visuals use primitive meshes, survivor behaviors are simplified, and combat, pathfinding, advanced pathfinding, deeper survivor needs, weather balance, building collision/placement validation, and full device performance testing still need further development.
