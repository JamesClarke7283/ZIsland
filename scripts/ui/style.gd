# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Style
## Shared look of every screen: a surf-shack palette, chunky fonts and hand-painted shapes.

const INK := Color("#1f1235")
const NIGHT := Color("#2d1b52")
const GRAPE := Color("#4b2f86")
const CREAM := Color("#fff3d9")
const SUN := Color("#ffc83d")
const CORAL := Color("#ff5b52")
const ORANGE := Color("#ff8a35")
const SLIME := Color("#9be34f")
const LEAF := Color("#3fae5a")
const SKY := Color("#4cc9ff")
const PINK := Color("#ff7ab8")
const WOOD := Color("#d99a55")
const WOOD_DARK := Color("#9c6232")
const STUFF := {"points": SUN, "wood": Color("#e8ab66"), "stone": Color("#cfc9de"), "metal": Color("#8fb4ea")}
## What the keys are called on a gamepad.
const PAD := {"E": "Y", "R": "X", "Q": "Right", "C": "Left", "I": "Up", "N": "Down", "Y": "Up", "LMB": "RT", "RMB": "LT", "F": "R3", "G": "LB", "T": "B",
	"Tab": "Back", "Esc": "Start", "Space": "A", "Shift": "L3", "1-9": "RB", "WASD": "Stick"}

static var pad := false         ## a gamepad was touched last, so its buttons are shown
static var _fonts := {}
static var _theme: Theme
static var _icons := {}
static var _caps := {}


## fat: headlines and numbers, comic: exclamations, body: everything else
static func font(kind := "body") -> Font:
	if not _fonts.has(kind):
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/%s.ttf" % {"fat": "LuckiestGuy-Regular", "comic": "Bangers-Regular", "body": "LilitaOne-Regular"}[kind])
		if kind == "comic":
			v.spacing_glyph = 1
		_fonts[kind] = v
	return _fonts[kind]


static func icon(n: String) -> Texture2D:
	if not _icons.has(n):
		var p := "res://assets/ui/icons/%s.png" % n
		if not ResourceLoader.exists(p):
			p = "res://assets/ui/icons/%s.svg" % n
		_icons[n] = load(p) if ResourceLoader.exists(p) else null
	return _icons[n]


