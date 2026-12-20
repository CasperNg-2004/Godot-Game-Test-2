extends SceneTree
## Retargets Mixamo animation FBX files onto the models' own rigs and saves one
## AnimationLibrary per model: the EVA-01 player and the Sachiel boss.
## Run after adding or changing a clip:
##   godot --headless --path . --script res://tools/bake_eva_animations.gd
##
## How it works: for every frame, each Mixamo bone's world rotation change from
## its rest pose is applied to the matching EVA bone. Arm and leg bones are
## first lined up with the Mixamo rest pose (the EVA rest pose has arms hanging
## down, Mixamo uses a T-pose), so a walk does not push the arms into the body.

const FPS := 30.0

## Output clip name -> [source FBX, loops?, optional start s, optional end s]
## Start/end cut a piece out of the source clip (e.g. hold a block pose).
const EVA_CLIPS := {
	# Supplied 20 Dec (was Walking.fbx in the project root); in place, mixamorig1_ rig.
	"walk": ["res://assets/animations/eva_walking.fbx", true],
	"sprint": ["res://assets/animations/Two Cycle Sprint.fbx", true],
	"punch": ["res://assets/animations/Punching.fbx", false],
	"idle": ["res://assets/animations/Idle.fbx", true],
	# Hands rise and stay up: keep only the raise, the last frame is held.
	"block": ["res://assets/animations/Spell Cast.fbx", false, 0.0, 0.5],
	"fire": ["res://assets/animations/Firing Rifle.fbx", true],
	# The source is 4.6 s; keep the flinch only.
	"hit": ["res://assets/animations/Getting Hit.fbx", false, 0.6, 2.8],
	# The source crouches for 0.5 s before leaving the ground; the game jumps
	# at once, so start near take-off and stop just after landing.
	"jump": ["res://assets/animations/Jump.fbx", false, 0.55, 1.6],
	# Berserk activation (Q).
	"scream": ["res://assets/animations/Zombie Scream.fbx", false],
}

