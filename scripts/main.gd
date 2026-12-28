extends Node3D

# VEIL — isometric survival colony prototype for Android ARM64.
# Procedural primitives keep the project self-contained.

const WORLD_RADIUS := 115.0
const MOVE_SPEED := 6.0
const DAY_LENGTH := 240.0
const MAX_ZOMBIES := 10
const BUILD_TYPES := ["House", "Fence", "Storage", "Workshop", "Farm", "Watchtower", "Well", "Clinic", "Barracks", "Greenhouse", "Gate", "Wall", "Kitchen", "RadioTower", "WaterTank", "Armory", "LumberMill", "AnimalPen", "Generator", "WaterPurifier", "Garage", "Hospital", "Market", "SnowShelter", "SolarArray", "Barricade"]
const ZOMBIE_TYPES := ["Walker", "Runner", "Brute", "Frostbitten"]
const SAVE_PATH := "user://veil_save.cfg"
const SETTINGS_PATH := "user://veil_settings.cfg"

var player: CharacterBody3D
var vehicle_visual: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var hud: Label
var status_label: Label
var message_label: Label
var wood := 12
var stone := 8
var food := 8
var planks := 0
var water := 30
var fuel := 6
var colony_temperature := 18.0
var production_timer := 0.0
var inside_building: Node3D
var interior_root: Node3D
var interior_return_position := Vector3.ZERO
var player_health := 100.0
var player_hunger := 100.0
var day_clock := 75.0
var joystick := Vector2.ZERO
var active_touch := -1
var touch_origin := Vector2.ZERO
var build_mode := false
var build_index := 0
var build_rotation := 0.0
var build_preview: Node3D
var npc_nodes: Array[CharacterBody3D] = []
var selected_survivor_index := 0
var zombie_nodes: Array[CharacterBody3D] = []
var resource_nodes: Array[Dictionary] = []
var built_nodes: Array[Node3D] = []
var poi_nodes: Array[Dictionary] = []
var message := "Explore the valley. Build a safe settlement before night."
var message_left := 8.0
var gather_cooldown := 0.0
var attack_cooldown := 0.0
var zombie_spawn_timer := 10.0
var day_number := 1
var night_was_active := false
var builder_progress := 0
var farm_timer := 0.0
var game_started := false
var menu_layer: CanvasLayer
var settings_panel: Control
var ground_material: StandardMaterial3D
var world_environment: Environment
var detail_roughness_texture: NoiseTexture2D
var detail_normal_texture: NoiseTexture2D
var season_index := 0
var season_name := "Spring"
var fps_limit := 60
var graphics_quality := 1
var snow_nodes: Array[MeshInstance3D] = []
var seasonal_visual_root: Node3D
var region_visual_root: Node3D
var region_world_root: Node3D
var region_ground_color := Color("#91a978")
var season_visuals_built := false
var expedition_timer := 0.0
var expedition_team: Array[String] = []
var expedition_site := ""
var region_index := 0
var region_names := ["Green Valley", "Frozen North", "Ashen Coast", "Pine Highlands", "Old City", "Riverlands"]
var faction_names := ["Free Settlers", "Northern Watch", "River Traders"]
var faction_relations := [50, 35, 60]
var faction_trade_timer := 0.0
var remote_colonies: Array[Dictionary] = []
var remote_colony_tick := 0.0
var weather_event_timer := 95.0
var active_weather_event := "Clear"
var vehicle_active := false
var vehicle_fuel_timer := 0.0
var npc_schedule_timer := 0.0
var npc_team_order := 0
var player_noise_timer := 0.0
var player_noise_position := Vector3.ZERO
var player_noise_radius := 0.0
var horde_wave := 0
var horde_remaining := 0
var horde_timer := 55.0

func _ready() -> void:
    randomize()
    _load_settings()
    Engine.max_fps = fps_limit
    _ensure_remote_colonies()
    _make_environment()
    _apply_graphics_settings()
    _make_world()
    _make_player()
    _make_survivors()
    _make_points_of_interest()
    _make_hud()
    _make_main_menu()
    _update_season(true)
    _refresh_hud()
    print("VEIL_RUNTIME_READY: main scene initialized")

func _animate_survivor_rigs(delta: float) -> void:
    var clock := float(Time.get_ticks_msec()) * 0.001
    for npc in npc_nodes:
        if not is_instance_valid(npc):
            continue
        var rig := npc.get_node_or_null("ProceduralRig") as Skeleton3D
        if rig == null:
            continue
        var velocity_length := Vector2(npc.velocity.x, npc.velocity.z).length()
        var moving := velocity_length > 0.12
        var phase := clock * (8.0 if moving else 1.7) + float(npc.get_instance_id() % 19)
        var stride := sin(phase) * (0.48 if moving else 0.035)
        var arm_swing := sin(phase + PI) * (0.36 if moving else 0.025)
        var state := String(npc.get_meta("state", "Working"))
        var attack_phase := maxf(0.0, float(npc.get_meta("combat_anim_phase", 0.0)) - delta)
        npc.set_meta("combat_anim_phase", attack_phase)
        var attack_pulse := sin((1.0 - attack_phase / 0.38) * PI) if attack_phase > 0.0 else 0.0
        if state in ["Defending", "Rescue", "Evacuating"]:
            arm_swing -= 0.24
        if state == "Taking Cover":
            stride *= 0.55
        if state == "Defending":
            arm_swing -= attack_pulse * 0.95
        var facing: Vector3 = npc.get_meta("combat_facing", npc.global_position)
        if state == "Defending" and npc.global_position.distance_to(facing) > 0.2:
            var look_dir := facing - npc.global_position
            npc.rotation.y = lerp_angle(npc.rotation.y, atan2(look_dir.x, look_dir.z), minf(1.0, delta * 10.0))
        var injured_factor := 1.0 if float(npc.get_meta("health", 100.0)) > 35.0 else 0.62
        stride *= injured_factor
        arm_swing *= injured_factor
        rig.set_bone_pose_rotation(2, Quaternion(Vector3.RIGHT, sin(clock * 1.5) * 0.025 + attack_pulse * 0.12))
        rig.set_bone_pose_rotation(3, Quaternion(Vector3.RIGHT, arm_swing - attack_pulse * 0.82))
        rig.set_bone_pose_rotation(4, Quaternion(Vector3.RIGHT, -arm_swing - attack_pulse * 0.82))
        rig.set_bone_pose_rotation(5, Quaternion(Vector3.RIGHT, stride))
        rig.set_bone_pose_rotation(6, Quaternion(Vector3.RIGHT, -stride))
        var bob := absf(sin(phase * 2.0)) * (0.035 if moving else 0.008)
        rig.set_bone_pose_position(0, Vector3(0, bob, 0))

func _process(delta: float) -> void:
    if not game_started:
        return
    _move_player(delta)
    _decay_player_noise(delta)
    _follow_camera()
    _update_survivors(delta)
    _animate_survivor_rigs(delta)
    _update_npc_team_support(delta)
    _update_social_life(delta)
    _update_expedition(delta)
    _update_world_events(delta)
    _update_factions(delta)
    _update_zombies(delta)
    _update_survival(delta)
    _update_colony_needs(delta)
    _update_production(delta)
    _update_farms(delta)
    _update_day_night(delta)
    _update_seasonal_effects(delta)
    gather_cooldown = maxf(0.0, gather_cooldown - delta)
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    message_left = maxf(0.0, message_left - delta)
    if message_label:
        message_label.text = message if message_left > 0.0 else ("PLACEMENT: " + BUILD_TYPES[build_index] if build_mode else "Left side: move  •  Explore marked sites  •  Survive the night")
    _update_build_preview()
    _refresh_hud()




func _attach_glb_character(actor: CharacterBody3D, model_path: String) -> void:
    # Optional licensed GLB slot; procedural fallback remains active if absent.
    var driver := Node.new()
    driver.name = "GLBCharacterDriver"
    driver.set_script(load("res://scripts/glb_character_driver.gd"))
    driver.set("model_path", model_path)
    actor.add_child(driver)

func _make_main_menu() -> void:
    menu_layer = CanvasLayer.new()
    menu_layer.layer = 20
    add_child(menu_layer)
    var shade := ColorRect.new()
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    shade.color = Color(0.015, 0.025, 0.02, 0.68)
    menu_layer.add_child(shade)

    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    menu_layer.add_child(center)

    var panel := PanelContainer.new()
    panel.custom_minimum_size = Vector2(390, 0)
    panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    center.add_child(panel)

    var stack := VBoxContainer.new()
    stack.add_theme_constant_override("separation", 14)
    panel.add_child(stack)

    var title := Label.new()
    title.text = "VEIL"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 64)
    title.add_theme_color_override("font_color", Color("#f1eddb"))
    stack.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "SURVIVAL  •  SETTLEMENT  •  FOUR SEASONS"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.add_theme_color_override("font_color", Color("#b9c5a8"))
    stack.add_child(subtitle)

    var description := Label.new()
    description.text = "Build a home. Grow a colony.\nPrepare for the changing seasons."
    description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    description.add_theme_font_size_override("font_size", 17)
    description.add_theme_color_override("font_color", Color("#e0e4d5"))
    stack.add_child(description)

    for entry in [
        ["NEW GAME", _new_game],
        ["CONTINUE", _continue_game],
        ["SETTINGS", _open_settings],
        ["QUIT", _quit_game]
    ]:
        var button := Button.new()
        button.text = entry[0]
        button.custom_minimum_size = Vector2(280, 48)
        button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        button.add_theme_font_size_override("font_size", 17)
        button.pressed.connect(entry[1])
        stack.add_child(button)

    var footer := Label.new()
    footer.text = "ANDROID EDITION  •  ARM64"
    footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    footer.add_theme_font_size_override("font_size", 11)
    footer.add_theme_color_override("font_color", Color("#879582"))
    stack.add_child(footer)

func _menu_button(parent: Node, caption: String, y: float, action: Callable) -> void:
    var b := Button.new()
    b.text = caption
    b.position = Vector2(42, y)
    b.size = Vector2(260, 48)
    b.add_theme_font_size_override("font_size", 18)
    b.pressed.connect(action)
    parent.add_child(b)

func _new_game() -> void:
    wood = 12
    stone = 8
    food = 8
    planks = 0
    water = 30
    fuel = 6
    colony_temperature = 18.0
    player_health = 100.0
    player_hunger = 100.0
    day_number = 1
    day_clock = 75.0
    remote_colony_tick = 0.0
    _ensure_remote_colonies(true)
    season_index = 0
    farm_timer = 0.0
    builder_progress = 0
    zombie_spawn_timer = 10.0
    horde_wave = 0
    horde_remaining = 0
    horde_timer = 55.0
    build_index = 0
    build_rotation = 0.0
    build_mode = false
    for item in resource_nodes:
        item.available = true
    for item in poi_nodes:
        item.looted = false
    for flake in snow_nodes:
        if is_instance_valid(flake):
            flake.queue_free()
    snow_nodes.clear()
    if is_instance_valid(build_preview):
        build_preview.queue_free()
        build_preview = null
    for n in built_nodes:
        if is_instance_valid(n): n.queue_free()
    built_nodes.clear()
    for n in npc_nodes:
        if is_instance_valid(n): n.queue_free()
    npc_nodes.clear()
    for n in zombie_nodes:
        if is_instance_valid(n): n.queue_free()
    zombie_nodes.clear()
    player.position = Vector3(0, 1.0, 0)
    _make_survivors()
    game_started = true
    menu_layer.hide()
    _update_season(true)
    _say("New settlement started. Prepare before winter.")
    _refresh_hud()

func _continue_game() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        _say("No save found. Start a new game.")
        return
    _load_game()
    game_started = true
    menu_layer.hide()

func _show_main_menu() -> void:
    game_started = false
    menu_layer.show()

func _open_settings() -> void:
    if is_instance_valid(settings_panel):
        settings_panel.queue_free()
    settings_panel = Control.new()
    settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    menu_layer.add_child(settings_panel)
    var bg := ColorRect.new()
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    bg.color = Color(0.02, 0.03, 0.025, 0.98)
    settings_panel.add_child(bg)
    var heading := Label.new()
    heading.text = "GAME SETTINGS"
    heading.position = Vector2(28, 65)
    heading.add_theme_font_size_override("font_size", 28)
    settings_panel.add_child(heading)
    _menu_button(settings_panel, "FPS LIMIT: %d" % fps_limit, 145, _cycle_fps)
    _menu_button(settings_panel, "GRAPHICS: " + ["LOW", "MEDIUM", "HIGH"][clampi(graphics_quality, 0, 2)], 205, _cycle_graphics)
    _menu_button(settings_panel, "BACK", 285, func(): settings_panel.queue_free())

func _cycle_fps() -> void:
    var choices := [30, 45, 60, 90, 120]
    var idx: int = choices.find(fps_limit)
    fps_limit = choices[(idx + 1) % choices.size()]
    Engine.max_fps = fps_limit
    _save_settings()
    _open_settings()

func _cycle_graphics() -> void:
    graphics_quality = (graphics_quality + 1) % 3
    _apply_graphics_settings()
    _save_settings()
    _open_settings()

func _apply_graphics_settings() -> void:
    get_viewport().scaling_3d_scale = [0.7, 0.85, 1.0][clampi(graphics_quality, 0, 2)]
    if is_instance_valid(sun):
        sun.shadow_enabled = graphics_quality >= 1
        sun.directional_shadow_max_distance = 75.0 if graphics_quality == 0 else (105.0 if graphics_quality == 1 else 145.0)

func _save_settings() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("video", "fps_limit", fps_limit)
    cfg.set_value("video", "graphics_quality", graphics_quality)
    var save_error: Error = cfg.save(SETTINGS_PATH)
    if save_error != OK:
        push_warning("VEIL settings could not be saved: " + error_string(save_error))

func _load_settings() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(SETTINGS_PATH) != OK:
        return
    var saved_fps: int = int(cfg.get_value("video", "fps_limit", 60))
    if saved_fps in [30, 45, 60, 90, 120]:
        fps_limit = saved_fps
    graphics_quality = clampi(int(cfg.get_value("video", "graphics_quality", 1)), 0, 2)

func _quit_game() -> void:
    get_tree().quit()

func _save_game() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("world", "wood", wood)
    cfg.set_value("world", "stone", stone)
    cfg.set_value("world", "food", food)
    cfg.set_value("world", "planks", planks)
    cfg.set_value("world", "water", water)
    cfg.set_value("world", "fuel", fuel)
    cfg.set_value("world", "temperature", colony_temperature)
    cfg.set_value("world", "production_timer", production_timer)
    cfg.set_value("world", "builder_progress", builder_progress)
    cfg.set_value("world", "farm_timer", farm_timer)
    cfg.set_value("world", "zombie_spawn_timer", zombie_spawn_timer)
    cfg.set_value("world", "horde_wave", horde_wave)
    cfg.set_value("world", "horde_remaining", horde_remaining)
    cfg.set_value("world", "horde_timer", horde_timer)
    cfg.set_value("world", "day", day_number)
    cfg.set_value("world", "clock", day_clock)
    cfg.set_value("world", "season", season_index)
    cfg.set_value("expedition", "timer", expedition_timer)
    cfg.set_value("expedition", "team", expedition_team)
    cfg.set_value("expedition", "site", expedition_site)
    cfg.set_value("world", "region_index", region_index)
    cfg.set_value("world", "faction_relations", faction_relations)
    cfg.set_value("colonies", "states", remote_colonies)
    cfg.set_value("colonies", "tick", remote_colony_tick)
    cfg.set_value("world", "weather_timer", weather_event_timer)
    cfg.set_value("world", "weather_event", active_weather_event)
    cfg.set_value("world", "vehicle_active", vehicle_active)
    cfg.set_value("world", "vehicle_fuel_timer", vehicle_fuel_timer)
    cfg.set_value("player", "position", player.global_position)
    cfg.set_value("player", "health", player_health)
    cfg.set_value("player", "hunger", player_hunger)
    var structures: Array[Dictionary] = []
    for n in built_nodes:
        if is_instance_valid(n):
            structures.append({"kind": String(n.get_meta("kind", "House")), "position": n.position, "rotation": n.rotation.y, "level": int(n.get_meta("level", 1)), "integrity": float(n.get_meta("integrity", 100.0))})
    cfg.set_value("world", "structures", structures)
    var survivors: Array[Dictionary] = []
    for n in npc_nodes:
        if is_instance_valid(n):
            survivors.append({"name": n.name, "role": String(n.get_meta("role")), "position": n.position, "hunger": float(n.get_meta("hunger")), "energy": float(n.get_meta("energy")), "health": float(n.get_meta("health")), "thirst": float(n.get_meta("thirst", 100.0)), "personality": String(n.get_meta("personality", "Practical")), "morale": float(n.get_meta("morale", 75.0)), "infection": float(n.get_meta("infection", 0.0)), "work_group": String(n.get_meta("work_group", _work_group_for_role(String(n.get_meta("role")))))})
    cfg.set_value("world", "survivors", survivors)
    var relationships_saved: Array[Dictionary] = []
    for n in npc_nodes:
        if is_instance_valid(n):
            relationships_saved.append({"name": n.name, "bonds": n.get_meta("bonds", {}), "home": String(n.get_meta("home", "Homeless")), "home_position": n.get_meta("home_position", n.global_position)})
    cfg.set_value("world", "social", relationships_saved)
    var resources_saved: Array[Dictionary] = []
    for item in resource_nodes:
        resources_saved.append({"available": bool(item.available)})
    cfg.set_value("world", "resource_states", resources_saved)
    var outposts_saved: Array[Dictionary] = []
    for item in poi_nodes:
        outposts_saved.append({"looted": bool(item.looted)})
    cfg.set_value("world", "outpost_states", outposts_saved)
    _enforce_storage_capacity()
    cfg.set_value("world", "wood", wood)
    cfg.set_value("world", "stone", stone)
    cfg.set_value("world", "food", food)
    cfg.set_value("world", "planks", planks)
    cfg.set_value("world", "water", water)
    cfg.set_value("world", "fuel", fuel)
    var err: Error = cfg.save(SAVE_PATH)
    _say("Game saved." if err == OK else "Save failed: %s" % error_string(err))

func _load_game() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(SAVE_PATH) != OK:
        _say("Save file could not be loaded.")
        return
    wood = int(cfg.get_value("world", "wood", 12))
    stone = int(cfg.get_value("world", "stone", 8))
    food = int(cfg.get_value("world", "food", 8))
    planks = int(cfg.get_value("world", "planks", 0))
    water = int(cfg.get_value("world", "water", 30))
    fuel = int(cfg.get_value("world", "fuel", 6))
    colony_temperature = float(cfg.get_value("world", "temperature", 18.0))
    production_timer = float(cfg.get_value("world", "production_timer", 0.0))
    builder_progress = int(cfg.get_value("world", "builder_progress", 0))
    farm_timer = float(cfg.get_value("world", "farm_timer", 0.0))
    zombie_spawn_timer = float(cfg.get_value("world", "zombie_spawn_timer", 10.0))
    horde_wave = maxi(0, int(cfg.get_value("world", "horde_wave", 0)))
    horde_remaining = clampi(int(cfg.get_value("world", "horde_remaining", 0)), 0, 12)
    horde_timer = maxf(0.0, float(cfg.get_value("world", "horde_timer", 55.0)))
    day_number = int(cfg.get_value("world", "day", 1))
    day_clock = float(cfg.get_value("world", "clock", 75.0))
    season_index = int(cfg.get_value("world", "season", 0))
    expedition_timer = float(cfg.get_value("expedition", "timer", 0.0))
    expedition_team.clear()
    for team_member in cfg.get_value("expedition", "team", []):
        expedition_team.append(String(team_member))
    expedition_site = String(cfg.get_value("expedition", "site", ""))
    region_index = clampi(int(cfg.get_value("world", "region_index", 0)), 0, region_names.size() - 1)
    _generate_region_world()
    _make_points_of_interest()
    faction_relations = cfg.get_value("world", "faction_relations", [50, 35, 60])
    remote_colonies.clear()
    for colony_data in cfg.get_value("colonies", "states", []):
        remote_colonies.append(colony_data)
    remote_colony_tick = float(cfg.get_value("colonies", "tick", 0.0))
    _ensure_remote_colonies()
    weather_event_timer = float(cfg.get_value("world", "weather_timer", 95.0))
    active_weather_event = String(cfg.get_value("world", "weather_event", "Clear"))
    vehicle_active = bool(cfg.get_value("world", "vehicle_active", false))
    _set_vehicle_visual_state(vehicle_active)
    vehicle_fuel_timer = float(cfg.get_value("world", "vehicle_fuel_timer", 0.0))
    player.global_position = cfg.get_value("player", "position", Vector3.ZERO)
    player_health = float(cfg.get_value("player", "health", 100.0))
    player_hunger = float(cfg.get_value("player", "hunger", 100.0))
    for n in built_nodes:
        if is_instance_valid(n): n.queue_free()
    built_nodes.clear()
    for data in cfg.get_value("world", "structures", []):
        var root := Node3D.new()
        root.position = data["position"]
        root.rotation.y = float(data["rotation"])
        add_child(root)
        _build_structure_mesh(root, String(data["kind"]), false)
        root.set_meta("kind", String(data["kind"]))
        root.set_meta("level", clampi(int(data.get("level", 1)), 1, 3))
        root.set_meta("integrity", clampf(float(data.get("integrity", 100.0)), 0.0, 100.0))
        _apply_structure_level(root)
        built_nodes.append(root)
    _enforce_storage_capacity()
    for n in npc_nodes:
        if is_instance_valid(n): n.queue_free()
    npc_nodes.clear()
    for data in cfg.get_value("world", "survivors", []):
        var saved_position: Vector3 = data["position"]
        _spawn_survivor(String(data["name"]), String(data["role"]), saved_position, Color("#8b9d78"))
        var survivor: CharacterBody3D = npc_nodes.back()
        survivor.set_meta("hunger", float(data["hunger"]))
        survivor.set_meta("energy", float(data["energy"]))
        survivor.set_meta("health", float(data["health"]))
        survivor.set_meta("thirst", float(data.get("thirst", 100.0)))
        survivor.set_meta("personality", String(data.get("personality", "Practical")))
        survivor.set_meta("morale", float(data.get("morale", 75.0)))
        survivor.set_meta("infection", float(data.get("infection", 0.0)))
        survivor.set_meta("work_group", String(data.get("work_group", _work_group_for_role(String(data.get("role", "Gatherer"))))))
        survivor.set_meta("bonds", {})
        survivor.set_meta("home", "Homeless")
    var saved_social: Array = cfg.get_value("world", "social", [])
    for social_data in saved_social:
        for survivor in npc_nodes:
            if survivor.name == String(social_data.get("name", "")):
                survivor.set_meta("bonds", social_data.get("bonds", {}))
                survivor.set_meta("home", String(social_data.get("home", "Homeless")))
                survivor.set_meta("home_position", social_data.get("home_position", survivor.global_position))
                break
    var saved_resources: Array = cfg.get_value("world", "resource_states", [])
    for i in range(mini(saved_resources.size(), resource_nodes.size())):
        resource_nodes[i].available = bool(saved_resources[i].get("available", true))
    var saved_outposts: Array = cfg.get_value("world", "outpost_states", [])
    for i in range(mini(saved_outposts.size(), poi_nodes.size())):
        poi_nodes[i].looted = bool(saved_outposts[i].get("looted", false))
    _assign_survivor_housing()
    _update_season(true)
    _refresh_hud()
    _say("Save loaded.")


