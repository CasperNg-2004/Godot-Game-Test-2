class_name Boss
extends CharacterBody3D
## The boss. It is protected by a barrier that soaks all damage until it is
## broken. While the barrier is down the boss takes real damage, and hits on
## its glowing core deal extra damage. The barrier comes back after a while.
## The barrier's orange bubble is hidden (see barrier_visible).
##
## Attack patterns (picked by distance):
##  - Slam:   ground ring telegraph, area damage around the boss, severs the
##            player's power cable on hit.
##  - Beam:   red aim line tracks you, then locks and fires. Buildings block it
##            but take heavy damage, so cover does not last.
##  - Cross:  a red cross warning appears on the ground under the player,
##            then after 2 s a tall red cross of light erupts there. It
##            cannot be blocked: move out of the cross shape.
##  - Volley: a burst of slow homing orbs (only if volley_enabled).
##  - Punch:  close-range melee (Mutant Punch clip) when the player is within
##            punch_range. Hits in front of the boss at the clip's impact.
## Below 50% health it becomes enraged and attacks faster.

signal health_changed(current: float, maximum: float)
signal barrier_changed(current: float, maximum: float)
signal status_message(text: String)
signal died

enum State { CHASE, TELEGRAPH, ATTACK, RECOVER, STUNNED, DEAD }

const ProjectileScript := preload("res://scripts/boss/boss_projectile.gd")
const LaserExplosionSfx := preload("res://assets/audio/evangelion-laser-explosion.mp3")
const AtFieldImpactSfx := preload("res://assets/audio/at-field-impact.mp3")
const AtFieldTexture := preload("res://assets/textures/at-field.png")
## evangelion-laser-explosion.mp3 holds both sounds: the laser shot from
## 0.10 s to 0.78 s, then the explosion (heavy bass hit at 0.78 s) to the end.
const LASER_SFX_FROM := 0.10
const LASER_SFX_TO := 0.78
const EXPLOSION_SFX_FROM := 0.78

@export_group("Health")
@export var max_health := 1200.0
@export var barrier_max := 200.0
## Off: the barrier still protects the boss, but its orange bubble is hidden.
@export var barrier_visible := false
## Seconds the barrier stays down after it breaks.
@export var barrier_down_time := 8.0
## Seconds the boss is stunned when its barrier breaks.
@export var stun_time_on_break := 2.5

@export_group("Movement")
@export var move_speed := 6.0
@export var turn_speed := 2.5
@export var gravity := 40.0
@export var preferred_distance := 4.0

@export_group("Attacks")
@export var attack_cooldown_min := 3.5
@export var attack_cooldown_max := 6.0
## The boss prefers the slam when the player is closer than this.
@export var slam_trigger_range := 20.0
@export var slam_radius := 16.0
@export var slam_damage := 30.0
@export var slam_telegraph := 1.1
## Seconds into the Stomping clip when the foot lands (the shockwave fires then).
@export var stomp_impact_time := 0.7
@export var stomp_clip_length := 1.8
@export var beam_damage := 25.0
@export var beam_telegraph := 1.4
@export var beam_width := 2.5
@export var beam_length := 250.0
## Red cross attack (the most common ranged attack; the beam is now rarer).
@export var cross_damage := 30.0
## Warning time before the cross erupts (seconds). Not sped up by enrage.
@export var cross_telegraph := 2.0
## Length of each bar of the cross footprint, and its width (metres).
@export var cross_arm_length := 26.0
@export var cross_arm_width := 7.0
## Height of the cross of light (visual; it hits at any height below this).
@export var cross_height := 70.0
@export var cross_building_damage := 250.0
## Chance of each ranged attack when not punching / stomping. The rest is
## volley. With the volley off, these two share all ranged attacks in the same
## proportion (0.5 and 0.15 become about 77% cross, 23% beam).
@export_range(0.0, 1.0) var cross_chance := 0.5
@export_range(0.0, 1.0) var beam_chance := 0.15
## Off: the boss never fires its homing orbs.
@export var volley_enabled := false
@export var volley_count := 5
@export var volley_interval := 0.25
@export var projectile_damage := 10.0
@export var projectile_speed := 30.0
## Melee punch, used instead of the other attacks when the player is this close.
@export var punch_range := 6.5
@export var punch_damage := 20.0
## Seconds into the punch clip when the blow lands (clip is 1.1 s).
@export var punch_hit_time := 0.55
@export var punch_clip_length := 1.1
@export var punch_knockback := 18.0
## Damage the boss's attacks deal to buildings (they are far stronger
## against scenery than against the player's armor).
@export var slam_building_damage := 150.0
@export var beam_building_damage := 200.0
@export var projectile_building_damage := 40.0

