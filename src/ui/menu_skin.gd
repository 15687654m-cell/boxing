extends Control
## Shared native controls. Keycaps and line icons never depend on emoji fonts.
const HEAVY = preload("res://assets/fonts/OpenSans-ExtraBoldItalic.res")
const BODY = preload("res://assets/fonts/OpenSans-Bold.res")
const INK = Color("101520")
const PAPER = Color("f6f7fb")
const MUTED = Color("b4c3d6")
const GOLD = Color("ffbf52")
const LINE = Color("ffffff26")
const PANEL = Color("111a28fc")
const ROW = Color("202e42f5")

static func box(fill: Color, radius=9, edge=LINE, border=1) -> StyleBoxFlat:
	var result = StyleBoxFlat.new()
	result.bg_color = fill
	result.set_corner_radius_all(radius)
	result.set_border_width_all(border)
	result.border_color = edge
	result.set_content_margin_all(0)
	return result

static func label(parent, caption, rect: Rect2, pts=16, tint=PAPER, align=HORIZONTAL_ALIGNMENT_LEFT, bold=false) -> Label:
	var node = Label.new()
	node.mouse_filter = MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font", HEAVY if bold else BODY)
	node.add_theme_font_size_override("font_size", pts)
	node.add_theme_color_override("font_color", tint)
	node.horizontal_alignment = align
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.text = caption
	node.position = rect.position
	node.size = rect.size
	parent.add_child(node)
	return node

static func format_button(b: Button, primary=false, icon="", key="", pts=16):
	b.focus_mode = FOCUS_ALL
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", HEAVY if primary else BODY)
	b.add_theme_font_size_override("font_size",pts)
	var left = not icon.is_empty() or not key.is_empty()
	var inset = 49 if icon else 16
	var cap = 0
	if key:
		cap = maxi(30,ceili(BODY.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+16)
		var hint = label(b,key,Rect2(b.size.x-cap-13,roundf((b.size.y-26)*.5),cap,26),13,
			INK if primary else MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		hint.name = "Key"
		hint.add_theme_stylebox_override("normal",box(Color("00000018") if primary else Color("ffffff0b"),6,
			Color("11182540") if primary else LINE))
	if icon:
		var glyph = Glyph.new()
		glyph.kind = icon
		glyph.tint = INK if primary else GOLD
		glyph.size = Vector2(24,24)
		glyph.position = Vector2(14,roundf((b.size.y-24)*.5))
		glyph.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(glyph)
	if left:b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var fill = GOLD if primary else ROW
		var edge = Color("ffffff33") if primary else LINE
		if state=="hover":
			fill=fill.lightened(.11)
			edge=Color("ffffff55")
		if state in ["pressed","hover_pressed"]:
			fill=GOLD.darkened(.07) if primary else Color("39404b")
			edge=GOLD
		if state=="focus":
			fill=Color.TRANSPARENT
			edge=Color("ffffff")
		var base = box(fill,9,edge,2 if state=="focus" else 1)
		if left:
			base.content_margin_left = inset
			base.content_margin_right = cap+20 if cap else 12
		b.add_theme_stylebox_override(state,base)
	for part in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		b.add_theme_color_override(part,INK if primary else PAPER)
	b.add_theme_color_override("font_disabled_color",MUTED)

class Glyph extends Control:
	var kind: String
	var tint: Color

	func stroke(points: Array):
		draw_polyline(PackedVector2Array(points),tint,2.,true)

	func _draw():
		var c=Vector2(12,12)
		match kind:
			"play":
				draw_colored_polygon(PackedVector2Array([Vector2(6,3),Vector2(21,12),Vector2(6,21)]),tint)
			"modes":
				for x in [3,14]:
					for y in [3,14]:
						draw_rect(Rect2(x,y,7,7),tint,false,1.8,true)
			"kit":
				stroke([Vector2(7,3),Vector2(3,6),Vector2(2,12),Vector2(6,17),Vector2(6,21),
					Vector2(17,21),Vector2(17,16),Vector2(21,11),Vector2(20,8),Vector2(17,8),
					Vector2(15,4),Vector2(7,3)])
				stroke([Vector2(6,16),Vector2(17,16)])
				stroke([Vector2(17,8),Vector2(14,12)])
			"options":
				for i in 3:
					var y=5+7*i
					var x=[8,16,10][i]
					draw_line(Vector2(2,y),Vector2(x-3,y),tint,2.,true)
					draw_line(Vector2(x+3,y),Vector2(22,y),tint,2.,true)
					draw_circle(Vector2(x,y),2.5,tint,false,1.8,true)
			"help":
				draw_arc(c,9.,0.,TAU,40,tint,2.,true)
				draw_line(Vector2(12,11),Vector2(12,17),tint,2.,true)
				draw_circle(Vector2(12,7.5),1.4,tint,true,-1.,true)
			"camera":
				draw_rect(Rect2(2,6,13,12),tint,false,2.,true)
				stroke([Vector2(15,10),Vector2(21,6),Vector2(21,18),Vector2(15,14)])
			"sound":
				stroke([Vector2(3,9),Vector2(7,9),Vector2(12,4),Vector2(12,20),Vector2(7,15),Vector2(3,15),Vector2(3,9)])
				for r in [5,9]:
					draw_arc(c,r,-.83,.83,18,tint,1.9,true)
			"back":
				stroke([Vector2(12,4),Vector2(4,12),Vector2(12,20)])
				draw_line(Vector2(4,12),Vector2(21,12),tint,2.,true)