func _update_season(force: bool = false) -> void:
    var new_index := int(floor(float(maxi(0, day_number - 1)) / 3.0)) % 4
    if force or new_index != season_index:
        season_index = new_index
        season_name = ["Spring", "Summer", "Autumn", "Winter"][season_index]
        if is_instance_valid(ground_material):
            var seasonal_colors := [Color("#648653"), Color("#78904d"), Color("#98734e"), Color("#c7d3dc")]
            ground_material.albedo_color = region_ground_color.lerp(seasonal_colors[season_index], 0.28)
        if is_instance_valid(sun):
            var light_colors := [Color("#fff1d6"), Color("#fff0cf"), Color("#f3c99c"), Color("#b9d7f0")]
            sun.light_color = light_colors[season_index]
            sun.light_energy = [1.25, 1.42, 1.05, 0.72][season_index]
        if is_instance_valid(world_environment):
            var fog_colors := [Color("#a9b8a1"), Color("#b9c4a0"), Color("#c3a17d"), Color("#b8cbd8")]
            world_environment.fog_light_color = fog_colors[season_index]
            world_environment.fog_density = [0.0018, 0.0012, 0.0024, 0.0032][season_index]
            world_environment.ambient_light_color = [Color("#b6c4ad"), Color("#d0c9a7"), Color("#c8a98c"), Color("#a9c2d4")][season_index]
        _rebuild_seasonal_world()
        if season_index == 3:
            _say("WINTER: snowfall, frozen ground and cold nights. Build a heated shelter.")
        elif season_index == 2:
            _say("AUTUMN: golden leaves are falling. Store food before winter.")
        elif season_index == 0:
            _say("SPRING: wildflowers bloom and the valley turns green.")
        else:
            _say("SUMMER: bright days and warm evenings. Protect your food and water.")

func _rebuild_seasonal_world() -> void:
    if not is_instance_valid(seasonal_visual_root):
        seasonal_visual_root = Node3D.new()
        seasonal_visual_root.name = "SeasonalWorldDetails"
        add_child(seasonal_visual_root)
    for child in seasonal_visual_root.get_children():
        child.queue_free()
    var patch_count := 115 if season_index == 3 else 72
    for i in range(patch_count):
        var patch := MeshInstance3D.new()
        var mesh := SphereMesh.new()
        mesh.radius = randf_range(0.45, 1.8)
        mesh.height = 0.12 if season_index == 3 else 0.08
        patch.mesh = mesh
        patch.position = Vector3(randf_range(-WORLD_RADIUS + 8.0, WORLD_RADIUS - 8.0), -0.035, randf_range(-WORLD_RADIUS + 8.0, WORLD_RADIUS - 8.0))
        patch.scale = Vector3(randf_range(1.2, 2.8), 0.22, randf_range(1.0, 2.4))
        var colors := [Color("#91b86a"), Color("#b1a34f"), Color("#bd854a"), Color("#e5edf2")]
        var mat := _mat(colors[season_index])
        mat.roughness = 1.0
        patch.material_override = mat
        seasonal_visual_root.add_child(patch)
    if season_index == 0 or season_index == 2:
        for i in range(95):
            var flower := MeshInstance3D.new()
            var flower_mesh := SphereMesh.new()
            flower_mesh.radius = 0.11 if season_index == 0 else 0.14
            flower.mesh = flower_mesh
            flower.position = Vector3(randf_range(-WORLD_RADIUS + 6.0, WORLD_RADIUS - 6.0), 0.08, randf_range(-WORLD_RADIUS + 6.0, WORLD_RADIUS - 6.0))
            var flower_colors := [Color("#f2d98b"), Color("#d8a1a0"), Color("#f2eee0"), Color("#c77b45")]
            flower.material_override = _mat(flower_colors[randi_range(0, flower_colors.size() - 1)] if season_index == 0 else Color("#bd8248"))
            seasonal_visual_root.add_child(flower)
    if season_index == 3:
        # Snow caps and icy highlights make winter visible on trees and settlement props.
        for tree in get_tree().get_nodes_in_group("veil_trees"):
            if not is_instance_valid(tree):
                continue
            var cap := MeshInstance3D.new()
            var cap_mesh := SphereMesh.new()
            cap_mesh.radius = 0.9
            cap.mesh = cap_mesh
            cap.position = tree.global_position + Vector3(0, 4.0 * tree.scale.y, 0)
            cap.scale = Vector3(tree.scale.x, 0.38 * tree.scale.y, tree.scale.z)
            cap.material_override = _mat(Color("#e8f1f5"))
            seasonal_visual_root.add_child(cap)
func _update_seasonal_effects(delta: float) -> void:
    _update_season()
    var target_count := 0
    if season_index == 3:
        target_count = 42
        player_hunger = maxf(0.0, player_hunger - delta * 0.05)
    elif season_index == 2:
        target_count = 14
    elif season_index == 1 and randf() < 0.018:
        target_count = 26

    while snow_nodes.size() < target_count:
        var particle := MeshInstance3D.new()
        var particle_mesh: Mesh
        var tint := Color("#e8f2f5")
        var kind := "snow"
        if season_index == 2:
            var leaf_mesh := SphereMesh.new()
            leaf_mesh.radius = 0.075
            leaf_mesh.height = 0.035
            particle_mesh = leaf_mesh
            tint = [Color("#c77b45"), Color("#d7a04c"), Color("#9d573c")][randi_range(0, 2)]
            kind = "leaf"
        elif season_index == 1:
            var rain_mesh := CylinderMesh.new()
            rain_mesh.top_radius = 0.012
            rain_mesh.bottom_radius = 0.012
            rain_mesh.height = 0.42
            particle_mesh = rain_mesh
            tint = Color("#a9c8d8")
            kind = "rain"
        else:
            var snow_mesh := SphereMesh.new()
            snow_mesh.radius = 0.045
            particle_mesh = snow_mesh
        particle.mesh = particle_mesh
        particle.material_override = _mat(tint)
        particle.position = player.global_position + Vector3(randf_range(-19.0, 19.0), randf_range(7.0, 20.0), randf_range(-19.0, 19.0))
        particle.set_meta("weather_kind", kind)
        particle.set_meta("fall_speed", randf_range(3.0, 5.2) if kind == "rain" else randf_range(1.4, 2.6))
        add_child(particle)
        snow_nodes.append(particle)

    for particle in snow_nodes.duplicate():
        if not is_instance_valid(particle):
            snow_nodes.erase(particle)
            continue
        var kind := String(particle.get_meta("weather_kind", "snow"))
        var fall_speed := float(particle.get_meta("fall_speed", 2.0))
        particle.position.y -= delta * fall_speed
        if kind == "leaf":
            particle.position.x += delta * 1.1
            particle.position.z += delta * 0.35
            particle.rotate_y(delta * 1.8)
        elif kind == "snow":
            particle.position.x += delta * 0.28
            particle.position.z += delta * 0.12
        else:
            particle.position.x -= delta * 0.2
        if particle.position.y < 0.0 or (kind == "snow" and season_index != 3) or (kind == "leaf" and season_index != 2) or (kind == "rain" and season_index != 1):
            particle.queue_free()
            snow_nodes.erase(particle)


func _make_environment() -> void:
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color("#344b5a")
    sky_material.sky_horizon_color = Color("#c4bda3")
    sky_material.ground_bottom_color = Color("#29352d")
    sky_material.ground_horizon_color = Color("#8c927d")
    sky_material.sun_angle_max = 18.0
    env.sky.sky_material = sky_material
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#b6c4ad")
    env.ambient_light_energy = 0.92
    env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
    env.ambient_light_sky_contribution = 0.72
    env.background_energy_multiplier = 0.9
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.05
    env.fog_enabled = true
    env.fog_light_color = Color("#a9b8a1")
    env.fog_density = 0.00135
    env.fog_sky_affect = 0.65
    env.adjustment_enabled = true
    env.adjustment_saturation = 1.08
    env.adjustment_contrast = 1.09
    env.adjustment_brightness = 1.015
    var detail_noise := FastNoiseLite.new()
    detail_noise.seed = 77123
    detail_noise.frequency = 0.19
    detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    detail_noise.fractal_octaves = 3
    detail_roughness_texture = NoiseTexture2D.new()
    detail_roughness_texture.width = 256
    detail_roughness_texture.height = 256
    detail_roughness_texture.seamless = true
    detail_roughness_texture.noise = detail_noise
    detail_normal_texture = NoiseTexture2D.new()
    detail_normal_texture.width = 256
    detail_normal_texture.height = 256
    detail_normal_texture.seamless = true
    detail_normal_texture.noise = detail_noise
    detail_normal_texture.as_normal_map = true
    detail_normal_texture.bump_strength = 0.22
    world_environment = env
    world_env.environment = env
    add_child(world_env)
    sun = DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -32, 0)
    sun.light_color = Color("#fff0d5")
    sun.light_energy = 1.3
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 125.0
    sun.shadow_bias = 0.035
    sun.shadow_normal_bias = 1.4
    sun.light_angular_distance = 0.35
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    add_child(sun)


func _make_world() -> void:
    _generate_region_world()

func _generate_region_world() -> void:
    if is_instance_valid(region_world_root):
        region_world_root.visible = false
        region_world_root.queue_free()
    region_world_root = Node3D.new()
    region_world_root.name = "Region_%02d_%s" % [region_index, region_names[region_index].replace(" ", "_")]
    add_child(region_world_root)
    region_visual_root = null
    resource_nodes.clear()
    poi_nodes.clear()

    var ground_body := StaticBody3D.new()
    ground_body.name = "WorldGround"
    var ground_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(WORLD_RADIUS * 2.0, WORLD_RADIUS * 2.0)
    plane.subdivide_width = 24
    plane.subdivide_depth = 24
    ground_mesh.mesh = plane
    ground_mesh.position.y = -0.14
    var region_colors := [
        Color("#91a978"), Color("#a9c6d8"), Color("#9b7967"),
        Color("#6f8b72"), Color("#777b78"), Color("#7596a0")
    ]
    region_ground_color = region_colors[region_index]
    ground_material = _mat(region_ground_color)
    ground_material.roughness = 1.0
    var terrain_noise := FastNoiseLite.new()
    terrain_noise.seed = 48127 + region_index * 7919
    terrain_noise.frequency = [0.035, 0.052, 0.028, 0.062, 0.045, 0.038][region_index]
    terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    terrain_noise.fractal_octaves = 4
    terrain_noise.fractal_gain = 0.48
    var terrain_texture := NoiseTexture2D.new()
    terrain_texture.width = 512
    terrain_texture.height = 512
    terrain_texture.seamless = true
    terrain_texture.noise = terrain_noise
    ground_material.albedo_texture = terrain_texture
    var terrain_roughness := NoiseTexture2D.new()
    terrain_roughness.width = 256
    terrain_roughness.height = 256
    var rough_noise := FastNoiseLite.new()
    rough_noise.seed = 9317 + region_index * 613
    rough_noise.frequency = 0.065 + float(region_index) * 0.006
    rough_noise.fractal_octaves = 3
    terrain_roughness.noise = rough_noise
    ground_material.roughness_texture = terrain_roughness
    var terrain_normal := NoiseTexture2D.new()
    terrain_normal.width = 512
    terrain_normal.height = 512
    terrain_normal.seamless = true
    terrain_normal.noise = terrain_noise
    terrain_normal.as_normal_map = true
    terrain_normal.bump_strength = 0.42
    ground_material.normal_enabled = true
    ground_material.normal_texture = terrain_normal
    ground_material.normal_scale = 0.48
    ground_material.uv1_scale = Vector3(18.0, 18.0, 1.0)
    ground_material.roughness = 0.96
    ground_mesh.material_override = ground_material
    ground_body.add_child(ground_mesh)
    var floor_shape := CollisionShape3D.new()
    var floor_box := BoxShape3D.new()
    floor_box.size = Vector3(WORLD_RADIUS * 2.0, 0.25, WORLD_RADIUS * 2.0)
    floor_shape.shape = floor_box
    floor_shape.position.y = -0.14
    ground_body.add_child(floor_shape)
    region_world_root.add_child(ground_body)

    var tree_counts := [190, 72, 34, 270, 42, 118]
    var rock_counts := [65, 155, 185, 88, 205, 105]
    var bush_counts := [115, 28, 12, 72, 18, 165]
    for i in range(tree_counts[region_index]):
        var p := Vector3(randf_range(-WORLD_RADIUS + 8, WORLD_RADIUS - 8), 0, randf_range(-WORLD_RADIUS + 8, WORLD_RADIUS - 8))
        if Vector2(p.x, p.z).length() > 13.0:
            _make_tree(p, randf_range(0.82, 1.5))
    for i in range(rock_counts[region_index]):
        var p := Vector3(randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5), 0, randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5))
        if Vector2(p.x, p.z).length() > 10.0:
            _make_rock(p, randf_range(0.6, 1.3))
    for i in range(bush_counts[region_index]):
        var p := Vector3(randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5), 0, randf_range(-WORLD_RADIUS + 5, WORLD_RADIUS - 5))
        if Vector2(p.x, p.z).length() > 9.0:
            _make_berry_bush(p)
    _make_ground_cover()
    for i in range(24):
        var a := TAU * float(i) / 24.0
        var near_pos := Vector3(cos(a) * randf_range(10.0, 18.0), 0, sin(a) * randf_range(10.0, 18.0))
        if region_index in [1, 2, 4] or i % 3 == 0:
            _make_rock(near_pos, randf_range(0.7, 1.0))
        else:
            _make_tree(near_pos, randf_range(0.7, 1.0))
    _build_region_landmarks()
    _add_world_detail_pass()


func _add_world_detail_pass() -> void:
    # Low-cost instanced environmental dressing for richer mobile scenes.
    var detail_root := Node3D.new()
    detail_root.name = "WorldDetailPass"
    region_world_root.add_child(detail_root)

    var debris_mesh := BoxMesh.new()
    debris_mesh.size = Vector3(0.9, 0.22, 0.34)
    var debris := MultiMeshInstance3D.new()
    debris.name = "FallenBranchesAndRubble"
    var debris_multi := MultiMesh.new()
    debris_multi.transform_format = MultiMesh.TRANSFORM_3D
    debris_multi.use_colors = true
    debris_multi.mesh = debris_mesh
    var debris_count := 180 if graphics_quality >= 2 else (105 if graphics_quality == 1 else 48)
    debris_multi.instance_count = debris_count
    debris.multimesh = debris_multi
    var debris_mat := StandardMaterial3D.new()
    debris_mat.vertex_color_use_as_albedo = true
    debris_mat.roughness = 1.0
    debris.material_override = debris_mat
    detail_root.add_child(debris)
    var debris_palette := [Color("#51483a"), Color("#76634a"), Color("#5b6255"), Color("#827b6c")]
    for i in range(debris_count):
        var p := Vector3(randf_range(-WORLD_RADIUS + 5.0, WORLD_RADIUS - 5.0), 0.12, randf_range(-WORLD_RADIUS + 5.0, WORLD_RADIUS - 5.0))
        if Vector2(p.x, p.z).length() < 15.0:
            p.x += 19.0
        var yaw := randf() * TAU
        var scale := Vector3(randf_range(0.55, 1.8), randf_range(0.7, 1.35), randf_range(0.65, 1.4))
        debris_multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(scale), p))
        debris_multi.set_instance_color(i, debris_palette[randi_range(0, debris_palette.size() - 1)])

    var scrub_mesh := SphereMesh.new()
    scrub_mesh.radius = 0.42
    scrub_mesh.height = 0.82
    var scrub := MultiMeshInstance3D.new()
    scrub.name = "LowShrubs"
    var scrub_multi := MultiMesh.new()
    scrub_multi.transform_format = MultiMesh.TRANSFORM_3D
    scrub_multi.use_colors = true
    scrub_multi.mesh = scrub_mesh
    var scrub_count := 125 if graphics_quality >= 2 else (72 if graphics_quality == 1 else 30)
    scrub_multi.instance_count = scrub_count
    scrub.multimesh = scrub_multi
    var scrub_mat := StandardMaterial3D.new()
    scrub_mat.vertex_color_use_as_albedo = true
    scrub_mat.roughness = 1.0
    scrub.material_override = scrub_mat
    detail_root.add_child(scrub)
    var shrub_colors := [Color("#3f633e"), Color("#567447"), Color("#71804b"), Color("#8b8050")]
    for i in range(scrub_count):
        var p := Vector3(randf_range(-WORLD_RADIUS + 5.0, WORLD_RADIUS - 5.0), 0.34, randf_range(-WORLD_RADIUS + 5.0, WORLD_RADIUS - 5.0))
        if Vector2(p.x, p.z).length() < 12.0:
            p.z += 17.0
        var size := randf_range(0.55, 1.35)
        var basis := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(size, size * randf_range(0.75, 1.25), size))
        scrub_multi.set_instance_transform(i, Transform3D(basis, p))
        scrub_multi.set_instance_color(i, shrub_colors[randi_range(0, shrub_colors.size() - 1)])


func _make_ground_cover() -> void:
    # Thousands of instanced grass blades add scale and depth without thousands of draw calls.
    var grass_mesh := BoxMesh.new()
    grass_mesh.size = Vector3(0.045, 0.34, 0.045)
    var grass_material := StandardMaterial3D.new()
    grass_material.albedo_color = Color.WHITE
    grass_material.vertex_color_use_as_albedo = true
    grass_material.roughness = 1.0
    var cover := MultiMeshInstance3D.new()
    cover.name = "InstancedGroundCover"
    var multi := MultiMesh.new()
    multi.transform_format = MultiMesh.TRANSFORM_3D
    multi.use_colors = true
    multi.mesh = grass_mesh
    var region_counts := [2600, 800, 650, 3200, 700, 2200]
    var quality_levels: Array[float] = [0.45, 0.8, 1.0]
    var quality_scale: float = quality_levels[clampi(graphics_quality, 0, 2)]
    var blade_count := int(float(region_counts[region_index]) * quality_scale)
    multi.instance_count = blade_count
    cover.multimesh = multi
    cover.material_override = grass_material
    region_world_root.add_child(cover)
    var palettes := [
        [Color("#526e3d"), Color("#71884a"), Color("#8b9654")],
        [Color("#9baeb0"), Color("#b8c5bd"), Color("#758f8a")],
        [Color("#746b55"), Color("#93856a"), Color("#a0957a")],
        [Color("#345c39"), Color("#527548"), Color("#71864d")],
        [Color("#656b62"), Color("#838477"), Color("#a09b80")],
        [Color("#54745b"), Color("#76906a"), Color("#9a9b65")]
    ]
    var palette: Array = palettes[region_index]
    for i in range(blade_count):
        var p := Vector3(randf_range(-WORLD_RADIUS + 4.0, WORLD_RADIUS - 4.0), 0.17, randf_range(-WORLD_RADIUS + 4.0, WORLD_RADIUS - 4.0))
        if Vector2(p.x, p.z).length() < 12.0:
            p.x += 16.0
        var blade_scale := randf_range(0.55, 1.5)
        var yaw := randf() * TAU
        var basis := Basis(Vector3.UP, yaw).scaled(Vector3(randf_range(0.7, 1.3), blade_scale, 1.0))
        multi.set_instance_transform(i, Transform3D(basis, p))
        multi.set_instance_color(i, palette[randi_range(0, palette.size() - 1)])