@export_group("Attack tells")
## Extra wind-up before the punch clip starts: Sachiel's hands glow first.
## Punch warning total = punch_windup + punch_hit_time.
@export var punch_windup := 0.35
## Colour of the warning glow on the body, hands and beam charge.
@export var tell_color := Color(1.0, 0.3, 0.05)
## Strongest body glow (0-1) just before an attack lands.
@export var tell_glow_max := 0.55
## Beam aim line thickness (metres).
@export var beam_aim_width := 0.15

@export_group("Hit reactions")
## Sachiel leans back when your knife lands (radians).
@export var flinch_lean := 0.05
@export var flinch_lean_heavy := 0.12
## While walking, a hit makes it stop for this long.
@export var flinch_time := 0.25
## A knife finisher (3rd combo hit) during a wind-up interrupts the attack,
## but only while the barrier is down. Stagger length after that:
@export var finisher_stagger_time := 0.6
## Stagger after the player perfect-blocks its punch or stomp.
@export var parry_stagger_time := 1.2
## Perfect blocks only stagger it when the player is this close.
@export var parry_stagger_range := 18.0

@export_group("Enrage")
@export_range(0.0, 1.0) var enrage_threshold := 0.5
@export var enrage_speed_mult := 1.35

@export_group("Model")
## Maps the game's animation names to clip names inside your imported model.
@export var animation_names := {
	"idle": "idle", "walk": "walk", "slam": "idle", "beam": "idle",
	"volley": "idle", "punch": "punch", "stomp": "stomp", "stunned": "idle", "death": "",
}

var health := 0.0
var barrier := 0.0
var state := State.CHASE
var player: Player

var _timer := 0.0
var _cooldown := 4.0
var _attack := ""
var _barrier_down_timer := 0.0
var _beam_dir := Vector3.FORWARD
var _cross_warning: Node3D
var _cross_warn_material := StandardMaterial3D.new()
var _volley_left := 0
var _volley_timer := 0.0
var _enraged := false
var _anim: AnimationPlayer
var _barrier_material: StandardMaterial3D
var _barrier_base_alpha := 0.25
var _telegraph_material := StandardMaterial3D.new()
var _beam_material := StandardMaterial3D.new()
var _ring_mesh := CylinderMesh.new()
var _line_mesh := BoxMesh.new()
var _telegraph: MeshInstance3D
var _stomp_started := false
var _punch_started := false
var _flinch_timer := 0.0
var _lean_tween: Tween
var _pending_stagger := false
var _tell_overlay := StandardMaterial3D.new()
var _tell_on := false
var _fill_material := StandardMaterial3D.new()
var _telegraph_fill: MeshInstance3D
var _charge_material := StandardMaterial3D.new()
var _beam_charge: MeshInstance3D
var _hand_glows: Array[MeshInstance3D] = []
var _hand_bones: Array[int] = []
var _skeleton: Skeleton3D

@onready var model: Node3D = $Model
@onready var barrier_mesh: MeshInstance3D = $Barrier
@onready var core_hurtbox: Hurtbox = $CoreHurtbox
@onready var beam_origin: Marker3D = $BeamOrigin
@onready var projectile_spawn: Marker3D = $ProjectileSpawn


