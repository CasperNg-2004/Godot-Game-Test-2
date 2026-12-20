class_name Player
extends CharacterBody3D
## The player's giant bio-mech.
## Handles: third-person camera, movement, jump, dash, block, two weapon modes
## (progressive knife melee combo / rifle with limited ammo), the power cable /
## internal battery, the rage meter and berserk mode. All tuning values are
## exported so they can be changed in the Inspector without touching code.
##
## Controls: LMB attack (current weapon), RMB switch knife/rifle, Space jump,
## Shift dash, E block (hold), Q berserk (rage full), F cable, R reload.

signal health_changed(current: float, maximum: float)
signal sync_changed(current: float, maximum: float, berserk_ready: bool)
signal ammo_changed(in_mag: int, reserve: int, reloading: bool)
signal power_changed(plugged: bool, battery: float, battery_max: float)
signal berserk_changed(active: bool)
## Q pressed while the rage meter is not full.
signal berserk_denied
signal weapon_mode_changed(mode_name: String)
signal status_message(text: String)
signal died(reason: String)

enum State { FREE, ATTACK, DODGE, SCREAM, DEAD }
enum WeaponMode { KNIFE, RIFLE }

## Timings (seconds) and forward lunge speed for each melee attack.
const ATTACKS := {
	"light": {"windup": 0.12, "active": 0.14, "recovery": 0.22, "lunge": 8.0},
	"heavy": {"windup": 0.45, "active": 0.18, "recovery": 0.5, "lunge": 16.0},
}

@export_group("Health")
@export var max_health := 100.0

@export_group("Movement")
@export var move_speed := 14.0
@export var turn_speed := 10.0
@export var gravity := 40.0
@export var dodge_speed := 42.0
@export var dodge_time := 0.25
@export var dodge_cooldown := 0.6
## Upward speed when jumping. With gravity 40 this is about 4 m high, 0.9 s.
@export var jump_velocity := 18.0

@export_group("Block")
## Damage multiplier when a hit lands on your raised guard (0.2 = 80% blocked).
@export var block_damage_mult := 0.2
@export var block_move_mult := 0.4

@export_group("Melee (progressive knife)")
@export var light_damage := 10.0
@export var heavy_damage := 30.0
## Seconds after a knife swing in which the next click continues the combo
## (slash, slash, heavy finisher).
@export var combo_window := 0.5

@export_group("Rifle")
@export var rifle_damage := 12.0
@export var mag_size := 8
@export var reserve_ammo := 32
@export var reload_time := 1.5
@export var fire_interval := 0.25
@export var rifle_range := 400.0
## Speed of the visible bullet (m/s). Damage lands when it arrives.
@export var bullet_speed := 250.0

@export_group("Power")
## Seconds of internal battery when the cable is unplugged (5 minutes).
@export var battery_max := 300.0
## Battery seconds recovered per second while plugged in.
@export var battery_recharge_rate := 10.0
## Moving further than this from the pylon pulls the cable out.
@export var cable_length := 45.0
## How close you must be to a pylon to plug in.
@export var pylon_reach := 10.0

@export_group("Rage & Berserk")
## The rage meter (code still calls it "sync"). Fills as you deal and take
## damage; when full, Q screams and then starts berserk.
@export var sync_max := 100.0
## Rage per point of damage dealt (+1 per 10 damage).
@export var sync_per_damage_dealt := 0.1
## Rage per point of damage taken (+1 per 2 damage).
@export var sync_per_damage_taken := 0.5
@export var berserk_duration := 10.0
@export var berserk_damage_mult := 1.5
@export var berserk_speed_mult := 1.5
## Length of the scream before berserk starts. You cannot act, but cannot be
## hurt either, while screaming.
@export var scream_time := 2.0

@export_group("Camera")
@export var mouse_sensitivity := 0.003
@export var camera_height := 8.0