func _make_tree(pos: Vector3, s: float) -> void:
    var root := Node3D.new()
    root.position = pos
    root.scale = Vector3.ONE * s
    root.add_to_group("veil_trees")
    region_world_root.add_child(root)
    var trunk := MeshInstance3D.new()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.15
    trunk_mesh.bottom_radius = 0.34
    trunk_mesh.height = 3.25
    trunk.mesh = trunk_mesh
    trunk.position.y = 1.58
    trunk.material_override = _mat(Color("#59402d"))
    root.add_child(trunk)
    for branch_index in range(4):
        var branch := MeshInstance3D.new()
        var branch_mesh := CylinderMesh.new()
        branch_mesh.top_radius = 0.055
        branch_mesh.bottom_radius = 0.12
        branch_mesh.height = 1.45
        branch.mesh = branch_mesh
        branch.position = Vector3([-0.52, 0.48, -0.18, 0.28][branch_index], 2.05 + branch_index * 0.12, [0.18, -0.28, 0.52, -0.5][branch_index])
        branch.rotation_degrees = Vector3(0, branch_index * 79.0, 48.0)
        branch.material_override = _mat(Color("#604832"))
        root.add_child(branch)
    var leaf_colors := [Color("#244b35"), Color("#315e3d"), Color("#3b7045"), Color("#4b8050")]
    var canopy_offsets := [Vector3(0, 3.35, 0), Vector3(-0.72, 3.2, 0.12), Vector3(0.72, 3.25, -0.18), Vector3(0.05, 4.0, 0.05), Vector3(-0.35, 3.85, 0.55), Vector3(0.38, 3.72, -0.55)]
    var canopy_sizes := [Vector3(1.12, 1.0, 1.12), Vector3(0.88, 0.82, 0.9), Vector3(0.9, 0.84, 0.9), Vector3(0.9, 0.84, 0.9), Vector3(0.72, 0.7, 0.78), Vector3(0.76, 0.72, 0.8)]
    for i in range(canopy_offsets.size()):
        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 1.0
        crown_mesh.height = 2.0
        crown.mesh = crown_mesh
        crown.position = canopy_offsets[i]
        crown.scale = canopy_sizes[i]
        crown.material_override = _mat(leaf_colors[i % leaf_colors.size()])
        root.add_child(crown)
    if region_index in [1, 3]:
        for branch_index in range(5):
            var pine_branch := MeshInstance3D.new()
            var pine_mesh := CylinderMesh.new()
            pine_mesh.top_radius = 0.0
            pine_mesh.bottom_radius = 0.72 - float(branch_index) * 0.075
            pine_mesh.height = 1.05
            pine_branch.mesh = pine_mesh
            pine_branch.position = Vector3(0, 1.55 + float(branch_index) * 0.48, 0)
            pine_branch.material_override = _mat(leaf_colors[(branch_index + 1) % leaf_colors.size()])
            root.add_child(pine_branch)
    for i in range(3):
        var twig := MeshInstance3D.new()
        var twig_mesh := CylinderMesh.new()
        twig_mesh.top_radius = 0.025
        twig_mesh.bottom_radius = 0.045
        twig_mesh.height = 0.55
        twig.mesh = twig_mesh
        twig.position = Vector3(-0.55 + i * 0.5, 2.75 + (i % 2) * 0.18, 0.18)
        twig.rotation_degrees = Vector3(0, 0, 12.0 * (i - 1))
        twig.material_override = _mat(Color("#315e3d"))
        root.add_child(twig)
    _add_resource(pos, "wood", 1)


func _make_rock(pos: Vector3, s: float) -> void:
    var root := Node3D.new()
    root.position = pos
    root.scale = Vector3.ONE * s
    region_world_root.add_child(root)
    var stone_colors := [Color("#626b69"), Color("#858b86"), Color("#737a78"), Color("#92958e")]
    var offsets := [Vector3(0, 0.42, 0), Vector3(-0.48, 0.28, 0.12), Vector3(0.42, 0.25, -0.22), Vector3(-0.08, 0.62, -0.22)]
    var sizes := [Vector3(0.92, 0.66, 0.78), Vector3(0.58, 0.42, 0.52), Vector3(0.52, 0.38, 0.5), Vector3(0.42, 0.3, 0.4)]
    for i in range(offsets.size()):
        var rock := MeshInstance3D.new()
        var mesh := SphereMesh.new()
        mesh.radius = 0.8
        mesh.height = 1.35
        rock.mesh = mesh
        rock.position = offsets[i]
        rock.scale = sizes[i]
        rock.rotation_degrees = Vector3(float(i * 17), float(i * 37), float(i * 11))
        rock.material_override = _mat(stone_colors[i])
        root.add_child(rock)
    _add_resource(pos, "stone", 1)


func _make_berry_bush(pos: Vector3) -> void:
    var root := Node3D.new()
    root.position = pos
    region_world_root.add_child(root)
    var bush_colors := [Color("#315b3b"), Color("#416e43"), Color("#527b46")]
    for i in range(5):
        var bush := MeshInstance3D.new()
        var mesh := SphereMesh.new()
        mesh.radius = 0.42
        mesh.height = 0.72
        bush.mesh = mesh
        bush.position = Vector3(-0.32 + (i % 3) * 0.3, 0.34 + (i % 2) * 0.12, -0.2 + float(i / 3) * 0.34)
        bush.scale = Vector3(1.0, 0.8, 0.95)
        bush.material_override = _mat(bush_colors[i % bush_colors.size()])
        root.add_child(bush)
    for i in range(5):
        var berry := MeshInstance3D.new()
        var bm := SphereMesh.new()
        bm.radius = 0.075
        berry.mesh = bm
        berry.position = Vector3(randf_range(-0.4, 0.4), randf_range(0.32, 0.68), randf_range(-0.35, 0.35))
        berry.material_override = _mat(Color("#a94f48"))
        root.add_child(berry)
    _add_resource(pos, "food", 1)

func _add_resource(pos: Vector3, kind: String, amount: int) -> void:
    resource_nodes.append({"position": pos, "kind": kind, "amount": amount, "available": true})

func _make_ruin(pos: Vector3, index: int) -> void:
    var ruin := Node3D.new()
    ruin.position = pos
    region_world_root.add_child(ruin)
    _box(ruin, Vector3(0, 0.6, 0), Vector3(4.5, 1.2, 3.8), Color("#665e50"))
    _box(ruin, Vector3(-1.6, 1.3, -1.2), Vector3(0.3, 2.6, 0.3), Color("#51483e"))
    _box(ruin, Vector3(1.6, 1.0, 1.2), Vector3(0.3, 2.0, 0.3), Color("#51483e"))
    var marker := Label3D.new()
    marker.text = "OUTPOST %02d  •  SUPPLIES" % (index + 1)
    marker.position.y = 3.2
    marker.font_size = 34
    marker.modulate = Color("#ffe1a3")
    ruin.add_child(marker)
    poi_nodes.append({"position": pos, "looted": false, "name": "Outpost %02d" % (index + 1)})


func _make_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = Vector3(0, 1.0, 0)
    add_child(player)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.38
    capsule.height = 1.75
    collision.shape = capsule
    player.add_child(collision)
    _make_humanoid_visual(player, Color("#647d62"), false, 0)
    _make_vehicle_visual()
    camera = Camera3D.new()
    camera.name = "IsometricCamera"
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 21.5
    camera.near = 0.1
    camera.far = 260.0
    add_child(camera)
    _follow_camera()
    camera.make_current()


func _make_vehicle_visual() -> void:
    vehicle_visual = Node3D.new()
    vehicle_visual.name = "VEIL_Utility_Truck"
    vehicle_visual.position = Vector3(0, -0.48, 0)
    vehicle_visual.visible = false
    player.add_child(vehicle_visual)
    _box(vehicle_visual, Vector3(0, 0.48, 0), Vector3(1.45, 0.42, 2.55), Color("#35483d"))
    _box(vehicle_visual, Vector3(0, 0.84, -0.12), Vector3(1.28, 0.58, 1.25), Color("#536c58"))
    _box(vehicle_visual, Vector3(0, 1.12, -0.12), Vector3(1.12, 0.34, 1.08), Color("#8ba6a0"))
    _box(vehicle_visual, Vector3(0, 0.78, 1.02), Vector3(1.25, 0.18, 0.55), Color("#28362f"))
    _box(vehicle_visual, Vector3(0, 0.38, -1.30), Vector3(1.28, 0.18, 0.12), Color("#d5c68b"))
    for side in [-1.0, 1.0]:
        for axle in [-0.82, 0.82]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.34
            wheel_mesh.bottom_radius = 0.34
            wheel_mesh.height = 0.2
            wheel.mesh = wheel_mesh
            wheel.rotation.z = PI * 0.5
            wheel.position = Vector3(side * 0.76, 0.34, axle)
            wheel.material_override = _mat(Color("#202321"))
            vehicle_visual.add_child(wheel)
            var hub := MeshInstance3D.new()
            var hub_mesh := CylinderMesh.new()
            hub_mesh.top_radius = 0.13
            hub_mesh.bottom_radius = 0.13
            hub_mesh.height = 0.215
            hub.mesh = hub_mesh
            hub.rotation.z = PI * 0.5
            hub.position = Vector3(side * 0.76, 0.34, axle)
            hub.material_override = _mat(Color("#a6aaa0"))
            vehicle_visual.add_child(hub)
    _box(vehicle_visual, Vector3(0, 0.68, 1.34), Vector3(1.3, 0.38, 0.12), Color("#394b40"))

func _set_vehicle_visual_state(active: bool) -> void:
    if is_instance_valid(vehicle_visual):
        vehicle_visual.visible = active
    for child in player.get_children():
        if child is MeshInstance3D:
            child.visible = not active

func _make_humanoid_visual(parent: Node3D, outfit: Color, infected: bool, variant: int) -> void:
    var skin_color := Color("#9b765e") if not infected else Color("#7b8a70")
    var dark_color := Color("#302c27") if not infected else Color("#39433a")
    var rig := Skeleton3D.new()
    rig.name = "ProceduralRig"
    parent.add_child(rig)
    var bone_names := ["root", "spine", "head", "arm_l", "arm_r", "leg_l", "leg_r"]
    for bone_name in bone_names:
        rig.add_bone(bone_name)
    rig.set_bone_parent(1, 0)
    rig.set_bone_parent(2, 1)
    rig.set_bone_parent(3, 1)
    rig.set_bone_parent(4, 1)
    rig.set_bone_parent(5, 0)
    rig.set_bone_parent(6, 0)
    rig.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)))
    rig.set_bone_rest(2, Transform3D(Basis.IDENTITY, Vector3(0, 0.72, -0.025)))
    rig.set_bone_rest(3, Transform3D(Basis.IDENTITY, Vector3(-0.34, 0.02, 0)))
    rig.set_bone_rest(4, Transform3D(Basis.IDENTITY, Vector3(0.34, 0.02, 0)))
    rig.set_bone_rest(5, Transform3D(Basis.IDENTITY, Vector3(-0.16, -0.58, 0)))
    rig.set_bone_rest(6, Transform3D(Basis.IDENTITY, Vector3(0.16, -0.58, 0)))
    var limb_attachments: Dictionary = {}
    for bone_name in ["arm_l", "arm_r", "leg_l", "leg_r"]:
        var attachment := BoneAttachment3D.new()
        attachment.name = bone_name + "_attachment"
        attachment.bone_name = bone_name
        rig.add_child(attachment)
        limb_attachments[bone_name] = attachment
    var torso := MeshInstance3D.new()
    var torso_mesh := CapsuleMesh.new()
    torso_mesh.radius = 0.29 if not infected else 0.34
    torso_mesh.height = 0.92 if not infected else 1.02
    torso.mesh = torso_mesh
    torso.position.y = 0.02
    torso.material_override = _mat(outfit)
    parent.add_child(torso)
    var collar := MeshInstance3D.new()
    var collar_mesh := CylinderMesh.new()
    collar_mesh.top_radius = 0.22
    collar_mesh.bottom_radius = 0.25
    collar_mesh.height = 0.12
    collar.mesh = collar_mesh
    collar.position.y = 0.39
    collar.material_override = _mat(outfit.darkened(0.16))
    parent.add_child(collar)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.235 if not infected else 0.25
    head.mesh = head_mesh
    head.position = Vector3(0, 0.72, -0.025)
    head.material_override = _mat(skin_color)
    parent.add_child(head)
    var hair := MeshInstance3D.new()
    var hair_mesh := SphereMesh.new()
    hair_mesh.radius = 0.245
    hair_mesh.height = 0.2
    hair.mesh = hair_mesh
    hair.position = Vector3(0, 0.88, 0.015)
    hair.material_override = _mat(dark_color)
    parent.add_child(hair)
    for side in [-1.0, 1.0]:
        var eye := MeshInstance3D.new()
        var eye_mesh := SphereMesh.new()
        eye_mesh.radius = 0.028
        eye.mesh = eye_mesh
        eye.position = Vector3(side * 0.09, 0.75, -0.235)
        eye.material_override = _mat(Color("#e7e1d1") if not infected else Color("#c2d89a"))
        parent.add_child(eye)
        var pupil := MeshInstance3D.new()
        var pupil_mesh := SphereMesh.new()
        pupil_mesh.radius = 0.012
        pupil.mesh = pupil_mesh
        pupil.position = Vector3(side * 0.09, 0.75, -0.258)
        pupil.material_override = _mat(Color("#26231f"))
        parent.add_child(pupil)
        var arm := MeshInstance3D.new()
        var arm_mesh := CapsuleMesh.new()
        arm_mesh.radius = 0.105
        arm_mesh.height = 0.68
        arm.mesh = arm_mesh
        arm.name = "SurvivorArmL" if side < 0 else "SurvivorArmR"
        arm.position = Vector3.ZERO
        arm.rotation.z = side * -0.12
        arm.material_override = _mat(outfit.darkened(0.18))
        var arm_attachment: Node3D = limb_attachments["arm_l" if side < 0 else "arm_r"]
        arm_attachment.add_child(arm)
        var sleeve := MeshInstance3D.new()
        var sleeve_mesh := CapsuleMesh.new()
        sleeve_mesh.radius = 0.13
        sleeve_mesh.height = 0.3
        sleeve.mesh = sleeve_mesh
        sleeve.position = Vector3(0, 0.18, 0)
        sleeve.material_override = _mat(outfit)
        arm_attachment.add_child(sleeve)
        var leg := MeshInstance3D.new()
        var leg_mesh := CapsuleMesh.new()
        leg_mesh.radius = 0.13
        leg_mesh.height = 0.7
        leg.mesh = leg_mesh
        leg.name = "SurvivorLegL" if side < 0 else "SurvivorLegR"
        leg.position = Vector3.ZERO
        leg.material_override = _mat(Color("#3c3933") if not infected else Color("#4a5148"))
        var leg_attachment: Node3D = limb_attachments["leg_l" if side < 0 else "leg_r"]
        leg_attachment.add_child(leg)
        var boot := MeshInstance3D.new()
        var boot_mesh := BoxMesh.new()
        boot_mesh.size = Vector3(0.24, 0.16, 0.38)
        boot.mesh = boot_mesh
        boot.position = Vector3(0, -0.33, -0.07)
        boot.material_override = _mat(Color("#292824"))
        leg_attachment.add_child(boot)
    if not infected:
        var pack := MeshInstance3D.new()
        var pack_mesh := BoxMesh.new()
        pack_mesh.size = Vector3(0.42, 0.48, 0.22)
        pack.mesh = pack_mesh
        pack.position = Vector3(0, 0.12, 0.29)
        pack.material_override = _mat(Color("#514c3d"))
        parent.add_child(pack)
        var strap := MeshInstance3D.new()
        var strap_mesh := BoxMesh.new()
        strap_mesh.size = Vector3(0.62, 0.12, 0.12)
        strap.mesh = strap_mesh
        strap.position = Vector3(0, 0.36, 0.02)
        strap.material_override = _mat(Color("#b29a69"))
        parent.add_child(strap)
        # Layered field vest, webbing, utility pouches and protective pads.
        var vest := MeshInstance3D.new()
        var vest_mesh := CapsuleMesh.new()
        vest_mesh.radius = 0.255
        vest_mesh.height = 0.68
        vest.mesh = vest_mesh
        vest.position = Vector3(0, 0.08, -0.19)
        vest.scale = Vector3(1.0, 1.0, 0.48)
        vest.material_override = _mat(Color("#3e493b"))
        parent.add_child(vest)
        _box(parent, Vector3(0, 0.22, -0.265), Vector3(0.34, 0.11, 0.045), Color("#78806a"))
        _box(parent, Vector3(-0.12, 0.02, -0.275), Vector3(0.09, 0.22, 0.055), Color("#a18b60"))
        _box(parent, Vector3(0.12, 0.02, -0.275), Vector3(0.09, 0.22, 0.055), Color("#a18b60"))
        _box(parent, Vector3(0, -0.31, -0.02), Vector3(0.62, 0.12, 0.38), Color("#34352e"))
        for side in [-1.0, 1.0]:
            _box(parent, Vector3(side * 0.25, -0.12, -0.285), Vector3(0.13, 0.17, 0.09), Color("#66583f"))
            _box(parent, Vector3(side * 0.16, -0.69, -0.105), Vector3(0.19, 0.16, 0.12), Color("#6d705e"))
            _box(parent, Vector3(side * 0.34, -0.19, -0.015), Vector3(0.16, 0.14, 0.16), Color("#4a4b3e"))
        _box(parent, Vector3(0, -0.31, -0.22), Vector3(0.12, 0.09, 0.045), Color("#b29a69"))
    else:
        var shoulder := MeshInstance3D.new()
        var shoulder_mesh := SphereMesh.new()
        shoulder_mesh.radius = 0.22
        shoulder.mesh = shoulder_mesh
        shoulder.position = Vector3(0.28 if variant % 2 == 0 else -0.28, 0.28, 0)
        shoulder.material_override = _mat(outfit.darkened(0.28))
        parent.add_child(shoulder)

func _follow_camera() -> void:
    if not is_instance_valid(camera) or not is_instance_valid(player):
        return
    camera.global_position = player.global_position + Vector3(0.0, 26.0, 26.0)
    camera.look_at(player.global_position + Vector3(0.0, 0.7, 0.0), Vector3.UP)

func _make_survivors() -> void:
    var names := ["Mira", "Jonas", "Rafi", "Nara", "Dimas"]
    var roles := ["Gatherer", "Builder", "Forager", "Guard", "Medic", "WaterCarrier", "Cook", "Lumberjack"]
    var colors := [Color("#8b9d78"), Color("#9b806b"), Color("#7c8eaa"), Color("#b08c68"), Color("#8d879d")]
    for i in range(names.size()):
        _spawn_survivor(names[i], roles[i], Vector3(randf_range(-7, 7), 0.95, randf_range(-7, 7)), colors[i])


func _spawn_survivor(survivor_name: String, role: String, spawn_position: Vector3, tint: Color) -> void:
    var npc := CharacterBody3D.new()
    npc.name = survivor_name
    npc.position = spawn_position
    add_child(npc)
    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.34
    shape.height = 1.65
    collision.shape = shape
    npc.add_child(collision)
    _make_humanoid_visual(npc, tint, false, npc_nodes.size() % 4)
    npc.set_meta("visual_tint", tint)
    npc.scale = Vector3.ONE * randf_range(0.94, 1.06)
    _attach_glb_character(npc, "res://assets/characters/UAL2_Standard.glb")
    var label := Label3D.new()
    label.text = survivor_name + " • " + role
    label.position.y = 1.35
    label.font_size = 25
    label.modulate = Color("#f4efdc")
    npc.add_child(label)
    npc.set_meta("role", role)
    npc.set_meta("work_group", _work_group_for_role(role))
    npc.set_meta("bonds", {})
    npc.set_meta("home", "Homeless")
    var traits := ["Brave", "Cautious", "Hardworking", "Kind", "Practical"]
    npc.set_meta("personality", traits[npc_nodes.size() % traits.size()])
    npc.set_meta("morale", randf_range(68.0, 88.0))
    npc.set_meta("infection", 0.0)
    npc.set_meta("hunger", randf_range(65.0, 100.0))
    npc.set_meta("energy", randf_range(65.0, 100.0))
    npc.set_meta("health", 100.0)
    npc.set_meta("thirst", randf_range(72.0, 100.0))
    npc.set_meta("target", spawn_position)
    npc.set_meta("think", randf_range(1.0, 3.0))
    npc.set_meta("state", "Working")
    npc.set_meta("combat_cooldown", randf_range(0.2, 1.0))
    npc.set_meta("combat_anim_phase", 0.0)
    npc.set_meta("combat_facing", spawn_position)
    npc.set_meta("care_cooldown", randf_range(0.5, 2.0))
    npc.set_meta("alerted", false)
    npc.set_meta("resource_target", -1)
    npc.set_meta("evac_patient", "")
    npc.set_meta("evac_target", Vector3.ZERO)
    npc.set_meta("activity_seed", randi_range(0, 5))
    npc_nodes.append(npc)
    _assign_survivor_housing()

func _assign_survivor_housing() -> void:
    var houses: Array[Node3D] = []
    for structure in built_nodes:
        if is_instance_valid(structure) and String(structure.get_meta("kind", "")) in ["House", "Barracks", "SnowShelter"]:
            houses.append(structure)
    var slots := 0
    for survivor in npc_nodes:
        if not is_instance_valid(survivor):
            continue
        var assigned := false
        for house_index in range(houses.size()):
            if slots < (house_index + 1) * 2:
                survivor.set_meta("home", "Home %02d" % (house_index + 1))
                survivor.set_meta("home_position", houses[house_index].global_position + Vector3(0, 0.95, 2.8))
                assigned = true
                break
        if not assigned:
            survivor.set_meta("home", "Homeless")
            survivor.set_meta("home_position", survivor.global_position)
        slots += 1