func _ready() -> void:
	health = max_health
	barrier = barrier_max
	barrier_mesh.visible = barrier_visible
	player = get_tree().get_first_node_in_group("player") as Player
	# The Sachiel model file brings its own AnimationPlayer (one "mixamo_com"
	# clip). Use the one that has our baked clips, not just the first found.
	for ap: AnimationPlayer in model.find_children("*", "AnimationPlayer", true, false):
		if AnimHelper.has(ap, animation_names, "walk"):
			_anim = ap
			break
	if _anim == null:
		_anim = AnimHelper.find_animation_player(model)

	_barrier_material = (barrier_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
	barrier_mesh.material_override = _barrier_material
	_barrier_base_alpha = _barrier_material.albedo_color.a

	_telegraph_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_telegraph_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_telegraph_material.albedo_color = Color(1.0, 0.1, 0.1, 0.35)
	_telegraph_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_material.albedo_color = Color(1.0, 0.85, 0.9)

	_ring_mesh.top_radius = slam_radius
	_ring_mesh.bottom_radius = slam_radius
	_ring_mesh.height = 0.2
	_ring_mesh.material = _telegraph_material
	_line_mesh.material = _telegraph_material

	_telegraph = MeshInstance3D.new()
	_telegraph.top_level = true
	_telegraph.visible = false
	add_child(_telegraph)
	_build_tells()


func emit_all_stats() -> void:
	health_changed.emit(health, max_health)
	barrier_changed.emit(barrier, barrier_max)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	velocity.x = 0.0
	velocity.z = 0.0
	if state == State.DEAD or player == null:
		move_and_slide()
		return

	var rate := enrage_speed_mult if _enraged else 1.0
	_update_barrier(delta)
	var to_player := player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	match state:
		State.CHASE:
			_face(to_player, delta)
			if _flinch_timer > 0.0:
				# Knocked off its stride by a hit: stand for a moment.
				_flinch_timer -= delta
				AnimHelper.play(_anim, animation_names, "idle", 0.05)
			elif dist > preferred_distance:
				var step := to_player.normalized() * move_speed * rate
				velocity.x = step.x
				velocity.z = step.z
				AnimHelper.play(_anim, animation_names, "walk")
			else:
				AnimHelper.play(_anim, animation_names, "idle")
			if player.state != Player.State.DEAD:
				_cooldown -= delta * rate
				if _cooldown <= 0.0:
					_choose_attack(dist)
		State.TELEGRAPH:
			# The cross keeps its full warning time even when enraged.
			_timer -= delta * (1.0 if _attack == "cross" else rate)
			_update_telegraph(to_player, delta)
			if _timer <= 0.0:
				_execute_attack()
		State.ATTACK:
			_face(to_player, delta)
			_volley_timer -= delta * rate
			if _volley_timer <= 0.0 and _volley_left > 0:
				_fire_projectile()
				_volley_left -= 1
				_volley_timer = volley_interval
			if _volley_left <= 0:
				_enter_recover(0.8)
		State.RECOVER, State.STUNNED:
			_timer -= delta
			if _timer <= 0.0:
				state = State.CHASE
				_cooldown = randf_range(attack_cooldown_min, attack_cooldown_max)

	move_and_slide()


func _face(direction: Vector3, delta: float) -> void:
	if direction.length() < 0.1:
		return
	var target := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, target, clampf(turn_speed * delta, 0.0, 1.0))


# --------------------------------------------------------------- attacks ---

func _choose_attack(dist: float) -> void:
	if dist <= punch_range:
		_attack = "punch"
	elif dist < slam_trigger_range and randf() < 0.7:
		_attack = "slam"
	else:
		var r := randf()
		if not volley_enabled:
			r *= cross_chance + beam_chance
		if r < cross_chance:
			_attack = "cross"
		elif r < cross_chance + beam_chance:
			_attack = "beam"
		else:
			_attack = "volley" if volley_enabled else "beam"

	state = State.TELEGRAPH
	match _attack:
		"slam":
			_timer = slam_telegraph
			_telegraph.mesh = _ring_mesh
			_telegraph.global_transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.15, 0.0))
			_telegraph.visible = true
			_stomp_started = false
		"beam":
			_timer = beam_telegraph
			_beam_dir = _aim_at_player()
			_line_mesh.size = Vector3(beam_aim_width, beam_aim_width, beam_length)
			_telegraph.mesh = _line_mesh
			_telegraph.visible = true
		"cross":
			_timer = cross_telegraph
			_telegraph.visible = false
			# Fixed on the ground where the player stands now, turned to face
			# the boss, so it can be dodged by moving out of the cross.
			var at := player.global_position
			at.y = global_position.y
			var yaw := atan2(at.x - global_position.x, at.z - global_position.z)
			_cross_warning.global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0.0, 0.2, 0.0))
			_cross_warning.scale = Vector3.ONE
			_cross_warning.visible = true
			status_message.emit("WARNING: cross pattern below you - MOVE!")
		"volley":
			_timer = 0.6
			_telegraph.visible = false
		"punch":
			# No ground marker: glowing hands, then the clip's own wind-up.
			_timer = punch_windup + punch_hit_time
			_telegraph.visible = false
			_punch_started = false
	# Stand still (idle) for the wind-up; the punch / stomp clips start later
	# in _update_telegraph so their blow lands when the wind-up ends.
	AnimHelper.play(_anim, animation_names, "idle")
	_set_tell(true)


