extends Node3D
## Wires the player, boss and HUD together and handles win / lose / restart.

@onready var player: Player = $Player
@onready var boss: Boss = $Boss
@onready var hud: Hud = $HUD

var _game_over := false

## Background music. It starts at 20% (the "Music" bus in
## default_bus_layout.tres); the settings menu can change it.
const BGM_PATH := "res://assets/audio/bgm_battle.ogg"


func _ready() -> void:
	player.health_changed.connect(hud.set_player_health)
	player.sync_changed.connect(hud.set_sync)
	player.ammo_changed.connect(hud.set_ammo)
	player.power_changed.connect(hud.set_power)
	player.berserk_changed.connect(hud.set_berserk)
	player.berserk_denied.connect(hud.deny_berserk)
	player.weapon_mode_changed.connect(hud.set_weapon_mode)
	player.status_message.connect(hud.show_message)
	player.died.connect(_on_player_died)

	boss.health_changed.connect(hud.set_boss_health)
	boss.barrier_changed.connect(hud.set_boss_barrier)
	boss.status_message.connect(hud.show_message)
	boss.died.connect(_on_boss_died)

	player.emit_all_stats()
	boss.emit_all_stats()
	hud.show_message("Break the barrier, then strike the core")
	_start_bgm()


## Loops the battle music from the start of each match.
func _start_bgm() -> void:
	var stream := load(BGM_PATH) as AudioStreamOggVorbis
	if stream == null:
		return
	stream.loop = true
	var bgm := AudioStreamPlayer.new()
	bgm.name = "BGM"
	bgm.stream = stream
	bgm.bus = &"Music"
	bgm.process_mode = Node.PROCESS_MODE_ALWAYS  # keeps playing in the settings menu
	add_child(bgm)
	bgm.play()


func _unhandled_input(event: InputEvent) -> void:
	if _game_over and event.is_action_pressed("restart"):
		get_tree().reload_current_scene()


func _on_player_died(reason: String) -> void:
	if _game_over:
		return
	_game_over = true
	hud.show_end_screen("MISSION FAILED", reason, false)


func _on_boss_died() -> void:
	if _game_over:
		return
	_game_over = true
	player.set_physics_process(false)
	hud.show_end_screen("TARGET ELIMINATED", "The city is safe... for now.", true)
