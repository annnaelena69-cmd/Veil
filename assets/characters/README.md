# VEIL character asset slots

Place licensed, optimized rigged GLB files here using these names:

- survivor.glb — survivor rig.
- zombie_walker.glb — standard infected rig.
- zombie_runner.glb — fast infected rig.
- zombie_brute.glb — heavy infected rig.
- zombie_frost.glb — cold-region infected rig.
- zombie_walker.glb — standard infected.
- zombie_runner.glb — fast infected.
- zombie_brute.glb — heavy infected.
- zombie_frost.glb — cold-region infected.

Recommended animation clips:
- Survivor: idle, walk, run, work, eat, sleep, talk, interact, attack, hit, death.
- Zombie: idle, walk, run, attack, hit, death.

Technical requirements:
- Godot-compatible glTF 2.0 binary (.glb), Node3D scene root.
- Rigged mesh with an AnimationPlayer and named animation clips.
- Apply transforms, use a consistent 1 metre character scale, face local -Z, and keep the root at ground level.
- Prefer mobile-friendly material counts, 2K textures maximum, mesh compression and LOD.
- Include creator, source URL and redistribution license for every asset committed here.

The runtime driver loads these assets when present. Missing files deliberately use the existing procedural characters, keeping a fresh checkout playable. This integration layer does not claim to include professional GLB model binaries; those must be added with redistribution rights.
