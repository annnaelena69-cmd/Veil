extends Node2D

const WORLD_SIZE := Vector2(1800, 1200)
const PLAYER_SPEED := 235.0
const TREE_COUNT := 34
const SHADE_LIMIT := 5

var player := Vector2(900, 600)
var wood := 0
var food := 0
var day_time := 0.0
var day_length := 110.0
var energy := 100.0
var joystick := Vector2.ZERO
var joystick_touch := -1
var joystick_center := Vector2.ZERO
var trees: Array[Vector2] = []
var berries: Array[Vector2] = []
var shelter_positions: Array[Vector2] = []
var shades: Array[Vector2] = []
var message := "Explore the forest. Gather supplies and build a shelter."
var message_timer := 5.0
var spawn_timer := 0.0
var hud: Label
var collect_button: Button
var build_button: Button

func _ready() -> void:
	randomize()
	for i in TREE_COUNT:
		var p := Vector2(randf_range(90, WORLD_SIZE.x - 90), randf_range(90, WORLD_SIZE.y - 90))
		if p.distance_to(player) > 170:
			trees.append(p)
	for i in 22:
		berries.append(Vector2(randf_range(70, WORLD_SIZE.x - 70), randf_range(70, WORLD_SIZE.y - 70)))
	_setup_hud()
	queue_redraw()

func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(20, 14)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_color", Color(0.95, 0.96, 0.88))
	layer.add_child(hud)

	var hint := Label.new()
	hint.text = "LEFT SIDE: MOVE  •  COLLECT: GATHER  •  BUILD: SHELTER"
	hint.position = Vector2(20, 48)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.78, 0.84, 0.77))
	layer.add_child(hint)

	collect_button = Button.new()
	collect_button.text = "GATHER"
	collect_button.position = Vector2(760, 390)
	collect_button.size = Vector2(150, 58)
	collect_button.add_theme_font_size_override("font_size", 18)
	collect_button.pressed.connect(_gather)
	layer.add_child(collect_button)

	build_button = Button.new()
	build_button.text = "BUILD"
	build_button.position = Vector2(760, 458)
	build_button.size = Vector2(150, 58)
	build_button.add_theme_font_size_override("font_size", 18)
	build_button.pressed.connect(_build_shelter)
	layer.add_child(build_button)

func _process(delta: float) -> void:
	var move := joystick
	move += Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if move.length() > 1.0:
		move = move.normalized()
	player += move * PLAYER_SPEED * delta
	player.x = clampf(player.x, 35, WORLD_SIZE.x - 35)
	player.y = clampf(player.y, 35, WORLD_SIZE.y - 35)

	day_time += delta
	if day_time >= day_length:
		day_time = 0.0
		energy = minf(100.0, energy + 12.0)
		message = "A new morning. The forest is quiet again."
		message_timer = 3.0
	var night := day_time > day_length * 0.58
	if night:
		spawn_timer += delta
		if spawn_timer > 7.0 and shades.size() < SHADE_LIMIT:
			spawn_timer = 0.0
			var angle := randf() * TAU
			shades.append(player + Vector2(cos(angle), sin(angle)) * 420.0)
	for i in range(shades.size()):
		var direction: Vector2 = player - shades[i]
		if direction.length() > 2:
			shades[i] += direction.normalized() * (72.0 if night else 0.0) * delta
		if shades[i].distance_to(player) < 28:
			energy = maxf(0.0, energy - 18.0 * delta)
			message = "A shadow is too close. Move toward the shelter!"
			message_timer = 1.0
	if energy <= 0:
		energy = 100
		player = shelter_positions[0] if not shelter_positions.is_empty() else Vector2(900, 600)
		shades.clear()
		message = "You made it back to safety. Take a moment to recover."
		message_timer = 4.0
	if message_timer > 0:
		message_timer -= delta
	_update_hud(night)
	queue_redraw()