func _update_telegraph(to_player: Vector3, delta: float) -> void:
	var rate := enrage_speed_mult if _enraged else 1.0
	var total := _telegraph_total()
	# 0 when the wind-up starts, 1 when the attack lands.
	var progress := clampf(1.0 - _timer / maxf(total, 0.01), 0.0, 1.0)
	var t := Time.get_ticks_msec() / 1000.0
	# Body glow builds up and pulses faster as the blow gets close.
	_tell_overlay.albedo_color.a = tell_glow_max * progress * (0.65 + 0.35 * absf(sin(t * (6.0 + 14.0 * progress))))
	match _attack:
		"slam":
			# Ring gets brighter and flashes faster; the inner disc grows to
			# the edge exactly when the shockwave hits.
			_telegraph_material.albedo_color = Color(1.0, 0.1, 0.05, 0.25 + 0.45 * progress * absf(sin(t * (8.0 + 22.0 * progress))))
			_telegraph_fill.visible = true
			_telegraph_fill.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(slam_radius * progress, 1.0, slam_radius * progress)), global_position + Vector3(0.0, 0.25, 0.0))
			# Start the Stomping clip so its foot lands as the wind-up ends.
			if not _stomp_started and _timer <= stomp_impact_time:
				_stomp_started = true
				AnimHelper.play(_anim, animation_names, "stomp", 0.1, stomp_clip_length / rate)
		"beam":
			# Track the player for most of the wind-up, then lock the aim.
			var locked := _timer <= beam_telegraph * 0.3
			if not locked:
				_face(to_player, delta)
				_beam_dir = _aim_at_player()
			var from := beam_origin.global_position
			_place_line(_telegraph, from, from + _beam_dir * beam_length)
			if locked:
				# Locked: the line turns white-hot and flickers - dodge now.
				_telegraph_material.albedo_color = Color(1.0, 0.9, 0.8, 0.6 + 0.4 * absf(sin(t * 40.0)))
			else:
				_telegraph_material.albedo_color = Color(1.0, 0.15, 0.1, 0.55)
			# Charge orb at the mouth grows until it fires.
			_beam_charge.visible = true
			_beam_charge.scale = Vector3.ONE * (0.3 + 2.2 * progress)
			_charge_material.albedo_color.a = 0.5 + 0.5 * progress
		"cross":
			_face(to_player, delta)
			# Red cross flashes faster and brighter as it is about to erupt.
			_cross_warn_material.albedo_color = Color(1.0, 0.05, 0.05, 0.3 + 0.6 * progress * absf(sin(t * (6.0 + 24.0 * progress))))
		"punch":
			_face(to_player, delta)
			for g in _hand_glows:
				g.visible = true
				g.scale = Vector3.ONE * (0.5 + 1.0 * progress)
			if not _punch_started and _timer <= punch_hit_time:
				_punch_started = true
				AnimHelper.play(_anim, animation_names, "punch", 0.1, punch_clip_length / rate)


func _telegraph_total() -> float:
	match _attack:
		"slam":
			return slam_telegraph
		"beam":
			return beam_telegraph
		"cross":
			return cross_telegraph
		"punch":
			return punch_windup + punch_hit_time
	return 0.6


func _execute_attack() -> void:
	_telegraph.visible = false
	_set_tell(false)
	_pending_stagger = false
	match _attack:
		"slam":
			_do_slam()
			# Rest of the Stomping clip (about 1.1 s) plays during recovery.
			_enter_recover(1.0)
		"beam":
			_do_beam()
			_enter_recover(1.2)
		"cross":
			_do_cross()
			_enter_recover(1.0)
		"punch":
			_do_punch()
			# Let the rest of the clip play out before moving again.
			_enter_recover(maxf(punch_clip_length - punch_hit_time, 0.0) + 0.2)
		"volley":
			state = State.ATTACK
			_volley_left = volley_count
			_volley_timer = 0.0
	# The player perfect-blocked this blow (set by parried()).
	if _pending_stagger:
		_pending_stagger = false
		_stagger(parry_stagger_time, 0.25)


