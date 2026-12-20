class_name Hud
extends CanvasLayer
## On-screen display. Built in code to keep the prototype easy to change.
## Layout:
##   top-left     power status + battery countdown
##   top-centre   boss health and barrier bars
##   bottom-left  mech health, rage meter, berserk state
##   bottom-right weapon mode (fist / rifle) and rifle ammo
##   centre       crosshair and status messages

const ORANGE := Color(1.0, 0.55, 0.1)
const RED := Color(0.9, 0.15, 0.15)
const GREEN := Color(0.3, 1.0, 0.45)

var _power_title: Label
var _power_timer: Label
var _boss_health: ProgressBar
var _boss_barrier: ProgressBar
var _barrier_label: Label
var _player_health: ProgressBar
var _sync_bar: ProgressBar
var _sync_label: Label
var _berserk_label: Label
var _ammo_label: Label
var _weapon_label: Label
var _mech_box: Control
var _rage_ready := false
var _berserk_active := false
var _flash_time := 0.0
var _shake_tween: Tween
var _message: Label
var _end_panel: PanelContainer
var _end_title: Label
var _end_reason: Label
var _message_tween: Tween


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- power (top-left)
	var power := _box(root, Control.PRESET_TOP_LEFT, Vector2(24, 20))
	_power_title = _label(power, "EXTERNAL POWER", 20, GREEN)
	_power_timer = _label(power, "", 48, ORANGE)

	# --- boss (top-centre)
	var boss := _box(root, Control.PRESET_CENTER_TOP, Vector2(-300, 20), 600)
	_label(boss, "TARGET", 18, Color.WHITE)
	_barrier_label = _label(boss, "BARRIER", 14, ORANGE)
	_boss_barrier = _bar(boss, ORANGE, 12)
	_label(boss, "INTEGRITY", 14, RED)
	_boss_health = _bar(boss, RED, 18)

	# --- player (bottom-left)
	var mech := _box(root, Control.PRESET_BOTTOM_LEFT, Vector2(24, -170), 360)
	_mech_box = mech
	_label(mech, "ARMOR", 14, Color.WHITE)
	_player_health = _bar(mech, GREEN, 18)
	_sync_label = _label(mech, "RAGE 0%", 14, Color(1.0, 0.45, 0.4))
	_sync_bar = _bar(mech, RED, 12)
	_berserk_label = _label(mech, "", 20, RED)

	# --- ammo (bottom-right)
	var ammo := _box(root, Control.PRESET_BOTTOM_RIGHT, Vector2(-240, -110), 220)
	_weapon_label = _label(ammo, "RIFLE", 14, Color.WHITE)
	_ammo_label = _label(ammo, "8 / 32", 36, Color.WHITE)

	# --- crosshair + messages (centre)
	var cross := _label(root, "+", 28, Color(1, 1, 1, 0.8))
	_place(cross, Control.PRESET_CENTER, Rect2(-20, -20, 40, 40))
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message = _label(root, "", 26, ORANGE)
	_place(_message, Control.PRESET_CENTER_TOP, Rect2(-500, 180, 1000, 40))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# --- controls hint (bottom-centre)
	var hint := _label(root, "WASD move | Mouse look | LMB attack | RMB fist/rifle | Space jump | Shift sprint | E block / AT Field | Q berserk | F cable | Esc free mouse", 13, Color(1, 1, 1, 0.55))
	_place(hint, Control.PRESET_CENTER_BOTTOM, Rect2(-760, -34, 1520, 24))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# --- end screen
	_end_panel = PanelContainer.new()
	_place(_end_panel, Control.PRESET_CENTER, Rect2(-280, -110, 560, 220))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.8)
	style.border_color = ORANGE
	style.set_border_width_all(3)
	style.set_content_margin_all(24)
	_end_panel.add_theme_stylebox_override("panel", style)
	var end_box := VBoxContainer.new()
	end_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_panel.add_child(end_box)
	_end_title = _label(end_box, "", 48, ORANGE)
	_end_reason = _label(end_box, "", 20, Color.WHITE)
	var restart := _label(end_box, "Press Enter to restart", 18, Color(1, 1, 1, 0.7))
	for l in [_end_title, _end_reason, restart]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_panel.visible = false
	root.add_child(_end_panel)


# ------------------------------------------------------------ public API ---

func set_player_health(current: float, maximum: float) -> void:
	_player_health.max_value = maximum
	_player_health.value = current


