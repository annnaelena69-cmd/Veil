extends Node3D

# VEIL — procedural 3D survival sandbox.
# All meshes are generated from built-in primitives so the project has no external asset dependency.

const WORLD_RADIUS := 115.0
const MOVE_SPEED := 5.8
const NPC_COUNT := 5

var player: CharacterBody3D
var camera: Camera3D
var hud: Label
var status_label: Label
var wood := 0
var stone := 0
var berries := 0
var planks := 0
var day_clock := 0.0
var day_duration := 180.0
var joystick := Vector2.ZERO
var active_touch := -1
var touch_origin := Vector2.ZERO
var build_mode := false
var build_kind := "Shelter"
var npc_nodes: Array[CharacterBody3D] = []
var resource_nodes: Array[Dictionary] = []
var built_nodes: Array[Node3D] = []
var message := "Explore, gather resources, meet survivors and build your camp."
var message_left := 6.0
var gather_cooldown := 0.0
var camera_yaw := 0.0

func _ready() -> void:
    randomize()
    _make_environment()
    _make_player()
    _make_survivors()
    _make_hud()
    _refresh_hud()

func _make_environment() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    env.sky.sky_material = ProceduralSkyMaterial.new()
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.62, 0.69, 0.62)
    env.ambient_light_energy = 0.8
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world_env.environment = env
    add_child(world_env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -32, 0)
    sun.light_energy = 1.25
    sun.shadow_enabled = true
    add_child(sun)

    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(WORLD_RADIUS * 2.0, WORLD_RADIUS * 2.0)
    ground.mesh = plane
    ground.position.y = -0.12
    var grass := StandardMaterial3D.new()
    grass.albedo_color = Color("#526d4a")
    grass.roughness = 1.0
    ground.material_override = grass
    add_child(ground)

    # A broad, walkable forest with a clearing around the starting camp.
    for i in range(165):
        var p := Vector3(randf_range(-WORLD_RADIUS + 8, WORLD_RADIUS - 8), 0, randf_range(-WORLD_RADIUS + 8, WORLD_RADIUS - 8))
        if Vector2(p.x, p.z).length() < 14.0:
            continue
        _make_tree(p, randf_range(0.78, 1.35))
    for i in range(95):
        var p := Vector3(randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5), 0, randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5))
        if Vector2(p.x, p.z).length() < 9.0:
            continue
        _make_rock(p, randf_range(0.55, 1.2))
    for i in range(55):
        var p := Vector3(randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5), 0, randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5))
        if Vector2(p.x, p.z).length() < 8.0:
            continue
        _make_resource(p, "berry")

func _make_tree(pos: Vector3, scale_factor: float) -> void:
    var root := Node3D.new()
    root.position = pos
    root.scale = Vector3.ONE * scale_factor
    add_child(root)
    var trunk := MeshInstance3D.new()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.24
    trunk_mesh.bottom_radius = 0.34
    trunk_mesh.height = 2.8
    trunk.mesh = trunk_mesh
    trunk.position.y = 1.4
    trunk.material_override = _mat(Color("#594331"))
    root.add_child(trunk)
    var crown := MeshInstance3D.new()
    var crown_mesh := SphereMesh.new()
    crown_mesh.radius = 1.75
    crown_mesh.height = 3.5
    crown.mesh = crown_mesh
    crown.position.y = 3.6
    crown.material_override = _mat(Color("#315b3b"))
    root.add_child(crown)
    _add_resource_area(pos, "wood", 1)

func _make_rock(pos: Vector3, scale_factor: float) -> void:
    var rock := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.85
    mesh.height = 1.25
    rock.mesh = mesh
    rock.position = pos + Vector3(0, 0.45 * scale_factor, 0)
    rock.scale = Vector3(scale_factor, scale_factor * 0.72, scale_factor)
    rock.material_override = _mat(Color("#777d78"))
    add_child(rock)
    _add_resource_area(pos, "stone", 1)