static func box(fill: Color, radius := 18, border := 5, edge := INK, drop := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = edge
	s.anti_aliasing_size = 1.2
	if drop > 0:
		s.shadow_color = Color(INK, 0.55)
		s.shadow_size = 1
		s.shadow_offset = Vector2(0, drop)
	s.set_content_margin_all(16)
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 28
	for c: String in ["Label", "RichTextLabel"]:
		t.set_color("font_color", c, CREAM)
	t.set_color("default_color", "RichTextLabel", CREAM)
	for n: String in ["normal_font_size", "bold_font_size", "mono_font_size"]:
		t.set_font_size(n, "RichTextLabel", 26)

	var b := {"normal": SUN, "hover": Color("#ffdf7a"), "pressed": ORANGE, "disabled": Color("#8a7a9c"), "focus": Color(1, 1, 1, 0)}
	for k: String in b:
		var s := box(b[k], 16, 5, INK, 6 if k == "normal" or k == "hover" else 1)
		s.content_margin_left = 24
		s.content_margin_right = 24
		s.content_margin_top = 10
		s.content_margin_bottom = 8
		if k == "pressed":
			s.content_margin_top = 13
			s.content_margin_bottom = 5
		if k == "focus":
			s.border_color = Color(1, 1, 1, 0.9)
			s.set_border_width_all(4)
			s.set_expand_margin_all(4)
			s.shadow_size = 0
			s.shadow_color = Color(0, 0, 0, 0)
			s.set_corner_radius_all(20)
		t.set_stylebox(k, "Button", s)
		t.set_stylebox(k, "OptionButton", s)
	for c: String in ["Button", "OptionButton"]:
		t.set_font("font", c, font("fat"))
		t.set_font_size("font_size", c, 28)
		for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(k, c, INK)
		t.set_color("font_disabled_color", c, Color("#4a3d5e"))

	var field := box(Color("#fffaf0"), 12, 4, INK, 0)
	field.content_margin_left = 18
	field.content_margin_right = 18
	field.content_margin_top = 8
	field.content_margin_bottom = 8
	t.set_stylebox("normal", "LineEdit", field)
	var lit := field.duplicate()
	lit.border_color = SKY
	t.set_stylebox("focus", "LineEdit", lit)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.45))
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("selection_color", "LineEdit", Color(SKY, 0.5))
	t.set_color("font_selected_color", "LineEdit", INK)
	t.set_font_size("font_size", "LineEdit", 28)

	t.set_stylebox("panel", "PanelContainer", box(Color(NIGHT, 0.95), 26, 6, INK, 8))
	t.set_stylebox("panel", "Panel", box(Color(NIGHT, 0.95), 26, 6, INK, 8))

	var rail := box(Color("#16092b"), 11, 4, INK, 0)
	rail.set_content_margin_all(0)
	rail.content_margin_top = 11
	rail.content_margin_bottom = 11
	var fill := box(SLIME, 11, 4, INK, 0)
	fill.content_margin_top = 11
	fill.content_margin_bottom = 11
	t.set_stylebox("slider", "HSlider", rail)
	t.set_stylebox("grabber_area", "HSlider", fill)
	var hot := fill.duplicate()
	hot.bg_color = Color("#bdf77e")
	t.set_stylebox("grabber_area_highlight", "HSlider", hot)
	t.set_icon("grabber", "HSlider", _knob(CREAM))
	t.set_icon("grabber_highlight", "HSlider", _knob(SUN))
	t.set_icon("grabber_disabled", "HSlider", _knob(Color.GRAY))

	t.set_icon("checked", "CheckButton", _switch(true))
	t.set_icon("unchecked", "CheckButton", _switch(false))
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover_pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", t.get_stylebox("focus", "Button"))

	var bar := StyleBoxFlat.new()
	bar.bg_color = Color(INK, 0.5)
	bar.set_corner_radius_all(6)
	bar.content_margin_left = 6
	bar.content_margin_right = 6
	var grab := StyleBoxFlat.new()
	grab.bg_color = SUN
	grab.set_corner_radius_all(6)
	t.set_stylebox("scroll", "VScrollBar", bar)
	for k: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(k, "VScrollBar", grab)
	var menu := box(CREAM, 12, 4, INK, 4)
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", CORAL)
	t.set_font_size("font_size", "PopupMenu", 26)
	t.set_constant("separation", "HBoxContainer", 14)
	t.set_constant("separation", "VBoxContainer", 12)
	_theme = t
	return t


static func _knob(c: Color) -> ImageTexture:
	return _raster(34, 34, func(p: Vector2) -> Color:
		var d := p.distance_to(Vector2(17, 17))
		var a := clampf(16.5 - d, 0.0, 1.0)
		return Color(INK.lerp(c, clampf(12.0 - d, 0.0, 1.0)), a))


static func _switch(on: bool) -> ImageTexture:
	return _raster(76, 40, func(p: Vector2) -> Color:
		var q := Vector2(clampf(p.x, 20.0, 56.0), 20.0)
		var d := p.distance_to(q)
		var a := clampf(19.5 - d, 0.0, 1.0)
		var c := INK.lerp(SLIME if on else Color("#7b6b93"), clampf(15.0 - d, 0.0, 1.0))
		var k := p.distance_to(Vector2(55.0 if on else 21.0, 20.0))
		c = c.lerp(INK, clampf(15.5 - k, 0.0, 1.0)).lerp(CREAM, clampf(11.5 - k, 0.0, 1.0))
		return Color(c, a))


static func _raster(w: int, h: int, f: Callable) -> ImageTexture:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			im.set_pixel(x, y, f.call(Vector2(x + 0.5, y + 0.5)))
	return ImageTexture.create_from_image(im)


# ------------------------------------------------------------------------ drawing helpers
## Outlined comic lettering. align: -1 left, 0 centre, 1 right. pos.y is the baseline.
static func text(on: CanvasItem, kind: String, pos: Vector2, s: String, size: int, colour: Color, align := -1, edge := -1, edge_colour := INK) -> float:
	var f := font(kind)
	if kind == "fat":
		s = s.to_upper()          # its lower case is a second, wonkier set of capitals
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if align == 0:
		pos.x -= w * 0.5
	elif align == 1:
		pos.x -= w
	if edge < 0:
		edge = maxi(6, size / 4)
	var e := Color(edge_colour, edge_colour.a * colour.a)
	if edge > 0:
		on.draw_string_outline(f, pos + Vector2(0, size * 0.06), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge, e)
		on.draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, edge, e)
	on.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, colour)
	return w