func _update_npc_team_support(delta: float) -> void:
    # Shift-based perimeter patrols: guards use watchtowers at night and patrol outside by day.
    for npc in npc_nodes:
        if not is_instance_valid(npc):
            continue
        var role := String(npc.get_meta("role", "Gatherer"))
        var personality := String(npc.get_meta("personality", "Practical"))
        var patient_name := String(npc.get_meta("evac_patient", ""))
        if patient_name != "":
            var patient: CharacterBody3D = null
            for candidate in npc_nodes:
                if candidate.name == patient_name and is_instance_valid(candidate):
                    patient = candidate
                    break
            if patient == null:
                npc.set_meta("evac_patient", "")
                npc.set_meta("evac_picked_up", false)
            else:
                var picked_up := bool(npc.get_meta("evac_picked_up", false))
                if not picked_up:
                    npc.set_meta("target", patient.global_position)
                    npc.set_meta("state", "Rescue")
                    if npc.global_position.distance_to(patient.global_position) < 2.3:
                        npc.set_meta("evac_picked_up", true)
                        patient.set_meta("state", "Being Evacuated")
                        patient.set_meta("evac_carrier", npc.name)
                        patient.set_collision_layer(0)
                        patient.set_collision_mask(0)
                        picked_up = true
                if picked_up:
                    var safe_pos: Vector3 = npc.get_meta("evac_target", npc.global_position)
                    patient.global_position = npc.global_position + Vector3(0, 0.85, 0)
                    npc.set_meta("target", safe_pos)
                    npc.set_meta("state", "Evacuating")
                    if npc.global_position.distance_to(safe_pos) < 2.4:
                        patient.global_position = safe_pos + Vector3(1.1, 0.0, 0.0)
                        patient.set_collision_layer(1)
                        patient.set_collision_mask(1)
                        patient.set_meta("state", "Recovering")
                        patient.set_meta("health", minf(100.0, float(patient.get_meta("health", 20.0)) + 8.0))
                        patient.set_meta("evac_carrier", "")
                        npc.set_meta("evac_patient", "")
                        npc.set_meta("evac_picked_up", false)
                        npc.set_meta("state", "Working")
                        npc.set_meta("think", 0.1)
                        _say(npc.name + " evacuated " + patient.name + " to safety.")
            continue
        if float(npc.get_meta("health", 100.0)) <= 32.0:
            continue
        if role == "Guard" or personality == "Brave":
            if _is_night():
                var tower: Node3D = null
                var tower_distance := 99999.0
                for structure in built_nodes:
                    if is_instance_valid(structure) and String(structure.get_meta("kind", "")) == "Watchtower":
                        var td := npc.global_position.distance_to(structure.global_position)
                        if td < tower_distance:
                            tower_distance = td
                            tower = structure
                if tower != null and String(npc.get_meta("state", "")) not in ["Defending", "Taking Cover", "Rescue", "Evacuating"]:
                    npc.set_meta("target", tower.global_position + Vector3(2.0, 0.95, 1.0))
                    npc.set_meta("state", "Night Watch")
            elif String(npc.get_meta("state", "")) == "Night Watch":
                npc.set_meta("state", "Patrolling")
                npc.set_meta("target", Vector3(randf_range(-18, 18), 0.95, randf_range(-18, 18)))

    # Any available survivor can rescue a critically wounded colony member.
    for patient in npc_nodes:
        if not is_instance_valid(patient) or float(patient.get_meta("health", 100.0)) > 30.0:
            continue
        if String(patient.get_meta("state", "")) == "Being Evacuated":
            continue
        var carrier: CharacterBody3D = null
        var nearest := 16.0
        for candidate in npc_nodes:
            if candidate == patient or not is_instance_valid(candidate):
                continue
            if String(candidate.get_meta("evac_patient", "")) != "":
                continue
            if float(candidate.get_meta("health", 100.0)) < 55.0:
                continue
            var state := String(candidate.get_meta("state", ""))
            if state in ["Defending", "Taking Cover", "Rescue", "Evacuating", "Treating"]:
                continue
            var d := candidate.global_position.distance_to(patient.global_position)
            if d < nearest:
                nearest = d
                carrier = candidate
        if carrier != null:
            var safe_position: Vector3 = carrier.get_meta("home_position", carrier.global_position)
            var safe_distance := carrier.global_position.distance_to(safe_position)
            for structure in built_nodes:
                if not is_instance_valid(structure):
                    continue
                if String(structure.get_meta("kind", "")) in ["Hospital", "Clinic", "Barracks", "House", "SnowShelter"]:
                    var sd := carrier.global_position.distance_to(structure.global_position)
                    if sd < safe_distance or safe_distance < 1.0:
                        safe_distance = sd
                        safe_position = structure.global_position + Vector3(1.0, 0.0, 1.0)
            carrier.set_meta("evac_patient", patient.name)
            carrier.set_meta("evac_target", safe_position)
            carrier.set_meta("evac_picked_up", false)
            carrier.set_meta("target", patient.global_position)
            carrier.set_meta("state", "Rescue")
            carrier.set_meta("think", 0.1)
            _say(carrier.name + " is responding to " + patient.name + "'s emergency.")

    # Nearby guards coordinate instead of fighting as isolated units.
    for zombie in zombie_nodes:
        if not is_instance_valid(zombie):
            continue
        var defenders: Array[CharacterBody3D] = []
        for npc in npc_nodes:
            if not is_instance_valid(npc):
                continue
            var can_defend := String(npc.get_meta("role", "")) == "Guard" or String(npc.get_meta("personality", "")) == "Brave"
            if can_defend and npc.global_position.distance_to(zombie.global_position) < 18.0:
                defenders.append(npc)
        if defenders.size() >= 2:
            zombie.set_meta("ai_state", "Engaged")
            for defender in defenders:
                if String(defender.get_meta("state", "")) not in ["Rescue", "Evacuating"]:
                    defender.set_meta("state", "Defending")
                    defender.set_meta("target", zombie.global_position)
                    var cooldown := maxf(0.0, float(defender.get_meta("combat_cooldown", 0.0)) - delta)
                    defender.set_meta("combat_cooldown", cooldown)
                    if cooldown <= 0.0 and defender.global_position.distance_to(zombie.global_position) < 2.8:
                        var damage := 4.0 if String(defender.get_meta("role", "")) == "Guard" else 3.0
                        zombie.set_meta("health", float(zombie.get_meta("health", 30.0)) - damage)
                        zombie.set_meta("hit_anim_timer", 0.42)
                        defender.set_meta("combat_cooldown", 1.4)
            if float(zombie.get_meta("health", 30.0)) <= 0.0:
                _kill_zombie_with_animation(zombie)
                _say("A survivor team coordinated and secured the perimeter.")

func _update_social_life(delta: float) -> void:
    for i in range(npc_nodes.size()):
        var first: CharacterBody3D = npc_nodes[i]
        if not is_instance_valid(first):
            continue
        var bonds: Dictionary = first.get_meta("bonds", {})
        for j in range(i + 1, npc_nodes.size()):
            var second: CharacterBody3D = npc_nodes[j]
            if not is_instance_valid(second):
                continue
            if first.global_position.distance_to(second.global_position) <= 3.5:
                var score: float = float(bonds.get(second.name, 0.0))
                var trait_a := String(first.get_meta("personality", "Practical"))
                var trait_b := String(second.get_meta("personality", "Practical"))
                var change := delta * (0.035 if trait_a == trait_b or trait_a == "Kind" or trait_b == "Kind" else 0.012)
                score = clampf(score + change, -100.0, 100.0)
                bonds[second.name] = score
                first.set_meta("bonds", bonds)
                var reverse: Dictionary = second.get_meta("bonds", {})
                reverse[first.name] = score
                second.set_meta("bonds", reverse)
                if String(first.get_meta("home", "Homeless")) != "Homeless" and String(first.get_meta("home")) == String(second.get_meta("home")):
                    first.set_meta("morale", minf(100.0, float(first.get_meta("morale", 75.0)) + delta * 0.012))
                    second.set_meta("morale", minf(100.0, float(second.get_meta("morale", 75.0)) + delta * 0.012))

func _recruit_survivor() -> void:
    var nearby_outpost := false
    for poi in poi_nodes:
        if player.global_position.distance_to(poi.position) <= 9.0:
            nearby_outpost = true
            break
    if not nearby_outpost:
        _say("Cari penyintas di outpost yang ditandai, lalu tekan RECRUIT.")
        return
    var house_count := 0
    for structure in built_nodes:
        if String(structure.get_meta("kind", "")) == "House":
            house_count += 1
    var population_limit := 5 + house_count * 2
    if npc_nodes.size() >= population_limit:
        _say("Kapasitas koloni penuh. Bangun rumah untuk menampung lebih banyak penyintas.")
        return
    if food < 3:
        _say("Butuh 3 makanan untuk menyiapkan bekal penyintas baru.")
        return
    food -= 3
    var new_number := npc_nodes.size() + 1
    var new_name := "Survivor %02d" % new_number
    var roles := ["Gatherer", "Builder", "Forager", "Guard", "Medic"]
    var colors := [Color("#8b9d78"), Color("#9b806b"), Color("#7c8eaa"), Color("#b08c68"), Color("#8d879d")]
    var role_index := (new_number - 1) % roles.size()
    var spawn_position := player.global_position + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
    spawn_position.y = 0.95
    _spawn_survivor(new_name, roles[role_index], spawn_position, colors[role_index])
    _say(new_name + " joined your colony. Population: %d/%d" % [npc_nodes.size(), population_limit])

func _make_points_of_interest() -> void:
    var used_positions: Array[Vector3] = []
    for i in range(8):
        var p := Vector3.ZERO
        var attempts := 0
        while attempts < 30:
            p = Vector3(randf_range(-WORLD_RADIUS + 18.0, WORLD_RADIUS - 18.0), 0.0, randf_range(-WORLD_RADIUS + 18.0, WORLD_RADIUS - 18.0))
            if Vector2(p.x, p.z).length() > 34.0:
                var spaced := true
                for existing in used_positions:
                    if existing.distance_to(p) < 22.0:
                        spaced = false
                        break
                if spaced:
                    break
            attempts += 1
        used_positions.append(p)
        _make_ruin(p, i)


func _make_hud() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 5
    add_child(layer)

    var panel := ColorRect.new()
    panel.position = Vector2(14, 12)
    panel.size = Vector2(650, 92)
    panel.color = Color(0.025, 0.04, 0.035, 0.88)
    layer.add_child(panel)

    hud = Label.new()
    hud.position = Vector2(16, 10)
    hud.add_theme_font_size_override("font_size", 19)
    hud.add_theme_color_override("font_color", Color("#f4f0df"))
    panel.add_child(hud)

    status_label = Label.new()
    status_label.position = Vector2(16, 48)
    status_label.add_theme_font_size_override("font_size", 15)
    status_label.add_theme_color_override("font_color", Color("#cbd7bf"))
    panel.add_child(status_label)

    message_label = Label.new()
    message_label.position = Vector2(22, 116)
    message_label.add_theme_font_size_override("font_size", 16)
    message_label.add_theme_color_override("font_color", Color("#fff0cf"))
    layer.add_child(message_label)

    var captions := ["GATHER", "EAT", "BUILD", "NEXT", "ROTATE", "PLACE", "ATTACK", "SCAVENGE", "JOB", "RECRUIT", "SAVE", "INTERACT", "MENU", "TRADE", "EXPEDITION", "REGION", "DIPLOMACY", "VEHICLE", "MAINTAIN"]
    var actions: Array[Callable] = [_gather, _eat, _toggle_build, _next_build, _rotate_build, _place_build, _attack, _scavenge, _cycle_job, _recruit_survivor, _save_game, _interact_building, _show_main_menu, _trade_colony, _start_expedition, _travel_region, _open_diplomacy, _toggle_vehicle, _maintain_nearest_structure]
    for i in range(captions.size()):
        var column := i % 7
        var row := int(i / 7)
        _add_button(layer, captions[i], Vector2(-628 + column * 90, -88 + row * 42), Vector2(86, 36), actions[i])


func _add_button(layer: CanvasLayer, caption: String, offset: Vector2, button_size: Vector2, action: Callable) -> void:
    var b := Button.new()
    b.text = caption
    b.size = button_size
    b.anchor_left = 1.0
    b.anchor_right = 1.0
    b.anchor_top = 1.0
    b.anchor_bottom = 1.0
    b.position = offset
    b.add_theme_font_size_override("font_size", 15)
    b.pressed.connect(action)
    layer.add_child(b)

func _emit_player_noise(radius: float, duration: float) -> void:
    player_noise_position = player.global_position
    player_noise_radius = maxf(player_noise_radius, radius)
    player_noise_timer = maxf(player_noise_timer, duration)

func _decay_player_noise(delta: float) -> void:
    player_noise_timer = maxf(0.0, player_noise_timer - delta)
    if player_noise_timer <= 0.0:
        player_noise_radius = 0.0

func _move_player(delta: float) -> void:
    var keyboard := Vector2(Input.get_action_strength("move_right") - Input.get_action_strength("move_left"), Input.get_action_strength("move_back") - Input.get_action_strength("move_forward"))
    var direction := (joystick + keyboard).limit_length(1.0)
    if direction.length() > 0.12:
        _emit_player_noise(42.0 if vehicle_active else 13.0, 1.4 if vehicle_active else 0.85)
    var travel_speed := MOVE_SPEED * (1.75 if vehicle_active else 1.0)
    if vehicle_active:
        vehicle_fuel_timer += delta
        if vehicle_fuel_timer >= 18.0:
            vehicle_fuel_timer = 0.0
            fuel = maxi(0, fuel - 1)
            if fuel <= 0:
                vehicle_active = false
                _set_vehicle_visual_state(false)
                _say("Vehicle ran out of fuel and was parked.")
    player.velocity.x = direction.x * travel_speed
    player.velocity.z = direction.y * travel_speed
    if direction.length() > 0.08:
        player.rotation.y = atan2(-direction.x, -direction.y)
    player.velocity.y -= 22.0 * delta
    player.move_and_slide()
    player.position.x = clampf(player.position.x, -WORLD_RADIUS + 3, WORLD_RADIUS - 3)
    player.position.z = clampf(player.position.z, -WORLD_RADIUS + 3, WORLD_RADIUS - 3)
    player.position.y = maxf(player.position.y, 0.95)

func _update_survivors(delta: float) -> void:
    for npc in npc_nodes.duplicate():
        var hunger := maxf(0.0, float(npc.get_meta("hunger")) - delta * 0.22)
        var energy := maxf(0.0, float(npc.get_meta("energy")) - delta * 0.12)
        var thirst := maxf(0.0, float(npc.get_meta("thirst", 100.0)) - delta * 0.16)
        if thirst < 18.0 and water > 0:
            water -= 1
            thirst = 100.0
        npc.set_meta("thirst", thirst)
        npc.set_meta("hunger", hunger)
        npc.set_meta("energy", energy)
        var morale: float = float(npc.get_meta("morale", 75.0))
        if hunger < 25.0 or thirst < 25.0:
            morale -= delta * 0.55
        elif hunger > 55.0 and thirst > 55.0:
            morale += delta * 0.10
        if float(npc.get_meta("health")) < 50.0:
            morale -= delta * 0.2
        if String(npc.get_meta("personality", "Practical")) == "Kind" and npc_nodes.size() > 1:
            morale += delta * 0.025
        morale = clampf(morale, 0.0, 100.0)
        npc.set_meta("morale", morale)
        var infection: float = float(npc.get_meta("infection", 0.0))
        if infection > 0.0:
            infection = minf(100.0, infection + delta * 0.22)
            npc.set_meta("infection", infection)
            if infection >= 100.0:
                _say(npc.name + " has succumbed to the infection and turned.")
                _spawn_zombie(npc.global_position)
                npc_nodes.erase(npc)
                npc.queue_free()
                continue
            if infection >= 45.0:
                npc.set_meta("health", maxf(0.0, float(npc.get_meta("health")) - delta * 0.12))
        var think := float(npc.get_meta("think")) - delta
        var target: Vector3 = npc.get_meta("target")
        var schedule_phase := day_clock / DAY_LENGTH
        var role_now := String(npc.get_meta("role", "Gatherer"))
        var care_cooldown := maxf(0.0, float(npc.get_meta("care_cooldown", 0.0)) - delta)
        npc.set_meta("care_cooldown", care_cooldown)
        var combat_cooldown := maxf(0.0, float(npc.get_meta("combat_cooldown", 0.0)) - delta)
        npc.set_meta("combat_cooldown", combat_cooldown)
        var nearest_threat: CharacterBody3D = null
        var threat_distance := 99999.0
        for threat in zombie_nodes:
            if is_instance_valid(threat):
                var threat_d: float = npc.global_position.distance_to(threat.global_position)
                if threat_d < threat_distance:
                    threat_distance = threat_d
                    nearest_threat = threat
        var care_target: CharacterBody3D = null
        var care_distance := 99999.0
        if role_now == "Medic" or String(npc.get_meta("personality", "")) == "Kind":
            for patient in npc_nodes:
                if patient != npc and is_instance_valid(patient):
                    var patient_health := float(patient.get_meta("health", 100.0))
                    if patient_health < 78.0 and patient_health > 0.0:
                        var patient_d: float = npc.global_position.distance_to(patient.global_position)
                        if patient_d < care_distance:
                            care_distance = patient_d
                            care_target = patient
        var personality := String(npc.get_meta("personality", "Practical"))
        var defending := role_now == "Guard" or personality == "Brave"
        if care_target != null and care_distance < 18.0 and (role_now == "Medic" or care_distance < 5.0):
            npc.set_meta("state", "Treating")
            target = care_target.global_position
            if care_distance < 2.0 and care_cooldown <= 0.0:
                care_target.set_meta("health", minf(100.0, float(care_target.get_meta("health", 100.0)) + (7.0 if role_now == "Medic" else 3.0)))
                care_target.set_meta("morale", minf(100.0, float(care_target.get_meta("morale", 70.0)) + 1.0))
                npc.set_meta("care_cooldown", 4.0 if role_now == "Medic" else 7.0)
                _say(npc.name + " is helping " + care_target.name + ".")
        elif defending and nearest_threat != null and threat_distance < 17.0:
            npc.set_meta("state", "Defending")
            target = nearest_threat.global_position
            if threat_distance < 2.5 and combat_cooldown <= 0.0:
                var threat_health := float(nearest_threat.get_meta("health", 30.0)) - (8.0 if role_now == "Guard" else 5.0)
                nearest_threat.set_meta("health", threat_health)
                npc.set_meta("combat_cooldown", 1.15)
                npc.set_meta("combat_anim_phase", 0.38)
                npc.set_meta("combat_facing", nearest_threat.global_position)
                if threat_health <= 0.0:
                    zombie_nodes.erase(nearest_threat)
                    nearest_threat.queue_free()
                    _say(npc.name + " defended the settlement and eliminated a zombie.")
        elif nearest_threat != null and threat_distance < (8.0 if personality == "Cautious" else 5.0):
            npc.set_meta("state", "Taking Cover")
            var escape_dir: Vector3 = npc.global_position - nearest_threat.global_position
            if escape_dir.length() < 0.1:
                escape_dir = Vector3.RIGHT
            target = npc.global_position + escape_dir.normalized() * 8.0
        var is_night_time := _is_night()
        var weather_shelter := active_weather_event in ["Heavy Rain", "Blizzard", "Thunderstorm"]
        var assigned_home: Vector3 = npc.get_meta("home_position", npc.position)
        if nearest_threat == null and String(npc.get_meta("state", "")) in ["Defending", "Taking Cover"]:
            npc.set_meta("state", "Working")
            think = 0.05
        var urgent_ai_state := String(npc.get_meta("state", "")) in ["Treating", "Defending", "Taking Cover", "Rescue", "Evacuating", "Being Evacuated"]
        if not urgent_ai_state and (think <= 0.0 or npc.position.distance_to(target) < 1.2):
            if npc.position.distance_to(target) < 1.5 and String(npc.get_meta("state", "")) == "Working":
                _complete_npc_work(npc, String(npc.get_meta("role")))
            if is_night_time and String(npc.get_meta("home", "Homeless")) != "Homeless":
                npc.set_meta("state", "Sleeping")
                target = assigned_home
                npc.set_meta("energy", minf(100.0, energy + delta * 0.8 + 5.0))
            elif energy < 18.0:
                npc.set_meta("state", "Resting")
                target = assigned_home if String(npc.get_meta("home", "Homeless")) != "Homeless" else Vector3(randf_range(-5, 5), 0.95, randf_range(-5, 5))
                npc.set_meta("energy", minf(100.0, energy + 13.0))
            elif hunger < 22.0 and food > 0:
                food -= 1
                npc.set_meta("hunger", 100.0)
                npc.set_meta("state", "Eating")
                target = assigned_home
            elif schedule_phase > 0.34 and schedule_phase < 0.52 and npc_nodes.size() > 1:
                npc.set_meta("state", "Socializing")
                target = Vector3(randf_range(-7, 7), 0.95, randf_range(-7, 7))
            elif personality == "Hardworking" and randf() < 0.55:
                npc.set_meta("state", "Extra Shift")
                target = _survivor_work_target(role_now)
            elif personality == "Kind" and care_target != null:
                npc.set_meta("state", "Helping")
                target = care_target.global_position
            elif personality == "Cautious" and is_night_time:
                npc.set_meta("state", "Early Shelter")
                target = assigned_home
            elif weather_shelter and randf() < 0.72:
                npc.set_meta("state", "Sheltering")
                target = assigned_home if String(npc.get_meta("home", "Homeless")) != "Homeless" else Vector3(randf_range(-4, 4), 0.95, randf_range(-4, 4))
            else:
                var role := String(npc.get_meta("role"))
                npc.set_meta("state", "Working")
                target = _survivor_work_target(role)
            npc.set_meta("target", target)
            npc.set_meta("think", randf_range(3.0, 7.0))
        var move: Vector3 = target - npc.position
        var is_moving: bool = move.length() > 0.8
        if is_moving:
            var npc_speed := 1.05
            if active_weather_event in ["Heavy Rain", "Blizzard", "Thunderstorm"]:
                npc_speed *= 0.62
            if String(npc.get_meta("state", "")) in ["Sleeping", "Resting", "Eating"]:
                npc_speed *= 0.75
            npc.velocity.x = move.normalized().x * npc_speed
            npc.velocity.z = move.normalized().z * npc_speed
            npc.move_and_slide()
        var current_activity := String(npc.get_meta("state", "Working"))
        # Survivors visibly enter their assigned shelter when they reach home to sleep
        # or take cover. They reappear automatically when their schedule changes.
        var has_home := String(npc.get_meta("home", "Homeless")) != "Homeless"
        var home_distance: float = npc.global_position.distance_to(assigned_home)
        var sheltered_activity := current_activity in ["Sleeping", "Sheltering", "Early Shelter"]
        npc.visible = not (has_home and sheltered_activity and home_distance <= 2.2)
        var activity_animation := "walk" if is_moving else "idle"
        if current_activity in ["Working", "Extra Shift"]:
            activity_animation = "work" if not is_moving else "walk"
        elif current_activity == "Eating":
            activity_animation = "eat"
        elif current_activity in ["Sleeping", "Resting"]:
            activity_animation = "sleep" if not is_moving else "walk"
        elif current_activity == "Defending":
            activity_animation = "combat"
        elif current_activity in ["Treating", "Helping"]:
            activity_animation = "interact"
        elif current_activity == "Socializing":
            activity_animation = "talk"
        npc.set_meta("animation_state", activity_animation)
        var anim_time := float(npc.get_meta("anim_time", 0.0)) + delta * (6.0 if is_moving else 1.8)
        npc.set_meta("anim_time", anim_time)
        var stride := sin(anim_time) * (0.42 if is_moving else 0.035)
        var arm_l := npc.get_node_or_null("SurvivorArmL") as Node3D
        var arm_r := npc.get_node_or_null("SurvivorArmR") as Node3D
        var leg_l := npc.get_node_or_null("SurvivorLegL") as Node3D
        var leg_r := npc.get_node_or_null("SurvivorLegR") as Node3D
        if is_moving:
            var desired_yaw := atan2(move.x, move.z)
            npc.rotation.y = lerp_angle(npc.rotation.y, desired_yaw, minf(1.0, delta * 7.5))
        if arm_l: arm_l.rotation.x = lerpf(arm_l.rotation.x, stride * 0.65, minf(1.0, delta * 11.0))
        if arm_r: arm_r.rotation.x = lerpf(arm_r.rotation.x, -stride * 0.65, minf(1.0, delta * 11.0))
        if leg_l: leg_l.rotation.x = lerpf(leg_l.rotation.x, -stride, minf(1.0, delta * 11.0))
        if leg_r: leg_r.rotation.x = lerpf(leg_r.rotation.x, stride, minf(1.0, delta * 11.0))
        var survivor_rig := npc.get_node_or_null("ProceduralRig") as Skeleton3D
        if survivor_rig:
            survivor_rig.set_bone_pose_rotation(survivor_rig.find_bone("arm_l"), Quaternion(Vector3.RIGHT, stride * 0.65))
            survivor_rig.set_bone_pose_rotation(survivor_rig.find_bone("arm_r"), Quaternion(Vector3.RIGHT, -stride * 0.65))
            survivor_rig.set_bone_pose_rotation(survivor_rig.find_bone("leg_l"), Quaternion(Vector3.RIGHT, -stride))
            survivor_rig.set_bone_pose_rotation(survivor_rig.find_bone("leg_r"), Quaternion(Vector3.RIGHT, stride))
        npc.position.y = 0.95 + absf(sin(anim_time * 0.5)) * (0.025 if is_moving else 0.008)
        if float(npc.get_meta("hunger")) < 10.0 or thirst < 10.0:
            npc.set_meta("health", maxf(0.0, float(npc.get_meta("health")) - delta * 1.5))

