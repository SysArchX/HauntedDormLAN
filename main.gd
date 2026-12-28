extends Node2D

# ---------- constants ----------
const WORLD_W := 1440.0
const WORLD_H := 1280.0
const ROOM_W := 220.0
const ROOM_H := 200.0
const CORR_Y := 540.0
const CORR_H := 200.0

# build slot types
const SLOT_EMPTY := "empty"
const SLOT_TOWER := "tower"
const SLOT_CONSOLE := "console"
const SLOT_MINE_COPPER := "mine_copper"
const SLOT_MINE_SILVER := "mine_silver"
const SLOT_MINE_GOLD := "mine_gold"
const SLOT_MINE_DIAMOND := "mine_diamond"
const SLOT_FRIDGE := "fridge"
const SLOT_AMP := "amp"
const SLOT_SHOCK := "shock"
const SLOT_GUILLOTINE := "guillotine"
const SLOT_SHIELD := "shield"

# ---------- state ----------
var cam: Camera2D
var world: Node2D
var ui: CanvasLayer

var tex_cache: Dictionary = {}
var font: Font

# entities
var survivors: Array = []  # {id, node, pos, target, speed, state, room, is_bot, hp?}
var hunter: Dictionary = {}
var hunter_node: Node2D

var menu_layer: Control
var hud_layer: Control
var sheet_layer: Control
var touch_layer: Control

var selected_room := -1
var selected_slot := -1
var sheet_open := false
var sheet_tab := 0

# touch
var joy_center := Vector2(120, 1160)
var joy_radius := 60.0
var joy_touch := -1
var joy_vec := Vector2.ZERO
var pan_touch := -1
var pan_last := Vector2.ZERO
var pinch_dist := 0.0

# game timing
var prep_timer := GameState.PREP_TIME

# floating texts & particles
var floats: Array = []
var particles: Array = []
var shake_timer := 0.0
var shake_amt := 0.0

# projectiles
var projectiles: Array = []

# doors visual
var room_nodes: Array = []

func _ready():
	font = ThemeDB.fallback_font
	_setup_camera()
	_setup_world()
	_setup_ui()
	_show_menu()
	if DisplayServer.get_name() == "headless":
		call_deferred("_on_start_solo")

func _tex(path: String) -> Texture2D:
	if tex_cache.has(path): return tex_cache[path]
	var t = load(path)
	tex_cache[path] = t
	return t

func _slot_icon(t: String) -> String:
	match t:
		"tower": return "res://assets/sprites/turret_top.png"
		"console": return "res://assets/sprites/console.png"
		"mine_copper": return "res://assets/sprites/mine_copper.png"
		"mine_silver": return "res://assets/sprites/mine_silver.png"
		"mine_gold": return "res://assets/sprites/mine_gold.png"
		"mine_diamond": return "res://assets/sprites/mine_diamond.png"
		"fridge": return "res://assets/sprites/fridge.png"
		"amp": return "res://assets/sprites/amp.png"
		"shock": return "res://assets/sprites/shock.png"
		"guillotine": return "res://assets/sprites/guillotine.png"
		"shield": return "res://assets/sprites/shield.png"
		_: return "res://assets/sprites/icon_star.png"

func _setup_camera():
	cam = Camera2D.new()
	cam.position = Vector2(WORLD_W*0.5, WORLD_H*0.5)
	cam.zoom = Vector2(0.9, 0.9)
	add_child(cam)

func _setup_world():
	world = Node2D.new()
	add_child(world)
	# background
	var bg = ColorRect.new()
	bg.color = Color(0.02,0.01,0.04)
	bg.size = Vector2(WORLD_W, WORLD_H)
	bg.z_index = -10
	world.add_child(bg)
	# corridor floor
	var corr = TextureRect.new()
	corr.texture = _tex("res://assets/sprites/floor_tile.png")
	corr.position = Vector2(0, CORR_Y)
	corr.size = Vector2(WORLD_W, CORR_H)
	corr.stretch_mode = TextureRect.STRETCH_TILE
	world.add_child(corr)
	# dim corridors
	var mod = CanvasModulate.new()
	mod.color = Color(0.5,0.5,0.6)
	world.add_child(mod)
	# rooms
	_build_rooms()
	# hunter
	_spawn_hunter()

func _build_rooms():
	room_nodes.clear()
	var xs = [120.0, 510.0, 900.0]
	# top row
	for i in range(3):
		var r = _make_room_node(i, Vector2(xs[i], CORR_Y - ROOM_H - 10), true)
		room_nodes.append(r)
		world.add_child(r)
	# bottom row
	for i in range(3):
		var idx = 3 + i
		var r = _make_room_node(idx, Vector2(xs[i], CORR_Y + CORR_H + 10), false)
		room_nodes.append(r)
		world.add_child(r)