## EVA bone -> [Mixamo bone, Mixamo child used for direction (or "" = no
## rest alignment), EVA child used for direction]
const EVA_MAP := {
	"Hip_01": ["mixamorig_Hips", "", ""],
	"Waist_02": ["mixamorig_Spine", "", ""],
	"Torso_03": ["mixamorig_Spine2", "", ""],
	"Neck_04": ["mixamorig_Neck", "", ""],
	"Head_05": ["mixamorig_Head", "", ""],
	"UpperArm.L_07": ["mixamorig_LeftArm", "mixamorig_LeftForeArm", "LowerArm.L_08"],
	"LowerArm.L_08": ["mixamorig_LeftForeArm", "mixamorig_LeftHand", "Hand.L_09"],
	"Hand.L_09": ["mixamorig_LeftHand", "mixamorig_LeftHandMiddle1", "Hand.L_end_021"],
	"UpperArm.R_00": ["mixamorig_RightArm", "mixamorig_RightForeArm", "LowerArm.R_010"],
	"LowerArm.R_010": ["mixamorig_RightForeArm", "mixamorig_RightHand", "Hand.R_011"],
	"Hand.R_011": ["mixamorig_RightHand", "mixamorig_RightHandMiddle1", "Hand.R_end_022"],
	"UpperLeg.L_012": ["mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "LowerLeg.L_013"],
	"LowerLeg.L_013": ["mixamorig_LeftLeg", "mixamorig_LeftFoot", "Toe.L_015"],
	"Toe.L_015": ["mixamorig_LeftFoot", "mixamorig_LeftToeBase", "Toe.L_end_024"],
	"Heel.L_014": ["mixamorig_LeftFoot", "", ""],
	"UpperLeg.R_016": ["mixamorig_RightUpLeg", "mixamorig_RightLeg", "LowerLeg.R_017"],
	"LowerLeg.R_017": ["mixamorig_RightLeg", "mixamorig_RightFoot", "Toe.R_019"],
	"Toe.R_019": ["mixamorig_RightFoot", "mixamorig_RightToeBase", "Toe.R_end_026"],
	"Heel.R_018": ["mixamorig_RightFoot", "", ""],
}


## Boss clips. Its rig is a Mixamo rig (bones named mixamorig_X_NN), so the
## bone map is built automatically.
const SACHIEL_SCENE := "res://assets/models/sachiel_rigged/scene.gltf"
const SACHIEL_CLIPS := {
	"idle": ["res://assets/animations/sachiel/Orc Idle.fbx", true],
	"walk": ["res://assets/animations/sachiel/sachiel_walking.fbx", true],
	"punch": ["res://assets/animations/sachiel/Mutant Punch.fbx", false],
	"stomp": ["res://assets/animations/sachiel/Stomping.fbx", false],
}

var TARGET_SCENE := ""
var OUTPUT := ""
var CLIPS := {}
var MAP := {}
var HIP := "Hip_01"
## Bone name prefix of the clip being baked. Mixamo exports use "mixamorig_"
## or "mixamorig1_" (the new Sachiel clips); the maps are written with
## "mixamorig_" and translated per clip.
var SRC_PREFIX := "mixamorig_"


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	TARGET_SCENE = "res://assets/models/eva01/scene.gltf"
	OUTPUT = "res://assets/animations/eva01_animations.tres"
	CLIPS = EVA_CLIPS
	MAP = EVA_MAP
	HIP = "Hip_01"
	await _run()
	TARGET_SCENE = SACHIEL_SCENE
	OUTPUT = "res://assets/animations/sachiel_animations.tres"
	CLIPS = SACHIEL_CLIPS
	HIP = ""
	MAP = {}
	await _run()
	quit()


## Mixamo rig -> map each target bone "mixamorig_Name_NN" to source
## "mixamorig_Name", aligning each bone toward its first child.
func _auto_map(tgt: Skeleton3D) -> void:
	var re := RegEx.create_from_string("^(mixamorig_.+?)_\\d+$")
	for i in tgt.get_bone_count():
		var m := re.search(tgt.get_bone_name(i))
		if m == null:
			continue
		var src_name := m.get_string(1)
		# Skip finger and end bones: the source clips animate them, but the
		# claws look better left at rest.
		if src_name.ends_with("_End") or src_name.ends_with("End") or "Thumb" in src_name or "Index" in src_name or "Middle" in src_name or "Ring" in src_name or "Pinky" in src_name:
			continue
		var kids := tgt.get_bone_children(i)
		var src_child := ""
		var tgt_child := ""
		if kids.size() > 0 and ("Arm" in src_name or "Leg" in src_name or "Foot" in src_name):
			var km := re.search(tgt.get_bone_name(kids[0]))
			if km:
				src_child = km.get_string(1)
				tgt_child = tgt.get_bone_name(kids[0])
		MAP[tgt.get_bone_name(i)] = [src_name, src_child, tgt_child]
		if src_name == "mixamorig_Hips":
			HIP = tgt.get_bone_name(i)


func _rot(skel: Skeleton3D, xf: Transform3D) -> Quaternion:
	return (skel.global_transform.basis * xf.basis).orthonormalized().get_rotation_quaternion()


func _pos(skel: Skeleton3D, xf: Transform3D) -> Vector3:
	return skel.global_transform * xf.origin


func _run() -> void:
	var tgt_root: Node3D = load(TARGET_SCENE).instantiate()
	root.add_child(tgt_root)
	var tgt: Skeleton3D = tgt_root.find_children("*", "Skeleton3D", true, false)[0]
	var tgt_path := String(tgt_root.get_path_to(tgt))
	if MAP.is_empty():
		_auto_map(tgt)

	# Target bones in parent-before-child order, and their rest data.
	var order: Array[int] = []
	for i in tgt.get_bone_count():
		order.append(i)
	order.sort_custom(func(a, b): return _depth(tgt, a) < _depth(tgt, b))

	var lib := AnimationLibrary.new()
	lib.add_animation("rest", _rest_clip(tgt, tgt_path))

	for clip_name: String in CLIPS:
		var src_root: Node3D = load(CLIPS[clip_name][0]).instantiate()
		root.add_child(src_root)
		var src: Skeleton3D = src_root.find_children("*", "Skeleton3D", true, false)[0]
		var ap: AnimationPlayer = src_root.find_children("*", "AnimationPlayer", true, false)[0]
		SRC_PREFIX = "mixamorig_"
		for i in src.get_bone_count():
			if src.get_bone_name(i).ends_with("Hips"):
				SRC_PREFIX = src.get_bone_name(i).trim_suffix("Hips")
				break
		var src_anim_name: String = ap.get_animation_list()[0]
		var src_len := ap.get_animation(src_anim_name).length
		var spec: Array = CLIPS[clip_name]
		var t0: float = spec[2] if spec.size() > 2 else 0.0
		var t1: float = minf(spec[3], src_len) if spec.size() > 3 else src_len
		var length := t1 - t0
		await process_frame

		# Rest data (source skeleton at rest, before any animation plays).
		src.reset_bone_poses()
		var align := {}
		var src_rest_rot := {}
		for tb: String in MAP:
			var m: Array = MAP[tb]
			var sb := _src_bone(src, m[0])
			var ti := tgt.find_bone(tb)
			assert(sb >= 0 and ti >= 0, "missing bone %s / %s" % [tb, m[0]])
			src_rest_rot[tb] = _rot(src, src.get_bone_global_pose(sb))
			var a := Quaternion.IDENTITY
			if m[1] != "":
				var sd := _pos(src, src.get_bone_global_pose(_src_bone(src, m[1]))) - _pos(src, src.get_bone_global_pose(sb))
				var td := _pos(tgt, tgt.get_bone_global_rest(tgt.find_bone(m[2]))) - _pos(tgt, tgt.get_bone_global_rest(ti))
				a = Quaternion(td.normalized(), sd.normalized())
			align[tb] = a
		var src_hip := _src_bone(src, "mixamorig_Hips")
		var src_hip_rest := _pos(src, src.get_bone_global_pose(src_hip))
		var tgt_hip := tgt.find_bone(HIP)
		var hip_scale := _pos(tgt, tgt.get_bone_global_rest(tgt_hip)).y / maxf(src_hip_rest.y, 0.001)

		var anim := Animation.new()
		anim.length = length
		anim.loop_mode = Animation.LOOP_LINEAR if CLIPS[clip_name][1] else Animation.LOOP_NONE
		var rot_tracks := {}
		for tb: String in MAP:
			var t := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(t, NodePath("%s:%s" % [tgt_path, tb]))
			rot_tracks[tb] = t
		var pos_track := anim.add_track(Animation.TYPE_POSITION_3D)
		anim.track_set_path(pos_track, NodePath("%s:%s" % [tgt_path, HIP]))

		ap.play(src_anim_name)
		var frames := int(ceil(length * FPS))
		var hip_offsets: Array[Vector3] = []
		var times: Array[float] = []
		for f in frames + 1:
			var time := minf(f / FPS, length)
			ap.seek(t0 + time, true)
			times.append(time)
			var world := {}  # target bone index -> world rotation this frame
			for ti in order:
				var tb := tgt.get_bone_name(ti)
				var parent := tgt.get_bone_parent(ti)
				var parent_world: Quaternion
				if parent < 0:
					parent_world = tgt.global_transform.basis.get_rotation_quaternion()
				elif world.has(parent):
					parent_world = world[parent]
				else:
					parent_world = _rot(tgt, tgt.get_bone_global_rest(parent))
				if MAP.has(tb):
					var sb := _src_bone(src, MAP[tb][0])
					var delta: Quaternion = _rot(src, src.get_bone_global_pose(sb)) * (src_rest_rot[tb] as Quaternion).inverse()
					var w: Quaternion = delta * (align[tb] as Quaternion) * _rot(tgt, tgt.get_bone_global_rest(ti))
					world[ti] = w
					anim.rotation_track_insert_key(rot_tracks[tb], time, (parent_world.inverse() * w).normalized())
				else:
					world[ti] = parent_world * tgt.get_bone_rest(ti).basis.get_rotation_quaternion()
			hip_offsets.append((_pos(src, src.get_bone_global_pose(src_hip)) - src_hip_rest) * hip_scale)

		# Remove forward drift (the game moves the mech itself), keep bob and sway.
		var drift := hip_offsets[-1] - hip_offsets[0]
		drift.y = 0.0
		var hip_parent_inv := (tgt.global_transform * tgt.get_bone_global_rest(tgt.get_bone_parent(tgt_hip))).basis.inverse()
		var hip_rest_local := tgt.get_bone_rest(tgt_hip).origin
		for f in times.size():
			var k := times[f] / maxf(length, 0.001)
			var off := hip_offsets[f] - hip_offsets[0] * Vector3(1, 0, 1) - drift * k
			anim.position_track_insert_key(pos_track, times[f], hip_rest_local + hip_parent_inv * off)

		lib.add_animation(clip_name, anim)
		print("baked %s: %.2fs, %d frames, hip drift removed %s" % [clip_name, length, frames, drift])
		src_root.queue_free()

	var err := ResourceSaver.save(lib, OUTPUT)
	print("saved ", OUTPUT, " err=", err)
	tgt_root.queue_free()


func _rest_clip(tgt: Skeleton3D, tgt_path: String) -> Animation:
	var anim := Animation.new()
	anim.length = 0.1
	anim.loop_mode = Animation.LOOP_LINEAR
	for tb: String in MAP:
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("%s:%s" % [tgt_path, tb]))
		anim.rotation_track_insert_key(t, 0.0, tgt.get_bone_rest(tgt.find_bone(tb)).basis.get_rotation_quaternion())
	var p := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(p, NodePath("%s:%s" % [tgt_path, HIP]))
	anim.position_track_insert_key(p, 0.0, tgt.get_bone_rest(tgt.find_bone(HIP)).origin)
	return anim


func _src_bone(src: Skeleton3D, bone_name: String) -> int:
	return src.find_bone(bone_name.replace("mixamorig_", SRC_PREFIX))


func _depth(skel: Skeleton3D, bone: int) -> int:
	var d := 0
	while skel.get_bone_parent(bone) >= 0:
		bone = skel.get_bone_parent(bone)
		d += 1
	return d