func _update_hud(night: bool) -> void:
	hud.text = "VEIL     WOOD %d     FOOD %d     ENERGY %d%%     %s" % [wood, food, int(energy), "NIGHT" if night else "DAY"]

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x < get_viewport_rect().size.x * 0.52 and event.position.y > get_viewport_rect().size.y * 0.48:
			joystick_touch = event.index
			joystick_center = event.position
			joystick = Vector2.ZERO
		elif not event.pressed and event.index == joystick_touch:
			joystick_touch = -1
			joystick = Vector2.ZERO
	elif event is InputEventScreenDrag and event.index == joystick_touch:
		joystick = (event.position - joystick_center).limit_length(1.0) / 55.0
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and event.position.x < get_viewport_rect().size.x * 0.52 and event.position.y > get_viewport_rect().size.y * 0.48:
			joystick_touch = 99
			joystick_center = event.position
		elif not event.pressed and joystick_touch == 99:
			joystick_touch = -1
			joystick = Vector2.ZERO
	elif event is InputEventMouseMotion and joystick_touch == 99 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		joystick = (event.position - joystick_center).limit_length(1.0) / 55.0

func _gather() -> void:
	var nearest_tree := _nearest(trees)
	var nearest_berry := _nearest(berries)
	if nearest_tree >= 0 and trees[nearest_tree].distance_to(player) < 105:
		trees.remove_at(nearest_tree)
		wood += 2
		_show_message("Collected 2 wood.")
	elif nearest_berry >= 0 and berries[nearest_berry].distance_to(player) < 105:
		berries.remove_at(nearest_berry)
		food += 1
		_show_message("Collected forest berries.")
	else:
		_show_message("Move closer to a tree or berry bush.")

func _nearest(items: Array[Vector2]) -> int:
	var best := -1
	var distance := INF
	for i in items.size():
		var d := items[i].distance_to(player)
		if d < distance:
			distance = d
			best = i
	return best

func _build_shelter() -> void:
	if wood < 5:
		_show_message("You need 5 wood to build a shelter.")
		return
	wood -= 5
	shelter_positions.append(player)
	_show_message("Shelter built. Its location is a safe return point.")

func _show_message(text: String) -> void:
	message = text
	message_timer = 3.0

func _draw() -> void:
	var screen := get_viewport_rect().size
	var offset := screen * 0.5 - player
	draw_set_transform(offset)
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color("#263c32"))
	# Forest floor details
	for x in range(40, int(WORLD_SIZE.x), 100):
		for y in range(40, int(WORLD_SIZE.y), 100):
			draw_circle(Vector2(x + fposmod(y * 0.31, 37), y), 2.0, Color("#31483a"))
	for p in trees:
		draw_circle(p + Vector2(0, 12), 25, Color("#17251f"))
		draw_circle(p, 24, Color("#426b4a"))
		draw_circle(p + Vector2(-8, -7), 13, Color("#588158"))
	for p in berries:
		draw_circle(p, 13, Color("#557b43"))
		draw_circle(p + Vector2(5, -4), 3, Color("#c66c68"))
	for p in shelter_positions:
		draw_rect(Rect2(p - Vector2(27, 18), Vector2(54, 36)), Color("#9a7048"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-34, -18), p + Vector2(0, -48), p + Vector2(34, -18)]), Color("#604733"))
	for p in shades:
		draw_circle(p, 15, Color("#171b27"))
		draw_circle(p + Vector2(-5, -4), 3, Color("#a9c6b3"))
		draw_circle(p + Vector2(5, -4), 3, Color("#a9c6b3"))
	draw_circle(player + Vector2(0, 13), 16, Color("#17221d"))
	draw_circle(player, 14, Color("#d5d6bd"))
	draw_circle(player + Vector2(0, -5), 8, Color("#829b86"))
	# Camera boundary hint
	draw_rect(Rect2(Vector2.ZERO, WORLD_SIZE), Color(0, 0, 0, 0), false, 8.0)
	draw_set_transform(Vector2.ZERO)
	if message_timer > 0:
		draw_rect(Rect2(Vector2(18, screen.y - 86), Vector2(minf(screen.x - 36, 590), 42)), Color(0.04, 0.06, 0.05, 0.82), true, 8.0)
		draw_string(ThemeDB.fallback_font, Vector2(32, screen.y - 59), message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#f0f1df"))