func _make_resource(pos: Vector3, kind: String) -> void:
    var bush := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.48
    mesh.height = 0.8
    bush.mesh = mesh
    bush.position = pos + Vector3(0, 0.4, 0)
    bush.material_override = _mat(Color("#547b43"))
    add_child(bush)
    var berry := MeshInstance3D.new()
    var berry_mesh := SphereMesh.new()
    berry_mesh.radius = 0.11
    berry_mesh.height = 0.18
    berry.mesh = berry_mesh
    berry.position = pos + Vector3(0.25, 0.48, 0.1)
    berry.material_override = _mat(Color("#b95b54"))
    add_child(berry)
    _add_resource_area(pos, kind, 1)

func _add_resource_area(pos: Vector3, kind: String, amount: int) -> void:
    resource_nodes.append({"position": pos, "kind": kind, "amount": amount, "available": true})

func _make_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = Vector3(0, 1.0, 0)
    add_child(player)
    var body := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.42
    capsule.height = 1.8
    body.shape = capsule
    player.add_child(body)
    var visual := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.42
    mesh.height = 1.8
    visual.mesh = mesh
    visual.material_override = _mat(Color("#d2c7a2"))
    player.add_child(visual)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.23
    head_mesh.height = 0.46
    head.mesh = head_mesh
    head.position = Vector3(0, 0.78, -0.03)
    head.material_override = _mat(Color("#b98e70"))
    player.add_child(head)

    camera = Camera3D.new()
    camera.position = Vector3(0, 7.5, 10.5)
    camera.rotation_degrees = Vector3(-32, 0, 0)
    camera.current = true
    player.add_child(camera)

func _make_survivors() -> void:
    var names := ["Mira", "Jonas", "Rafi", "Nara", "Dimas"]
    for i in NPC_COUNT:
        var npc := CharacterBody3D.new()
        npc.name = names[i]
        npc.position = Vector3(randf_range(-7, 7), 0.95, randf_range(-7, 7))
        add_child(npc)
        var collision := CollisionShape3D.new()
        var shape := CapsuleShape3D.new()
        shape.radius = 0.38
        shape.height = 1.65
        collision.shape = shape
        npc.add_child(collision)
        var model := MeshInstance3D.new()
        var capsule_mesh := CapsuleMesh.new()
        capsule_mesh.radius = 0.38
        capsule_mesh.height = 1.65
        model.mesh = capsule_mesh
        model.material_override = _mat([Color("#8b9d78"), Color("#9b806b"), Color("#7c8eaa"), Color("#b08c68"), Color("#8d879d")][i])
        npc.add_child(model)
        var label := Label3D.new()
        label.text = names[i] + " • Survivor"
        label.position.y = 1.35
        label.font_size = 36
        label.modulate = Color("#f4efdc")
        npc.add_child(label)
        npc.set_meta("wander_target", npc.position)
        npc.set_meta("wander_timer", randf_range(1.0, 4.0))
        npc_nodes.append(npc)

func _make_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var panel := ColorRect.new()
    panel.position = Vector2(14, 12)
    panel.size = Vector2(610, 88)
    panel.color = Color(0.035, 0.055, 0.045, 0.76)
    layer.add_child(panel)
    hud = Label.new()
    hud.position = Vector2(28, 20)
    hud.add_theme_font_size_override("font_size", 19)
    hud.add_theme_color_override("font_color", Color("#f1f0df"))
    panel.add_child(hud)
    status_label = Label.new()
    status_label.position = Vector2(28, 53)
    status_label.add_theme_font_size_override("font_size", 15)
    status_label.add_theme_color_override("font_color", Color("#c5d0b9"))
    panel.add_child(status_label)

    _add_button(layer, "GATHER", Vector2(-190, -150), Vector2(166, 58), _gather)
    _add_button(layer, "CRAFT", Vector2(-190, -84), Vector2(166, 58), _craft)
    _add_button(layer, "BUILD", Vector2(-190, -18), Vector2(166, 58), _toggle_build)
    _add_button(layer, "PLACE", Vector2(-190, 48), Vector2(166, 58), _place_build)
    _add_button(layer, "TALK", Vector2(-190, 114), Vector2(166, 58), _talk)
    message_label = Label.new()
    message_label.position = Vector2(18, 112)
    message_label.add_theme_font_size_override("font_size", 16)
    message_label.add_theme_color_override("font_color", Color("#fff0cf"))
    layer.add_child(message_label)

