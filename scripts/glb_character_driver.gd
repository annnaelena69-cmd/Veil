extends Node
## Runtime adapter for Quaternius UAL2 CC0 animated humanoid GLB.

@export_file("*.glb") var model_path: String = ""
var actor: Node3D
var model_instance: Node3D
var animation_player: AnimationPlayer
var active_clip: String = ""

# Exact clip names present in UAL2_Standard.glb (43 clips).
const CLIP_ALIASES := {
    "idle": ["Idle_No_Loop", "Zombie_Idle_Loop", "Idle_Loop"],
    "walk": ["Walk_Fwd_Loop", "Walk_Carry_Loop", "Zombie_Walk_Fwd_Loop"],
    "run": ["Run_Fwd_Loop", "Run_Loop", "Walk_Fwd_Loop", "Zombie_Walk_Fwd_Loop"],
    "attack": ["Zombie_Scratch", "Melee_Hook", "Sword_Regular_A"],
    "combat": ["Melee_Hook", "Sword_Regular_A", "Zombie_Scratch"],
    "work": ["TreeChopping_Loop", "Farm_Harvest", "Farm_PlantSeed", "Farm_Watering"],
    "eat": ["Consume"],
    "sleep": ["Idle_No_Loop", "Zombie_Idle_Loop"],
    "talk": ["Idle_Rail_Call", "Yes", "Idle_No_Loop"],
    "interact": ["Chest_Open", "Consume", "Idle_No_Loop"],
    "hit": ["Hit_Knockback", "Zombie_Scratch"],
    "death": ["Hit_Knockback", "LayToIdle"]
}

func _ready() -> void:
    actor = get_parent() as Node3D
    if model_path.is_empty() or not ResourceLoader.exists(model_path):
        return
    var packed := load(model_path) as PackedScene
    if packed == null:
        push_warning("VEIL character GLB could not load: " + model_path)
        return
    model_instance = packed.instantiate() as Node3D
    if model_instance == null:
        push_warning("VEIL character GLB root must be Node3D: " + model_path)
        return
    model_instance.name = "ImportedGLBCharacter"
    actor.add_child(model_instance)
    _apply_actor_tint()
    animation_player = _find_animation_player(model_instance)
    _hide_procedural_visuals()
    if animation_player == null:
        push_warning("VEIL character GLB has no AnimationPlayer: " + model_path)
    else:
        _play_state("idle")

func _process(_delta: float) -> void:
    if not is_instance_valid(actor) or animation_player == null:
        return
    _play_state(String(actor.get_meta("animation_state", "idle")).to_lower())

func _play_state(state: String) -> void:
    if animation_player == null:
        return
    var aliases: Array = CLIP_ALIASES.get(state, CLIP_ALIASES["idle"])
    var selected := ""
    var available := animation_player.get_animation_list()
    # GLB importers may prefix clips with an AnimationLibrary name. Resolve
    # both exact names and suffix/substring matches instead of silently freezing.
    for alias in aliases:
        var wanted := String(alias).to_lower()
        for clip in available:
            var candidate := String(clip)
            var normalized := candidate.to_lower()
            if normalized == wanted or normalized.ends_with("/" + wanted) or normalized.ends_with(wanted):
                selected = candidate
                break
        if not selected.is_empty():
            break
    # Never choose a bind-pose clip as the idle fallback.
    if selected.is_empty() and state == "idle":
        for clip in available:
            var candidate := String(clip)
            var normalized := candidate.to_lower()
            if not normalized.contains("tpose") and not normalized.contains("bind"):
                selected = candidate
                break
    if selected.is_empty():
        return
    if selected == active_clip:
        return
    active_clip = selected
    animation_player.play(active_clip, 0.18)

func _find_animation_player(root: Node) -> AnimationPlayer:
    if root is AnimationPlayer:
        return root as AnimationPlayer
    for child in root.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func _hide_procedural_visuals() -> void:
    if not is_instance_valid(actor):
        return
    for child in actor.get_children():
        if child == self or child == model_instance:
            continue
        if child is MeshInstance3D or child is Skeleton3D or child.name == "ProceduralRig":
            child.visible = false

func _apply_actor_tint() -> void:
    if not is_instance_valid(actor) or not is_instance_valid(model_instance):
        return
    var tint: Color = actor.get_meta("visual_tint", Color.WHITE)
    if tint == Color.WHITE:
        return
    _tint_meshes(model_instance, tint)

func _tint_meshes(node: Node, tint: Color) -> void:
    if node is MeshInstance3D:
        var mesh_instance := node as MeshInstance3D
        if mesh_instance.mesh != null:
            for surface in range(mesh_instance.mesh.get_surface_count()):
                var source := mesh_instance.get_active_material(surface)
                var material: StandardMaterial3D
                if source is StandardMaterial3D:
                    material = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
                else:
                    material = StandardMaterial3D.new()
                material.albedo_color = material.albedo_color * tint
                mesh_instance.set_surface_override_material(surface, material)
    for child in node.get_children():
        _tint_meshes(child, tint)