func _make_room_node(idx: int, pos: Vector2, top: bool) -> Node2D:
	var node = Node2D.new()
	node.position = pos
	# floor
	var floorr = TextureRect.new()
	floorr.texture = _tex("res://assets/sprites/floor_wood.png")
	floorr.size = Vector2(ROOM_W, ROOM_H)
	floorr.stretch_mode = TextureRect.STRETCH_TILE
	node.add_child(floorr)
	# walls
	var wall = TextureRect.new()
	wall.texture = _tex("res://assets/sprites/wall.png")
	if top:
		wall.position = Vector2(0, ROOM_H-16)
		wall.size = Vector2(ROOM_W, 16)
	else:
		wall.position = Vector2(0,0)
		wall.size = Vector2(ROOM_W, 16)
	wall.stretch_mode = TextureRect.STRETCH_TILE
	node.add_child(wall)
	# door (on corridor side)
	var door = Sprite2D.new()
	door.name = "Door"
	door.texture = _tex("res://assets/sprites/door.png")
	if top:
		door.position = Vector2(ROOM_W*0.5, ROOM_H)
	else:
		door.position = Vector2(ROOM_W*0.5, 0)
	door.scale = Vector2(0.7, 0.7)
	node.add_child(door)
	# bed
	var bed = Sprite2D.new()
	bed.name = "Bed"
	bed.texture = _tex("res://assets/sprites/bed.png")
	if top:
		bed.position = Vector2(40, ROOM_H-30)
	else:
		bed.position = Vector2(40, 30)
	bed.scale = Vector2(2.0, 2.0)
	node.add_child(bed)
	# build slots grid (2x4)
	var grid = Node2D.new()
	grid.name = "Slots"
	grid.position = Vector2(10, 60)
	node.add_child(grid)
	for s in range(8):
		var sx = (s % 4) * 50
		var sy = int(s / 4) * 50
		var slot = ColorRect.new()
		slot.name = "Slot%d" % s
		slot.color = Color(0.1,0.1,0.15,0.5)
		slot.size = Vector2(44,44)
		slot.position = Vector2(sx, sy)
		grid.add_child(slot)
	# light
	var light = PointLight2D.new()
	light.color = Color(1.0,0.85,0.6)
	light.energy = 0.9
	light.texture = _make_light_tex()
	light.position = Vector2(ROOM_W*0.5, ROOM_H*0.5)
	node.add_child(light)
	return node

func _make_light_tex() -> Texture2D:
	if tex_cache.has("light"): return tex_cache["light"]
	var img = Image.create(128,128,false,Image.FORMAT_RGBA8)
	var c = Vector2(64,64)
	for y in range(128):
		for x in range(128):
			var d = Vector2(x,y).distance_to(c)/64.0
			var a = clamp(1.0 - d, 0, 1)
			img.set_pixel(x,y, Color(1,1,1,a))
	var t = ImageTexture.create_from_image(img)
	tex_cache["light"] = t
	return t

func _spawn_hunter():
	hunter = {"pos": Vector2(WORLD_W*0.5, CORR_Y+CORR_H*0.5), "target": Vector2(WORLD_W*0.5, CORR_Y+CORR_H*0.5), "state": "patrol", "speed": 90.0, "attack_timer": 0.0, "target_room": -1, "heal_timer": 0.0}
	hunter_node = Node2D.new()
	hunter_node.position = hunter["pos"]
	var spr = Sprite2D.new()
	spr.texture = _tex("res://assets/sprites/hunter.png")
	spr.scale = Vector2(1.4,1.4)
	spr.modulate = Color(1.0,0.3,0.3)
	hunter_node.add_child(spr)
	# aura light
	var l = PointLight2D.new()
	l.color = Color(1.0,0.2,0.1)
	l.energy = 1.2
	l.texture = _make_light_tex()
	hunter_node.add_child(l)
	world.add_child(hunter_node)

func _setup_ui():
	ui = CanvasLayer.new()
	add_child(ui)
	# HUD
	hud_layer = Control.new()
	hud_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud_layer)
	_build_hud()
	# touch
	touch_layer = Control.new()
	touch_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(touch_layer)
	_build_touch()
	# sheet
	sheet_layer = Control.new()
	sheet_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet_layer.visible = false
	ui.add_child(sheet_layer)
	_build_sheet()
	# menu
	menu_layer = Control.new()
	menu_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu_layer)
	_build_menu()