@export_group("Model")
## Maps the game's animation names to the clip names inside your imported
## model. Change the right-hand values to match your clips. An empty value
## means "no clip yet": the current animation keeps playing.
## Clips come from assets/animations/eva01_animations.tres (made by
## tools/bake_eva_animations.gd).
@export var animation_names := {
	"idle": "idle", "run": "sprint", "walk": "walk", "dodge": "", "block": "block",
	"attack_light": "punch", "attack_heavy": "punch",
	"fire": "fire", "hit": "hit", "death": "", "jump": "jump", "scream": "scream",
}
## How long the hit flinch plays (seconds).
@export var hit_anim_time := 1.2
## The right-hand bone the rifle is attached to.
@export var rifle_hand_bone := "Hand.R_011"
@export var rifle_hand_bone_end := "Hand.R_end_022"
## Playback speed of the run clip. Raise it if the feet look like they slide.
@export var run_anim_speed := 1.0

var health := 0.0
var sync_value := 0.0
var battery := 0.0
var ammo_in_mag := 0
var ammo_reserve := 0
var state := State.FREE
var is_blocking := false
var berserk_time := 0.0
var plugged_pylon: PowerPylon = null
var weapon_mode := WeaponMode.RIFLE
var is_jumping := false

var _air_time := 0.0
var _combo_step := 0
var _combo_timer := 0.0
var _scream_timer := 0.0
var _knife: Node3D
var _berserk_overlay: StandardMaterial3D

var _dodge_timer := 0.0
var _dodge_cooldown_timer := 0.0
var _dodge_dir := Vector3.ZERO
var _attack_name := ""
var _attack_timer := 0.0
var _attack_hits: Array[Node] = []
var _fire_timer := 0.0
var _reload_timer := 0.0
var _knockback := Vector3.ZERO
var _yaw := 0.0
var _pitch := -0.25
var _anim: AnimationPlayer
## While > 0, a one-off clip (fire, hit) plays and locomotion clips wait.
var _action_anim_timer := 0.0
var _muzzle_flash: OmniLight3D
var _cable_mesh := ImmediateMesh.new()
var _cable_material := StandardMaterial3D.new()
var _tracer_material := StandardMaterial3D.new()

@onready var model: Node3D = $Model
@onready var melee_hitbox: Area3D = $MeleeHitbox
@onready var slash_fx: MeshInstance3D = $MeleeHitbox/SlashFX
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var muzzle: Marker3D = $Model/Rifle/Muzzle
@onready var rifle: Node3D = $Model/Rifle
@onready var cable_attach: Marker3D = $CableAttach
@onready var cable_line: MeshInstance3D = $CableLine
@onready var berserk_light: OmniLight3D = $BerserkLight


func _ready() -> void:
	add_to_group("player")
	health = max_health
	battery = battery_max
	ammo_in_mag = mag_size
	ammo_reserve = reserve_ammo
	_yaw = rotation.y
	spring_arm.add_excluded_object(get_rid())
	slash_fx.visible = false
	berserk_light.visible = false

	_cable_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cable_material.albedo_color = Color(0.05, 0.05, 0.05)
	cable_line.mesh = _cable_mesh
	cable_line.material_override = _cable_material

	_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_material.albedo_color = Color(1.0, 0.85, 0.4)

	_anim = AnimHelper.find_animation_player(model)
	_mount_rifle()
	_build_knife()
	_berserk_overlay = StandardMaterial3D.new()
	_berserk_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_berserk_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_berserk_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_berserk_overlay.albedo_color = Color(1.0, 0.08, 0.02, 0.35)
	_set_weapon_mode(WeaponMode.RIFLE, false)
	_muzzle_flash = OmniLight3D.new()
	_muzzle_flash.light_color = Color(1.0, 0.75, 0.35)
	_muzzle_flash.light_energy = 8.0
	_muzzle_flash.omni_range = 10.0
	_muzzle_flash.visible = false
	muzzle.add_child(_muzzle_flash)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Start the fight plugged into the nearest pylon (pylons are ready by then).
	_plug_into_nearest.call_deferred(true)


## Called by the main scene after it has connected to our signals.
func emit_all_stats() -> void:
	health_changed.emit(health, max_health)
	sync_changed.emit(sync_value, sync_max, false)
	ammo_changed.emit(ammo_in_mag, ammo_reserve, false)
	power_changed.emit(plugged_pylon != null, battery, battery_max)
	berserk_changed.emit(false)
	weapon_mode_changed.emit(_weapon_mode_name())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - motion.relative.y * mouse_sensitivity, -1.2, 0.6)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	_update_camera()
	if state == State.DEAD:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= gravity * delta
		move_and_slide()
		return
	_update_timers(delta)
	_action_anim_timer = maxf(0.0, _action_anim_timer - delta)
	_update_power(delta)
	_update_berserk(delta)
	_handle_actions()
	_update_movement(delta)
	_update_animation()