func _work_group_for_role(role: String) -> String:
    match role:
        "Gatherer", "Lumberjack":
            return "Resource"
        "Builder":
            return "Construction"
        "Forager", "Cook":
            return "Food"
        "Guard", "Medic":
            return "Security & Care"
        "WaterCarrier":
            return "Utilities"
    return "General"

func _work_group_size(group_name: String) -> int:
    var count := 0
    for survivor in npc_nodes:
        if is_instance_valid(survivor) and String(survivor.get_meta("work_group", "General")) == group_name:
            count += 1
    return count

func _complete_npc_work(npc: CharacterBody3D, role: String) -> void:
    if role in ["Gatherer", "Forager", "Lumberjack"]:
        var wanted_kind := "food" if role == "Forager" else "wood"
        var nearest_resource_index := -1
        var best_distance := 99999.0
        for i in range(resource_nodes.size()):
            var item: Dictionary = resource_nodes[i]
            if not bool(item.get("available", false)):
                continue
            var item_kind := String(item.get("kind", "wood"))
            if wanted_kind == "food" and item_kind != "food":
                continue
            if wanted_kind == "wood" and item_kind not in ["wood", "stone"]:
                continue
            var d := npc.global_position.distance_to(Vector3(item.get("position", Vector3.ZERO)))
            if d < best_distance:
                best_distance = d
                nearest_resource_index = i
        npc.set_meta("resource_target", nearest_resource_index)
    var group_name := String(npc.get_meta("work_group", _work_group_for_role(role)))
    var team_bonus := 1 if _work_group_size(group_name) >= 2 else 0
    for structure in built_nodes:
        if not is_instance_valid(structure) or npc.global_position.distance_to(structure.global_position) > 6.0:
            continue
        var structure_kind := String(structure.get_meta("kind", ""))
        structure.set_meta("worker_count", int(structure.get_meta("worker_count", 0)) + 1)
        if role == "Builder" and bool(structure.get_meta("damaged", false)):
            structure.set_meta("damaged", false)
            structure.set_meta("integrity", 100.0)
            _say(npc.name + " repaired the " + structure_kind + ".")
        elif role == "Medic" and structure_kind in ["Clinic", "Hospital"]:
            npc.set_meta("health", minf(100.0, float(npc.get_meta("health", 100.0)) + 4.0))
        elif role == "WaterCarrier" and structure_kind in ["Well", "WaterTank", "WaterPurifier"]:
            water += 1
        elif role == "Cook" and structure_kind in ["Kitchen", "Farm", "Greenhouse"]:
            food += 1
        break
    match role:
        "Gatherer", "Lumberjack", "Forager":
            var resource_index := int(npc.get_meta("resource_target", -1))
            if resource_index >= 0 and resource_index < resource_nodes.size():
                var resource: Dictionary = resource_nodes[resource_index]
                if bool(resource.get("available", false)) and npc.global_position.distance_to(Vector3(resource.get("position", npc.global_position))) < 3.8:
                    var amount := int(resource.get("amount", 1))
                    var kind := String(resource.get("kind", "wood"))
                    var gathered := mini(amount, 1 + team_bonus)
                    if kind == "food": food += gathered
                    elif kind == "stone": stone += gathered
                    else: wood += gathered
                    resource["amount"] = amount - gathered
                    resource["available"] = int(resource["amount"]) > 0
                    resource_nodes[resource_index] = resource
                else:
                    _say(npc.name + " could not reach the resource and is searching again.")
            else:
                if role == "Forager": food += 1 + team_bonus
                else: wood += 1 + team_bonus
            npc.set_meta("resource_target", -1)
        "Builder":
            builder_progress += 1 + team_bonus
            if builder_progress >= 3 and wood >= 2 and stone >= 1:
                wood -= 2
                stone -= 1
                builder_progress = 0
                var fence := Node3D.new()
                fence.position = Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
                add_child(fence)
                _build_structure_mesh(fence, "Fence", false)
                built_nodes.append(fence)
        "Medic":
            if float(npc.get_meta("health")) < 100.0:
                npc.set_meta("health", minf(100.0, float(npc.get_meta("health")) + 2.0 + float(team_bonus)))
        "WaterCarrier":
            water += 2 + team_bonus
        "Cook":
            if food >= 2:
                food -= 1
                food += 2 + team_bonus
        "Lumberjack":
            wood += 2 + team_bonus

func _update_colony_needs(delta: float) -> void:
    var heaters := 0
    var generators := 0
    for structure in built_nodes:
        var kind := String(structure.get_meta("kind", ""))
        if kind == "SnowShelter" or kind == "Kitchen":
            heaters += 1
        if kind == "Generator":
            generators += 1
    if season_index == 3:
        if generators > 0 and fuel > 0:
            colony_temperature = minf(19.0, colony_temperature + delta * (0.10 + heaters * 0.08))
        else:
            colony_temperature = maxf(-18.0, colony_temperature - delta * (0.035 if heaters > 0 else 0.12))
        if colony_temperature < 2.0:
            player_health = maxf(0.0, player_health - delta * 0.35)
            for npc in npc_nodes:
                npc.set_meta("health", maxf(0.0, float(npc.get_meta("health")) - delta * 0.22))
    else:
        colony_temperature = minf(20.0, colony_temperature + delta * 0.08)

func _count_staff_near(structure: Node3D, roles: Array) -> int:
    var staff := 0
    for npc in npc_nodes:
        if not is_instance_valid(npc):
            continue
        if String(npc.get_meta("role", "")) in roles and npc.global_position.distance_to(structure.global_position) <= 7.5:
            staff += 1
    return staff


func _update_production(delta: float) -> void:
    production_timer += delta
    if production_timer < 30.0:
        return
    production_timer = 0.0
    var workshop_output := 0
    var mill_output := 0
    var purifier_output := 0
    var generator_count := 0
    for structure in built_nodes:
        if not is_instance_valid(structure):
            continue
        match String(structure.get_meta("kind", "")):
            "Workshop":
                workshop_output += 1 + mini(2, _count_staff_near(structure, ["Builder"]))
            "LumberMill":
                mill_output += 1 + mini(2, _count_staff_near(structure, ["Lumberjack", "Gatherer"]))
            "WaterPurifier":
                purifier_output += 3 + mini(4, _count_staff_near(structure, ["WaterCarrier"]))
            "Generator":
                generator_count += 1
    var workshop_cost := int(ceil(float(workshop_output) * 1.5))
    if workshop_output > 0 and wood >= workshop_cost:
        wood -= workshop_cost
        planks += workshop_output
    if mill_output > 0:
        wood += mill_output
    if purifier_output > 0:
        water += purifier_output
    if generator_count > 0 and fuel > 0:
        fuel = maxi(0, fuel - generator_count)
    _enforce_storage_capacity()
    _refresh_hud()

func _update_farms(delta: float) -> void:
    farm_timer += delta
    if farm_timer >= 35.0:
        farm_timer = 0.0
        var farm_output := 0
        var greenhouse_output := 0
        var animal_pen_count := 0
        for structure in built_nodes:
            if not is_instance_valid(structure):
                continue
            var kind := String(structure.get_meta("kind", ""))
            if kind == "Farm":
                farm_output += (1 if season_index == 3 else 2) + mini(2, _count_staff_near(structure, ["Forager", "Cook"]))
            elif kind == "Greenhouse":
                greenhouse_output += 2 + mini(3, _count_staff_near(structure, ["Forager", "Cook"]))
            elif kind == "AnimalPen":
                animal_pen_count += 1
        food += farm_output
        food += greenhouse_output
        food += animal_pen_count
        _enforce_storage_capacity()
        _refresh_hud()

func _resource_work_target(kind: String) -> Vector3:
    var best_index := -1
    var best_distance := 99999.0
    for i in range(resource_nodes.size()):
        var item: Dictionary = resource_nodes[i]
        if not bool(item.get("available", false)):
            continue
        var item_kind := String(item.get("kind", "wood"))
        if kind == "wood" and item_kind not in ["wood", "stone"]:
            continue
        if kind == "food" and item_kind != "food":
            continue
        var pos: Vector3 = item.get("position", Vector3.ZERO)
        var d := player.global_position.distance_to(pos)
        if d < best_distance:
            best_distance = d
            best_index = i
    if best_index >= 0:
        return Vector3(resource_nodes[best_index].get("position", Vector3.ZERO))
    return Vector3(randf_range(-WORLD_RADIUS + 12, WORLD_RADIUS - 12), 0.95, randf_range(-WORLD_RADIUS + 12, WORLD_RADIUS - 12))

func _facility_work_target(kinds: Array, fallback: Vector3) -> Vector3:
    var best_position := fallback
    var best_distance := 99999.0
    for structure in built_nodes:
        if not is_instance_valid(structure) or String(structure.get_meta("kind", "")) not in kinds:
            continue
        var distance := player.global_position.distance_to(structure.global_position)
        if distance < best_distance:
            best_distance = distance
            best_position = structure.global_position + Vector3(1.5, 0.95, 1.5)
    return best_position

func _survivor_work_target(role: String) -> Vector3:
    match role:
        "Gatherer":
            return _resource_work_target("wood")
        "Builder":
            var fallback := Vector3(randf_range(-8, 8), 0.95, randf_range(-8, 8))
            return _facility_work_target(["Workshop", "Storage"], built_nodes[0].global_position if not built_nodes.is_empty() else fallback)
        "Forager":
            return _resource_work_target("food")
        "Guard":
            if _is_night():
                for structure in built_nodes:
                    if is_instance_valid(structure) and String(structure.get_meta("kind", "")) == "Watchtower":
                        return structure.global_position + Vector3(2.0, 0.95, 1.0)
            return Vector3(randf_range(-18, 18), 0.95, randf_range(-18, 18))
        "WaterCarrier":
            return _facility_work_target(["Well", "WaterTank", "WaterPurifier"], Vector3(randf_range(-10, 10), 0.95, randf_range(-10, 10)))
        "Cook":
            return _facility_work_target(["Kitchen", "Farm", "Greenhouse"], Vector3(randf_range(-5, 5), 0.95, randf_range(-5, 5)))
        "Medic":
            return _facility_work_target(["Clinic", "Hospital"], Vector3(randf_range(-5, 5), 0.95, randf_range(-5, 5)))
        "Lumberjack":
            return _resource_work_target("wood")
        _:
            return Vector3(randf_range(-6, 6), 0.95, randf_range(-6, 6))



func _spawn_zombie(spawn_override: Vector3 = Vector3.ZERO) -> void:
    if not is_instance_valid(player):
        return
    var spawn_pos := spawn_override
    if spawn_override == Vector3.ZERO:
        var angle := randf() * TAU
        spawn_pos = player.global_position + Vector3(cos(angle), 0, sin(angle)) * randf_range(28.0, 42.0)
    spawn_pos.x = clampf(spawn_pos.x, -WORLD_RADIUS + 4.0, WORLD_RADIUS - 4.0)
    spawn_pos.z = clampf(spawn_pos.z, -WORLD_RADIUS + 4.0, WORLD_RADIUS - 4.0)
    var zombie := CharacterBody3D.new()
    var type_index := randi_range(0, ZOMBIE_TYPES.size() - 1)
    if season_index != 3:
        type_index = randi_range(0, 2)
    zombie.name = ZOMBIE_TYPES[type_index]
    zombie.position = Vector3(spawn_pos.x, 0.95, spawn_pos.z)
    zombie.set_meta("zombie_type", ZOMBIE_TYPES[type_index])
    zombie.set_meta("move_speed", [1.5, 2.8, 0.85, 1.9][type_index])
    zombie.set_meta("damage", [5.0, 3.0, 11.0, 7.0][type_index])
    zombie.set_meta("anim_time", randf() * TAU)
    zombie.set_meta("base_y", 0.95)
    zombie.set_meta("ai_state", "Roaming")
    zombie.set_meta("alert", 0.0)
    zombie.set_meta("wander_target", spawn_pos + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)))
    zombie.set_meta("attack_cooldown", randf_range(0.0, 1.0))
    zombie.set_meta("health", 30.0 if type_index != 2 else 58.0)
    add_child(zombie)
    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.58 if type_index == 2 else 0.4
    shape.height = 2.25 if type_index == 2 else 1.85
    collision.shape = shape
    zombie.add_child(collision)
    _make_zombie_visual(zombie, type_index)
    # Use a dedicated licensed GLB for each infected class when supplied.
    # Procedural silhouettes remain visible as a playable fallback when a slot is empty.
    var zombie_model_paths := [
        "res://assets/characters/zombie_walker.glb",
        "res://assets/characters/zombie_runner.glb",
        "res://assets/characters/zombie_brute.glb",
        "res://assets/characters/zombie_frost.glb"
    ]
    zombie.set_meta("visual_tint", Color.WHITE)
    _attach_glb_character(zombie, zombie_model_paths[type_index])
    if type_index == 1:
        zombie.scale = Vector3(0.88, 0.94, 0.88)
    elif type_index == 2:
        zombie.scale = Vector3(1.3, 1.25, 1.3)
    elif type_index == 3:
        zombie.scale = Vector3(1.05, 1.1, 1.05)
    zombie_nodes.append(zombie)
    _say("A hostile presence is approaching...")

