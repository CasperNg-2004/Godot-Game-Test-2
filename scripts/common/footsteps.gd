class_name Footsteps
extends Node3D
## Plays a footstep sound each time a foot touches down in a walk/run clip.
## Add as a child of a character (player or boss) and set the foot bone names.
## A step is detected from the foot bone's height: when a lifted foot comes
## back down near its lowest point, that is a contact. So steps follow the
## animation (and its speed) with no hand-made timings.
## Steps only play while the character is on the floor and its AnimationPlayer
## is playing one of `locomotion_clips` (so: not idle, dodging, attacking, dead).

const StompSfx := preload("res://assets/audio/giant-stomp.mp3")
## giant-stomp.mp3 holds four stomps; each starts at one of these times.
const STOMP_STARTS: Array[float] = [0.10, 2.15, 4.15, 6.20]
const STOMP_LENGTH := 1.3

## Substrings of the left/right foot bone names (first matching bone is used).
@export var left_foot := "LeftFoot"
@export var right_foot := "RightFoot"
@export var locomotion_clips: Array[String] = ["walk", "sprint"]
@export var volume_db := 0.0
@export var pitch_min := 0.9
@export var pitch_max := 1.1

var steps_played := 0  # for tests

var _body: CharacterBody3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _feet: Array[int] = []
var _lo: Array[float] = [0.0, 0.0]
var _hi: Array[float] = [0.0, 0.0]
var _lifted: Array[bool] = [false, false]
var _primed := false
var _players: Array[AudioStreamPlayer3D] = []
var _stop_at: Array[float] = [0.0, 0.0]
var _next_player := 0


func _ready() -> void:
	_body = get_parent() as CharacterBody3D
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.stream = StompSfx
		p.bus = &"SFX"
		p.volume_db = volume_db
		p.unit_size = 40.0
		p.max_distance = 600.0
		add_child(p)
		_players.append(p)
	_setup.call_deferred()


func _setup() -> void:
	var skels := get_parent().find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	_skeleton = skels[0]
	for needle in [left_foot, right_foot]:
		for i in _skeleton.get_bone_count():
			if needle in _skeleton.get_bone_name(i):
				_feet.append(i)
				break
	if _feet.size() != 2:
		push_warning("Footsteps: foot bones not found on %s" % get_parent().name)
		_feet.clear()


func _physics_process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for i in _players.size():
		if _players[i].playing and now >= _stop_at[i]:
			_players[i].stop()
	if _feet.is_empty():
		return
	if _anim == null:
		var a = get_parent().get("_anim")
		_anim = a as AnimationPlayer
		if _anim == null:
			return
	var active := _body != null and _body.is_on_floor() and _anim.is_playing() \
		and String(_anim.current_animation) in locomotion_clips
	if not active:
		_primed = false
		return
	for f in 2:
		var y := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_feet[f])).origin.y
		if not _primed:
			_lo[f] = y
			_hi[f] = y
			_lifted[f] = false
			continue
		# Track the foot's low and high points; let them drift slowly so they
		# follow clip changes (walk -> run) and slopes.
		var r := maxf(_hi[f] - _lo[f], 0.01)
		_lo[f] = minf(y, _lo[f] + r * 0.3 * delta)
		_hi[f] = maxf(y, _hi[f] - r * 0.3 * delta)
		r = _hi[f] - _lo[f]
		if r < 0.2:
			continue  # foot barely moves: no real steps yet
		if _lifted[f] and y < _lo[f] + r * 0.2:
			_lifted[f] = false
			_step(_skeleton.global_transform * _skeleton.get_bone_global_pose(_feet[f]).origin)
		elif not _lifted[f] and y > _lo[f] + r * 0.5:
			_lifted[f] = true
	_primed = true


func _step(pos: Vector3) -> void:
	var p := _players[_next_player]
	_stop_at[_next_player] = Time.get_ticks_msec() / 1000.0 + STOMP_LENGTH
	_next_player = (_next_player + 1) % _players.size()
	p.global_position = pos
	p.pitch_scale = randf_range(pitch_min, pitch_max)
	p.play(STOMP_STARTS[randi() % STOMP_STARTS.size()])
	steps_played += 1