var message_label: Label

func _add_button(layer: CanvasLayer, text_value: String, from_bottom: Vector2, button_size: Vector2, action: Callable) -> void:
    var button := Button.new()
    button.text = text_value
    button.size = button_size
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = from_bottom
    button.add_theme_font_size_override("font_size", 17)
    button.pressed.connect(action)
    layer.add_child(button)

func _process(delta: float) -> void:
    _move_player(delta)
    _update_npcs(delta)
    day_clock = fposmod(day_clock + delta, day_duration)
    gather_cooldown = maxf(0.0, gather_cooldown - delta)
    message_left = maxf(0.0, message_left - delta)
    if message_label:
        message_label.text = message if message_left > 0.0 else ("BUILD MODE: " + build_kind if build_mode else "Drag on the left side to move • Find survivors nearby")
    _refresh_hud()
    _update_lighting()

func _move_player(delta: float) -> void:
    var keyboard := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )
    var direction := joystick + keyboard
    direction = direction.limit_length(1.0)
    var world_direction := Vector3(direction.x, 0, direction.y)
    player.velocity.x = world_direction.x * MOVE_SPEED
    player.velocity.z = world_direction.z * MOVE_SPEED
    player.velocity.y -= 18.0 * delta
    player.move_and_slide()
    player.position.x = clampf(player.position.x, -WORLD_RADIUS + 3, WORLD_RADIUS - 3)
    player.position.z = clampf(player.position.z, -WORLD_RADIUS + 3, WORLD_RADIUS - 3)
    player.position.y = maxf(player.position.y, 0.95)

func _update_npcs(delta: float) -> void:
    for npc in npc_nodes:
        var timer := float(npc.get_meta("wander_timer")) - delta
        var target: Vector3 = npc.get_meta("wander_target")
        if timer <= 0.0 or npc.position.distance_to(target) < 1.0:
            target = Vector3(randf_range(-WORLD_RADIUS + 10, WORLD_RADIUS - 10), 0.95, randf_range(-WORLD_RADIUS + 10, WORLD_RADIUS - 10))
            npc.set_meta("wander_target", target)
            timer = randf_range(2.0, 6.0)
        npc.set_meta("wander_timer", timer)
        var delta_pos := target - npc.position
        if delta_pos.length() > 0.6:
            npc.velocity.x = delta_pos.normalized().x * 1.15
            npc.velocity.z = delta_pos.normalized().z * 1.15
            npc.move_and_slide()

func _gather() -> void:
    if gather_cooldown > 0.0:
        return
    var nearest_index := -1
    var nearest_distance := 4.2
    for i in resource_nodes.size():
        if not resource_nodes[i].available:
            continue
        var d: float = player.position.distance_to(resource_nodes[i].position)
        if d < nearest_distance:
            nearest_distance = d
            nearest_index = i
    if nearest_index < 0:
        _say("No resources nearby. Walk closer to a tree, rock or berry bush.")
        return
    var resource: Dictionary = resource_nodes[nearest_index]
    match resource.kind:
        "wood":
            wood += 2
            _say("Gathered 2 wood.")
        "stone":
            stone += 2
            _say("Collected 2 stone.")
        "berry":
            berries += 2
            _say("Collected 2 forest berries.")
    resource_nodes[nearest_index].available = false
    gather_cooldown = 0.45

