extends Node
## Runtime adapter for optional rigged GLB characters.

@export_file("*.glb") var model_path: String = ""
var actor: Node3D
var model_instance: Node3D
var animation_player: AnimationPlayer
var active_clip: String = ""

const CLIP_ALIASES := {
    "idle": ["idle", "Idle", "mixamo.com", "Armature|Idle"],
    "walk": ["walk", "Walk", "Walking", "Armature|Walk"],
    "run": ["run", "Run", "Running", "Armature|Run"],
    "attack": ["attack", "Attack", "Bite", "Armature|Attack"],
    "combat": ["attack", "Attack", "Punch", "Armature|Attack"],
    "work": ["work", "Work", "Gather", "Armature|Work"],
    "eat": ["eat", "Eat", "Eating"],
    "sleep": ["sleep", "Sleep", "Sleeping"],
    "talk": ["talk", "Talk", "Talking", "Idle"],
    "interact": ["interact", "Interact", "Use", "Idle"],
    "hit": ["hit", "Hit", "Hurt", "Armature|Hit"],
    "death": ["death", "Death", "Die", "Armature|Death"]
}

func _ready() -> void:
    actor = get_parent() as Node3D
    if model_path.is_empty() or not ResourceLoader.exists(model_path):
        return
    var packed := load(model_path) as PackedScene
    if packed == null:
        push_warning("VEIL GLB slot could not load: " + model_path)
        return
    model_instance = packed.instantiate() as Node3D
    if model_instance == null:
        push_warning("GLB root must be Node3D: " + model_path)
        return
    model_instance.name = "ImportedGLBCharacter"
    actor.add_child(model_instance)
    animation_player = _find_animation_player(model_instance)
    _hide_procedural_visuals()
    if animation_player == null:
        push_warning("GLB has no AnimationPlayer: " + model_path)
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
    for alias in aliases:
        if animation_player.has_animation(String(alias)):
            selected = String(alias)
            break
    if selected.is_empty():
        for clip_name in animation_player.get_animation_list():
            if String(clip_name).to_lower().contains(state):
                selected = String(clip_name)
                break
    if selected.is_empty() or selected == active_clip:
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