func _enter_recover(seconds: float) -> void:
	state = State.RECOVER
	_timer = seconds


func _aim_at_player() -> Vector3:
	var target := player.global_position + Vector3(0.0, 4.5, 0.0)
	return (target - beam_origin.global_position).normalized()


func _do_slam() -> void:
	_spawn_shockwave()
	for node in get_tree().get_nodes_in_group("building"):
		var b := node as Building
		var d := Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length()
		if d <= slam_radius + maxf(b.size.x, b.size.z) * 0.5:
			b.receive_hit(slam_building_damage)
	var offset := player.global_position - global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	if flat.length() <= slam_radius and offset.y < 6.0:
		var dealt := player.take_damage(slam_damage, global_position, self)
		if dealt > 0.0:
			player.unplug("Cable severed by the shockwave!")
			player.apply_knockback(flat.normalized() * 30.0 + Vector3.UP * 8.0)


func _do_punch() -> void:
	var offset := player.global_position - global_position
	var flat := Vector3(offset.x, 0.0, offset.z)
	var forward := -global_transform.basis.z
	forward.y = 0.0
	# Only hits a player in front of the boss and still in reach.
	if flat.length() <= punch_range + 1.0 and offset.y < 6.0 and forward.normalized().dot(flat.normalized()) > 0.3:
		var dealt := player.take_damage(punch_damage, global_position, self)
		if dealt > 0.0:
			player.apply_knockback(flat.normalized() * punch_knockback + Vector3.UP * 4.0)


func _do_beam() -> void:
	var from := beam_origin.global_position
	var to := from + _beam_dir * beam_length
	# Buildings (world layer) block the beam, so they work as cover.
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		to = hit["position"]
		# The beam blasts the building it hits (it still stops there this shot).
		if hit["collider"].has_method("receive_hit"):
			hit["collider"].receive_hit(beam_building_damage)
	# Laser sound from the boss as it fires; explosion and flash where it hits.
	_play_sfx(LaserExplosionSfx, from, LASER_SFX_FROM, LASER_SFX_TO - LASER_SFX_FROM)
	_play_sfx(LaserExplosionSfx, to, EXPLOSION_SFX_FROM)
	_spawn_explosion_fx(to)
	var target := player.global_position + Vector3(0.0, 4.5, 0.0)
	var closest := Geometry3D.get_closest_point_to_segment(target, from, to)
	if closest.distance_to(target) <= beam_width + 1.6:
		player.take_damage(beam_damage, from, self)
	_spawn_beam_fx(from, to)


## Is a world position inside the cross footprint (plus `margin` metres)?
func _in_cross(xf: Transform3D, pos: Vector3, margin: float) -> bool:
	var local := xf.affine_inverse() * pos
	var half_l := cross_arm_length * 0.5 + margin
	var half_w := cross_arm_width * 0.5 + margin
	var ax := absf(local.x)
	var az := absf(local.z)
	return (ax <= half_w and az <= half_l) or (az <= half_w and ax <= half_l)


func _do_cross() -> void:
	var xf := _cross_warning.global_transform
	_cross_warning.visible = false
	var center := xf.origin
	_play_sfx(LaserExplosionSfx, center, EXPLOSION_SFX_FROM)
	_spawn_cross_fx(xf)
	for node in get_tree().get_nodes_in_group("building"):
		var b := node as Building
		if _in_cross(xf, b.global_position, maxf(b.size.x, b.size.z) * 0.5):
			b.receive_hit(cross_building_damage)
	var offset := player.global_position - center
	if offset.y < cross_height and _in_cross(xf, player.global_position, 1.5):
		# Unblockable: the AT Field and perfect block do not stop it.
		player.take_damage(cross_damage, center, self, true)
	else:
		player.add_shake(0.4)