func _process(_delta: float) -> void:
	_update_cable_visual()


# ---------------------------------------------------------------- camera ---

func _update_camera() -> void:
	camera_pivot.global_position = global_position + Vector3(0.0, camera_height, 0.0)
	camera_pivot.global_rotation = Vector3(_pitch, _yaw, 0.0)


# ------------------------------------------------------------- movement ---

func _update_movement(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)).normalized()
	var horizontal := Vector3.ZERO

	match state:
		State.DODGE:
			horizontal = _dodge_dir * dodge_speed
		State.SCREAM:
			horizontal = Vector3.ZERO
		State.ATTACK:
			var a: Dictionary = ATTACKS[_attack_name]
			var windup: float = a["windup"]
			var active: float = a["active"]
			if _attack_timer >= windup * 0.5 and _attack_timer < windup + active:
				horizontal = -global_transform.basis.z * float(a["lunge"])
		_:
			var speed := move_speed * _speed_mult()
			if is_blocking:
				speed *= block_move_mult
			horizontal = dir * speed
			var target_yaw := rotation.y
			if is_blocking or _fire_timer > 0.0:
				target_yaw = _yaw
			elif dir.length() > 0.1:
				target_yaw = atan2(-dir.x, -dir.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))

	_knockback = _knockback.move_toward(Vector3.ZERO, 60.0 * delta)
	velocity.x = horizontal.x + _knockback.x
	velocity.z = horizontal.z + _knockback.z
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -1.0
	velocity.y -= gravity * delta
	move_and_slide()
	if is_jumping:
		_air_time += delta
		if _air_time > 0.15 and is_on_floor():
			is_jumping = false


func apply_knockback(impulse: Vector3) -> void:
	_knockback = Vector3(impulse.x, 0.0, impulse.z)
	velocity.y = maxf(velocity.y, impulse.y)


# --------------------------------------------------------------- actions ---

func _handle_actions() -> void:
	is_blocking = state == State.FREE and not is_jumping and Input.is_action_pressed("block")

	var can_cancel := state == State.FREE or (state == State.ATTACK and _in_recovery())
	if Input.is_action_just_pressed("dodge") and can_cancel and _dodge_cooldown_timer <= 0.0:
		_start_dodge()
	elif state == State.FREE:
		if Input.is_action_just_pressed("jump") and is_on_floor() and not is_jumping and not is_blocking:
			_start_jump()
		elif Input.is_action_just_pressed("switch_weapon"):
			_set_weapon_mode(WeaponMode.RIFLE if weapon_mode == WeaponMode.KNIFE else WeaponMode.KNIFE)
		elif weapon_mode == WeaponMode.KNIFE and Input.is_action_just_pressed("attack"):
			_start_combo_attack()
		elif weapon_mode == WeaponMode.RIFLE and Input.is_action_pressed("attack") and not is_blocking:
			_try_fire()
	elif state == State.ATTACK and _in_recovery() and Input.is_action_just_pressed("attack"):
		_start_combo_attack()  # chain the next knife swing

	if Input.is_action_just_pressed("reload") and weapon_mode == WeaponMode.RIFLE:
		_start_reload()
	if Input.is_action_just_pressed("interact"):
		_toggle_cable()
	if Input.is_action_just_pressed("berserk"):
		_try_berserk()


func _update_timers(delta: float) -> void:
	_dodge_cooldown_timer = maxf(0.0, _dodge_cooldown_timer - delta)
	_fire_timer = maxf(0.0, _fire_timer - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)

	if state == State.SCREAM:
		_scream_timer -= delta
		if _scream_timer <= 0.0:
			state = State.FREE
			_start_berserk()

	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if state == State.DODGE:
		_dodge_timer -= delta
		if _dodge_timer <= 0.0:
			state = State.FREE

	if state == State.ATTACK:
		_attack_timer += delta * _speed_mult()
		var a: Dictionary = ATTACKS[_attack_name]
		var windup: float = a["windup"]
		var active: float = a["active"]
		var recovery: float = a["recovery"]
		var is_active := _attack_timer >= windup and _attack_timer < windup + active
		slash_fx.visible = is_active
		if is_active:
			_check_melee_hits()
		if _attack_timer >= windup + active + recovery:
			state = State.FREE
			slash_fx.visible = false
			_combo_timer = combo_window