func _zombie_part(parent: Node3D, mesh: Mesh, part_name: String, pos: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = part_name
    part.mesh = mesh
    part.position = pos
    part.rotation = rot
    part.material_override = material
    parent.add_child(part)
    return part

func _zombie_glow(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.emission_enabled = true
    material.emission = color
    material.emission_energy_multiplier = 1.35
    material.roughness = 0.35
    return material

func _make_zombie_visual(parent: Node3D, variant: int) -> void:
    var skin_colors := [Color("#65745d"), Color("#89906a"), Color("#4e514b"), Color("#7896a5")]
    var cloth_colors := [Color("#393c36"), Color("#51463b"), Color("#343b3d"), Color("#3f5968")]
    var skin := _mat(skin_colors[variant])
    var cloth := _mat(cloth_colors[variant])
    var dark := _mat(Color("#242824"))
    var torn := _mat(Color("#77766a") if variant != 3 else Color("#a4c4d1"))

    var torso_mesh := CapsuleMesh.new()
    torso_mesh.radius = 0.34 if variant != 2 else 0.46
    torso_mesh.height = 1.08 if variant != 2 else 1.22
    _zombie_part(parent, torso_mesh, "ZombieTorso", Vector3(0, 0.02, 0.06), cloth, Vector3(0.18, 0, 0))
    var chest_mesh := BoxMesh.new()
    chest_mesh.size = Vector3(0.48, 0.17, 0.12)
    _zombie_part(parent, chest_mesh, "TornChest", Vector3(0, 0.24, -0.29), torn, Vector3(0, 0, -0.12))
    var belt_mesh := BoxMesh.new()
    belt_mesh.size = Vector3(0.54, 0.1, 0.34)
    _zombie_part(parent, belt_mesh, "RaggedBelt", Vector3(0, -0.39, 0.02), dark)

    var neck_mesh := CylinderMesh.new()
    neck_mesh.top_radius = 0.13
    neck_mesh.bottom_radius = 0.18
    neck_mesh.height = 0.3
    _zombie_part(parent, neck_mesh, "ZombieNeck", Vector3(0, 0.62, 0.04), skin)
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.26 if variant != 2 else 0.3
    head_mesh.height = 0.68
    _zombie_part(parent, head_mesh, "ZombieHead", Vector3(0, 0.86, -0.06), skin, Vector3(0.12, 0, -0.1))
    var brow_mesh := BoxMesh.new()
    brow_mesh.size = Vector3(0.46, 0.12, 0.16)
    _zombie_part(parent, brow_mesh, "HeavyBrow", Vector3(0, 0.94, -0.265), dark, Vector3(0, 0, -0.08))
    var eye_mesh := SphereMesh.new()
    eye_mesh.radius = 0.047
    var eye_material := _zombie_glow(Color("#c6d58a") if variant != 3 else Color("#9beaff"))
    _zombie_part(parent, eye_mesh, "EyeL", Vector3(-0.105, 0.87, -0.285), eye_material)
    _zombie_part(parent, eye_mesh, "EyeR", Vector3(0.105, 0.87, -0.285), eye_material)
    var mouth_mesh := BoxMesh.new()
    mouth_mesh.size = Vector3(0.2, 0.075, 0.035)
    _zombie_part(parent, mouth_mesh, "ShadowMouth", Vector3(0, 0.68, -0.29), dark)
    # Original procedural facial details: uneven teeth, infected scars and dark eye sockets.
    var tooth_material := _mat(Color("#d8d0ae"))
    for tooth_index in range(5):
        var tooth := BoxMesh.new()
        tooth.size = Vector3(0.035, 0.065 if tooth_index % 2 == 0 else 0.045, 0.025)
        _zombie_part(parent, tooth, "BrokenTooth" + str(tooth_index), Vector3(-0.075 + tooth_index * 0.037, 0.68, -0.316), tooth_material, Vector3(0, 0, float(tooth_index % 2) * 0.12))
    var scar_material := _mat(Color("#493d38"))
    for scar_index in range(3):
        var scar := BoxMesh.new()
        scar.size = Vector3(0.16 + scar_index * 0.025, 0.025, 0.018)
        _zombie_part(parent, scar, "FaceScar" + str(scar_index), Vector3(-0.12 + scar_index * 0.08, 0.99 - scar_index * 0.13, -0.272), scar_material, Vector3(0, 0, -0.35 + scar_index * 0.18))
    for wound_index in range(4):
        var wound := SphereMesh.new()
        wound.radius = 0.065 if wound_index % 2 == 0 else 0.045
        wound.height = 0.035
        var wound_part := _zombie_part(parent, wound, "InfectionMark" + str(wound_index), Vector3([-0.22, 0.2, 0.19, -0.16][wound_index], [0.35, -0.05, 0.08, -0.32][wound_index], -0.305), _mat(Color("#594b42")))
        wound_part.rotation.z = float(wound_index) * 0.3

    for side in [-1.0, 1.0]:
        var arm_pivot := Node3D.new()
        arm_pivot.name = "ZombieArmL" if side < 0 else "ZombieArmR"
        arm_pivot.position = Vector3(side * 0.36, 0.34, 0.02)
        parent.add_child(arm_pivot)
        var arm_mesh := CapsuleMesh.new()
        arm_mesh.radius = 0.115 if variant != 2 else 0.16
        arm_mesh.height = 0.78 if variant != 2 else 0.92
        _zombie_part(arm_pivot, arm_mesh, "ArmMesh", Vector3(0, -0.34, 0), skin, Vector3(0.12, 0, side * 0.14))
        var sleeve_mesh := BoxMesh.new()
        sleeve_mesh.size = Vector3(0.28, 0.28, 0.29)
        _zombie_part(arm_pivot, sleeve_mesh, "TornSleeve", Vector3(0, -0.12, 0), cloth, Vector3(0, 0, side * 0.12))
        var hand_mesh := SphereMesh.new()
        hand_mesh.radius = 0.13
        _zombie_part(arm_pivot, hand_mesh, "Hand", Vector3(0, -0.76, -0.02), skin)
        for claw_index in range(3):
            var claw_mesh := PrismMesh.new()
            claw_mesh.size = Vector3(0.055, 0.19, 0.06)
            _zombie_part(arm_pivot, claw_mesh, "FingerClaw" + str(claw_index), Vector3(-0.075 + claw_index * 0.075, -0.88, -0.09), dark, Vector3(0.18, 0, 0))

        var leg_pivot := Node3D.new()
        leg_pivot.name = "ZombieLegL" if side < 0 else "ZombieLegR"
        leg_pivot.position = Vector3(side * 0.17, -0.47, 0.02)
        parent.add_child(leg_pivot)
        var leg_mesh := CapsuleMesh.new()
        leg_mesh.radius = 0.14
        leg_mesh.height = 0.7
        _zombie_part(leg_pivot, leg_mesh, "LegMesh", Vector3(0, -0.31, 0), skin)
        var boot_mesh := BoxMesh.new()
        boot_mesh.size = Vector3(0.25, 0.16, 0.38)
        _zombie_part(leg_pivot, boot_mesh, "Boot", Vector3(0, -0.65, -0.08), dark)

    if variant == 1:
        var hood_mesh := SphereMesh.new()
        hood_mesh.radius = 0.31
        hood_mesh.height = 0.34
        _zombie_part(parent, hood_mesh, "RunnerHood", Vector3(0, 1.02, 0.04), dark)
        var scarf_mesh := BoxMesh.new()
        scarf_mesh.size = Vector3(0.52, 0.12, 0.12)
        _zombie_part(parent, scarf_mesh, "RunnerScarf", Vector3(0, 0.43, -0.24), torn)
    elif variant == 2:
        var shoulder_mesh := SphereMesh.new()
        shoulder_mesh.radius = 0.3
        _zombie_part(parent, shoulder_mesh, "BruteShoulderL", Vector3(-0.39, 0.48, 0.02), torn)
        _zombie_part(parent, shoulder_mesh, "BruteShoulderR", Vector3(0.39, 0.48, 0.02), torn)
        var armor_mesh := BoxMesh.new()
        armor_mesh.size = Vector3(0.82, 0.28, 0.22)
        _zombie_part(parent, armor_mesh, "BruteScrapArmor", Vector3(0, 0.24, -0.32), dark)
    elif variant == 3:
        for i in range(5):
            var shard := MeshInstance3D.new()
            var shard_mesh := PrismMesh.new()
            shard_mesh.size = Vector3(0.22, 0.48, 0.2)
            shard.mesh = shard_mesh
            shard.name = "IceSpine" + str(i)
            shard.position = Vector3(-0.28 + i * 0.14, 0.35 + (i % 2) * 0.12, 0.28)
            shard.rotation_degrees = Vector3(-18, 0, float(i * 9 - 18))
            shard.material_override = _zombie_glow(Color("#8bcde0"))
            parent.add_child(shard)
        var frost_crown := SphereMesh.new()
        frost_crown.radius = 0.29
        frost_crown.height = 0.18
        _zombie_part(parent, frost_crown, "FrostCrown", Vector3(0, 1.12, 0.02), _zombie_glow(Color("#8bcde0")))


func _update_zombies(delta: float) -> void:
    var night := _is_night()
    if night:
        var night_cap: int = clampi(MAX_ZOMBIES + int(day_number / 4), MAX_ZOMBIES, 18)
        horde_timer = maxf(0.0, horde_timer - delta)
        zombie_spawn_timer = maxf(0.0, zombie_spawn_timer - delta)
        if horde_timer <= 0.0 and horde_remaining <= 0:
            horde_wave += 1
            horde_remaining = clampi(2 + int(day_number / 2), 2, 10)
            horde_timer = randf_range(150.0, 185.0)
            _say("HORDE %d — %d infected are moving toward the settlement!" % [horde_wave, horde_remaining])
        if horde_remaining > 0 and zombie_nodes.size() < night_cap:
            _spawn_zombie()
            horde_remaining -= 1
            zombie_spawn_timer = randf_range(2.0, 3.5)
        elif zombie_spawn_timer <= 0.0 and zombie_nodes.size() < night_cap:
            _spawn_zombie()
            zombie_spawn_timer = randf_range(9.0, 15.0)
    else:
        zombie_spawn_timer = 8.0
        horde_timer = maxf(horde_timer, 25.0)
    for zombie in zombie_nodes.duplicate():
        if not is_instance_valid(zombie):
            zombie_nodes.erase(zombie)
            continue
        var target_pos: Vector3 = zombie.get_meta("wander_target", zombie.global_position)
        var nearest_npc: CharacterBody3D = null
        var nearest_d := 99999.0
        for npc in npc_nodes:
            var d: float = zombie.global_position.distance_to(npc.global_position)
            if d < nearest_d:
                nearest_d = d
                nearest_npc = npc
        var player_distance: float = zombie.global_position.distance_to(player.global_position)
        var zombie_type := String(zombie.get_meta("zombie_type", "Walker"))
        var detection_range := 34.0 if zombie_type == "Runner" else (12.0 if zombie_type == "Brute" else 22.0)
        if _is_night():
            detection_range += 8.0
        var sees_player: bool = player_distance < detection_range
        var sees_survivor := nearest_npc != null and nearest_d < 20.0
        var noise_distance: float = zombie.global_position.distance_to(player_noise_position)
        var hears_player: bool = player_noise_timer > 0.0 and noise_distance <= player_noise_radius
        if sees_player or sees_survivor or hears_player:
            var has_visual_target := sees_player or sees_survivor
            zombie.set_meta("ai_state", "Hunting" if has_visual_target else "Investigating")
            if not bool(zombie.get_meta("alerted_colony", false)):
                zombie.set_meta("alerted_colony", true)
                for survivor in npc_nodes:
                    if is_instance_valid(survivor):
                        survivor.set_meta("think", 0.05)
                        survivor.set_meta("alerted", true)
            zombie.set_meta("alert", 5.0)
            if sees_survivor and nearest_npc and nearest_d < player_distance:
                target_pos = nearest_npc.global_position
            elif sees_player:
                target_pos = player.global_position
            else:
                target_pos = player_noise_position
            zombie.set_meta("wander_target", target_pos)
        else:
            var alert := maxf(0.0, float(zombie.get_meta("alert", 0.0)) - delta)
            zombie.set_meta("alert", alert)
            if alert <= 0.0 and zombie.global_position.distance_to(target_pos) < 2.0:
                target_pos = zombie.global_position + Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))
                zombie.set_meta("wander_target", target_pos)
                zombie.set_meta("ai_state", "Roaming")
        var delta_pos: Vector3 = target_pos - zombie.global_position
        var moving := delta_pos.length() > 1.15
        if moving:
            var zombie_speed: float = float(zombie.get_meta("move_speed", 1.65))
            zombie.velocity.x = delta_pos.normalized().x * zombie_speed
            zombie.velocity.z = delta_pos.normalized().z * zombie_speed
            zombie.move_and_slide()
            zombie.look_at(Vector3(target_pos.x, zombie.global_position.y, target_pos.z), Vector3.UP)
        elif zombie.global_position.distance_to(player.global_position) < 1.8:
            # Telegraph each attack and apply damage on a cooldown instead of draining
            # player health every rendered frame.
            var hit_timer := maxf(0.0, float(zombie.get_meta("attack_cooldown", 0.0)) - delta)
            zombie.set_meta("attack_cooldown", hit_timer)
            if hit_timer <= 0.0:
                var defense := 0.0
                for structure in built_nodes:
                    if String(structure.get_meta("kind", "")) == "Watchtower" and structure.global_position.distance_to(zombie.global_position) < 16.0:
                        defense = 0.45
                        break
                player_health = maxf(0.0, player_health - float(zombie.get_meta("damage", 7.0)) * (1.0 - defense))
                zombie.set_meta("attack_cooldown", 1.35 if zombie_type == "Brute" else 1.0)
                zombie.set_meta("attack_phase", 0.42)
        elif nearest_npc and nearest_d < 1.8:
            var hit_timer := maxf(0.0, float(zombie.get_meta("attack_cooldown", 0.0)) - delta)
            zombie.set_meta("attack_cooldown", hit_timer)
            if hit_timer <= 0.0:
                nearest_npc.set_meta("health", maxf(0.0, float(nearest_npc.get_meta("health")) - float(zombie.get_meta("damage", 5.0))))
                nearest_npc.set_meta("infection", minf(100.0, float(nearest_npc.get_meta("infection", 0.0)) + 18.0))
                nearest_npc.set_meta("state", "Under Attack")
                nearest_npc.set_meta("think", 0.05)
                zombie.set_meta("attack_cooldown", 1.25)
                if float(nearest_npc.get_meta("health")) <= 0.0:
                    _say(String(nearest_npc.name) + " has fallen. Protect your colony.")
                    npc_nodes.erase(nearest_npc)
                    nearest_npc.queue_free()

        var attacking := player_distance < 1.9 or (nearest_npc != null and nearest_d < 1.9)
        var hit_anim_timer := maxf(0.0, float(zombie.get_meta("hit_anim_timer", 0.0)) - delta)
        zombie.set_meta("hit_anim_timer", hit_anim_timer)
        var zombie_anim_state := "attack" if attacking else ("run" if moving and zombie_type == "Runner" else ("walk" if moving else "idle"))
        if float(zombie.get_meta("health", 1.0)) <= 0.0:
            zombie_anim_state = "death"
        elif hit_anim_timer > 0.0:
            zombie_anim_state = "hit"
        zombie.set_meta("animation_state", zombie_anim_state)
        var attack_phase := maxf(0.0, float(zombie.get_meta("attack_phase", 0.0)) - delta)
        zombie.set_meta("attack_phase", attack_phase)
        var anim_time := float(zombie.get_meta("anim_time", 0.0)) + delta * (7.2 if moving else (5.2 if attacking else 1.8))
        zombie.set_meta("anim_time", anim_time)
        var swing := sin(anim_time) * (0.58 if moving else 0.12)
        var arm_l := zombie.get_node_or_null("ZombieArmL") as Node3D
        var arm_r := zombie.get_node_or_null("ZombieArmR") as Node3D
        var leg_l := zombie.get_node_or_null("ZombieLegL") as Node3D
        var leg_r := zombie.get_node_or_null("ZombieLegR") as Node3D
        var strike := sin((1.0 - attack_phase / 0.42) * PI) if attack_phase > 0.0 else 0.0
        if arm_l: arm_l.rotation.x = (-1.0 if attacking else -0.7) + swing - strike * 0.62
        if arm_r: arm_r.rotation.x = (-1.0 if attacking else -0.7) - swing - strike * 0.62
        if attacking:
            if arm_l: arm_l.rotation.z = -0.28 - strike * 0.12 + sin(anim_time * 2.0) * 0.08
            if arm_r: arm_r.rotation.z = 0.28 + strike * 0.12 - sin(anim_time * 2.0) * 0.08
        else:
            if arm_l: arm_l.rotation.z = 0.0
            if arm_r: arm_r.rotation.z = 0.0
        if leg_l: leg_l.rotation.x = swing * 0.7
        if leg_r: leg_r.rotation.x = -swing * 0.7
        var torso := zombie.get_node_or_null("ZombieTorso") as Node3D
        if torso:
            torso.rotation.z = 0.18 + sin(anim_time * 0.5) * 0.055 - strike * 0.11
            torso.rotation.x = strike * 0.16
        # A short forward body lean gives each hit a readable wind-up/impact.
        var impact_root := zombie.get_node_or_null("CombatLean") as Node3D
        if impact_root:
            impact_root.rotation.x = -strike * 0.08
        zombie.position.y = float(zombie.get_meta("base_y", 0.95)) + absf(sin(anim_time * 0.5)) * (0.035 if moving else 0.012)

        var zombie_rig := zombie.get_node_or_null("ProceduralRig") as Skeleton3D
        if zombie_rig:
            zombie_rig.set_bone_pose_rotation(zombie_rig.find_bone("arm_l"), Quaternion(Vector3.RIGHT, (-1.0 if attacking else -0.7) + swing))
            zombie_rig.set_bone_pose_rotation(zombie_rig.find_bone("arm_r"), Quaternion(Vector3.RIGHT, (-1.0 if attacking else -0.7) - swing))
            zombie_rig.set_bone_pose_rotation(zombie_rig.find_bone("leg_l"), Quaternion(Vector3.RIGHT, swing * 0.7))
            zombie_rig.set_bone_pose_rotation(zombie_rig.find_bone("leg_r"), Quaternion(Vector3.RIGHT, -swing * 0.7))
        if zombie.global_position.distance_to(player.global_position) > 175.0:
            zombie.queue_free()
            zombie_nodes.erase(zombie)

func _update_survival(delta: float) -> void:
    var kitchen_bonus := 0.0
    for structure in built_nodes:
        if String(structure.get_meta("kind", "")) == "Kitchen":
            kitchen_bonus = 0.045
            break
    player_hunger = maxf(0.0, player_hunger - delta * (0.16 - kitchen_bonus))
    if player_hunger <= 0.0:
        player_health = maxf(0.0, player_health - delta * 2.0)
    if player_health <= 0.0:
        player_health = 65.0
        player_hunger = 45.0
        player.position = Vector3.ZERO
        _say("You were rescued and returned to camp. Restock your supplies.")

func _update_day_night(delta: float) -> void:
    day_clock += delta
    if day_clock >= DAY_LENGTH:
        day_clock = 0.0
        day_number += 1
    var phase := day_clock / DAY_LENGTH
    var daylight := 0.22 + 0.78 * maxf(0.0, sin(phase * TAU - PI / 2.0) * 0.5 + 0.5)
    sun.light_energy = daylight * 1.35
    sun.rotation_degrees.x = -18.0 - daylight * 42.0
    var now_night := _is_night()
    if now_night and not night_was_active:
        _say("NIGHTFALL — stay near your defenses.")
    elif not now_night and night_was_active:
        _say("Dawn has arrived. Search the valley for supplies.")
    night_was_active = now_night

func _is_night() -> bool:
    var phase := day_clock / DAY_LENGTH
    return phase > 0.58 or phase < 0.12

func _toggle_build() -> void:
    build_mode = not build_mode
    if build_mode:
        _say("Placement mode: NEXT selects a structure, ROTATE turns it, PLACE builds.")
        _create_preview()
    elif is_instance_valid(build_preview):
        build_preview.queue_free()
        build_preview = null

func _next_build() -> void:
    build_index = (build_index + 1) % BUILD_TYPES.size()
    _say("Selected: " + BUILD_TYPES[build_index])

func _rotate_build() -> void:
    build_rotation = fposmod(build_rotation + PI / 4.0, TAU)
    _say("Building rotation: %d°" % int(rad_to_deg(build_rotation)))

func _create_preview() -> void:
    if is_instance_valid(build_preview):
        build_preview.queue_free()
    build_preview = Node3D.new()
    build_preview.name = "BuildPreview"
    add_child(build_preview)
    _build_structure_mesh(build_preview, BUILD_TYPES[build_index], true)

func _update_build_preview() -> void:
    if build_mode and is_instance_valid(build_preview):
        build_preview.global_position = _build_position()
        build_preview.rotation.y = build_rotation

func _build_position() -> Vector3:
    return player.global_position + Vector3(0, 0, -5.0).rotated(Vector3.UP, build_rotation)

func _place_build() -> void:
    if not build_mode:
        _say("Tap BUILD to enter construction mode.")
        return
    var kind: String = BUILD_TYPES[build_index]
    var cost: Vector3i = _build_cost(kind)
    if not _can_place_build(kind):
        _say("Area is blocked. Move or rotate the structure before placing it.")
        return
    if wood < cost.x or stone < cost.y or planks < cost.z:
        _say("Not enough supplies. Need %d wood, %d stone, %d planks." % [cost.x, cost.y, cost.z])
        return
    wood -= cost.x
    stone -= cost.y
    planks -= cost.z
    var root := Node3D.new()
    root.position = _build_position()
    root.rotation.y = build_rotation
    add_child(root)
    _build_structure_mesh(root, kind, false)
    root.set_meta("kind", kind)
    root.set_meta("integrity", 100.0)
    root.set_meta("level", 1)
    root.set_meta("worker_count", 0)
    built_nodes.append(root)
    _assign_survivor_housing()
    _assign_survivor_housing()
    _say(kind + " constructed. Survivors can now use it for work, rest, treatment or defense.")
    if is_instance_valid(build_preview):
        build_preview.queue_free()
        build_preview = null
    _create_preview()

func _apply_structure_level(structure: Node3D) -> void:
    var level := clampi(int(structure.get_meta("level", 1)), 1, 3)
    structure.scale = Vector3.ONE * (1.0 + float(level - 1) * 0.045)
    structure.set_meta("integrity", clampf(float(structure.get_meta("integrity", 100.0)), 0.0, 100.0))
    # Small upgrade marker makes progression readable without replacing the base model.
    var marker_node := structure.get_node_or_null("UpgradeMarker")
    if is_instance_valid(marker_node):
        marker_node.queue_free()
    if level > 1:
        var marker_root := Node3D.new()
        marker_root.name = "UpgradeMarker"
        structure.add_child(marker_root)
        var trim := MeshInstance3D.new()
        var trim_mesh := BoxMesh.new()
        trim_mesh.size = Vector3(0.9 + level * 0.22, 0.12, 0.12)
        trim.mesh = trim_mesh
        trim.position = Vector3(0, 2.65 + float(level - 2) * 0.18, 0)
        var trim_mat := StandardMaterial3D.new()
        trim_mat.albedo_color = Color("#c6a36a") if level == 2 else Color("#8db8a0")
        trim_mat.metallic = 0.28
        trim_mat.roughness = 0.48
        trim.material_override = trim_mat
        marker_root.add_child(trim)


func _maintain_nearest_structure() -> void:
    var nearest: Node3D = null
    var nearest_distance := 8.5
    for structure in built_nodes:
        if not is_instance_valid(structure):
            continue
        var distance := player.global_position.distance_to(structure.global_position)
        if distance < nearest_distance:
            nearest = structure
            nearest_distance = distance
    if nearest == null:
        _say("Move within 8.5 m of a building to repair or upgrade it.")
        return
    var integrity := float(nearest.get_meta("integrity", 100.0))
    if integrity < 99.5:
        if wood < 2 or stone < 1:
            _say("Repair needs 2 wood and 1 stone.")
            return
        wood -= 2
        stone -= 1
        nearest.set_meta("integrity", minf(100.0, integrity + 35.0))
        _say("%s repaired: integrity %.0f%%." % [String(nearest.get_meta("kind", "Structure")), float(nearest.get_meta("integrity"))])
        return
    var level := int(nearest.get_meta("level", 1))
    if level >= 3:
        _say("This structure has reached upgrade level 3.")
        return
    var wood_cost := 4 + level * 3
    var stone_cost := 2 + level
    var plank_cost := 1 + level
    if wood < wood_cost or stone < stone_cost or planks < plank_cost:
        _say("Upgrade L%d needs %d wood, %d stone and %d planks." % [level + 1, wood_cost, stone_cost, plank_cost])
        return
    wood -= wood_cost
    stone -= stone_cost
    planks -= plank_cost
    nearest.set_meta("level", level + 1)
    nearest.set_meta("integrity", 100.0)
    _apply_structure_level(nearest)
    _say("%s upgraded to level %d. Improvements are saved with your colony." % [String(nearest.get_meta("kind", "Structure")), level + 1])


func _can_place_build(kind: String) -> bool:
    var candidate := _build_position()
    var radius := 3.0
    if kind in ["Hospital", "Garage", "Market"]:
        radius = 4.0
    elif kind in ["Fence", "Wall", "Gate", "Barricade"]:
        radius = 1.8
    for structure in built_nodes:
        if not is_instance_valid(structure):
            continue
        var other_kind := String(structure.get_meta("kind", "House"))
        var other_radius := 3.0
        if other_kind in ["Hospital", "Garage", "Market"]:
            other_radius = 4.0
        elif other_kind in ["Fence", "Wall", "Gate", "Barricade"]:
            other_radius = 1.8
        if Vector2(candidate.x - structure.global_position.x, candidate.z - structure.global_position.z).length() < radius + other_radius:
            return false
    if Vector2(candidate.x, candidate.z).length() < 7.0:
        return false
    return true


func _build_cost(kind: String) -> Vector3i:
    match kind:
        "House": return Vector3i(8, 2, 0)
        "Fence": return Vector3i(3, 1, 0)
        "Storage": return Vector3i(5, 2, 0)
        "Workshop": return Vector3i(6, 3, 2)
        "Farm": return Vector3i(4, 1, 0)
        "Watchtower": return Vector3i(5, 5, 1)
        "Well": return Vector3i(5, 3, 0)
        "Clinic": return Vector3i(8, 5, 2)
        "Barracks": return Vector3i(10, 4, 2)
        "Greenhouse": return Vector3i(7, 3, 2)
        "Gate": return Vector3i(4, 2, 0)
        "Wall": return Vector3i(4, 2, 0)
        "Kitchen": return Vector3i(6, 2, 1)
        "RadioTower": return Vector3i(8, 6, 3)
        "WaterTank": return Vector3i(5, 4, 1)
        "Armory": return Vector3i(9, 6, 3)
        "LumberMill": return Vector3i(7, 4, 2)
        "AnimalPen": return Vector3i(6, 2, 1)
        "Generator": return Vector3i(8, 5, 2)
        "WaterPurifier": return Vector3i(6, 4, 2)
        "Garage": return Vector3i(10, 5, 3)
        "Hospital": return Vector3i(14, 8, 4)
        "Market": return Vector3i(9, 4, 2)
        "SnowShelter": return Vector3i(8, 4, 2)
        "SolarArray": return Vector3i(7, 2, 3)
        "Barricade": return Vector3i(3, 2, 0)
    return Vector3i(0, 0, 0)

