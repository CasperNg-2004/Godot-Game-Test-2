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


## Seven-segment "digital" number readout, like an LCD/LED counter.
## Supports 0-9, space, '-', ':', '.', '/' and '%'. Unlit segments are drawn
## faintly so every digit shows its "8" ghost, as on a real display.
## Text is right-aligned (or left-aligned) when narrower than the control.
class SevenSegment extends Control:
	var text := "":
		set(v):
			if v != text:
				text = v
				queue_redraw()
	var color := AMBER:
		set(v):
			if v != color:
				color = v
				queue_redraw()
	## Brightness of unlit segments (0 hides them).
	var align_right := true
	var ghost_alpha := 0.09
	## Italic lean of the digits, as a fraction of height.
	var skew := 0.08

	# Bits: a=top, b=top-right, c=bottom-right, d=bottom, e=bottom-left,
	# f=top-left, g=middle.
	const MASKS := {
		"0": 0b0111111, "1": 0b0000110, "2": 0b1011011, "3": 0b1001111,
		"4": 0b1100110, "5": 0b1101101, "6": 0b1111101, "7": 0b0000111,
		"8": 0b1111111, "9": 0b1101111, "-": 0b1000000, " ": 0,
	}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _digit_w() -> float:
		return size.y * 0.5

	func _gap() -> float:
		return size.y * 0.14

	func _char_w(ch: String) -> float:
		match ch:
			":", ".":
				return size.y * 0.16
			"%":
				return size.y * 0.55
			"/":
				return size.y * 0.32
		return _digit_w()

	func _draw() -> void:
		var total := 0.0
		for i in text.length():
			total += _char_w(text[i]) + (_gap() if i > 0 else 0.0)
		var x := maxf(size.x - total - size.y * skew, 0.0) if align_right else 0.0
		for i in text.length():
			var ch := text[i]
			match ch:
				":":
					_draw_dot(x, size.y * 0.3)
					_draw_dot(x, size.y * 0.7)
				".":
					_draw_dot(x, size.y * 0.92)
				"%":
					_draw_percent(x)
				"/":
					var t := maxf(size.y * 0.1, 1.5)
					var w := _char_w("/")
					_poly([Vector2(x + w - t, 0), Vector2(x + w, 0),
							Vector2(x + t, size.y), Vector2(x, size.y)], color)
				_:
					_draw_digit(x, MASKS.get(ch, 0))
			x += _char_w(ch) + _gap()

	func _sk(p: Vector2) -> Vector2:
		return Vector2(p.x + (size.y - p.y) * skew, p.y)

	func _poly(pts: Array, c: Color) -> void:
		var out := PackedVector2Array()
		for p in pts:
			out.append(_sk(p))
		draw_colored_polygon(out, c)

	func _hseg(xa: float, xb: float, yc: float, t: float, c: Color) -> void:
		var h := t * 0.5
		_poly([Vector2(xa, yc), Vector2(xa + h, yc - h), Vector2(xb - h, yc - h),
				Vector2(xb, yc), Vector2(xb - h, yc + h), Vector2(xa + h, yc + h)], c)

	func _vseg(xc: float, ya: float, yb: float, t: float, c: Color) -> void:
		var h := t * 0.5
		_poly([Vector2(xc, ya), Vector2(xc + h, ya + h), Vector2(xc + h, yb - h),
				Vector2(xc, yb), Vector2(xc - h, yb - h), Vector2(xc - h, ya + h)], c)

	func _draw_digit(x0: float, mask: int) -> void:
		var w := _digit_w()
		var h := size.y
		var t := maxf(h * 0.12, 2.0)
		var g := t * 0.18  # gap between neighbouring segments
		var on := color
		var off := Color(color, ghost_alpha)
		var xl := x0 + t * 0.5
		var xr := x0 + w - t * 0.5
		var ym := h * 0.5
		_hseg(xl + g, xr - g, t * 0.5, t, on if mask & 1 else off)            # a
		_vseg(xr, t * 0.5 + g, ym - g, t, on if mask & 2 else off)            # b
		_vseg(xr, ym + g, h - t * 0.5 - g, t, on if mask & 4 else off)        # c
		_hseg(xl + g, xr - g, h - t * 0.5, t, on if mask & 8 else off)        # d
		_vseg(xl, ym + g, h - t * 0.5 - g, t, on if mask & 16 else off)       # e
		_vseg(xl, t * 0.5 + g, ym - g, t, on if mask & 32 else off)           # f
		_hseg(xl + g, xr - g, ym, t, on if mask & 64 else off)                # g

	func _draw_dot(x0: float, yc: float) -> void:
		var s := size.y * 0.13
		_poly([Vector2(x0, yc - s * 0.5), Vector2(x0 + s, yc - s * 0.5),
				Vector2(x0 + s, yc + s * 0.5), Vector2(x0, yc + s * 0.5)], color)

	func _draw_percent(x0: float) -> void:
		var w := _char_w("%")
		var h := size.y
		var s := h * 0.2
		var t := maxf(h * 0.1, 1.5)
		_poly([Vector2(x0, h * 0.05), Vector2(x0 + s, h * 0.05),
				Vector2(x0 + s, h * 0.05 + s), Vector2(x0, h * 0.05 + s)], color)
		_poly([Vector2(x0 + w - s, h * 0.95 - s), Vector2(x0 + w, h * 0.95 - s),
				Vector2(x0 + w, h * 0.95), Vector2(x0 + w - s, h * 0.95)], color)
		_poly([Vector2(x0 + w - t, 0), Vector2(x0 + w, 0),
				Vector2(x0 + t, h), Vector2(x0, h)], color)