func _in_recovery() -> bool:
	var a: Dictionary = ATTACKS[_attack_name]
	return _attack_timer >= float(a["windup"]) + float(a["active"])


func _start_dodge() -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)).normalized()
	if dir.length() < 0.1:
		dir = global_transform.basis.z  # no input: hop backwards
	_dodge_dir = dir
	_dodge_timer = dodge_time
	_dodge_cooldown_timer = dodge_cooldown + dodge_time
	state = State.DODGE
	slash_fx.visible = false
	AnimHelper.play(_anim, animation_names, "dodge", 0.05)


## Knife combo: slash, slash, heavy finisher. Clicking again within
## combo_window (or during a swing's recovery) continues the chain.
func _start_combo_attack() -> void:
	var chaining := state == State.ATTACK or _combo_timer > 0.0
	_combo_step = (_combo_step + 1) % 3 if chaining else 0
	_combo_timer = 0.0
	_start_attack("heavy" if _combo_step == 2 else "light")


func _start_jump() -> void:
	velocity.y = jump_velocity
	is_jumping = true
	_air_time = 0.0
	# Fit the jump clip to the time in the air.
	var air := 2.0 * jump_velocity / maxf(gravity, 0.1)
	AnimHelper.play(_anim, animation_names, "jump", 0.08, air)


func _weapon_mode_name() -> String:
	return "KNIFE" if weapon_mode == WeaponMode.KNIFE else "RIFLE"


func _set_weapon_mode(mode: WeaponMode, announce := true) -> void:
	weapon_mode = mode
	rifle.visible = mode == WeaponMode.RIFLE
	if _knife:
		_knife.visible = mode == WeaponMode.KNIFE
	if mode == WeaponMode.KNIFE:
		_reload_timer = 0.0  # switching away cancels a reload
		ammo_changed.emit(ammo_in_mag, ammo_reserve, false)
	weapon_mode_changed.emit(_weapon_mode_name())
	if announce:
		status_message.emit("Progressive knife" if mode == WeaponMode.KNIFE else "Rifle")


## Builds a simple progressive knife (no model supplied): a dark grip and a
## long blade with a glowing orange edge. It sits in the right hand like the
## rifle and is shown only in knife mode.
func _build_knife() -> void:
	_knife = Node3D.new()
	_knife.name = "ProgressiveKnife"
	var grip_mat := StandardMaterial3D.new()
	grip_mat.albedo_color = Color(0.12, 0.12, 0.14)
	var blade_mat := StandardMaterial3D.new()
	blade_mat.albedo_color = Color(0.75, 0.77, 0.8)
	blade_mat.metallic = 0.9
	blade_mat.roughness = 0.2
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color(1.0, 0.45, 0.1)
	edge_mat.emission_enabled = true
	edge_mat.emission = Color(1.0, 0.35, 0.05)
	edge_mat.emission_energy_multiplier = 3.0
	var grip := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.28, 0.32, 0.9)
	gm.material = grip_mat
	grip.mesh = gm
	_knife.add_child(grip)
	var blade := MeshInstance3D.new()
	var bm := PrismMesh.new()  # pointed tip
	bm.size = Vector3(0.45, 2.4, 0.08)
	bm.material = blade_mat
	blade.mesh = bm
	blade.rotation.x = -PI / 2.0  # tip forward (-Z)
	blade.position = Vector3(0.0, 0.0, -1.65)
	_knife.add_child(blade)
	var edge := MeshInstance3D.new()
	var em := BoxMesh.new()
	em.size = Vector3(0.06, 0.1, 2.0)
	em.material = edge_mat
	edge.mesh = em
	edge.position = Vector3(0.2, 0.0, -1.45)
	_knife.add_child(edge)
	# Same hand and grip as the rifle, so it follows every animation.
	rifle.get_parent().add_child(_knife)
	_knife.transform = rifle.transform