## Tall cross of red light that shoots up from the ground, then fades.
func _spawn_cross_fx(xf: Transform3D) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Normal (not additive) blending so it stays red against the bright sky.
	mat.albedo_color = Color(1.0, 0.08, 0.06, 0.9)
	var root := Node3D.new()
	scene.add_child(root)
	root.global_transform = Transform3D(xf.basis, xf.origin - Vector3(0.0, 0.2, 0.0))
	var w := cross_arm_width * 0.6
	var pillar := BoxMesh.new()
	pillar.size = Vector3(w, cross_height, w)
	pillar.material = mat
	var p := MeshInstance3D.new()
	p.mesh = pillar
	p.position.y = cross_height * 0.5
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	var bar := BoxMesh.new()
	bar.size = Vector3(cross_height * 0.55, w, w)
	bar.material = mat
	var b := MeshInstance3D.new()
	b.mesh = bar
	b.position.y = cross_height * 0.72
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(b)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.15, 0.1)
	light.light_energy = 10.0
	light.omni_range = 60.0
	light.position.y = 10.0
	root.add_child(light)
	# Shoot up from the ground, hold briefly, then fade out.
	root.scale = Vector3(1.0, 0.01, 1.0)
	var tween := root.create_tween()
	tween.tween_property(root, "scale", Vector3.ONE, 0.18).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.35)
	tween.tween_property(mat, "albedo_color:a", 0.0, 1.0)
	tween.parallel().tween_property(light, "light_energy", 0.0, 1.0)
	tween.parallel().tween_property(root, "scale:x", 0.3, 1.0)
	tween.parallel().tween_property(root, "scale:z", 0.3, 1.0)
	tween.tween_callback(root.queue_free)


func _fire_projectile() -> void:
	var orb: Area3D = ProjectileScript.new()
	orb.set("damage", projectile_damage)
	orb.set("speed", projectile_speed)
	orb.set("target", player)
	orb.set("building_damage", projectile_building_damage)
	get_tree().current_scene.add_child(orb)
	var spread := Vector3(randf_range(-0.3, 0.3), randf_range(0.0, 0.3), randf_range(-0.3, 0.3))
	orb.global_position = projectile_spawn.global_position
	orb.set("direction", (_aim_at_player() + spread).normalized())


# -------------------------------------------------------------------- fx ---

func _place_line(node: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var dir := to - from
	if dir.length() < 0.01:
		return
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	node.look_at_from_position((from + to) * 0.5, to, up)
	var mesh := node.mesh as BoxMesh
	if mesh:
		node.scale = Vector3(1.0, 1.0, dir.length() / mesh.size.z)


func _spawn_beam_fx(from: Vector3, to: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(beam_width, beam_width, 1.0)
	mesh.material = _beam_material
	var beam := MeshInstance3D.new()
	beam.mesh = mesh
	get_tree().current_scene.add_child(beam)
	_place_line(beam, from, to)
	var tween := beam.create_tween()
	tween.tween_property(beam, "scale:x", 0.05, 0.35)
	tween.parallel().tween_property(beam, "scale:y", 0.05, 0.35)
	tween.tween_callback(beam.queue_free)


func _spawn_shockwave() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.6, 0.2, 0.7)
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.8
	mesh.outer_radius = 1.0
	mesh.material = mat
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	get_tree().current_scene.add_child(ring)
	ring.global_position = global_position + Vector3(0.0, 0.5, 0.0)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(slam_radius, 3.0, slam_radius), 0.3)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tween.tween_callback(ring.queue_free)


## Plays part of a sound at a world position. length <= 0 plays to the end.
func _play_sfx(stream: AudioStream, pos: Vector3, from := 0.0, length := 0.0) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = &"SFX"
	p.unit_size = 40.0  # the city is huge: keep sounds audible across it
	p.max_distance = 600.0
	scene.add_child(p)
	p.global_position = pos
	p.play(from)
	var life := length if length > 0.0 else maxf(stream.get_length() - from, 0.1)
	get_tree().create_timer(life, false).timeout.connect(p.queue_free)


func _spawn_explosion_fx(pos: Vector3) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.55, 0.1, 0.9)
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.material = mat
	var ball := MeshInstance3D.new()
	ball.mesh = mesh
	scene.add_child(ball)
	ball.global_position = pos
	ball.scale = Vector3.ONE * 1.5
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.1)
	light.light_energy = 8.0
	light.omni_range = 30.0
	ball.add_child(light)
	var tween := ball.create_tween()
	tween.tween_property(ball, "scale", Vector3.ONE * 9.0, 0.45).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tween.parallel().tween_property(light, "light_energy", 0.0, 0.6)
	tween.tween_callback(ball.queue_free)


