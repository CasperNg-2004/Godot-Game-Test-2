class_name SettingsMenu
extends CanvasLayer
## Settings screen: music and SFX volume. Esc opens and closes it. The fight
## (including the battery countdown) is paused while it is open; the music
## keeps playing so volume changes can be heard.

const MW := preload("res://scripts/ui/monitor_widgets.gd")
## Played after the SFX slider moves, so the new level can be heard.
const PREVIEW_SFX := preload("res://assets/audio/at-field-impact.mp3")
## Wait this long after the last slider movement before saving / previewing.
const SETTLE_TIME := 0.25

var is_open := false

var _root: Control
var _sliders := {}  # bus name -> HSlider
var _settle: Timer
var _preview: AudioStreamPlayer
var _preview_due := false


func _ready() -> void:
	layer = 10  # above the HUD
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioSettings.load_file()
	_build()
	_root.visible = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		get_viewport().set_input_as_handled()
		if is_open:
			close()
		else:
			open()


func open() -> void:
	if is_open:
		return
	is_open = true
	for bus: StringName in _sliders:
		var slider: HSlider = _sliders[bus]
		slider.set_value_no_signal(roundf(AudioSettings.get_volume(bus) * 100.0))
		_refresh_row(slider)
	_root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(_sliders[AudioSettings.MUSIC] as HSlider).grab_focus()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_flush()
	_preview.stop()
	_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	_flush()


## Saves now if a slider moved and the settle timer has not fired yet.
func _flush() -> void:
	if not _settle.is_stopped():
		_settle.stop()
		AudioSettings.save_file()
	_preview_due = false


func _on_slider_changed(value: float, bus: StringName) -> void:
	AudioSettings.set_volume(bus, value / 100.0)
	_refresh_row(_sliders[bus])
	if bus == AudioSettings.SFX:
		_preview_due = true
	_settle.start()


func _on_settled() -> void:
	AudioSettings.save_file()
	if _preview_due:
		_preview_due = false
		_preview.play()


func _refresh_row(slider: HSlider) -> void:
	(slider.get_meta("bar") as MW.SegmentBar).set_value(slider.value / 100.0)
	(slider.get_meta("digits") as MW.SevenSegment).text = "%3d%%" % roundi(slider.value)


# ------------------------------------------------------------------ build ---

func _build() -> void:
	_settle = Timer.new()
	_settle.one_shot = true
	_settle.wait_time = SETTLE_TIME
	_settle.timeout.connect(_on_settled)
	add_child(_settle)
	_preview = AudioStreamPlayer.new()
	_preview.stream = PREVIEW_SFX
	_preview.bus = AudioSettings.SFX
	add_child(_preview)

	# Dims the fight and stops clicks from reaching it.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_root = dim

	var panel := MW.MonitorPanel.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -280
	panel.offset_top = -160
	panel.offset_right = 280
	panel.offset_bottom = 160
	dim.add_child(panel)

	_label(panel, "SETTINGS", 24, MW.AMBER, Vector2(32, 22))
	_volume_row(panel, "MUSIC VOLUME", AudioSettings.MUSIC, 78)
	_volume_row(panel, "SFX VOLUME", AudioSettings.SFX, 152)

	var resume := Button.new()
	resume.text = "RESUME (ESC)"
	resume.position = Vector2(180, 246)
	resume.size = Vector2(200, 42)
	resume.add_theme_font_override("font", MW.mono_font())
	resume.add_theme_font_size_override("font_size", 16)
	for state: String in ["font_color", "font_focus_color"]:
		resume.add_theme_color_override(state, MW.AMBER)
	for state: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		resume.add_theme_color_override(state, Color.BLACK)
	resume.add_theme_stylebox_override("normal", _box(Color.TRANSPARENT, MW.AMBER, 1))
	resume.add_theme_stylebox_override("hover", _box(MW.AMBER, MW.AMBER, 1))
	resume.add_theme_stylebox_override("pressed", _box(MW.AMBER, Color.WHITE, 2))
	resume.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, Color.WHITE, 2))
	resume.pressed.connect(close)
	panel.add_child(resume)


## A title, a segmented gauge with a real slider on top of it, and a readout.
func _volume_row(panel: Control, title: String, bus: StringName, y: float) -> void:
	var label := _label(panel, title, 16, MW.AMBER, Vector2(32, y))

	var bar := MW.SegmentBar.new()
	bar.position = Vector2(32, y + 32)
	bar.size = Vector2(400, 16)
	bar.segments = 25
	panel.add_child(bar)

	var digits := MW.SevenSegment.new()
	digits.position = Vector2(448, y + 28)
	digits.size = Vector2(80, 24)
	panel.add_child(digits)

	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.position = Vector2(32, y + 24)
	slider.size = Vector2(400, 32)
	# The gauge is the visible track, so the slider only draws its handle.
	for part: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(part, StyleBoxEmpty.new())
	slider.add_theme_icon_override("grabber", _handle(Color(1.0, 0.85, 0.6)))
	slider.add_theme_icon_override("grabber_highlight", _handle(Color.WHITE))
	slider.set_meta("bar", bar)
	slider.set_meta("digits", digits)
	slider.value_changed.connect(_on_slider_changed.bind(bus))
	# Keyboard users can see which row the arrow keys will change.
	slider.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", Color.WHITE))
	slider.focus_exited.connect(func() -> void: label.add_theme_color_override("font_color", MW.AMBER))
	panel.add_child(slider)
	_sliders[bus] = slider


func _label(parent: Control, text: String, font_size: int, color: Color, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_override("font", MW.mono_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	return s


func _handle(color: Color) -> ImageTexture:
	var img := Image.create_empty(8, 30, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)