func _start_attack(attack_name: String) -> void:
	state = State.ATTACK
	_attack_name = attack_name
	_attack_timer = 0.0
	_attack_hits.clear()
	rotation.y = _yaw  # swing where the camera is looking
	var a: Dictionary = ATTACKS[attack_name]
	var total := (float(a["windup"]) + float(a["active"]) + float(a["recovery"])) / _speed_mult()
	AnimHelper.play(_anim, animation_names, "attack_" + attack_name, 0.05, total)


## Damages every receiver inside the melee hitbox once per swing. If both the
## body and the core are inside, the zone with the higher multiplier wins.
func _check_melee_hits() -> void:
	var base := light_damage if _attack_name == "light" else heavy_damage
	var best := {}
	for area in melee_hitbox.get_overlapping_areas():
		var hb := area as Hurtbox
		if hb == null or hb.receiver in _attack_hits:
			continue
		if not best.has(hb.receiver) or hb.damage_multiplier > (best[hb.receiver] as Hurtbox).damage_multiplier:
			best[hb.receiver] = hb
	for receiver: Node in best:
		_attack_hits.append(receiver)
		var dealt := (best[receiver] as Hurtbox).apply_hit(base * _damage_mult(), self)
		_gain_sync(dealt * sync_per_damage_dealt)


func _try_fire() -> void:
	if _reload_timer > 0.0 or _fire_timer > 0.0:
		return
	if ammo_in_mag <= 0:
		if ammo_reserve > 0:
			_start_reload()
		else:
			status_message.emit("Out of ammo")
			_fire_timer = 0.5
		return
	ammo_in_mag -= 1
	_fire_timer = fire_interval
	rotation.y = _yaw
	if state == State.FREE and not is_blocking:
		AnimHelper.play(_anim, animation_names, "fire", 0.08)
		_action_anim_timer = fire_interval + 0.35

	# Shoot along the camera's centre line so the crosshair is accurate.
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * rifle_range
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 8, [get_rid()])
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point := to
	if not hit.is_empty():
		end_point = hit["position"]
	var collider: Object = null if hit.is_empty() else hit["collider"]
	var damage := rifle_damage * _damage_mult()
	_flash_muzzle()
	_spawn_bullet(muzzle.global_position, end_point, collider, damage)
	ammo_changed.emit(ammo_in_mag, ammo_reserve, false)