func set_sync(current: float, maximum: float, berserk_ready: bool) -> void:
	_sync_bar.max_value = maximum
	_sync_bar.value = current
	_sync_label.text = "RAGE %d%%" % roundi(current / maximum * 100.0)
	_rage_ready = berserk_ready and not _berserk_active
	if _rage_ready:
		_berserk_label.text = "RAGE FULL - PRESS Q"
	elif not _berserk_active:
		_berserk_label.text = ""
		_berserk_label.modulate.a = 1.0


func set_berserk(active: bool) -> void:
	_berserk_active = active
	_rage_ready = false
	_berserk_label.text = "BERSERK" if active else ""
	_berserk_label.modulate.a = 1.0


## Q pressed with the rage meter not full: a short shake of the player panel.
func deny_berserk() -> void:
	if _shake_tween:
		_shake_tween.kill()
	var x := 24.0  # the panel's resting x (see _ready)
	_mech_box.position.x = x
	_shake_tween = create_tween().set_ignore_time_scale(true)
	for dx: float in [10.0, -10.0, 6.0, -6.0, 0.0]:
		_shake_tween.tween_property(_mech_box, "position:x", x + dx, 0.04)


func set_weapon_mode(mode_name: String) -> void:
	_weapon_label.text = mode_name
	# Fists have no ammo.
	_ammo_label.visible = mode_name == "RIFLE"


func _process(delta: float) -> void:
	# "RAGE FULL" flashes; "BERSERK" pulses.
	if _rage_ready or _berserk_active:
		# Real time, so hit-stop freezes don't pause the HUD.
		_flash_time += delta / maxf(Engine.time_scale, 0.001)
		var speed := 6.0 if _rage_ready else 3.0
		_berserk_label.modulate.a = 0.45 + 0.55 * absf(sin(_flash_time * speed))


func set_ammo(in_mag: int, reserve: int, reloading: bool) -> void:
	if in_mag < 0:
		_ammo_label.text = "∞"  # unlimited ammo
	else:
		_ammo_label.text = "RELOADING" if reloading else "%d / %d" % [in_mag, reserve]


func set_power(plugged: bool, battery: float, battery_max: float) -> void:
	if plugged:
		_power_title.text = "EXTERNAL POWER"
		_power_title.add_theme_color_override("font_color", GREEN)
		_power_timer.text = "" if battery >= battery_max else "CHARGING %d%%" % roundi(battery / battery_max * 100.0)
		_power_timer.add_theme_font_size_override("font_size", 20)
	else:
		_power_title.text = "INTERNAL BATTERY"
		_power_title.add_theme_color_override("font_color", RED)
		var secs := maxf(battery, 0.0)
		_power_timer.text = "%02d:%05.2f" % [int(secs) / 60, fmod(secs, 60.0)]
		_power_timer.add_theme_font_size_override("font_size", 48)
		_power_timer.add_theme_color_override("font_color", RED if secs < 15.0 else ORANGE)


func set_boss_health(current: float, maximum: float) -> void:
	_boss_health.max_value = maximum
	_boss_health.value = current


func set_boss_barrier(current: float, maximum: float) -> void:
	_boss_barrier.max_value = maximum
	_boss_barrier.value = current
	_barrier_label.text = "BARRIER" if current > 0.0 else "BARRIER DOWN - CORE EXPOSED"


func show_message(text: String) -> void:
	_message.text = text
	_message.modulate.a = 1.0
	if _message_tween:
		_message_tween.kill()
	_message_tween = create_tween().set_ignore_time_scale(true)
	_message_tween.tween_interval(1.8)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.6)


func show_end_screen(title: String, reason: String, won: bool) -> void:
	_end_title.text = title
	_end_title.add_theme_color_override("font_color", GREEN if won else RED)
	_end_reason.text = reason
	_end_panel.visible = true


# --------------------------------------------------------------- helpers ---

## Anchors `c` with `preset`, then sets its offsets from that anchor point.
func _place(c: Control, preset: Control.LayoutPreset, rect: Rect2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = rect.position.x
	c.offset_top = rect.position.y
	c.offset_right = rect.position.x + rect.size.x
	c.offset_bottom = rect.position.y + rect.size.y

func _box(parent: Control, preset: Control.LayoutPreset, offset: Vector2, width := 280) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(preset)
	box.offset_left = offset.x
	box.offset_top = offset.y
	box.offset_right = offset.x + width
	box.offset_bottom = offset.y
	box.custom_minimum_size.x = width
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(box)
	return box


func _label(parent: Control, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	parent.add_child(l)
	return l


func _bar(parent: Control, color: Color, height: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.6)
	bg.border_color = Color(1, 1, 1, 0.3)
	bg.set_border_width_all(1)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	parent.add_child(bar)
	return bar