func _build_menu():
	for c in menu_layer.get_children(): c.queue_free()
	var bg = ColorRect.new()
	bg.color = Color(0.02,0.01,0.04,0.95)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(bg)
	var title = Label.new()
	title.text = "HAUNTED DORM\nLAN EDITION"
	title.position = Vector2(180, 300)
	title.add_theme_font_size_override("font_size", 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_layer.add_child(title)
	var btn = Button.new()
	btn.text = "Start Game (Solo + Bots)"
	btn.position = Vector2(210, 520)
	btn.size = Vector2(300, 60)
	btn.pressed.connect(_on_start_solo)
	menu_layer.add_child(btn)
	var btn2 = Button.new()
	btn2.text = "Host LAN"
	btn2.position = Vector2(210, 600)
	btn2.size = Vector2(300, 60)
	btn2.pressed.connect(_on_host)
	menu_layer.add_child(btn2)
	var btn3 = Button.new()
	btn3.text = "Join LAN (scan)"
	btn3.position = Vector2(210, 680)
	btn3.size = Vector2(300, 60)
	btn3.pressed.connect(_on_join_scan)
	menu_layer.add_child(btn3)

func _build_hud():
	for c in hud_layer.get_children(): c.queue_free()
	# top bar
	var gold_lbl = Label.new()
	gold_lbl.name = "GoldLbl"
	gold_lbl.position = Vector2(10,10)
	gold_lbl.add_theme_font_size_override("font_size", 20)
	hud_layer.add_child(gold_lbl)
	var en_lbl = Label.new()
	en_lbl.name = "EnLbl"
	en_lbl.position = Vector2(10,36)
	en_lbl.add_theme_font_size_override("font_size", 20)
	hud_layer.add_child(en_lbl)
	var hp_lbl = Label.new()
	hp_lbl.name = "HpLbl"
	hp_lbl.position = Vector2(10,62)
	hp_lbl.add_theme_font_size_override("font_size", 18)
	hud_layer.add_child(hp_lbl)
	var time_lbl = Label.new()
	time_lbl.name = "TimeLbl"
	time_lbl.position = Vector2(560,10)
	time_lbl.add_theme_font_size_override("font_size", 20)
	hud_layer.add_child(time_lbl)
	var ticket_lbl = Label.new()
	ticket_lbl.name = "TicketLbl"
	ticket_lbl.position = Vector2(560,36)
	ticket_lbl.add_theme_font_size_override("font_size", 18)
	hud_layer.add_child(ticket_lbl)
	var center_btn = Button.new()
	center_btn.text = "Center"
	center_btn.position = Vector2(600, 1220)
	center_btn.size = Vector2(110, 50)
	center_btn.pressed.connect(_center_camera)
	hud_layer.add_child(center_btn)

func _build_touch():
	# joystick visual
	var base = ColorRect.new()
	base.color = Color(1,1,1,0.15)
	base.size = Vector2(joy_radius*2, joy_radius*2)
	base.position = joy_center - Vector2(joy_radius, joy_radius)
	touch_layer.add_child(base)
	var knob = ColorRect.new()
	knob.name = "Knob"
	knob.color = Color(1,1,1,0.4)
	knob.size = Vector2(40,40)
	knob.position = joy_center - Vector2(20,20)
	touch_layer.add_child(knob)

func _build_sheet():
	for c in sheet_layer.get_children(): c.queue_free()
	var panel = ColorRect.new()
	panel.color = Color(0.05,0.04,0.1,0.95)
	panel.position = Vector2(0, 700)
	panel.size = Vector2(720, 580)
	sheet_layer.add_child(panel)
	# tabs
	var tabs = ["Basic","Mines","Tech","Aladin"]
	for i in range(4):
		var b = Button.new()
		b.text = tabs[i]
		b.position = Vector2(20 + i*170, 710)
		b.size = Vector2(160, 40)
		b.pressed.connect(func(): _set_sheet_tab(i))
		sheet_layer.add_child(b)
	# content container
	var cont = VBoxContainer.new()
	cont.name = "Content"
	cont.position = Vector2(20, 760)
	cont.size = Vector2(680, 500)
	sheet_layer.add_child(cont)
	# close
	var close = Button.new()
	close.text = "Close"
	close.position = Vector2(600, 710)
	close.size = Vector2(100,40)
	close.pressed.connect(_close_sheet)
	sheet_layer.add_child(close)

func _set_sheet_tab(t: int):
	sheet_tab = t
	_refresh_sheet_content()

func _refresh_sheet_content():
	var cont = sheet_layer.get_node("Content")
	for c in cont.get_children(): c.queue_free()
	var room = null
	if selected_room >= 0 and selected_room < GameState.rooms.size():
		room = GameState.rooms[selected_room]
	if room == null: return
	match sheet_tab:
		0:
			_add_build_btn(cont, "Tower", 0, "basic")
			_add_build_btn(cont, "Console", 0, "console")
		1:
			_add_build_btn(cont, "Copper Mine (8E)", 8, "mine_copper")
			_add_build_btn(cont, "Silver Mine (32E)", 32, "mine_silver")
			_add_build_btn(cont, "Gold Mine (128E)", 128, "mine_gold")
			_add_build_btn(cont, "Diamond Mine (512E)", 512, "mine_diamond")
		2:
			_add_build_btn(cont, "Cryo Fridge (16E)", 16, "fridge")
			_add_build_btn(cont, "Energy Amp (32E)", 32, "amp")
			_add_build_btn(cont, "Shock Net (64E)", 64, "shock")
			_add_build_btn(cont, "Guillotine (128E)", 128, "guillotine")
			_add_build_btn(cont, "Shield Gen (256E)", 256, "shield")
		3:
			var b = Button.new()
			b.text = "Aladin Box (use ticket)"
			b.pressed.connect(_use_aladin)
			cont.add_child(b)
	for i in range(room["slots"].size()):
		var s = room["slots"][i]
		var lbl = Label.new()
		lbl.text = "Slot %d: %s" % [i, s["type"]]
		cont.add_child(lbl)

func _add_build_btn(cont, text, cost, kind):
	var b = Button.new()
	b.text = text
	b.pressed.connect(func(): _build_in_slot(kind))
	cont.add_child(b)

func _build_in_slot(kind: String):
	if selected_room < 0 or selected_slot < 0: 
		_close_sheet()
		return
	var room = GameState.rooms[selected_room]
	var slot = room["slots"][selected_slot]
	if slot["type"] != SLOT_EMPTY:
		Audio.play_sfx("error" if false else "hit")
		return
	# cost in energy for mines/tech, gold for basic? Basic uses gold for towers? We'll use energy for consoles? Spec: consoles produce energy. Towers cost gold? Spec doesn't specify tower cost. Use gold 50 for tower, energy for mines/tech, gold for console? Let's: tower 50 gold, console 30 gold.
	var ok := false
	match kind:
		"basic":
			if GameState.gold >= 50:
				GameState.gold -= 50; ok = true
		"console":
			if GameState.gold >= 30:
				GameState.gold -= 30; ok = true
		"mine_copper":
			if GameState.energy >= 8:
				GameState.energy -= 8; ok = true
		"mine_silver":
			if GameState.energy >= 32:
				GameState.energy -= 32; ok = true
		"mine_gold":
			if GameState.energy >= 128:
				GameState.energy -= 128; ok = true
		"mine_diamond":
			if GameState.energy >= 512:
				GameState.energy -= 512; ok = true
		"fridge":
			if GameState.energy >= 16:
				GameState.energy -= 16; ok = true
		"amp":
			if GameState.energy >= 32:
				GameState.energy -= 32; ok = true
		"shock":
			if GameState.energy >= 64:
				GameState.energy -= 64; ok = true
		"guillotine":
			if GameState.energy >= 128:
				GameState.energy -= 128; ok = true
		"shield":
			if GameState.energy >= 256:
				GameState.energy -= 256; ok = true
	if not ok:
		Audio.play_sfx("hit")
		return
	slot["type"] = kind
	slot["level"] = 1
	Audio.play_sfx("build")
	_spawn_float(selected_room_pos() + Vector2(0,0), "+Built", Color(0.4,1,0.4))
	_refresh_sheet_content()

func selected_room_pos() -> Vector2:
	if selected_room < 3:
		var xs = [120.0,510.0,900.0]
		return Vector2(xs[selected_room]+ROOM_W*0.5, CORR_Y - ROOM_H*0.5)
	else:
		var xs = [120.0,510.0,900.0]
		var i = selected_room-3
		return Vector2(xs[i]+ROOM_W*0.5, CORR_Y + CORR_H + ROOM_H*0.5)

func _use_aladin():
	if GameState.aladin_tickets <= 0:
		return
	GameState.aladin_tickets -= 1
	# roulette visual on selected slot for 2.5s
	if selected_room < 0 or selected_slot < 0:
		GameState.aladin_tickets += 1
		return
	var room = GameState.rooms[selected_room]
	var slot = room["slots"][selected_slot]
	if slot["type"] != SLOT_EMPTY:
		GameState.aladin_tickets += 1
		return
	# start roulette
	_roulette_slot(selected_room, selected_slot)

func _roulette_slot(ri: int, si: int):
	# visual tween alternating icons
	var icons = ["Mina Diamante","Mina Ouro","Console Nv3","Torre Nv4","Guilhotina","Escudo"]
	var idx = 0
	var timer = 0.0
	var total = 2.5
	# We'll use a coroutine-like via _process? Simpler: await via timer using a loop with await get_tree().create_timer
	_run_roulette(ri, si, icons, total)

func _run_roulette(ri, si, icons, total):
	var room = GameState.rooms[ri]
	var slot = room["slots"][si]
	var steps = 25
	for k in range(steps):
		var icon = icons[k % icons.size()]
		# update a label? We'll just play sfx
		Audio.play_sfx("roulette")
		var delay = 0.05 + (float(k)/steps)*0.15
		await get_tree().create_timer(delay).timeout
	# final
	var roll = randi() % icons.size()
	var result_type := "mine_diamond"
	match roll:
		0: result_type = "mine_diamond"
		1: result_type = "mine_gold"
		2: result_type = "console"
		3: result_type = "tower"  # will store as tower high level? store tower level 4 via a field
		4: result_type = "guillotine"
		5: result_type = "shield"
	slot["type"] = result_type
	if result_type == "tower":
		slot["level"] = 4
	if result_type == "console":
		slot["level"] = 3
	Audio.play_sfx("levelup")
	_spawn_float(selected_room_pos(), "ALADIN!", Color(1,0.85,0.2))
	GameState.gold += 0  # no
	_refresh_sheet_content()

func _on_start_solo():
	menu_layer.visible = false
	GameState.reset_match()
	GameState.players[1] = {"name":"You","is_bot":false,"room":-1}
	_fill_bots()
	GameState.set_state(GameState.State.PREP)
	_spawn_survivors()
	prep_timer = GameState.PREP_TIME
	Audio.play_sfx("confirm")

func _fill_bots():
	var id = 2
	# ensure 6 survivors
	var existing = GameState.players.size()
	for i in range(existing, GameState.SURVIVOR_COUNT):
		GameState.players[id] = {"name":"Bot%d"%id, "is_bot":true, "room":-1}
		id += 1
	# hunter
	GameState.hunter_id = 100

func _spawn_survivors():
	survivors.clear()
	var idx = 0
	for pid in GameState.players.keys():
		var p = {"id": pid, "pos": Vector2(200 + idx*80, CORR_Y + CORR_H*0.5), "target": Vector2(200+idx*80, CORR_Y+CORR_H*0.5), "speed": 120.0, "state": "idle", "room": -1, "is_bot": GameState.players[pid]["is_bot"], "bed_timer": 0.0}
		# node
		var node = Node2D.new()
		node.position = p["pos"]
		var spr = Sprite2D.new()
		spr.texture = _tex("res://assets/sprites/survivor.png")
		spr.scale = Vector2(0.7, 0.7)
		if p["is_bot"]:
			spr.modulate = Color(0.4,1.0,0.5)
		node.add_child(spr)
		var lbl = Label.new()
		lbl.text = "P%d"%pid
		lbl.position = Vector2(-10,-30)
		lbl.add_theme_font_size_override("font_size", 12)
		node.add_child(lbl)
		world.add_child(node)
		p["node"] = node
		survivors.append(p)
		idx += 1

func _on_host():
	var err = Net.host()
	if err == OK:
		menu_layer.visible = false
		GameState.reset_match()
		GameState.players[1] = {"name":"You","is_bot":false,"room":-1}
		_fill_bots()
		GameState.is_host = true
		GameState.set_state(GameState.State.PREP)
		_spawn_survivors()
		prep_timer = GameState.PREP_TIME

func _on_join_scan():
	Net._start_udp_listen()
	# wait a bit then join first discovered
	await get_tree().create_timer(2.0).timeout
	if Net.discovered.size() > 0:
		var ip = Net.discovered[0]["ip"]
		var err = Net.join(ip)
		if err == OK:
			menu_layer.visible = false
			GameState.reset_match()
			GameState.is_host = false
			GameState.set_state(GameState.State.PREP)
			_spawn_survivors()
			prep_timer = GameState.PREP_TIME

func _center_camera():
	if survivors.size() > 0:
		var me = _local_survivor()
		if me:
			cam.position = me["pos"]

func _local_survivor():
	for s in survivors:
		if not s["is_bot"]:
			return s
	return survivors[0] if survivors.size() > 0 else null

func _process(delta):
	# camera shake
	if shake_timer > 0:
		shake_timer -= delta
		cam.offset = Vector2(randf_range(-shake_amt,shake_amt), randf_range(-shake_amt,shake_amt))
	else:
		cam.offset = Vector2.ZERO

	# menu state
	if GameState.state == GameState.State.MENU:
		return

	# prep timer
	if GameState.state == GameState.State.PREP:
		prep_timer -= delta
		if prep_timer <= 0:
			prep_timer = 0
			GameState.set_state(GameState.State.PLAY)

	GameState.survival_time += delta if GameState.state == GameState.State.PLAY else 0.0

	# aladin ticket timer
	if GameState.state == GameState.State.PLAY:
		GameState.aladin_timer += delta
		if GameState.aladin_timer >= 60.0:
			GameState.aladin_timer = 0.0
			if GameState.aladin_tickets < GameState.aladin_max:
				GameState.aladin_tickets += 1

	# economy
	_update_economy(delta)
	# survivors AI + movement
	_update_survivors(delta)
	# hunter
	_update_hunter(delta)
	# bots decisions
	if GameState.state == GameState.State.PLAY:
		_bot_decisions(delta)
	# projectiles
	_update_projectiles(delta)
	# floating texts / particles
	_update_floats(delta)
	# ui
	_update_hud()
	# touch joystick apply to local player
	_apply_joystick(delta)
	# danger audio
	_update_danger_audio()

func _apply_joystick(delta):
	var me = _local_survivor()
	if me == null: return
	if GameState.state != GameState.State.PLAY and GameState.state != GameState.State.PREP:
		return
	if joy_vec.length() > 0.1:
		me["target"] = me["pos"] + joy_vec * 10.0
	# move toward target
	var dir = me["target"] - me["pos"]
	if dir.length() > 2.0:
		var step = dir.normalized() * me["speed"] * delta
		if step.length() > dir.length():
			step = dir
		me["pos"] += step
		me["node"].position = me["pos"]

func _update_economy(delta):
	# bed generation: per room with owner, bed_level generates gold
	for ri in range(GameState.rooms.size()):
		var room = GameState.rooms[ri]
		if room["owner"] < 0: continue
		var lvl = room["bed_level"]
		if lvl <= 0: continue
		var rate = pow(2, lvl-1) * 1.0  # gold/s, doubles each level (simplified)
		GameState.gold += rate * delta
		# consoles generate energy
		var cons = room["consoles"]
		if cons > 0:
			GameState.energy += cons * 2.0 * delta
		# mines
		for s in room["slots"]:
			var stype = str(s["type"])
			match stype:
				"mine_copper":
					GameState.gold += 8.0 * delta
				"mine_silver":
					GameState.gold += 32.0 * delta
				"mine_gold":
					GameState.gold += 128.0 * delta
				"mine_diamond":
					GameState.gold += 512.0 * delta
				_:
					pass
	# door repair timers
	for room in GameState.rooms:
		if room["repair_timer"] > 0:
			room["repair_timer"] -= delta
			room["door_hp"] = min(room["door_max_hp"], room["door_hp"] + room["door_max_hp"]*0.05*delta)
		if room["shield_timer"] > 0:
			room["shield_timer"] -= delta
		if room["shock_cd"] > 0:
			room["shock_cd"] -= delta
		if room["shield_cd"] > 0:
			room["shield_cd"] -= delta
		if room["repair_cd"] > 0:
			room["repair_cd"] -= delta

func _update_survivors(delta):
	for s in survivors:
		if s["is_bot"]:
			# bot movement toward target
			var dir = s["target"] - s["pos"]
			if dir.length() > 2.0:
				var step = dir.normalized() * s["speed"] * delta
				if step.length() > dir.length(): step = dir
				s["pos"] += step
				s["node"].position = s["pos"]
		# bed timer for gold? handled in economy by bed_level
		# if survivor in room and bed_level>0, ensure owner set
	# assign rooms when survivor enters a room rect
	for s in survivors:
		if s["room"] == -1:
			var ri = _room_at(s["pos"])
			if ri >= 0:
				var room = GameState.rooms[ri]
				if room["owner"] == -1 or room["owner"] == s["id"]:
					room["owner"] = s["id"]
					s["room"] = ri
					GameState.players[s["id"]]["room"] = ri
					# auto bed level 1
					if room["bed_level"] == 0:
						room["bed_level"] = 1
	# update door visuals
	_update_room_visuals()

func _room_at(pos: Vector2) -> int:
	for i in range(room_nodes.size()):
		var node = room_nodes[i]
		var rect = Rect2(node.position, Vector2(ROOM_W, ROOM_H))
		if rect.has_point(pos):
			return i
	return -1

func _update_room_visuals():
	for i in range(room_nodes.size()):
		var node = room_nodes[i]
		var room = GameState.rooms[i]
		var door = node.get_node("Door")
		# color by level
		var lvl = room["door_level"]
		var cols = [Color(0.45,0.30,0.18), Color(0.5,0.5,0.5), Color(0.7,0.7,0.75), Color(0.85,0.85,0.9), Color(0.2,0.9,1.0)]
		door.modulate = cols[clamp(lvl-1,0,4)]
		# hp bar via alpha
		var ratio = room["door_hp"] / max(1.0, room["door_max_hp"])
		door.modulate.a = 0.4 + 0.6 * ratio
		# slot icons
		var grid = node.get_node("Slots")
		for s in range(8):
			var slot = grid.get_node("Slot%d" % s)
			for c in slot.get_children():
				c.queue_free()
			var stype = str(room["slots"][s]["type"])
			if stype != "empty":
				var icon = Sprite2D.new()
				icon.texture = _tex(_slot_icon(stype))
				icon.position = Vector2(22, 22)
				icon.scale = Vector2(0.45, 0.45)
				slot.add_child(icon)

func _update_hunter(delta):
	if GameState.state != GameState.State.PLAY: return
	var h = hunter
	# state machine
	match h["state"]:
		"patrol":
			# move toward target; pick random target in corridor
			if h["pos"].distance_to(h["target"]) < 5.0:
				h["target"] = Vector2(randf_range(100, WORLD_W-100), CORR_Y + randf_range(20, CORR_H-20))
			# maybe select a room to attack
			if randf() < 0.01:
				# pick room with door hp>0
				var candidates = []
				for i in range(GameState.rooms.size()):
					if GameState.rooms[i]["door_hp"] > 0:
						candidates.append(i)
				if candidates.size() > 0:
					var ri = candidates[randi()%candidates.size()]
					h["target_room"] = ri
					h["state"] = "approach"
		"approach":
			var ri = h["target_room"]
			if ri < 0:
				h["state"] = "patrol"; return
			var node = room_nodes[ri]
			var door_pos = node.position + Vector2(ROOM_W*0.5, (0 if ri>=3 else ROOM_H))  # corridor side
			# corridor-side door center
			if ri < 3:
				door_pos = node.position + Vector2(ROOM_W*0.5, ROOM_H)
			else:
				door_pos = node.position + Vector2(ROOM_W*0.5, 0)
			h["target"] = door_pos + Vector2(0, (20 if ri<3 else -20))
			if h["pos"].distance_to(h["target"]) < 8.0:
				h["state"] = "attack"
		"attack":
			var ri = h["target_room"]
			if ri < 0:
				h["state"]="patrol"; return
			var room = GameState.rooms[ri]
			# damage door
			var dmg = (10.0 + GameState.hunter_level*5.0) * delta
			if room["shield_timer"] > 0:
				dmg = 0
			else:
				room["door_hp"] -= dmg
				# guillotine
				# check slots for guillotine
				for s in room["slots"]:
					if s["type"] == "guillotine":
						# damage hunter when he hits
						pass
				# shock net
				if room["door_hp"] < room["door_max_hp"]*0.4 and room["shock_cd"] <= 0:
					# check shock slot
					for s in room["slots"]:
						if s["type"] == "shock":
							h["state"] = "stunned"
							h["stun_timer"] = 2.5
							room["shock_cd"] = 20.0
							Audio.play_sfx("hit")
							_spawn_float(room_pos(ri), "STUN", Color(0.6,0.6,1.0))
				# shield gen
				if room["door_hp"] <= room["door_max_hp"]*0.15 and room["shield_cd"] <= 0:
					for s in room["slots"]:
						if s["type"] == "shield":
							room["shield_timer"] = 4.0
							room["shield_cd"] = 30.0
							_spawn_float(room_pos(ri), "SHIELD", Color(0.2,1,1))
			# guillotine damage to hunter on hit
			for s in room["slots"]:
				if s["type"] == "guillotine":
					GameState.hunter_hp -= GameState.hunter_max_hp * 0.05 * (delta*2) # per hit approx
			# hunter xp on hit
			GameState.hunter_hp = GameState.hunter_hp # no
			# gain hunter xp/level: increase level based on damage dealt? Simplify: level up every 3 door breaks
			if room["door_hp"] <= 0:
				room["door_hp"] = 0
				GameState.hunter_level = min(10, GameState.hunter_level + 1)
				GameState.hunter_max_hp += 20
				GameState.hunter_hp = GameState.hunter_max_hp
				Audio.play_sfx("levelup")
				_spawn_float(h["pos"], "LEVEL UP", Color(1,0.3,0.3))
				# freeze door? mark broken
				h["state"] = "patrol"
				h["target_room"] = -1
				# fridge slow effect applied via speed mod? handle in approach speed
			# flee if hp low
			if GameState.hunter_hp < GameState.hunter_max_hp * 0.2:
				h["state"] = "flee"
				h["heal_target"] = _safe_spot()
		"stunned":
			h["stun_timer"] -= delta
			if h["stun_timer"] <= 0:
				h["state"] = "attack" if h["target_room"]>=0 else "patrol"
		"flee":
			h["target"] = h["heal_target"]
			if h["pos"].distance_to(h["target"]) < 8.0:
				h["heal_timer"] += delta
				GameState.hunter_hp = min(GameState.hunter_max_hp, GameState.hunter_hp + GameState.hunter_max_hp*0.02*delta)
				# heal 2%/s? spec returns to 85%
				GameState.hunter_hp = min(GameState.hunter_max_hp*0.85, GameState.hunter_hp + GameState.hunter_max_hp*0.05*delta)
				if GameState.hunter_hp >= GameState.hunter_max_hp*0.85:
					h["state"] = "patrol"
			else:
				pass
	# movement
	var speed = h["speed"]
	# fridge slow: if attacking a room with fridge, slow
	if h["state"] == "attack" and h["target_room"]>=0:
		var room = GameState.rooms[h["target_room"]]
		for s in room["slots"]:
			if s["type"]=="fridge":
				speed *= 0.75
	if h.get("stun_timer",0) > 0:
		speed = 0
	var dir = h["target"] - h["pos"]
	if dir.length() > 2.0:
		var step = dir.normalized() * speed * delta
		if step.length() > dir.length(): step = dir
		h["pos"] += step
	hunter_node.position = h["pos"]
	# amp buff: damage/ range of towers handled in projectile
	# update hunter visual scale by level
	var spr = hunter_node.get_child(0)
	spr.scale = Vector2(1.0 + (GameState.hunter_level-1)*0.08, 1.0 + (GameState.hunter_level-1)*0.08)
	# aura color
	# danger audio check
	# (handled separately)

func _safe_spot() -> Vector2:
	return Vector2(WORLD_W*0.5, CORR_Y + CORR_H*0.5)

func room_pos(ri: int) -> Vector2:
	if ri < 3:
		var xs = [120.0,510.0,900.0]
		return Vector2(xs[ri]+ROOM_W*0.5, CORR_Y - ROOM_H*0.5)
	else:
		var xs = [120.0,510.0,900.0]
		var i = ri-3
		return Vector2(xs[i]+ROOM_W*0.5, CORR_Y + CORR_H + ROOM_H*0.5)

func _bot_decisions(delta):
	# survivors bots: pathfind to free room, lock door, build, repair/upgrade
	for s in survivors:
		if not s["is_bot"]: continue
		if GameState.state == GameState.State.PREP:
			if s["room"] == -1:
				# find free room
				var free_room = -1
				for i in range(GameState.rooms.size()):
					if GameState.rooms[i]["owner"] == -1:
						free_room = i; break
				if free_room >= 0:
					s["target"] = room_pos(free_room)
			else:
				# lie on bed: stay in room center
				var rp = room_pos(s["room"])
				s["target"] = rp
		else:
			# play: if door attacked, repair; build towers if hunter level high
			var ri = s["room"]
			if ri < 0: continue
			var room = GameState.rooms[ri]
			# repair door if hp < 50%
			if room["door_hp"] < room["door_max_hp"]*0.5 and room["repair_cd"] <= 0:
				room["repair_timer"] = 5.0
				room["repair_cd"] = 15.0
				Audio.play_sfx("repair")
			# upgrade door if affordable
			var door_cost = int(pow(2, room["door_level"])) * 20
			if GameState.gold >= door_cost and room["door_level"] < 12:
				GameState.gold -= door_cost
				room["door_level"] += 1
				room["door_max_hp"] *= 1.5
				room["door_hp"] = room["door_max_hp"]
			# upgrade bed
			var bed_cost = int(pow(2, room["bed_level"])) * 15
			if room["bed_level"] < 15 and GameState.gold >= bed_cost:
				GameState.gold -= bed_cost
				room["bed_level"] += 1
			# build tower in empty slot if hunter level >=2
			if GameState.hunter_level >= 2:
				for si in range(room["slots"].size()):
					var sl = room["slots"][si]
					if sl["type"] == "empty" and GameState.gold >= 50:
						sl["type"] = "tower"
						sl["level"] = 1
						GameState.gold -= 50
						break
			# consoles
			if room["consoles"] < 3 and GameState.gold >= 40:
				room["consoles"] += 1
				GameState.gold -= 40
			# mines: copper if energy enough
			for si in range(room["slots"].size()):
				var sl = room["slots"][si]
				if sl["type"]=="empty" and GameState.energy >= 8:
					sl["type"]="mine_copper"; sl["level"]=1
					GameState.energy -= 8
					break
	# tower shooting
	_update_towers(delta)

func _update_towers(delta):
	for ri in range(GameState.rooms.size()):
		var room = GameState.rooms[ri]
		for si in range(room["slots"].size()):
			var sl = room["slots"][si]
			if sl["type"] != "tower" and sl["type"] != SLOT_TOWER: 
				# tower stored as "tower"
				pass
			if sl["type"] == "tower":
				# cooldown per slot stored?
				if not sl.has("cd"): sl["cd"] = 0.0
				sl["cd"] -= delta
				if sl["cd"] <= 0:
					sl["cd"] = 1.0 / (1.0 + sl["level"]*0.3)
					# fire projectile toward hunter if in range
					var rp = room_pos(ri)
					var dist = rp.distance_to(hunter["pos"])
					var rng = 220.0 + (1 if _has_amp(room) else 0)*66.0
					if dist < rng:
						# damage amp
						var dmg = (8.0 + sl["level"]*4.0)
						if _has_amp(room):
							dmg *= 1.3
						# spawn projectile
						projectiles.append({"pos": rp, "target": hunter["pos"], "speed": 300.0, "dmg": dmg, "room": ri, "life": 2.0})
						Audio.play_sfx("shot")

func _has_amp(room) -> bool:
	for s in room["slots"]:
		if s["type"] == "amp": return true
	return false

func _update_projectiles(delta):
	var alive = []
	for p in projectiles:
		p["life"] -= delta
		var dir = (hunter["pos"] - p["pos"])
		# homing
		if dir.length() > 2.0:
			p["pos"] += dir.normalized() * p["speed"] * delta
		if p["pos"].distance_to(hunter["pos"]) < 12.0:
			GameState.hunter_hp -= p["dmg"]
			_spawn_float(hunter["pos"], "-%d"%int(p["dmg"]), Color(1,0.4,0.4))
			Audio.play_sfx("hit")
			# skip (hit)
			continue
		if p["life"] > 0:
			alive.append(p)
	projectiles = alive
	# draw projectiles? We'll draw via _draw override maybe. For simplicity create nodes? We'll just draw in _draw.

func _draw():
	# projectiles
	var ptex = _tex("res://assets/sprites/projectile.png")
	for p in projectiles:
		draw_texture_rect(ptex, Rect2(p["pos"] - Vector2(8,8), Vector2(16,16)), false)
	# hunter aura handled by light
	# floating texts
	for f in floats:
		draw_string(font, f["pos"], f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, f["color"])
	# particles
	for pt in particles:
		draw_circle(pt["pos"], pt["size"], pt["color"])

func _update_floats(delta):
	var alive = []
	for f in floats:
		f["pos"].y -= 30*delta
		f["life"] -= delta
		if f["life"] > 0:
			alive.append(f)
	floats = alive

func _spawn_float(pos: Vector2, text: String, color: Color):
	floats.append({"pos": pos, "text": text, "color": color, "life": 1.2})

func _update_danger_audio():
	var me = _local_survivor()
	var danger = false
	if me and me["room"] >= 0:
		var room = GameState.rooms[me["room"]]
		# hunter attacking this room?
		if hunter["state"] == "attack" and hunter["target_room"] == me["room"]:
			danger = true
	Audio.set_danger(danger)
	# vibration on danger
	if danger:
		Audio.vibrate(30)

func _update_hud():
	var g = hud_layer.get_node("GoldLbl")
	g.text = "Gold: %d" % int(GameState.gold)
	var e = hud_layer.get_node("EnLbl")
	e.text = "Energy: %d" % int(GameState.energy)
	var h = hud_layer.get_node("HpLbl")
	var me = _local_survivor()
	if me and me["room"] >= 0:
		var room = GameState.rooms[me["room"]]
		h.text = "Door HP: %d/%d (Lv%d)" % [int(room["door_hp"]), int(room["door_max_hp"]), room["door_level"]]
	else:
		h.text = "Door: -"
	var t = hud_layer.get_node("TimeLbl")
	t.text = "Time: %d" % int(GameState.survival_time)
	var tk = hud_layer.get_node("TicketLbl")
	tk.text = "Tickets: %d" % GameState.aladin_tickets
	# hunter hp
	# show in hud maybe
	# sheet visibility
	sheet_layer.visible = sheet_open

func _input(event):
	if event is InputEventScreenTouch:
		if event.pressed:
			# joystick?
			if event.position.distance_to(joy_center) < joy_radius + 20:
				joy_touch = event.index
			else:
				# if tap on a room slot? handle selection
				_try_select_slot(event.position)
				# pan
				pan_touch = event.index
				pan_last = event.position
		else:
			if event.index == joy_touch:
				joy_touch = -1
				joy_vec = Vector2.ZERO
				_update_knob()
			if event.index == pan_touch:
				pan_touch = -1
	if event is InputEventScreenDrag:
		if event.index == joy_touch:
			var v = event.position - joy_center
			if v.length() > joy_radius:
				v = v.normalized() * joy_radius
			joy_vec = v / joy_radius
			_update_knob_pos(event.position)
		elif event.index == pan_touch:
			var delta = (pan_last - event.position) / cam.zoom.x
			cam.position += delta
			pan_last = event.position
	# mouse fallback for editor
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if event.position.distance_to(joy_center) < joy_radius + 20:
					joy_touch = 999
				else:
					_try_select_slot(event.position)
					pan_touch = 999
					pan_last = event.position
			else:
				joy_touch = -1
				joy_vec = Vector2.ZERO
				pan_touch = -1
				_update_knob()
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if joy_touch == 999 and Input.get_mouse_button_mask() & MOUSE_BUTTON_MASK_LEFT:
			var v = event.position - joy_center
			if v.length() > joy_radius: v = v.normalized()*joy_radius
			joy_vec = v/joy_radius
			_update_knob_pos(event.position)
		elif pan_touch == 999:
			var delta = (pan_last - event.position)/cam.zoom.x
			cam.position += delta
			pan_last = event.position

func _update_knob():
	var knob = touch_layer.get_node("Knob")
	knob.position = joy_center - Vector2(20,20)

func _update_knob_pos(pos: Vector2):
	var knob = touch_layer.get_node("Knob")
	var v = pos - joy_center
	if v.length() > joy_radius: v = v.normalized()*joy_radius
	knob.position = joy_center + v - Vector2(20,20)

func _try_select_slot(screen_pos: Vector2):
	# convert screen to world
	var world_pos = (screen_pos - Vector2(720,1280)*0.5)/cam.zoom + cam.position
	# find room
	var ri = _room_at(world_pos)
	if ri < 0: 
		# maybe open door upgrade? close sheet
		_close_sheet()
		return
	var room = GameState.rooms[ri]
	# only own room
	var me = _local_survivor()
	if me == null or room["owner"] != me["id"]:
		_close_sheet()
		return
	selected_room = ri
	# find slot
	var node = room_nodes[ri]
	var local = world_pos - node.position
	var grid = node.get_node("Slots")
	var slot_idx = -1
	for i in range(8):
		var sx = (i % 4)*50
		var sy = int(i/4)*50
		var rect = Rect2(sx, sy, 44, 44)
		if rect.has_point(local - grid.position):
			slot_idx = i
			break
	if slot_idx >= 0:
		selected_slot = slot_idx
		sheet_open = true
		_refresh_sheet_content()
	else:
		# tap on door/bed? repair/upgrade door
		# if tap near door, upgrade door
		_close_sheet()

func _close_sheet():
	sheet_open = false
	selected_slot = -1

func _show_menu():
	menu_layer.visible = true
