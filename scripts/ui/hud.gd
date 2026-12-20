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
const MW := preload("res://scripts/ui/monitor_widgets.gd")
## Shown in the boss panel header.
const BOSS_NAME := "SACHIEL"

var _power_title: Label
var _power_timer: MW.SevenSegment
var _power_panel: MW.MonitorPanel
var _battery_bar: MW.SegmentBar
var _lamp_internal: MW.Lamp
var _lamp_external: MW.Lamp
var _boss_health: MW.SegmentBar
var _boss_barrier: MW.SegmentBar
var _boss_health_pct: MW.SevenSegment
var _boss_barrier_pct: MW.SevenSegment
var _barrier_label: Label
var _pattern_lamp: MW.Lamp
var _low_power := false
var _blink_time := 0.0
var _player_health: ProgressBar
var _sync_bar: ProgressBar
var _sync_label: Label
var _sync_digits: MW.SevenSegment
var _berserk_label: Label
var _ammo_label: Label
var _ammo_digits: MW.SevenSegment
var _ammo_rifle := true
var _ammo_mode_counted := true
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

	var mono := MW.mono_font()

	# --- power (top-left): EVA "active time remaining" monitor
	var power := MW.MonitorPanel.new()
	_place(power, Control.PRESET_TOP_LEFT, Rect2(24, 20, 400, 172))
	root.add_child(power)
	_power_panel = power
	var head := _mlabel(power, "ACTIVE TIME REMAINING", 14, MW.AMBER, mono, Vector2(18, 8))
	head.size.x = 220
	_lamp_internal = _lamp(power, "INTERNAL", mono, Rect2(232, 10, 76, 20))
	_lamp_external = _lamp(power, "EXTERNAL", mono, Rect2(312, 10, 76, 20))
	_power_timer = _digits(power, "05:00:00", MW.AMBER, Rect2(18, 38, 290, 66))
	_battery_bar = MW.SegmentBar.new()
	_battery_bar.segments = 25
	_battery_bar.warn_below = 0.2
	_place(_battery_bar, Control.PRESET_TOP_LEFT, Rect2(18, 116, 364, 14))
	power.add_child(_battery_bar)
	_power_title = _mlabel(power, "UMBILICAL CABLE CONNECTED", 14, GREEN, mono, Vector2(18, 138))

	# --- boss (top-centre): target analysis monitor
	var boss := MW.MonitorPanel.new()
	_place(boss, Control.PRESET_CENTER_TOP, Rect2(-320, 20, 640, 128))
	root.add_child(boss)
	_mlabel(boss, "TARGET : " + BOSS_NAME, 18, MW.AMBER, mono, Vector2(18, 8))
	_pattern_lamp = _lamp(boss, "PATTERN BLUE", mono, Rect2(498, 10, 126, 22))
	_pattern_lamp.set_on(true, Color(0.2, 0.6, 1.0))
	_barrier_label = _mlabel(boss, "A.T. FIELD", 13, MW.AMBER, mono, Vector2(18, 40))
	_boss_barrier = _segbar(boss, Rect2(18, 60, 540, 12), MW.AMBER, 40)
	_boss_barrier_pct = _digits(boss, "100%", MW.AMBER, Rect2(566, 58, 60, 14))
	_mlabel(boss, "TARGET INTEGRITY", 13, MW.RED, mono, Vector2(18, 78))
	_boss_health = _segbar(boss, Rect2(18, 98, 540, 18), MW.RED, 40)
	_boss_health_pct = _digits(boss, "100%", MW.RED, Rect2(566, 97, 60, 20))

	# --- player (bottom-left)
	var mech := _box(root, Control.PRESET_BOTTOM_LEFT, Vector2(24, -170), 360)
	_mech_box = mech
	_label(mech, "ARMOR", 14, Color.WHITE)
	_player_health = _bar(mech, GREEN, 18)
	var rage_row := HBoxContainer.new()
	rage_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rage_row.add_theme_constant_override("separation", 8)
	mech.add_child(rage_row)
	_sync_label = _label(rage_row, "RAGE", 14, Color(1.0, 0.45, 0.4))
	_sync_digits = _row_digits(rage_row, "  0%", Color(1.0, 0.45, 0.4), Vector2(44, 15))
	_sync_digits.align_right = false
	_sync_bar = _bar(mech, RED, 12)
	_berserk_label = _label(mech, "", 20, RED)

	# --- ammo (bottom-right)
	var ammo := _box(root, Control.PRESET_BOTTOM_RIGHT, Vector2(-240, -110), 220)
	_weapon_label = _label(ammo, "RIFLE", 14, Color.WHITE)
	_ammo_label = _label(ammo, "", 36, Color.WHITE)
	_ammo_label.visible = false
	_ammo_digits = _row_digits(ammo, "8/32", Color.WHITE, Vector2(220, 36))
	_ammo_digits.align_right = false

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
	_sync_digits.text = "%3d%%" % roundi(current / maxf(maximum, 0.001) * 100.0)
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
	_ammo_rifle = mode_name == "RIFLE"
	_refresh_ammo_visibility()


