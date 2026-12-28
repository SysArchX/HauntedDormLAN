extends Node

# Global game state and constants.
const VIEW_W := 720
const VIEW_H := 1280
const ROOM_COUNT := 6
const SURVIVOR_COUNT := 6
const PREP_TIME := 30.0

enum State { MENU, LOBBY, PREP, PLAY, GAMEOVER }
var state: State = State.MENU

var is_host := false
var local_id := 1
var players: Dictionary = {} # id -> {name, is_bot, room}
var hunter_id := -1

var gold := 0.0
var energy := 0.0

var rooms: Array = [] # list of Room data dicts

var hunter_level := 1
var hunter_hp := 100.0
var hunter_max_hp := 100.0

var aladin_tickets := 1
var aladin_timer := 0.0
var aladin_max := 4

var survival_time := 0.0

signal state_changed(s)
signal gold_changed(v)
signal energy_changed(v)
signal hunter_changed()

func reset_match():
	gold = 0.0
	energy = 0.0
	hunter_level = 1
	hunter_hp = 100.0
	hunter_max_hp = 100.0
	aladin_tickets = 1
	aladin_timer = 0.0
	survival_time = 0.0
	rooms.clear()
	players.clear()
	for i in range(ROOM_COUNT):
		rooms.append({
			"id": i,
			"owner": -1,
			"door_level": 1,
			"door_hp": 100.0,
			"door_max_hp": 100.0,
			"bed_level": 0,
			"consoles": 0,
			"slots": [], # 4x? grid slots
			"shock_cd": 0.0,
			"shield_cd": 0.0,
			"shield_timer": 0.0,
			"repair_timer": 0.0,
			"repair_cd": 0.0,
		})
	for r in rooms:
		for s in range(8):
			r["slots"].append({"type": "empty", "level": 0})
	state = State.PREP
	state_changed.emit(state)

func set_state(s: State):
	state = s
	state_changed.emit(s)