## The aim is decided when the trigger is pulled (camera ray). A glowing round
## then flies from the muzzle to that point and deals damage on arrival.
func _spawn_bullet(from: Vector3, to: Vector3, collider: Object, damage: float) -> void:
	var length := from.distance_to(to)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.25, 0.25, 2.5)
	var bullet := MeshInstance3D.new()
	bullet.mesh = mesh
	bullet.material_override = _tracer_material
	bullet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(bullet)
	var up := Vector3.UP if absf((to - from).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	bullet.look_at_from_position(from, to, up)
	var tween := bullet.create_tween()
	tween.tween_property(bullet, "global_position", to, maxf(length / bullet_speed, 0.01))
	tween.tween_callback(func() -> void:
		bullet.queue_free()
		_bullet_arrived(collider, damage))


func _bullet_arrived(collider: Object, damage: float) -> void:
	if collider == null or not is_instance_valid(collider):
		return
	var dealt := 0.0
	if collider is Hurtbox:
		dealt = (collider as Hurtbox).apply_hit(damage, self)
	elif collider.has_method("receive_hit"):  # e.g. a building's body
		dealt = collider.receive_hit(damage, 1.0, self)
	_gain_sync(dealt * sync_per_damage_dealt)


func _flash_muzzle() -> void:
	_muzzle_flash.visible = true
	get_tree().create_timer(0.05).timeout.connect(func() -> void: _muzzle_flash.visible = false)


## Moves the rifle into the right hand so it follows the animations. Its
## offset is worked out from the middle of the "fire" clip, so the barrel
## points straight ahead while shooting.
func _mount_rifle() -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	if skel.find_bone(rifle_hand_bone) < 0:
		return
	var hand := skel.find_bone(rifle_hand_bone)
	var hand_end := skel.find_bone(rifle_hand_bone_end)
	if _anim and _anim.has_animation(animation_names.get("fire", "")):
		var clip: String = animation_names["fire"]
		_anim.play(clip)
		_anim.seek(_anim.get_animation(clip).length * 0.5, true)
	var hand_xf := skel.global_transform * skel.get_bone_global_pose(hand)
	var grip := hand_xf.origin
	if hand_end >= 0:
		grip = (grip + (skel.global_transform * skel.get_bone_global_pose(hand_end)).origin) * 0.5
	var want := Transform3D(global_transform.basis.orthonormalized(), grip)
	var attach := BoneAttachment3D.new()
	attach.name = "RifleHand"
	skel.add_child(attach)
	attach.bone_name = rifle_hand_bone
	attach.global_transform = hand_xf
	rifle.reparent(attach, false)
	rifle.transform = (hand_xf.orthonormalized().affine_inverse() * want)
	# Undo the parent's scale so the rifle keeps its own size.
	rifle.scale = Vector3.ONE / hand_xf.basis.get_scale()
	if _anim:
		_anim.play(animation_names.get("idle", "idle"))


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.15, 0.15, length)
	var tracer := MeshInstance3D.new()
	tracer.mesh = mesh
	tracer.material_override = _tracer_material
	get_tree().current_scene.add_child(tracer)
	var mid := (from + to) * 0.5
	var up := Vector3.UP if absf((to - from).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	tracer.look_at_from_position(mid, to, up)
	get_tree().create_timer(0.05).timeout.connect(tracer.queue_free)


func _start_reload() -> void:
	if _reload_timer > 0.0 or ammo_in_mag >= mag_size or ammo_reserve <= 0:
		return
	_reload_timer = reload_time
	ammo_changed.emit(ammo_in_mag, ammo_reserve, true)


func _finish_reload() -> void:
	var taken := mini(mag_size - ammo_in_mag, ammo_reserve)
	ammo_in_mag += taken
	ammo_reserve -= taken
	ammo_changed.emit(ammo_in_mag, ammo_reserve, false)


# ----------------------------------------------------------------- power ---

func _update_power(delta: float) -> void:
	if plugged_pylon:
		var dist := global_position.distance_to(plugged_pylon.socket_position())
		if dist > cable_length:
			unplug("Cable pulled out - running on internal battery!")
		else:
			battery = minf(battery_max, battery + battery_recharge_rate * delta)
	elif berserk_time <= 0.0:  # berserk ignores the battery
		battery -= delta
		if battery <= 0.0:
			battery = 0.0
			_die("Internal battery depleted")
	power_changed.emit(plugged_pylon != null, battery, battery_max)


func _toggle_cable() -> void:
	if plugged_pylon:
		unplug("Cable ejected - running on internal battery!")
	elif not _plug_into_nearest(false):
		status_message.emit("No power pylon in reach")


func _plug_into_nearest(ignore_reach: bool) -> bool:
	var best: PowerPylon = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("power_pylon"):
		var pylon := node as PowerPylon
		if pylon == null:
			continue
		var d := Vector2(global_position.x - pylon.global_position.x, global_position.z - pylon.global_position.z).length()
		if d < best_dist:
			best_dist = d
			best = pylon
	if best == null or (not ignore_reach and best_dist > pylon_reach):
		return false
	plugged_pylon = best
	best.set_in_use(true)
	if not ignore_reach:
		status_message.emit("External power connected")
	power_changed.emit(true, battery, battery_max)
	return true


## Disconnects the cable. Called by the boss when an attack severs it.
func unplug(message: String) -> void:
	if plugged_pylon == null:
		return
	plugged_pylon.set_in_use(false)
	plugged_pylon = null
	status_message.emit(message)
	power_changed.emit(false, battery, battery_max)


func _update_cable_visual() -> void:
	_cable_mesh.clear_surfaces()
	if plugged_pylon == null:
		return
	var a := plugged_pylon.socket_position()
	var b := cable_attach.global_position
	# Draw a sagging cable as a few line segments.
	_cable_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var segments := 12
	for i in segments + 1:
		var t := float(i) / segments
		var p := a.lerp(b, t)
		p.y -= sin(t * PI) * minf(6.0, a.distance_to(b) * 0.15)
		p.y = maxf(p.y, 0.1)
		_cable_mesh.surface_add_vertex(p)
	_cable_mesh.surface_end()


# -------------------------------------------------------- sync / berserk ---

func _gain_sync(amount: float) -> void:
	if berserk_time > 0.0 or amount <= 0.0 or state == State.DEAD:
		return
	var was_full := sync_value >= sync_max
	sync_value = minf(sync_max, sync_value + amount)
	var full := sync_value >= sync_max
	sync_changed.emit(sync_value, sync_max, full)
	if full and not was_full:
		status_message.emit("RAGE FULL - press Q to go berserk")


## Q: only works when the rage meter is full. Plays the scream (you can't act
## but can't be hurt), then berserk starts.
func _try_berserk() -> void:
	if berserk_time > 0.0 or state == State.SCREAM:
		return
	if sync_value < sync_max:
		berserk_denied.emit()
		return
	if state != State.FREE or is_jumping:
		return  # wait until you're on your feet and not mid-swing
	state = State.SCREAM
	_scream_timer = scream_time
	is_blocking = false
	slash_fx.visible = false
	_action_anim_timer = 0.0
	AnimHelper.play(_anim, animation_names, "scream", 0.1, scream_time)
	status_message.emit("RAAAGH!")


func _start_berserk() -> void:
	berserk_time = berserk_duration
	berserk_light.visible = true
	_set_berserk_glow(true)
	berserk_changed.emit(true)
	status_message.emit("BERSERK")


## Red glow over the whole Eva while berserk (an additive overlay material).
func _set_berserk_glow(on: bool) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.get_parent() == _knife or mi.get_parent() == rifle:
			continue
		(mi as MeshInstance3D).material_overlay = _berserk_overlay if on else null


func _update_berserk(delta: float) -> void:
	if berserk_time <= 0.0:
		return
	berserk_time -= delta
	sync_value = sync_max * maxf(0.0, berserk_time) / berserk_duration
	sync_changed.emit(sync_value, sync_max, false)
	if berserk_time <= 0.0:
		berserk_time = 0.0
		sync_value = 0.0
		berserk_light.visible = false
		_set_berserk_glow(false)
		berserk_changed.emit(false)
		status_message.emit("Berserk ended")


func _damage_mult() -> float:
	return berserk_damage_mult if berserk_time > 0.0 else 1.0


func _speed_mult() -> float:
	return berserk_speed_mult if berserk_time > 0.0 else 1.0


# ---------------------------------------------------------------- damage ---

func is_invulnerable() -> bool:
	return state == State.DODGE or state == State.SCREAM or state == State.DEAD


## Returns the damage actually taken (0 if dodged).
func take_damage(amount: float, source_position: Vector3) -> float:
	if is_invulnerable():
		return 0.0
	var dmg := amount
	if is_blocking:
		var to_source := source_position - global_position
		to_source.y = 0.0
		var forward := -global_transform.basis.z
		if to_source.length() < 0.01 or forward.dot(to_source.normalized()) > 0.2:
			dmg *= block_damage_mult
	health = maxf(0.0, health - dmg)
	health_changed.emit(health, max_health)
	_gain_sync(dmg * sync_per_damage_taken)
	if health <= 0.0:
		_die("Mech destroyed")
	else:
		if state == State.FREE and not is_blocking:
			AnimHelper.play(_anim, animation_names, "hit", 0.05, hit_anim_time)
			_action_anim_timer = hit_anim_time
	return dmg


func _die(reason: String) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	slash_fx.visible = false
	berserk_light.visible = false
	AnimHelper.play(_anim, animation_names, "death", 0.1)
	if not AnimHelper.has(_anim, animation_names, "death"):
		if _anim:
			_anim.pause()
		# Placeholder "death": tip the model over.
		create_tween().tween_property(model, "rotation:x", -PI / 2.0, 0.8)
	died.emit(reason)


func _update_animation() -> void:
	if state != State.FREE or is_jumping:
		return
	if is_blocking:
		_action_anim_timer = 0.0
		AnimHelper.play(_anim, animation_names, "block", 0.1)
		return
	if _action_anim_timer > 0.0:
		return
	var moving := Vector2(velocity.x, velocity.z).length() > 1.0
	if moving:
		AnimHelper.play(_anim, animation_names, "run")
		if _anim:
			_anim.speed_scale = run_anim_speed * _speed_mult()
		return
	else:
		AnimHelper.play(_anim, animation_names, "idle")