func _build_structure_mesh(root: Node3D, kind: String, ghost: bool) -> void:
    var wood_color := Color("#876344")
    var roof_color := Color("#4f4436")
    var dark := Color("#242824")
    if ghost:
        wood_color.a = 0.48
        roof_color.a = 0.48
    match kind:
        "House":
            _box(root, Vector3(0, 0.12, 0), Vector3(4.0, 0.24, 3.5), _alpha_color("#655b4d", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 1.0, 0), Vector3(3.8, 2.0, 3.2), wood_color)
            _box(root, Vector3(0, 2.2, 0), Vector3(4.35, 0.34, 3.72), roof_color)
            _box(root, Vector3(0, 2.42, 0), Vector3(4.05, 0.12, 0.18), _alpha_color("#332d27", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 0.8, -1.64), Vector3(0.82, 1.5, 0.08), _alpha_color("#352c25", 0.6 if ghost else 1.0))
            for x in [-1.12, 1.12]:
                _box(root, Vector3(x, 1.28, -1.66), Vector3(0.62, 0.62, 0.08), _alpha_color("#9fc1c0", 0.55 if ghost else 1.0))
                _box(root, Vector3(x, 1.28, -1.72), Vector3(0.08, 0.72, 0.05), _alpha_color("#493c30", 0.55 if ghost else 1.0))
            _box(root, Vector3(-1.9, 1.0, 0), Vector3(0.12, 2.05, 3.25), _alpha_color("#59412f", 0.55 if ghost else 1.0))
            _box(root, Vector3(1.9, 1.0, 0), Vector3(0.12, 2.05, 3.25), _alpha_color("#59412f", 0.55 if ghost else 1.0))
            _box(root, Vector3(1.25, 2.65, 0.85), Vector3(0.42, 0.85, 0.42), _alpha_color("#6e6255", 0.55 if ghost else 1.0))
        "Fence":
            _box(root, Vector3(0, 0.8, 0), Vector3(3.6, 1.6, 0.28), wood_color)
            for x in [-1.5, 0.0, 1.5]:
                _box(root, Vector3(x, 0.8, 0), Vector3(0.18, 1.9, 0.42), roof_color)
        "Storage":
            _box(root, Vector3(0, 0.9, 0), Vector3(2.8, 1.8, 2.8), _alpha_color("#8c704d", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 1.9, 0), Vector3(3.0, 0.25, 3.0), roof_color)
        "Workshop":
            _box(root, Vector3(0, 1.0, 0), Vector3(3.8, 2.0, 3.2), _alpha_color("#777064", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 2.2, 0), Vector3(4.0, 0.3, 3.4), roof_color)
            _box(root, Vector3(0, 0.45, -1.7), Vector3(1.8, 0.9, 0.25), _alpha_color("#4b4034", 0.6 if ghost else 1.0))
        "Farm":
            _box(root, Vector3(0, 0.12, 0), Vector3(4.0, 0.24, 3.0), _alpha_color("#6e5737", 0.6 if ghost else 1.0))
            for x in [-1.2, 0.0, 1.2]:
                for z in [-0.8, 0.0, 0.8]:
                    _box(root, Vector3(x, 0.4, z), Vector3(0.25, 0.55, 0.25), _alpha_color("#668348", 0.6 if ghost else 1.0))
        "Watchtower":
            _box(root, Vector3(0, 1.8, 0), Vector3(0.35, 3.6, 0.35), wood_color)
            _box(root, Vector3(0, 3.3, 0), Vector3(2.2, 0.25, 2.2), roof_color)
            _box(root, Vector3(0, 4.0, 0), Vector3(2.5, 0.25, 2.5), wood_color)
        "Well":
            _box(root, Vector3(0, 0.5, 0), Vector3(1.8, 1.0, 1.8), wood_color)
            _box(root, Vector3(0, 1.6, 0), Vector3(2.2, 0.15, 0.15), roof_color)
        "Clinic":
            _box(root, Vector3(0, 1.0, 0), Vector3(4.0, 2.0, 3.6), _alpha_color("#c5c7b7", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 2.15, 0), Vector3(4.3, 0.3, 3.9), roof_color)
            _box(root, Vector3(0, 1.35, -1.86), Vector3(0.95, 0.18, 0.08), _alpha_color("#b84a45", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 1.35, -1.86), Vector3(0.18, 0.7, 0.08), _alpha_color("#b84a45", 0.55 if ghost else 1.0))
        "Barracks", "Kitchen":
            _box(root, Vector3(0, 1.0, 0), Vector3(4.0, 2.0, 3.6), wood_color)
            _box(root, Vector3(0, 2.15, 0), Vector3(4.3, 0.3, 3.9), roof_color)
            for x in [-1.2, 1.2]:
                _box(root, Vector3(x, 1.25, -1.86), Vector3(0.62, 0.62, 0.08), _alpha_color("#9fc1c0", 0.55 if ghost else 1.0))
        "Greenhouse":
            _box(root, Vector3(0, 0.12, 0), Vector3(4.0, 0.24, 3.6), wood_color)
            for x in [-1.8, 1.8]:
                _box(root, Vector3(x, 1.15, 0), Vector3(0.12, 2.1, 3.6), _alpha_color("#9fc9bf", 0.34 if ghost else 0.48))
            for z in [-1.8, 1.8]:
                _box(root, Vector3(0, 1.15, z), Vector3(3.6, 2.1, 0.12), _alpha_color("#9fc9bf", 0.34 if ghost else 0.48))
            _box(root, Vector3(0, 2.25, 0), Vector3(3.8, 0.12, 3.8), _alpha_color("#a7c8b5", 0.4 if ghost else 0.62))
        "Gate", "Wall":
            _box(root, Vector3(0, 1.1, 0), Vector3(4.0, 2.2, 0.35), wood_color)
        "RadioTower":
            _box(root, Vector3(0, 2.4, 0), Vector3(0.2, 4.8, 0.2), roof_color)
            _box(root, Vector3(0, 4.8, 0), Vector3(2.4, 0.15, 0.15), wood_color)
        "WaterTank":
            _box(root, Vector3(0, 1.7, 0), Vector3(2.2, 3.4, 2.2), _alpha_color("#657e91", 0.65 if ghost else 1.0))
            _box(root, Vector3(0, 3.5, 0), Vector3(2.5, 0.2, 2.5), roof_color)
        "Armory":
            _box(root, Vector3(0, 1.0, 0), Vector3(4.0, 2.0, 3.4), _alpha_color("#6b6258", 0.6 if ghost else 1.0))
            _box(root, Vector3(0, 2.2, 0), Vector3(4.3, 0.3, 3.7), roof_color)
        "LumberMill":
            _box(root, Vector3(0, 0.8, 0), Vector3(4.2, 1.6, 3.2), wood_color)
            _box(root, Vector3(0, 1.8, 0), Vector3(4.5, 0.2, 3.5), roof_color)
            _box(root, Vector3(0, 0.5, 2.0), Vector3(2.2, 0.7, 0.25), roof_color)
        "AnimalPen":
            for x in [-1.8, 1.8]:
                _box(root, Vector3(x, 0.65, 0), Vector3(0.18, 1.3, 3.6), wood_color)
            for z in [-1.8, 1.8]:
                _box(root, Vector3(0, 0.65, z), Vector3(3.6, 1.3, 0.18), wood_color)
        "Generator":
            _box(root, Vector3(0, 0.75, 0), Vector3(2.5, 1.5, 1.8), _alpha_color("#4d5556", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 1.55, 0), Vector3(2.7, 0.12, 2.0), roof_color)
            _box(root, Vector3(0.7, 1.0, -0.95), Vector3(0.45, 0.65, 0.12), _alpha_color("#e4b34e", 0.55 if ghost else 1.0))
        "WaterPurifier":
            _box(root, Vector3(0, 0.9, 0), Vector3(2.2, 1.8, 2.2), _alpha_color("#668a9a", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 1.9, 0), Vector3(2.5, 0.18, 2.5), roof_color)
            _box(root, Vector3(0, 2.35, 0), Vector3(0.35, 0.8, 0.35), _alpha_color("#b8d9df", 0.55 if ghost else 1.0))
        "Garage":
            _box(root, Vector3(0, 1.0, 0), Vector3(5.0, 2.0, 4.2), _alpha_color("#59636a", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 2.1, 0), Vector3(5.3, 0.25, 4.5), roof_color)
            _box(root, Vector3(0, 0.9, -2.13), Vector3(3.4, 1.7, 0.12), dark if not ghost else _alpha_color("#242824", 0.4))
        "Hospital":
            _box(root, Vector3(0, 1.1, 0), Vector3(5.2, 2.2, 4.4), _alpha_color("#c7c9bd", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 2.3, 0), Vector3(5.5, 0.25, 4.7), roof_color)
            _box(root, Vector3(0, 2.9, -2.25), Vector3(1.0, 0.22, 0.12), _alpha_color("#b84a45", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 2.9, -2.25), Vector3(0.22, 0.8, 0.12), _alpha_color("#b84a45", 0.55 if ghost else 1.0))
        "Market":
            _box(root, Vector3(0, 0.9, 0), Vector3(4.6, 1.8, 3.5), wood_color)
            _box(root, Vector3(0, 1.9, 0), Vector3(4.9, 0.18, 3.8), _alpha_color("#a75b45", 0.55 if ghost else 1.0))
            for x in [-1.4, 0.0, 1.4]:
                _box(root, Vector3(x, 0.8, -1.85), Vector3(0.08, 1.5, 0.08), roof_color)
        "SnowShelter":
            _box(root, Vector3(0, 0.8, 0), Vector3(3.4, 1.6, 3.0), _alpha_color("#8b765d", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 1.7, 0), Vector3(3.8, 0.2, 3.4), _alpha_color("#e1e8eb", 0.55 if ghost else 1.0))
            _box(root, Vector3(0, 0.5, -1.55), Vector3(0.8, 1.0, 0.08), dark if not ghost else _alpha_color("#242824", 0.4))
        "SolarArray":
            for x in [-0.8, 0.8]:
                _box(root, Vector3(x, 0.8, 0), Vector3(0.12, 1.6, 0.12), roof_color)
            _box(root, Vector3(0, 1.7, 0), Vector3(3.4, 0.12, 2.2), _alpha_color("#34556c", 0.6 if ghost else 1.0))
            for x in [-1.0, 0.0, 1.0]:
                _box(root, Vector3(x, 1.78, 0), Vector3(0.04, 0.02, 2.0), _alpha_color("#9bbdca", 0.55 if ghost else 1.0))
        "Barricade":
            for x in [-1.4, -0.45, 0.45, 1.4]:
                _box(root, Vector3(x, 0.7, 0), Vector3(0.24, 1.4, 0.35), wood_color)
            _box(root, Vector3(0, 0.65, 0), Vector3(3.2, 0.22, 0.4), roof_color)
        _:
            _box(root, Vector3(0, 0.8, 0), Vector3(3.0, 1.6, 3.0), wood_color)

func _gather() -> void:
    if gather_cooldown > 0.0:
        return
    var best_index := -1
    var best_distance := 5.0
    for i in range(resource_nodes.size()):
        if not resource_nodes[i].available:
            continue
        var d: float = player.global_position.distance_to(resource_nodes[i].position)
        if d < best_distance:
            best_distance = d
            best_index = i
    if best_index < 0:
        _say("No nearby resources. Explore further from camp.")
        return
    var item: Dictionary = resource_nodes[best_index]
    _emit_player_noise(19.0, 2.2)
    match item.kind:
        "wood":
            wood += 3
            _say("Collected 3 wood.")
        "stone":
            stone += 2
            _say("Collected 2 stone.")
        "food":
            food += 3
            _say("Collected 3 food.")
    resource_nodes[best_index].available = false
    gather_cooldown = 0.5

func _eat() -> void:
    if food <= 0:
        _say("No food left. Search berry bushes or outposts.")
        return
    food -= 1
    player_hunger = minf(100.0, player_hunger + 35.0)
    player_health = minf(100.0, player_health + 5.0)
    _say("You ate a ration. Hunger restored.")

func _kill_zombie_with_animation(zombie: CharacterBody3D) -> void:
    if not is_instance_valid(zombie):
        return
    zombie_nodes.erase(zombie)
    zombie.set_meta("health", 0.0)
    zombie.set_meta("animation_state", "death")
    zombie.set_collision_layer(0)
    zombie.set_collision_mask(0)
    zombie.velocity = Vector3.ZERO
    var cleanup_timer := get_tree().create_timer(0.9)
    cleanup_timer.timeout.connect(Callable(zombie, "queue_free"))


func _attack() -> void:
    if attack_cooldown > 0.0:
        return
    var target: CharacterBody3D = null
    var nearest := 3.8
    for zombie in zombie_nodes:
        var d := player.global_position.distance_to(zombie.global_position)
        if d < nearest:
            nearest = d
            target = zombie
    _emit_player_noise(30.0, 3.0)
    if target:
        target.set_meta("health", float(target.get_meta("health", 30.0)) - 18.0)
        target.set_meta("hit_anim_timer", 0.42)
        if float(target.get_meta("health", 0.0)) <= 0.0:
            _kill_zombie_with_animation(target)
            _say("You eliminated the nearby infected.")
        else:
            target.set_meta("ai_state", "Hunting")
            _say("The infected staggered from your strike.")
    else:
        _say("No threat close enough.")
    attack_cooldown = 0.8

func _scavenge() -> void:
    var best := -1
    var nearest := 7.0
    for i in range(poi_nodes.size()):
        if poi_nodes[i].looted:
            continue
        var d: float = player.global_position.distance_to(poi_nodes[i].position)
        if d < nearest:
            nearest = d
            best = i
    if best < 0:
        _say("No supply outpost nearby. Look for golden markers in the distance.")
        return
    poi_nodes[best].looted = true
    wood += randi_range(3, 7)
    stone += randi_range(2, 5)
    food += randi_range(3, 6)
    planks += randi_range(0, 2)
    _say("Scavenged " + String(poi_nodes[best].name) + ". Supplies recovered!")


func _interact_building() -> void:
    if is_instance_valid(interior_root):
        if is_instance_valid(inside_building):
            inside_building.visible = true
        player.global_position = interior_return_position
        interior_root.queue_free()
        interior_root = null
        inside_building = null
        _say("You left the building.")
        return
    var nearest: Node3D = null
    var nearest_distance := 6.0
    for structure in built_nodes:
        var distance := player.global_position.distance_to(structure.global_position)
        if distance < nearest_distance:
            nearest = structure
            nearest_distance = distance
    if nearest == null:
        _say("Move closer to a building to enter it.")
        return
    var building_kind := String(nearest.get_meta("kind", "building"))
    if building_kind in ["Clinic", "Hospital"]:
        player_health = minf(100.0, player_health + 12.0)
        for survivor in npc_nodes:
            if survivor.global_position.distance_to(nearest.global_position) < 10.0:
                survivor.set_meta("health", minf(100.0, float(survivor.get_meta("health", 100.0)) + 8.0))
        _say("Medical station used. Nearby survivors receive treatment.")
    elif building_kind in ["Kitchen", "Farm", "Greenhouse"]:
        food += 1
        _say("Settlement food station supplied +1 food.")
    elif building_kind in ["Well", "WaterTank", "WaterPurifier"]:
        water += 2
        _say("Water facility supplied +2 water.")
    elif building_kind in ["Barracks", "House", "SnowShelter"]:
        for survivor in npc_nodes:
            if survivor.global_position.distance_to(nearest.global_position) < 12.0:
                survivor.set_meta("energy", minf(100.0, float(survivor.get_meta("energy", 70.0)) + 10.0))
        _say("Shelter interaction: nearby survivors recover energy.")
    elif building_kind == "Watchtower":
        _say("Watchtower reports perimeter status. Guards will prioritize this post.")
    inside_building = nearest
    interior_return_position = player.global_position
    inside_building.visible = false
    # Interior dressing varies by building role so entering a facility is more
    # than a generic empty room.
    interior_root = Node3D.new()
    interior_root.name = "BuildingInterior"
    interior_root.global_position = nearest.global_position
    add_child(interior_root)
    _box(interior_root, Vector3(0, 0.05, 0), Vector3(7.0, 0.16, 6.0), Color("#8b775e"))
    _box(interior_root, Vector3(0, 1.5, -3.0), Vector3(7.0, 3.0, 0.18), Color("#594737"))
    _box(interior_root, Vector3(-3.5, 1.5, 0), Vector3(0.18, 3.0, 6.0), Color("#594737"))
    _box(interior_root, Vector3(3.5, 1.5, 0), Vector3(0.18, 3.0, 6.0), Color("#594737"))
    _box(interior_root, Vector3(0, 3.0, 0), Vector3(7.0, 0.16, 6.0), Color("#443b32"))
    _box(interior_root, Vector3(-1.8, 0.55, -1.5), Vector3(1.6, 0.8, 0.9), Color("#72513a"))
    _box(interior_root, Vector3(1.6, 0.4, 1.2), Vector3(1.5, 0.6, 0.8), Color("#76634a"))
    _box(interior_root, Vector3(0, 1.0, 2.2), Vector3(1.0, 1.9, 0.12), Color("#33291f"))
    # Reusable furnishing set: shelves, storage crates, lights and role-specific
    # workstations make interiors visually distinct and readable.
    _box(interior_root, Vector3(-2.65, 1.0, -1.8), Vector3(0.42, 1.8, 1.5), Color("#4b3829"))
    _box(interior_root, Vector3(-2.65, 1.65, -1.8), Vector3(0.5, 0.08, 1.55), Color("#92704b"))
    _box(interior_root, Vector3(-2.65, 0.95, -1.8), Vector3(0.5, 0.08, 1.55), Color("#92704b"))
    _box(interior_root, Vector3(2.55, 0.55, -1.75), Vector3(0.85, 0.75, 0.8), Color("#65503a"))
    _box(interior_root, Vector3(0.0, 2.72, 0.0), Vector3(0.22, 0.22, 0.22), Color("#e5c58a"))
    if building_kind in ["Workshop", "LumberMill", "Garage", "Armory"]:
        _box(interior_root, Vector3(0.9, 0.62, -1.0), Vector3(1.9, 0.18, 1.0), Color("#594735"))
        _box(interior_root, Vector3(0.9, 1.05, -1.0), Vector3(0.18, 0.72, 0.18), Color("#a68a5d"))
        _box(interior_root, Vector3(1.5, 0.95, -1.0), Vector3(0.42, 0.52, 0.42), Color("#68716a"))
    elif building_kind in ["Clinic", "Hospital"]:
        _box(interior_root, Vector3(0.9, 0.38, -1.0), Vector3(2.0, 0.28, 0.9), Color("#d1d0c2"))
        _box(interior_root, Vector3(0.9, 0.68, -1.0), Vector3(0.12, 0.18, 0.9), Color("#b94d48"))
    elif building_kind in ["House", "Barracks", "SnowShelter"]:
        _box(interior_root, Vector3(1.5, 0.38, -1.0), Vector3(1.8, 0.32, 1.0), Color("#7b6046"))
        _box(interior_root, Vector3(1.5, 0.62, -1.0), Vector3(1.7, 0.12, 0.92), Color("#b8a58a"))
    elif building_kind in ["Kitchen", "Market"]:
        _box(interior_root, Vector3(0.8, 0.62, -1.0), Vector3(1.8, 0.22, 0.85), Color("#6d5138"))
        _box(interior_root, Vector3(0.8, 0.95, -1.0), Vector3(0.7, 0.5, 0.12), Color("#8b5140"))
    player.global_position = nearest.global_position + Vector3(0, 0.95, 1.8)
    _say("Entered %s. Press INTERACT to exit." % String(nearest.get_meta("kind", "building")))

func _cycle_job() -> void:
    if npc_nodes.is_empty():
        _say("No survivors to assign.")
        return
    var npc := npc_nodes[selected_survivor_index % npc_nodes.size()]
    var roles := ["Gatherer", "Builder", "Forager", "Guard", "Medic", "WaterCarrier", "Cook", "Lumberjack"]
    var current: int = roles.find(String(npc.get_meta("role")))
    var next_role: String = roles[(current + 1) % roles.size()]
    npc.set_meta("role", next_role)
    npc.set_meta("work_group", _work_group_for_role(next_role))
    npc.set_meta("think", 0.1)
    for child in npc.get_children():
        if child is Label3D:
            child.text = npc.name + " • " + next_role + " • " + _work_group_for_role(next_role)
            break
    _say(npc.name + " assigned to " + next_role + " / " + _work_group_for_role(next_role) + ". Teams of 2+ gain a work bonus.")
    selected_survivor_index = (selected_survivor_index + 1) % npc_nodes.size()

func _start_expedition() -> void:
    if expedition_timer > 0.0:
        _say("Expedition active: %s — %.0f seconds remaining." % [expedition_site, expedition_timer])
        return
    var candidates: Array[CharacterBody3D] = []
    for survivor in npc_nodes:
        if is_instance_valid(survivor) and float(survivor.get_meta("health", 100.0)) >= 45.0 and float(survivor.get_meta("infection", 0.0)) < 35.0:
            candidates.append(survivor)
    if candidates.size() < 2:
        _say("Need at least 2 healthy survivors for an expedition.")
        return
    if food < 3 or water < 3:
        _say("Expedition requires 3 food and 3 water for supplies.")
        return
    food -= 3
    water -= 3
    expedition_team.clear()
    for i in range(mini(3, candidates.size())):
        expedition_team.append(candidates[i].name)
        candidates[i].set_meta("energy", maxf(0.0, float(candidates[i].get_meta("energy", 100.0)) - 18.0))
    var sites := ["Abandoned Farm", "Riverside Depot", "Old Ranger Station", "Overgrown Village"]
    expedition_site = sites[randi_range(0, sites.size() - 1)]
    expedition_timer = 75.0
    _say("Expedition departed for %s with %d survivors." % [expedition_site, expedition_team.size()])