func _refresh_ammo_visibility() -> void:
	_ammo_label.visible = _ammo_rifle and not _ammo_mode_counted
	_ammo_digits.visible = _ammo_rifle and _ammo_mode_counted


func _process(delta: float) -> void:
	# Low battery: the power panel frame blinks red.
	if _low_power:
		_blink_time += delta / maxf(Engine.time_scale, 0.001)
		_power_panel.frame_color = MW.RED if fmod(_blink_time, 0.6) < 0.3 else MW.AMBER
		_power_panel.queue_redraw()
	# "RAGE FULL" flashes; "BERSERK" pulses.
	if _rage_ready or _berserk_active:
		# Real time, so hit-stop freezes don't pause the HUD.
		_flash_time += delta / maxf(Engine.time_scale, 0.001)
		var speed := 6.0 if _rage_ready else 3.0
		_berserk_label.modulate.a = 0.45 + 0.55 * absf(sin(_flash_time * speed))


func set_ammo(in_mag: int, reserve: int, reloading: bool) -> void:
	# Digital digits for counts; the plain label for "∞" and "RELOADING".
	var counted := in_mag >= 0 and not reloading
	if in_mag < 0:
		_ammo_label.text = "∞"  # unlimited ammo
	elif reloading:
		_ammo_label.text = "RELOADING"
	else:
		_ammo_digits.text = "%d/%d" % [in_mag, reserve]
	_ammo_mode_counted = counted
	_refresh_ammo_visibility()


func set_power(plugged: bool, battery: float, battery_max: float) -> void:
	var secs := maxf(battery, 0.0)
	var frac := secs / maxf(battery_max, 0.001)
	_power_timer.text = "%02d:%02d:%02d" % [int(secs) / 60, int(secs) % 60, int(fmod(secs, 1.0) * 100.0)]
	_battery_bar.set_value(frac)
	_lamp_external.set_on(plugged, GREEN)
	_lamp_internal.set_on(not plugged, MW.RED if secs < 60.0 else MW.AMBER)
	var was_low := _low_power
	_low_power = not plugged and secs < 60.0
	if was_low and not _low_power:
		_power_panel.frame_color = MW.AMBER
		_power_panel.queue_redraw()
	if plugged:
		_power_title.text = "UMBILICAL CABLE CONNECTED" if frac >= 1.0 \
				else "CHARGING  %d%%" % roundi(frac * 100.0)
		_power_title.add_theme_color_override("font_color", GREEN)
		_power_timer.color = Color(MW.AMBER, 0.55)
	else:
		_power_title.text = "INTERNAL BATTERY - ACTIVITY LIMIT" if secs >= 60.0 \
				else "WARNING: POWER CRITICAL"
		_power_title.add_theme_color_override("font_color", MW.RED)
		_power_timer.color = MW.RED if secs < 60.0 else MW.AMBER


func set_boss_health(current: float, maximum: float) -> void:
	var frac := clampf(current / maxf(maximum, 0.001), 0.0, 1.0)
	_boss_health.set_value(frac)
	_boss_health_pct.text = "%3d%%" % roundi(frac * 100.0)


func set_boss_barrier(current: float, maximum: float) -> void:
	var frac := clampf(current / maxf(maximum, 0.001), 0.0, 1.0)
	_boss_barrier.set_value(frac)
	_boss_barrier_pct.text = "%3d%%" % roundi(frac * 100.0)
	var down := current <= 0.0
	_barrier_label.text = "A.T. FIELD NEUTRALIZED - CORE EXPOSED" if down else "A.T. FIELD"
	_barrier_label.add_theme_color_override("font_color", MW.RED if down else MW.AMBER)
	_boss_health.blink = down
	if not down:
		_boss_health.queue_redraw()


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


## Label at a fixed position inside a monitor panel.
func _mlabel(parent: Control, text: String, size: int, color: Color, font: Font, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Seven-segment digital number readout inside a monitor panel.
func _digits(parent: Control, text: String, color: Color, rect: Rect2) -> MW.SevenSegment:
	var d := MW.SevenSegment.new()
	d.text = text
	d.color = color
	_place(d, Control.PRESET_TOP_LEFT, rect)
	parent.add_child(d)
	return d


## Seven-segment readout placed in a container row (needs a minimum size).
func _row_digits(parent: Control, text: String, color: Color, min_size: Vector2) -> MW.SevenSegment:
	var d := MW.SevenSegment.new()
	d.text = text
	d.color = color
	d.custom_minimum_size = min_size
	parent.add_child(d)
	return d


func _lamp(parent: Control, text: String, font: Font, rect: Rect2) -> MW.Lamp:
	var lamp := MW.Lamp.new()
	lamp.text = text
	lamp.font = font
	lamp.position = rect.position
	lamp.size = rect.size
	parent.add_child(lamp)
	return lamp


func _segbar(parent: Control, rect: Rect2, color: Color, segments: int) -> MW.SegmentBar:
	var bar := MW.SegmentBar.new()
	bar.color = color
	bar.segments = segments
	bar.position = rect.position
	bar.size = rect.size
	parent.add_child(bar)
	return bar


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