static func width(kind: String, s: String, size: int) -> float:
	return font(kind).get_string_size(s.to_upper() if kind == "fat" else s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## The biggest size up to px at which a text is no wider than this.
static func fit(kind: String, s: String, px: int, wide: float) -> int:
	var w := width(kind, s, px)
	if w <= wide:
		return px
	px = maxi(int(px * wide / w) + 1, 9)
	while px > 9 and width(kind, s, px) > wide:
		px -= 1
	return px


static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out


## A pill-shaped meter with an ink rim and a glossy top.
static func meter(on: CanvasItem, r: Rect2, amount: float, colour: Color, back := Color("#16092b"), ghost := 0.0) -> void:
	var rad := r.size.y * 0.5
	pill(on, r.grow(5), INK)
	pill(on, r, back)
	if ghost > amount:
		_part_pill(on, r, ghost, Color(CREAM, 0.75))
	if amount > 0.001:
		_part_pill(on, r, amount, colour)
		var g := Rect2(r.position + Vector2(rad * 0.7, r.size.y * 0.17), Vector2(maxf(r.size.x * amount - rad * 1.4, 0.0), r.size.y * 0.22))
		if g.size.x > 2.0:
			pill(on, g, Color(1, 1, 1, 0.38))


static func _part_pill(on: CanvasItem, r: Rect2, amount: float, colour: Color) -> void:
	var w := r.size.x * clampf(amount, 0.0, 1.0)
	if w >= r.size.y:
		pill(on, Rect2(r.position, Vector2(w, r.size.y)), colour)
	else:
		on.draw_circle(r.position + Vector2(r.size.y * 0.5, r.size.y * 0.5), w * 0.5, colour, true, -1.0, true)


static func pill(on: CanvasItem, r: Rect2, colour: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = colour
	s.set_corner_radius_all(int(r.size.y * 0.5))
	s.anti_aliasing_size = 1.0
	on.draw_style_box(s, r)


static func card(on: CanvasItem, r: Rect2, fill: Color, radius := 16, border := 5, edge := INK, drop := 5) -> void:
	on.draw_style_box(box(fill, radius, border, edge, drop), r)


static func picture(on: CanvasItem, n: String, mid: Vector2, size: float, tint := Color.WHITE, turn := 0.0) -> void:
	var t := icon(n)
	if t == null:
		return
	var k := size / maxf(t.get_width(), t.get_height())
	on.draw_set_transform(mid, turn, Vector2(k, k))
	on.draw_texture(t, -t.get_size() * 0.5, tint)
	on.draw_set_transform(Vector2.ZERO)


## Like picture(), but shrinks to stay inside a box.
static func picture_in(on: CanvasItem, n: String, r: Rect2, tint := Color.WHITE, turn := 0.0, zoom := 1.0) -> void:
	var t := icon(n)
	if t == null:
		return
	var k := minf(r.size.x / t.get_width(), r.size.y / t.get_height()) * zoom
	picture(on, n, r.get_center(), k * maxf(t.get_width(), t.get_height()), tint, turn)


static func key_width(k: String, size: int) -> float:
	if k in ["LMB", "RMB"] and not pad:
		return size * 1.04
	return maxf(width("body", key_name(k), size) + size * 0.7, size * 1.35)


## What is printed on a key: k is its name on a US keyboard, or stands for a gamepad button.
static func key_name(k: String) -> String:
	if pad:
		return PAD.get(k, k)
	if not _caps.has(k):
		_caps[k] = _printed(k)
	return _caps[k]


static func _printed(k: String) -> String:
	if k == "WASD":
		var four := [_printed("W"), _printed("A"), _printed("S"), _printed("D")]
		return ("" if four.all(func(n: String) -> bool: return n.length() == 1) else " ").join(four)       # such as Comma A O E
	if k == "Ctrl" and OS.get_name() == "macOS":
		return "Option"                 # see Main._mac_keys
	if k.length() > 1 or DisplayServer.get_name() == "headless":
		return k
	var on := DisplayServer.keyboard_get_label_from_physical(OS.find_keycode_from_string(k))
	return OS.get_keycode_string(on) if on != KEY_NONE else k


## A mouse with one of its buttons lit up. pos is the baseline, like text.
static func mouse(on: CanvasItem, pos: Vector2, right: bool, size := 30) -> void:
	var w := size * 1.04
	var r := Rect2(pos.x, pos.y - size * 1.12, w, size * 1.5)
	card(on, r, CREAM, int(w * 0.5), 4, INK, 3)
	var b := StyleBoxFlat.new()
	b.bg_color = CORAL
	b.anti_aliasing_size = 1.0
	b.set("corner_radius_top_right" if right else "corner_radius_top_left", int(w * 0.5 - 4.0))
	var mid := r.position.x + w * 0.5
	var low := r.position.y + r.size.y * 0.46
	on.draw_style_box(b, Rect2(mid if right else r.position.x + 4.0, r.position.y + 4.0, w * 0.5 - 4.0, low - r.position.y - 4.0))
	on.draw_line(Vector2(mid, r.position.y + 3.0), Vector2(mid, low), INK, 3.0)
	on.draw_line(Vector2(r.position.x + 3.0, low), Vector2(r.end.x - 3.0, low), INK, 3.0)


## Text in which [E] turns into a key cap and [LMB] into a mouse. Returns its width.
static func tokens(on: CanvasItem, pos: Vector2, s: String, px := 30, colour := CREAM, align := 0) -> float:
	var bits := []
	var total := 0.0
	var rest := s
	while rest != "":
		var a := rest.find("[")
		if a == 0:
			var b := rest.find("]")
			var k := rest.substr(1, b - 1)
			var w := key_width(k, px)
			bits.append([true, k, w])
			total += w
			rest = rest.substr(b + 1)
		else:
			var t := rest if a < 0 else rest.substr(0, a)
			var w := width("body", t, px)
			bits.append([false, t, w])
			total += w
			rest = "" if a < 0 else rest.substr(a)
	var x := pos.x - total * (0.5 if align == 0 else 1.0 if align == 1 else 0.0)
	for b: Array in bits:
		if b[0]:
			keycap(on, Vector2(x, pos.y), b[1], px)
		else:
			text(on, "body", Vector2(x, pos.y), b[1], px, colour, -1, 9)
		x += b[2]
	return total


static func tokens_width(s: String, px: int) -> float:
	var w := 0.0
	for bit in s.split("["):
		var b := bit.find("]")
		if b >= 0:
			w += key_width(bit.substr(0, b), px)
			bit = bit.substr(b + 1)
		w += width("body", bit, px)
	return w


## Text over several lines.
static func lines(on: CanvasItem, pos: Vector2, s: String, wide: float, px := 24, colour := CREAM, align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	on.draw_multiline_string(font(), pos, s, align, wide, px, -1, colour)
	return font().get_multiline_string_size(s, align, wide, px).y


## Keyboard key, drawn as a little cap. Returns its width.
static func keycap(on: CanvasItem, pos: Vector2, k: String, size := 30) -> float:
	if k in ["LMB", "RMB"] and not pad:
		mouse(on, pos, k == "RMB", size)
		return size * 1.04
	k = key_name(k)
	var w := maxf(width("body", k, size) + size * 0.7, size * 1.35)
	var r := Rect2(pos.x, pos.y - size * 1.02, w, size * 1.35)
	card(on, r, CREAM, 9, 4, INK, 4)
	on.draw_string(font("body"), Vector2(pos.x + (w - width("body", k, size)) * 0.5, pos.y + size * 0.01), k, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
	return w


static func label(s: String, size := 28, colour := CREAM, kind := "body", edge := 0) -> Label:
	var l := Label.new()
	l.text = s
	l.uppercase = kind == "fat"
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if edge > 0:
		l.add_theme_constant_override("outline_size", edge)
		l.add_theme_color_override("font_outline_color", INK)
	return l


static func button(s: String, on_press: Callable, size := 28, fill := SUN) -> Button:
	var b := Button.new()
	b.text = s.to_upper()
	b.add_theme_font_size_override("font_size", size)
	if fill != SUN:
		for k: String in ["normal", "hover", "pressed"]:
			var st: StyleBoxFlat = theme().get_stylebox(k, "Button").duplicate()
			st.bg_color = fill if k == "normal" else fill.lightened(0.25) if k == "hover" else fill.darkened(0.15)
			b.add_theme_stylebox_override(k, st)
	b.mouse_entered.connect(func() -> void: Sfx.ui("tick", -16.0, 1.2))
	b.pressed.connect(func() -> void: Sfx.ui("click", -8.0))
	b.pressed.connect(on_press)
	return b