## AT field hit: orange octagon (at-field.png) flashes on the barrier at the
## side facing the attacker, plus the impact sound.
func _at_field_hit(source: Node) -> void:
	var center := barrier_mesh.global_position
	var radius := 5.0
	var sphere := barrier_mesh.mesh as SphereMesh
	if sphere:
		radius = sphere.radius * 1.05
	var dir := -global_transform.basis.z
	if source is Node3D:
		var to_src := (source as Node3D).global_position + Vector3(0.0, 4.5, 0.0) - center
		if to_src.length() > 0.1:
			dir = to_src.normalized()
	var pos := center + dir * radius
	_play_sfx(AtFieldImpactSfx, pos)
	var scene := get_tree().current_scene
	if scene == null:
		return
	var spr := Sprite3D.new()
	spr.texture = AtFieldTexture
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.shaded = false
	spr.no_depth_test = true
	spr.pixel_size = 9.0 / AtFieldTexture.get_width()  # about 9 m wide
	scene.add_child(spr)
	spr.global_position = pos
	var tween := spr.create_tween()
	tween.tween_property(spr, "scale", Vector3.ONE * 1.4, 0.3).from(Vector3.ONE * 0.6)
	# Over-bright tint so the pale rings stand out against the orange barrier.
	spr.modulate = Color(2.2, 1.3, 0.7, 1.0)
	tween.parallel().tween_property(spr, "modulate:a", 0.0, 0.3)
	tween.tween_callback(spr.queue_free)


## Builds the attack-tell effects: a glow overlay for the body, a growing
## disc for the stomp, a charge orb for the beam and glows for both hands.
func _build_tells() -> void:
	_tell_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tell_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tell_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tell_overlay.albedo_color = Color(tell_color, 0.0)

	_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fill_material.albedo_color = Color(1.0, 0.45, 0.1, 0.35)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.1
	disc.material = _fill_material
	_telegraph_fill = MeshInstance3D.new()
	_telegraph_fill.mesh = disc
	_telegraph_fill.top_level = true
	_telegraph_fill.visible = false
	_telegraph_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_telegraph_fill)

	_charge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_material.albedo_color = Color(1.0, 0.75, 0.5, 0.5)
	_beam_charge = _glow_ball(_charge_material, 0.5)
	beam_origin.add_child(_beam_charge)

	# Red cross ground warning: two flat crossed bars.
	_cross_warn_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cross_warn_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cross_warn_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cross_warn_material.albedo_color = Color(1.0, 0.05, 0.05, 0.4)
	_cross_warning = Node3D.new()
	_cross_warning.top_level = true
	_cross_warning.visible = false
	add_child(_cross_warning)
	for size: Vector3 in [Vector3(cross_arm_width, 0.1, cross_arm_length), Vector3(cross_arm_length, 0.1, cross_arm_width)]:
		var box := BoxMesh.new()
		box.size = size
		box.material = _cross_warn_material
		var arm := MeshInstance3D.new()
		arm.mesh = box
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cross_warning.add_child(arm)

	# Hand glows follow the hand bones (updated in _process).
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		_skeleton = skels[0] as Skeleton3D
		var re := RegEx.create_from_string("(Left|Right)Hand_\\d+$")
		for i in _skeleton.get_bone_count():
			if re.search(_skeleton.get_bone_name(i)):
				_hand_bones.append(i)
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color = Color(tell_color.lightened(0.3), 0.75)
				var g := _glow_ball(mat, 0.8)
				g.top_level = true
				add_child(g)
				_hand_glows.append(g)


func _glow_ball(mat: StandardMaterial3D, radius: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.material = mat
	var ball := MeshInstance3D.new()
	ball.mesh = mesh
	ball.visible = false
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = tell_color
	light.light_energy = 3.0
	light.omni_range = radius * 10.0
	ball.add_child(light)
	return ball


func _process(_delta: float) -> void:
	if _skeleton == null:
		return
	for i in _hand_glows.size():
		if _hand_glows[i].visible:
			_hand_glows[i].global_position = _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand_bones[i]).origin


## Turns the wind-up glow on (body overlay) or off (and hides every tell).
func _set_tell(on: bool) -> void:
	if on != _tell_on:
		_tell_on = on
		_tell_overlay.albedo_color.a = 0.0
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _tell_overlay if on else null
	if not on:
		_telegraph_fill.visible = false
		if _cross_warning:
			_cross_warning.visible = false
		_beam_charge.visible = false
		for g in _hand_glows:
			g.visible = false