func _update_expedition(delta: float) -> void:
    if expedition_timer <= 0.0:
        return
    expedition_timer = maxf(0.0, expedition_timer - delta)
    if expedition_timer > 0.0:
        return
    var success_chance := clampf(0.72 - float(expedition_team.size() - 2) * 0.04, 0.55, 0.8)
    if randf() <= success_chance:
        var gained_wood := randi_range(4, 9)
        var gained_stone := randi_range(2, 5)
        var gained_food := randi_range(3, 7)
        wood += gained_wood
        stone += gained_stone
        food += gained_food
        planks += randi_range(1, 3)
        _say("Expedition returned from %s: +%d wood, +%d stone, +%d food and planks." % [expedition_site, gained_wood, gained_stone, gained_food])
    else:
        var injured_name := expedition_team[randi_range(0, expedition_team.size() - 1)] if not expedition_team.is_empty() else ""
        for survivor in npc_nodes:
            if survivor.name == injured_name:
                survivor.set_meta("health", maxf(20.0, float(survivor.get_meta("health", 100.0)) - 20.0))
                survivor.set_meta("morale", maxf(0.0, float(survivor.get_meta("morale", 75.0)) - 12.0))
                break
        _say("Expedition at %s met danger. %s returned injured; supplies were lost." % [expedition_site, injured_name])
    expedition_team.clear()
    expedition_site = ""


func _travel_region() -> void:
    if expedition_timer > 0.0:
        _say("Wait until the expedition team returns before relocating.")
        return
    if vehicle_active:
        vehicle_active = false
        _set_vehicle_visual_state(false)
    region_index = (region_index + 1) % region_names.size()
    for zombie in zombie_nodes:
        if is_instance_valid(zombie):
            zombie.queue_free()
    zombie_nodes.clear()
    _generate_region_world()
    _make_points_of_interest()
    var at_home := region_index == 0
    for structure in built_nodes:
        if is_instance_valid(structure):
            structure.visible = at_home
    for survivor in npc_nodes:
        if is_instance_valid(survivor):
            survivor.visible = at_home
    player.global_position = Vector3(0, 1.0, 0)
    if region_index == 1:
        season_index = 3
    elif region_index != 1 and season_index == 3:
        season_index = 0
    _update_season(true)
    _say("Arrived at %s. New map generated with its own terrain texture, resource balance, vegetation and outposts." % region_names[region_index])


func _build_region_landmarks() -> void:
    if not is_instance_valid(region_visual_root):
        region_visual_root = Node3D.new()
        region_visual_root.name = "RegionalLandmarks"
        region_world_root.add_child(region_visual_root)
    for child in region_visual_root.get_children():
        child.queue_free()
    var palette := [
        [Color("#718d5c"), Color("#c5a16a"), Color("#4b6847")],
        [Color("#b9d0df"), Color("#e6eef2"), Color("#708b9c")],
        [Color("#665b55"), Color("#a16d54"), Color("#393b3b")],
        [Color("#365b43"), Color("#71875c"), Color("#4a392d")],
        [Color("#686c70"), Color("#99958a"), Color("#494b50")],
        [Color("#527c82"), Color("#9aa879"), Color("#48645a")]
    ]
    var colors: Array = palette[region_index]
    for i in range(22):
        var pos := Vector3(randf_range(-WORLD_RADIUS + 10.0, WORLD_RADIUS - 10.0), 0.0, randf_range(-WORLD_RADIUS + 10.0, WORLD_RADIUS - 10.0))
        if Vector2(pos.x, pos.z).length() < 14.0:
            continue
        var landmark := Node3D.new()
        landmark.position = pos
        region_visual_root.add_child(landmark)
        if region_index == 1:
            _box(landmark, Vector3(0, 0.16, 0), Vector3(randf_range(1.2, 2.8), 0.32, randf_range(1.2, 2.8)), colors[0])
            _box(landmark, Vector3(0, 0.9, 0), Vector3(0.34, 1.5, 0.34), colors[1])
            _box(landmark, Vector3(0, 1.7, 0), Vector3(0.72, 0.3, 0.72), colors[2])
        elif region_index == 2:
            _box(landmark, Vector3(0, 0.35, 0), Vector3(randf_range(1.0, 2.2), 0.7, randf_range(1.0, 2.2)), colors[0])
            _box(landmark, Vector3(0.3, 0.85, 0.2), Vector3(0.55, 0.45, 0.55), colors[1])
        elif region_index == 3:
            var pine := MeshInstance3D.new()
            var cone := CylinderMesh.new()
            cone.top_radius = 0.0
            cone.bottom_radius = 0.9
            cone.height = 3.0
            pine.mesh = cone
            pine.position.y = 1.5
            pine.material_override = _mat(colors[0])
            landmark.add_child(pine)
            _box(landmark, Vector3(0, 0.65, 0), Vector3(0.28, 1.3, 0.28), colors[2])
        elif region_index == 4:
            _box(landmark, Vector3(0, 0.55, 0), Vector3(2.1, 1.1, 1.7), colors[0])
            _box(landmark, Vector3(0.35, 1.25, 0), Vector3(0.45, 0.4, 0.45), colors[1])
        elif region_index == 5:
            for reed in range(4):
                var stem := MeshInstance3D.new()
                var stem_mesh := CylinderMesh.new()
                stem_mesh.top_radius = 0.025
                stem_mesh.bottom_radius = 0.055
                stem_mesh.height = randf_range(1.0, 1.8)
                stem.mesh = stem_mesh
                stem.position = Vector3(randf_range(-0.6, 0.6), stem_mesh.height * 0.5, randf_range(-0.6, 0.6))
                stem.material_override = _mat(colors[1])
                landmark.add_child(stem)
        else:
            _box(landmark, Vector3(0, 0.22, 0), Vector3(1.5, 0.44, 1.5), colors[0])
            _box(landmark, Vector3(0.2, 0.62, 0.1), Vector3(0.45, 0.8, 0.45), colors[2])
    _say("Regional landscape generated: %s." % region_names[region_index])


    # Old City receives a denser ruin field with broken walls, exposed floors,
    # collapsed beams and scattered masonry instead of isolated primitive blocks.
    if region_index == 4:
        for ruin_index in range(9):
            var ruin_pos := Vector3(randf_range(-WORLD_RADIUS + 24.0, WORLD_RADIUS - 24.0), 0.0, randf_range(-WORLD_RADIUS + 24.0, WORLD_RADIUS - 24.0))
            if Vector2(ruin_pos.x, ruin_pos.z).length() < 24.0:
                continue
            _make_ruin_cluster(region_visual_root, ruin_pos, randf_range(0.8, 1.35), colors)


func _make_ruin_cluster(parent: Node3D, origin: Vector3, scale_factor: float, colors: Array) -> void:
    var ruin := Node3D.new()
    ruin.name = "CollapsedCityBlock"
    ruin.position = origin
    ruin.rotation.y = randf_range(-PI, PI)
    ruin.scale = Vector3.ONE * scale_factor
    parent.add_child(ruin)
    var concrete: Color = colors[0]
    var exposed: Color = colors[1]
    var shadow: Color = colors[2]
    _box(ruin, Vector3(0, 0.12, 0), Vector3(5.8, 0.24, 4.8), shadow)
    # Broken perimeter walls leave visible gaps and irregular heights.
    _box(ruin, Vector3(-2.65, 0.92, 0), Vector3(0.28, 1.6, 4.8), concrete)
    _box(ruin, Vector3(2.65, 0.55, -1.45), Vector3(0.28, 0.9, 1.9), concrete)
    _box(ruin, Vector3(2.65, 1.0, 1.55), Vector3(0.28, 1.8, 1.7), concrete)
    _box(ruin, Vector3(0.0, 1.55, -2.2), Vector3(5.2, 0.3, 0.28), concrete)
    _box(ruin, Vector3(-1.1, 0.72, 2.2), Vector3(2.2, 1.35, 0.25), concrete)
    # Exposed interior partitions and a collapsed roof beam.
    _box(ruin, Vector3(0.15, 0.58, -0.65), Vector3(0.22, 1.1, 2.6), exposed)
    _box_rotated(ruin, Vector3(1.2, 0.38, 0.45), Vector3(2.1, 0.18, 0.22), shadow, Vector3(0, 0, -0.18))
    _box_rotated(ruin, Vector3(-0.35, 1.05, 0.35), Vector3(3.8, 0.2, 0.24), exposed, Vector3(0, 0, 0.34))
    for debris_index in range(18):
        var rubble := MeshInstance3D.new()
        var rubble_mesh := BoxMesh.new()
        rubble_mesh.size = Vector3(randf_range(0.18, 0.62), randf_range(0.12, 0.34), randf_range(0.18, 0.55))
        rubble.mesh = rubble_mesh
        rubble.position = Vector3(randf_range(-2.8, 2.8), rubble_mesh.size.y * 0.5 + 0.13, randf_range(-2.3, 2.3))
        rubble.rotation = Vector3(randf_range(-0.25, 0.25), randf_range(-PI, PI), randf_range(-0.25, 0.25))
        rubble.material_override = _mat(exposed if debris_index % 3 == 0 else concrete)
        ruin.add_child(rubble)
    # Rusted remains of a street fixture make each ruin silhouette less uniform.
    var post := MeshInstance3D.new()
    var post_mesh := CylinderMesh.new()
    post_mesh.top_radius = 0.045
    post_mesh.bottom_radius = 0.075
    post_mesh.height = 1.35
    post.mesh = post_mesh
    post.position = Vector3(2.0, 0.8, 1.9)
    post.rotation.z = 0.16
    post.material_override = _mat(Color("#514b43"))
    ruin.add_child(post)


func _open_diplomacy() -> void:
    if wood >= 4:
        wood -= 4
        food += 3
        water += 2
        faction_relations[0] = mini(100, faction_relations[0] + 8)
        _say("Free Settlers trade: 4 wood for 3 food and 2 water. Reputation %d." % faction_relations[0])
    elif food >= 4:
        food -= 4
        wood += 3
        faction_relations[1] = mini(100, faction_relations[1] + 5)
        _say("Northern Watch trade completed. Reputation %d." % faction_relations[1])
    else:
        var reports: Array[String] = []
        for i in range(remote_colonies.size()):
            var colony: Dictionary = remote_colonies[i]
            reports.append("%s P:%d F:%d W:%d %s" % [String(colony.get("name", "Colony")), int(colony.get("population", 0)), int(colony.get("food", 0)), int(colony.get("water", 0)), String(colony.get("status", "Stable"))])
        _say("OUTPOSTS | " + " / ".join(reports) + " | Reputation %d/%d/%d. Trade needs 4 wood or food." % [faction_relations[0], faction_relations[1], faction_relations[2]])

func _toggle_vehicle() -> void:
    if vehicle_active:
        vehicle_active = false
        _set_vehicle_visual_state(false)
        _say("Vehicle parked.")
        return
    var has_garage := false
    for structure in built_nodes:
        if is_instance_valid(structure) and String(structure.get_meta("kind", "")) == "Garage":
            has_garage = true
            break
    if not has_garage:
        _say("Build a Garage before using a vehicle.")
        return
    if fuel <= 0:
        _say("Vehicle needs fuel. Find fuel at supply sites.")
        return
    vehicle_active = true
    _set_vehicle_visual_state(true)
    _say("Utility truck started. Drive carefully; fuel is consumed while moving.")

func _update_world_events(delta: float) -> void:
    weather_event_timer -= delta
    if weather_event_timer > 0.0:
        return
    weather_event_timer = randf_range(115.0, 190.0)
    var events := ["Heavy Rain", "Blizzard", "Heatwave", "Thunderstorm"]
    active_weather_event = events[randi_range(0, events.size() - 1)]
    match active_weather_event:
        "Heavy Rain":
            colony_temperature -= 1.5
            for npc in npc_nodes:
                npc.set_meta("morale", maxf(0.0, float(npc.get_meta("morale", 75.0)) - 2.0))
            _say("EXTREME WEATHER: heavy rain. Outdoor work slows and morale drops.")
        "Blizzard":
            colony_temperature -= 5.0
            player_health = maxf(0.0, player_health - 2.0)
            for npc in npc_nodes:
                npc.set_meta("health", maxf(0.0, float(npc.get_meta("health", 100.0)) - 3.0))
            _say("DISASTER: blizzard! Survivors need heated shelter.")
        "Heatwave":
            colony_temperature += 5.0
            water = maxi(0, water - 2)
            _say("EXTREME WEATHER: heatwave. Water demand rises.")
        "Thunderstorm":
            if not built_nodes.is_empty() and randf() < 0.45:
                var damaged: Node3D = built_nodes[randi_range(0, built_nodes.size() - 1)]
                if is_instance_valid(damaged):
                    damaged.set_meta("integrity", maxf(15.0, float(damaged.get_meta("integrity", 100.0)) - randf_range(18.0, 35.0)))
            _say("DISASTER: thunderstorm. Inspect and repair your settlement.")
    var tint := Color("#8296a0")
    if active_weather_event == "Heatwave":
        tint = Color("#c59a65")
    elif active_weather_event == "Blizzard":
        tint = Color("#b7c9d5")
    if is_instance_valid(ground_material):
        ground_material.albedo_color = tint

func _ensure_remote_colonies(reset: bool = false) -> void:
    if reset:
        remote_colonies.clear()
    if not remote_colonies.is_empty():
        return
    remote_colonies = [
        {"name": "Free Settlers", "population": 18, "wood": 24, "food": 28, "water": 34, "morale": 72.0, "danger": 24.0, "status": "Stable"},
        {"name": "Northern Watch", "population": 12, "wood": 38, "food": 16, "water": 22, "morale": 64.0, "danger": 42.0, "status": "Guarded"},
        {"name": "River Traders", "population": 21, "wood": 17, "food": 32, "water": 48, "morale": 80.0, "danger": 18.0, "status": "Trading"}
    ]

func _update_factions(delta: float) -> void:
    _ensure_remote_colonies()
    remote_colony_tick += delta
    faction_trade_timer += delta
    if remote_colony_tick >= 35.0:
        remote_colony_tick = 0.0
        for i in range(remote_colonies.size()):
            var colony: Dictionary = remote_colonies[i]
            var population := int(colony.get("population", 10))
            var danger := float(colony.get("danger", 20.0))
            var morale := float(colony.get("morale", 65.0))
            colony["wood"] = maxi(0, int(colony.get("wood", 10)) + int(ceil(float(population) * 0.025)))
            colony["food"] = maxi(0, int(colony.get("food", 10)) + int(floor(float(population) * 0.035)) - maxi(1, int(ceil(float(population) * 0.035))))
            colony["water"] = maxi(0, int(colony.get("water", 10)) - maxi(1, int(ceil(float(population) * 0.025))))
            if int(colony["food"]) <= 3 or int(colony["water"]) <= 3:
                morale = maxf(10.0, morale - 3.0)
                danger = minf(95.0, danger + 2.0)
            else:
                morale = minf(100.0, morale + 0.5)
                danger = maxf(5.0, danger - 0.4)
            if danger >= 75.0 and randf() < 0.12:
                colony["population"] = maxi(3, population - 1)
                colony["status"] = "Under attack"
            elif int(colony["food"]) <= 3:
                colony["status"] = "Food shortage"
            elif int(colony["water"]) <= 3:
                colony["status"] = "Water shortage"
            elif danger >= 55.0:
                colony["status"] = "Under threat"
            else:
                colony["status"] = "Stable"
            colony["morale"] = morale
            colony["danger"] = danger
            remote_colonies[i] = colony
    if faction_trade_timer >= 120.0:
        faction_trade_timer = 0.0
        var partner_index := -1
        for i in range(remote_colonies.size()):
            if faction_relations[i] >= 60 and int(remote_colonies[i].get("food", 0)) >= 8 and int(remote_colonies[i].get("water", 0)) >= 5:
                partner_index = i
                break
        if partner_index >= 0 and wood >= 2:
            var partner: Dictionary = remote_colonies[partner_index]
            wood -= 2
            food += 2
            partner["wood"] = int(partner.get("wood", 0)) + 2
            partner["food"] = maxi(0, int(partner.get("food", 0)) - 2)
            remote_colonies[partner_index] = partner
            _say("%s caravan arrived: 2 wood exchanged for 2 food." % String(partner["name"]))

func _trade_colony() -> void:
    var has_market := false
    for structure in built_nodes:
        if is_instance_valid(structure) and String(structure.get_meta("kind", "")) == "Market" and player.global_position.distance_to(structure.global_position) <= 12.0:
            has_market = true
            break
    if not has_market:
        _say("Build a Market and stand nearby to trade colony supplies.")
        return
    if wood >= 3:
        wood -= 3
        food += 2
        water += 1
        _say("Market trade complete: 3 wood exchanged for 2 food and 1 water.")
    elif food >= 3:
        food -= 3
        wood += 2
        _say("Market trade complete: 3 food exchanged for 2 wood.")
    else:
        _say("Not enough supplies to trade. Need 3 wood or 3 food.")

func _talk() -> void:
    var closest: CharacterBody3D = null
    var best := 6.0
    for npc in npc_nodes:
        var d := npc.global_position.distance_to(player.global_position)
        if d < best:
            best = d
            closest = npc
    if closest:
        var bonds: Dictionary = closest.get_meta("bonds", {})
        var best_friend := "No close bond"
        var best_score := 0.0
        for survivor_name in bonds:
            var bond_score := float(bonds[survivor_name])
            if bond_score > best_score:
                best_score = bond_score
                best_friend = String(survivor_name)
        _say(closest.name + ": " + String(closest.get_meta("personality", "Practical")) + " • " + String(closest.get_meta("role")) + " • " + String(closest.get_meta("work_group", "General")) + " • " + String(closest.get_meta("home", "Homeless")) + " • bond: " + best_friend + " (%d) • morale %d%% • infection %d%%." % [int(best_score), int(closest.get_meta("morale", 75.0)), int(closest.get_meta("infection", 0.0))])
    else:
        _say("No survivor nearby. Return to the settlement.")

func _update_hud() -> void:
    pass

func _storage_capacity() -> int:
    var capacity := 120
    for structure in built_nodes:
        if is_instance_valid(structure) and String(structure.get_meta("kind", "")) in ["Storage", "Warehouse"]:
            capacity += 80 * clampi(int(structure.get_meta("level", 1)), 1, 3)
    return capacity


func _enforce_storage_capacity() -> void:
    var capacity := _storage_capacity()
    var total := wood + stone + food + planks + water + fuel
    if total <= capacity:
        return
    var overflow := total - capacity
    var reduction := mini(overflow, fuel)
    fuel -= reduction
    overflow -= reduction
    reduction = mini(overflow, water)
    water -= reduction
    overflow -= reduction
    reduction = mini(overflow, food)
    food -= reduction
    overflow -= reduction
    reduction = mini(overflow, wood)
    wood -= reduction
    overflow -= reduction
    reduction = mini(overflow, stone)
    stone -= reduction
    overflow -= reduction
    reduction = mini(overflow, planks)
    planks -= reduction
    _say("Warehouse full. Excess supplies were lost; build or upgrade Storage.")


func _refresh_hud() -> void:
    if hud:
        hud.text = "VEIL  •  WOOD %d  STONE %d  FOOD %d  PLANKS %d  WATER %d  FUEL %d  STORAGE %d/%d" % [wood, stone, food, planks, water, fuel, wood + stone + food + planks + water + fuel, _storage_capacity()]
        var outpost_population := 0
        for colony in remote_colonies:
            outpost_population += int(colony.get("population", 0))
        status_label.text = "DAY %d • %s • %s • %s • TEMP %.1f°C • SETTLEMENT %d • OUTPOSTS %d • HORDE %d (+%d)" % [day_number, region_names[region_index], season_name, active_weather_event, colony_temperature, npc_nodes.size(), outpost_population, horde_wave, horde_remaining]

func _say(text_value: String) -> void:
    message = text_value
    message_left = 4.0

func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, color: Color) -> void:
    var part := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = dimensions
    part.mesh = box
    part.position = pos
    part.material_override = _mat(color)
    parent.add_child(part)

func _box_rotated(parent: Node3D, pos: Vector3, dimensions: Vector3, color: Color, rot: Vector3) -> void:
    var part := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = dimensions
    part.mesh = box
    part.position = pos
    part.rotation = rot
    part.material_override = _mat(color)
    parent.add_child(part)


func _alpha_color(hex_color: String, alpha: float) -> Color:
    var result := Color(hex_color)
    result.a = alpha
    return result

func _mat(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.94
    if detail_roughness_texture != null:
        material.roughness_texture = detail_roughness_texture
        material.roughness = 0.88
    if detail_normal_texture != null and color.a >= 1.0:
        material.normal_enabled = true
        material.normal_texture = detail_normal_texture
        material.normal_scale = 0.18
    if color.a < 1.0:
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    return material

func _input(event: InputEvent) -> void:
    var viewport_size := get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed and event.position.x < viewport_size.x * 0.48 and event.position.y > viewport_size.y * 0.32:
            active_touch = event.index
            touch_origin = event.position
            joystick = Vector2.ZERO
        elif not event.pressed and event.index == active_touch:
            active_touch = -1
            joystick = Vector2.ZERO
    elif event is InputEventScreenDrag and event.index == active_touch:
        joystick = ((event.position - touch_origin) / 65.0).limit_length(1.0)