func _craft() -> void:
    if wood >= 3:
        wood -= 3
        planks += 2
        _say("Crafted 2 planks from 3 wood.")
    elif berries >= 2:
        berries -= 2
        _say("You prepared a small food ration.")
    else:
        _say("Crafting needs 3 wood for planks, or 2 berries for a ration.")

func _toggle_build() -> void:
    build_mode = not build_mode
    _say("Build mode on. Tap PLACE to build a " + build_kind + "." if build_mode else "Build mode off.")

func _place_build() -> void:
    if not build_mode:
        _say("Tap BUILD first to enter free placement mode.")
        return
    var cost_wood := 5 if build_kind == "Shelter" else 2
    var cost_stone := 0 if build_kind == "Shelter" else 2
    if wood < cost_wood or stone < cost_stone:
        _say("Need %d wood and %d stone." % [cost_wood, cost_stone])
        return
    wood -= cost_wood
    stone -= cost_stone
    var root := Node3D.new()
    root.position = player.position + Vector3(0, 0, -3.2)
    add_child(root)
    if build_kind == "Shelter":
        _build_shelter_mesh(root)
    else:
        _build_wall_mesh(root)
    built_nodes.append(root)
    _say(build_kind + " placed. Build again to add more structures.")
    build_kind = "Wall" if build_kind == "Shelter" else "Shelter"

func _build_shelter_mesh(root: Node3D) -> void:
    _box(root, Vector3(0, 1.0, 0), Vector3(3.0, 2.0, 2.6), Color("#876344"))
    _box(root, Vector3(0, 2.2, 0), Vector3(3.5, 0.35, 3.0), Color("#4f4436"))
    _box(root, Vector3(0, 0.8, -1.34), Vector3(0.9, 1.5, 0.08), Color("#352c25"))

func _build_wall_mesh(root: Node3D) -> void:
    _box(root, Vector3(0, 0.8, 0), Vector3(3.2, 1.6, 0.28), Color("#98734f"))

func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: Color) -> void:
    var part := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = dimensions
    part.mesh = box
    part.position = pos
    part.material_override = _mat(color)
    parent.add_child(part)

func _talk() -> void:
    var closest: CharacterBody3D = null
    var best := 5.0
    for npc in npc_nodes:
        var d := npc.position.distance_to(player.position)
        if d < best:
            best = d
            closest = npc
    if closest:
        _say(closest.name + ": We should gather supplies and make this place safe.")
    else:
        _say("No survivor close enough to talk. Find one in the forest.")

func _update_lighting() -> void:
    var t := day_clock / day_duration
    var daylight := 0.35 + 0.65 * maxf(0.0, sin(t * TAU - PI / 2.0) * 0.5 + 0.5)
    var light := get_child(1) as DirectionalLight3D
    if light:
        light.light_energy = daylight * 1.25
        light.rotation_degrees.x = -20.0 - daylight * 38.0

func _refresh_hud() -> void:
    if hud:
        hud.text = "VEIL  •  WOOD %d   STONE %d   BERRIES %d   PLANKS %d" % [wood, stone, berries, planks]
        status_label.text = "SURVIVORS %d   •   WORLD %dm × %dm   •   %s" % [npc_nodes.size(), int(WORLD_RADIUS * 2), int(WORLD_RADIUS * 2), "DAY" if day_clock < day_duration * 0.55 else "NIGHT"]

func _say(text_value: String) -> void:
    message = text_value
    message_left = 3.5

func _mat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.94
    return material

func _input(event: InputEvent) -> void:
    var viewport_size := get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed and event.position.x < viewport_size.x * 0.48 and event.position.y > viewport_size.y * 0.35:
            active_touch = event.index
            touch_origin = event.position
            joystick = Vector2.ZERO
        elif not event.pressed and event.index == active_touch:
            active_touch = -1
            joystick = Vector2.ZERO
    elif event is InputEventScreenDrag and event.index == active_touch:
        joystick = ((event.position - touch_origin) / 65.0).limit_length(1.0)