## Called by the player's knife when it lands. Sachiel leans back a little;
## while walking it also stops for a moment. A finisher during a wind-up
## interrupts the attack, but only while the barrier is down.
func flinch(_from: Vector3, heavy: bool) -> void:
	if state == State.DEAD:
		return
	_lean(flinch_lean_heavy if heavy else flinch_lean, 0.08, 0.25)
	if state == State.CHASE:
		_flinch_timer = flinch_time
	elif heavy and state == State.TELEGRAPH and barrier <= 0.0:
		_stagger(finisher_stagger_time, flinch_lean_heavy)
		status_message.emit("Attack interrupted!")


## Called by the player on a perfect block. Punch and stomp stagger Sachiel
## once the blow has resolved (see _execute_attack); the beam is only negated.
func parried(by: Node3D) -> void:
	if state == State.DEAD or not (_attack == "punch" or _attack == "slam"):
		return
	var flat := by.global_position - global_position
	flat.y = 0.0
	if flat.length() <= parry_stagger_range:
		_pending_stagger = true


func _stagger(seconds: float, lean: float) -> void:
	_telegraph.visible = false
	_set_tell(false)
	_volley_left = 0
	_stomp_started = true
	_punch_started = true
	state = State.STUNNED
	_timer = seconds
	AnimHelper.play(_anim, animation_names, "stunned", 0.1)
	_lean(lean, 0.1, seconds * 0.8)


## Leans the model back by `angle` (radians), then returns upright.
func _lean(angle: float, out_time: float, back_time: float) -> void:
	if _lean_tween:
		_lean_tween.kill()
	_lean_tween = create_tween()
	_lean_tween.tween_property(model, "rotation:x", angle, out_time).set_ease(Tween.EASE_OUT)
	_lean_tween.tween_property(model, "rotation:x", 0.0, back_time).set_ease(Tween.EASE_IN_OUT)


func _flash_barrier() -> void:
	_barrier_material.albedo_color.a = 0.7
	var tween := create_tween()
	tween.tween_property(_barrier_material, "albedo_color:a", _barrier_base_alpha, 0.25)


# ---------------------------------------------------------------- damage ---

## Called by Hurtbox. Returns the damage actually dealt.
func receive_hit(amount: float, multiplier: float, source: Node) -> float:
	if state == State.DEAD:
		return 0.0
	if barrier > 0.0:
		var absorbed := minf(amount, barrier)
		barrier -= amount
		_flash_barrier()
		_at_field_hit(source)
		if barrier <= 0.0:
			_break_barrier()
		barrier_changed.emit(maxf(barrier, 0.0), barrier_max)
		return absorbed

	var dmg := amount * multiplier
	health = maxf(0.0, health - dmg)
	health_changed.emit(health, max_health)
	if not _enraged and health <= max_health * enrage_threshold:
		_enraged = true
		status_message.emit("The target is enraged!")
	if health <= 0.0:
		_die()
	return dmg


func _break_barrier() -> void:
	barrier = 0.0
	_barrier_down_timer = barrier_down_time
	barrier_mesh.visible = false
	_telegraph.visible = false
	_volley_left = 0
	_set_tell(false)
	state = State.STUNNED
	_timer = stun_time_on_break
	AnimHelper.play(_anim, animation_names, "stunned")
	status_message.emit("BARRIER BROKEN - strike the core!")


func _update_barrier(delta: float) -> void:
	if barrier > 0.0:
		return
	_barrier_down_timer -= delta
	if _barrier_down_timer <= 0.0:
		barrier = barrier_max
		barrier_mesh.visible = barrier_visible
		barrier_changed.emit(barrier, barrier_max)
		status_message.emit("Barrier restored")


func is_barrier_up() -> bool:
	return barrier > 0.0


func _die() -> void:
	state = State.DEAD
	_telegraph.visible = false
	_set_tell(false)
	barrier_mesh.visible = false
	AnimHelper.play(_anim, animation_names, "death")
	if not AnimHelper.has(_anim, animation_names, "death"):
		var tween := create_tween()
		tween.tween_property(model, "position:y", -25.0, 4.0).set_ease(Tween.EASE_IN)
	died.emit()
