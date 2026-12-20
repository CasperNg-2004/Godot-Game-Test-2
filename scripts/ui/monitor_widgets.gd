extends RefCounted
## Drawing helpers for the NERV-style "control monitor" HUD panels:
## black glass panels with cut corners, amber frame lines, scanlines and
## segmented gauges. All drawn in code (no image files needed).

const AMBER := Color(1.0, 0.55, 0.08)
const AMBER_DIM := Color(1.0, 0.55, 0.08, 0.25)
const RED := Color(1.0, 0.12, 0.1)
const GREEN := Color(0.35, 1.0, 0.45)
const BG := Color(0.02, 0.01, 0.0, 0.88)


## A monospace font for digits and labels (Consolas on Windows).
static func mono_font(bold := true) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Consolas", "Lucida Console", "DejaVu Sans Mono", "Courier New", "monospace"])
	f.font_weight = 700 if bold else 400
	return f


## Panel frame: dark fill, cut top-left and bottom-right corners, thin amber
## outline, corner ticks and faint scanlines.
class MonitorPanel extends Control:
	var frame_color := AMBER
	var cut := 14.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _shape() -> PackedVector2Array:
		var w := size.x
		var h := size.y
		return PackedVector2Array([
			Vector2(cut, 0), Vector2(w, 0), Vector2(w, h - cut),
			Vector2(w - cut, h), Vector2(0, h), Vector2(0, cut)])

	func _draw() -> void:
		var pts := _shape()
		draw_colored_polygon(pts, BG)
		# Scanlines.
		var y := 2.0
		while y < size.y - 1.0:
			draw_line(Vector2(2, y), Vector2(size.x - 2, y), Color(frame_color, 0.05), 1.0)
			y += 3.0
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(frame_color, 0.85), 2.0, true)
		# Bold corner ticks.
		draw_line(Vector2(size.x - 34, 0), Vector2(size.x, 0), frame_color, 5.0)
		draw_line(Vector2(0, size.y), Vector2(34, size.y), frame_color, 5.0)


## Segmented gauge: a row of slanted cells. Cells light from the left.
class SegmentBar extends Control:
	var segments := 30
	var value := 1.0  # 0..1
	var color := AMBER
	## Below this fraction the lit cells turn red.
	var warn_below := 0.0
	var blink := false
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(v: float) -> void:
		value = clampf(v, 0.0, 1.0)
		queue_redraw()

	func _process(delta: float) -> void:
		if blink:
			_t += delta / maxf(Engine.time_scale, 0.001)
			queue_redraw()

	func _draw() -> void:
		var gap := 3.0
		var w := (size.x - gap * (segments - 1)) / segments
		var slant := minf(size.y * 0.35, w * 0.6)
		var lit := ceili(value * segments - 0.001)
		var c := RED if value < warn_below else color
		if blink and fmod(_t, 0.5) < 0.25:
			c = Color(c, 0.35)
		for i in segments:
			var x := i * (w + gap)
			var cell := PackedVector2Array([
				Vector2(x + slant, 0), Vector2(x + w, 0),
				Vector2(x + w - slant, size.y), Vector2(x, size.y)])
			draw_colored_polygon(cell, c if i < lit else Color(color, 0.12))


## Small lamp box with a word in it, e.g. INTERNAL / EXTERNAL.
class Lamp extends Control:
	var text := ""
	var on := false
	var color := AMBER
	var font: Font
	var font_size := 13

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_on(v: bool, c: Color) -> void:
		if v != on or c != color:
			on = v
			color = c
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if on:
			draw_rect(r, color)
		draw_rect(r, Color(color, 0.9 if on else 0.35), false, 1.5)
		var f := font if font else get_theme_default_font()
		var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pos := Vector2((size.x - ts.x) * 0.5, (size.y + f.get_ascent(font_size) - f.get_descent(font_size)) * 0.5)
		draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				Color.BLACK if on else Color(color, 0.45))
