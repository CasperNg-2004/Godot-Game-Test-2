extends SceneTree
## Headless smoke test: loads the main scene, drives the systems directly and
## prints PASS/FAIL lines. Run with:
##   godot --headless --path . --script res://tools/smoke_test.gd

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		_failures += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await _frames(5)
	# Loading can take longer on a busy machine: wait up to ~5 s.
	for i in 300:
		if current_scene != null:
			break
		await physics_frame
	var main := current_scene
	var player: Player = main.get_node("Player")
	var spawn_pos := player.global_position
	var boss: Boss = main.get_node("Boss")
	var sun: DirectionalLight3D = main.get_node("Sun")
	print("sun shines along ", -sun.global_transform.basis.z)

	_check(player.plugged_pylon != null, "player starts plugged into a pylon")
	_check(get_nodes_in_group("power_pylon").size() == 4, "4 pylons in group")
	_check(main.get_node("Arena").get_child_count() > 10, "arena generated buildings")

	# Barrier soaks damage, core does nothing extra while it is up.
	var core: Hurtbox = boss.get_node("CoreHurtbox")
	var body: Hurtbox = boss.get_node("BodyHurtbox")
	_check(boss.is_barrier_up() and not boss.barrier_mesh.visible, "barrier is up but its bubble is hidden")
	core.apply_hit(50.0, player)
	_check(is_equal_approx(boss.barrier, boss.barrier_max - 50.0) and boss.health == boss.max_health, "barrier absorbs hits")
	body.apply_hit(500.0, player)
	_check(not boss.is_barrier_up() and boss.state == Boss.State.STUNNED, "barrier breaks and boss is stunned")
	var hp := boss.health
	body.apply_hit(10.0, player)
	_check(is_equal_approx(boss.health, hp - 10.0), "body takes normal damage when barrier down")
	hp = boss.health
	core.apply_hit(10.0, player)
	_check(is_equal_approx(boss.health, hp - 30.0), "core takes x3 damage")

	# Ranged attacks: only cross and beam, never the homing orbs.
	var ranged := {}
	for i in 500:
		boss._choose_attack(100.0)
		ranged[boss._attack] = ranged.get(boss._attack, 0) + 1
	print("ranged attacks: ", ranged)
	_check(ranged.size() == 2 and ranged.has("cross") and ranged.has("beam"), "no homing orbs, only cross and beam")
	boss._stagger(2.5, 0.0)  # stand still for the melee check

	# Melee: put the player in front of the boss and swing.
	player.global_position = boss.global_position + (-boss.global_transform.basis.z) * 6.0
	player._yaw = atan2(boss.global_position.x - player.global_position.x, boss.global_position.z - player.global_position.z) + PI
	await _frames(2)
	hp = boss.health
	player._start_attack("heavy")
	await _frames(60)
	_check(boss.health < hp, "heavy melee hits the boss (%.0f -> %.0f)" % [hp, boss.health])
	_check(player.sync_value > 0.0, "dealing damage fills sync (%.1f)" % player.sync_value)

	# Rifle has unlimited ammo (for now).
	var mag := player.ammo_in_mag
	player._try_fire()
	_check(player.infinite_ammo and player.ammo_in_mag == mag and player._fire_timer > 0.0, "rifle fires with unlimited ammo")

	# Blocking reduces damage from the front.
	player.state = Player.State.FREE
	player.is_blocking = true
	var before := player.health
	var front := player.global_position - player.global_transform.basis.z * 5.0
	var taken := player.take_damage(20.0, front)
	_check(is_equal_approx(taken, 20.0 * player.block_damage_mult), "block reduces frontal damage")
	player.is_blocking = false
	player.health = before

	# Sprint: holding Shift while moving is faster and uses the sprint clip.
	player.state = Player.State.FREE
	player.global_position = spawn_pos  # open ground, away from Sachiel
	await _frames(5)
	Input.action_press("move_forward")
	await _frames(20)
	var walk_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var walk_clip := player._anim.current_animation
	Input.action_press("sprint")
	await _frames(20)
	var sprint_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var sprint_clip := player._anim.current_animation
	Input.action_release("sprint")
	Input.action_release("move_forward")
	_check(sprint_speed > walk_speed * 1.4, "sprint is faster than walking (%.1f -> %.1f)" % [walk_speed, sprint_speed])
	_check(walk_clip.ends_with("walk") and sprint_clip.ends_with("sprint"), "walk / sprint clips (%s, %s)" % [walk_clip, sprint_clip])
	await _frames(30)

	# Power: unplug, battery drains.
	player.unplug("test")
	var batt := player.battery
	await _frames(60)
	_check(player.battery < batt, "battery drains when unplugged (%.2f -> %.2f)" % [batt, player.battery])

	# Weapon modes: fists hide the rifle.
	player.state = Player.State.FREE
	player._set_weapon_mode(Player.WeaponMode.FIST)
	_check(not player.rifle.visible and player._weapon_mode_name() == "FIST", "fist mode hides the rifle")
	player._start_combo_attack()
	_check(player.state == Player.State.ATTACK and player._attack_name == "light", "fist combo starts with a light punch")
	await _frames(60)
	player._set_weapon_mode(Player.WeaponMode.RIFLE)
	_check(player.rifle.visible, "rifle mode shows the rifle")

	# Jump.
	await _frames(10)
	player._start_jump()
	await _frames(12)
	_check(player.is_jumping and player.global_position.y > 1.0, "jump leaves the ground (y %.1f)" % player.global_position.y)
	await _frames(90)
	_check(not player.is_jumping and player.is_on_floor(), "jump lands")

	# Berserk: denied when rage is not full.
	var denied := [false]
	player.berserk_denied.connect(func() -> void: denied[0] = true)
	player.sync_value = 10.0
	player._try_berserk()
	_check(denied[0] and player.state == Player.State.FREE and player.berserk_time == 0.0, "Q denied when rage not full")
	# Full rage: scream (invulnerable), then berserk.
	player._gain_sync(1000.0)
	player._try_berserk()
	_check(player.state == Player.State.SCREAM and player.take_damage(50.0, front) == 0.0, "scream is invulnerable")
	await _frames(int(player.scream_time * 60.0) + 10)
	_check(player.berserk_time > 0.0 and player._damage_mult() == player.berserk_damage_mult, "berserk activates after the scream")
	batt = player.battery
	await _frames(30)
	_check(is_equal_approx(player.battery, batt), "battery frozen during berserk")

	# Hit-stop freezes time briefly, then restores it.
	CombatFx.hit_stop(self, 0.1)
	_check(Engine.time_scale < 1.0, "hit-stop slows time")
	await create_timer(0.25, true, false, true).timeout
	_check(is_equal_approx(Engine.time_scale, 1.0), "hit-stop ends")

	# Perfect block: E pressed just before Sachiel's punch lands.
	boss.state = Boss.State.CHASE
	var to_eva := -boss.global_transform.basis.z
	to_eva.y = 0.0
	player.global_position = boss.global_position + to_eva.normalized() * 5.0
	await _frames(3)
	var hp_before := player.health
	var d := boss.global_position - player.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	player.state = Player.State.FREE
	player.is_blocking = true
	player._parry_cooldown_timer = 0.0
	player.open_parry_window()
	boss._attack = "punch"
	boss.state = Boss.State.TELEGRAPH
	boss._execute_attack()
	_check(player.perfect_blocks == 1 and player.health == hp_before, "perfect block negates the punch")
	_check(boss.state == Boss.State.STUNNED, "perfect block staggers Sachiel")
	player.open_parry_window()
	_check(player._parry_timer == 0.0, "E spam does not reopen the parry window")
	# A plain block (window closed) still only reduces damage.
	player.is_blocking = true
	var t2 := player.take_damage(20.0, boss.global_position, boss)
	_check(is_equal_approx(t2, 20.0 * player.block_damage_mult), "normal block after the window")
	player.is_blocking = false
	player.health = player.max_health
	await create_timer(0.3, true, false, true).timeout

	# Boss attacks: let it fight for a while.
	player.berserk_time = 0.01
	player.health = player.max_health
	player.global_position = boss.global_position + Vector3(0, 0, 12)
	boss.state = Boss.State.CHASE
	boss._cooldown = 0.0
	var seen := {}
	for i in 1200:
		await physics_frame
		if boss.state == Boss.State.TELEGRAPH:
			seen[boss._attack] = true
		player.health = maxf(player.health, 50.0)
	print("attacks seen: ", seen.keys())
	_check(boss.is_barrier_up() and not boss.barrier_mesh.visible, "barrier comes back, bubble still hidden")
	_check(seen.size() >= 2, "boss uses several attack patterns")

	# Destructible buildings.
	var buildings := get_nodes_in_group("building")
	_check(buildings.size() > 10, "buildings are destructible (%d)" % buildings.size())
	var b: Building = buildings[0]
	b.receive_hit(10.0)
	_check(b.health < b.max_health and not b.is_destroyed, "building takes damage")
	b.receive_hit(9999.0)
	await _frames(5)
	_check(b.is_destroyed and not b.is_in_group("building"), "building collapses at 0 health")
	var rubble := b.find_children("*", "RigidBody3D", false, false)
	_check(rubble.size() == Building.RUBBLE_CHUNKS, "collapse spawns rubble")
	# Player melee into a building.
	var b2: Building = get_nodes_in_group("building")[0]
	boss.set_physics_process(false)
	player.state = Player.State.FREE
	player.global_position = b2.global_position + Vector3(0, 0, b2.size.z * 0.5 + 4.0)
	player._yaw = 0.0
	await _frames(2)
	var bh := b2.health
	player._start_attack("heavy")
	await _frames(60)
	_check(b2.health < bh, "player melee damages building")
	# Boss slam near a building.
	var b3: Building = get_nodes_in_group("building")[1]
	boss.global_position = b3.global_position + Vector3(b3.size.x * 0.5 + 5.0, 0, 0)
	bh = b3.health
	boss._do_slam()
	_check(b3.health <= bh - boss.slam_building_damage + 0.01, "boss slam damages building")
	await _frames(300)
	var frozen := true
	for r in rubble:
		frozen = frozen and (r as RigidBody3D).freeze
	_check(frozen, "rubble freezes after settling")
	boss.set_physics_process(true)

	# Win condition.
	boss.barrier = 0.0
	boss.receive_hit(99999.0, 1.0, player)
	_check(boss.state == Boss.State.DEAD and main.get("_game_over"), "boss death ends the game")

	print("SMOKE TEST: %s" % ("OK" if _failures == 0 else "%d FAILURES" % _failures))
	quit(1 if _failures else 0)
