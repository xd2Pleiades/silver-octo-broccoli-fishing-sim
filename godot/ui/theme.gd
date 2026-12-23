class_name UITheme
extends RefCounted
## One theme, built in code. 1962 ship's paper and brass: dark navy translucent plates with thin
## brass edges and cream text for the HUD; cream paper with ink for the chart, auction and sheet.
## Built-in font only. Nothing below 15 px.

const NAVY := Color(0.07, 0.11, 0.17, 0.86)
const NAVY_EDGE := Color(0.78, 0.60, 0.30, 0.90)
const NAVY_DIM := Color(0.55, 0.42, 0.22, 0.90)
const BRASS := Color(0.90, 0.72, 0.40)
const CREAM := Color(0.96, 0.92, 0.82)
const CREAM_DIM := Color(0.78, 0.75, 0.68)
const PAPER := Color(0.93, 0.88, 0.76, 1.0)
const PAPER_BTN := Color(0.84, 0.78, 0.64, 1.0)
const PAPER_BTN_HOVER := Color(0.90, 0.85, 0.72, 1.0)
const PAPER_EDGE := Color(0.50, 0.38, 0.22)
const INK := Color(0.14, 0.11, 0.08)
const INK_DIM := Color(0.34, 0.28, 0.22)
const WARN := Color(1.0, 0.70, 0.30)
const DANGER := Color(1.0, 0.45, 0.38)
const GOOD := Color(0.66, 0.88, 0.60)
const GREY := Color(0.55, 0.55, 0.52)
const BAR_BG := Color(0.02, 0.03, 0.05, 0.92)
const BTN_BG := Color(0.12, 0.18, 0.26, 0.96)
const BTN_HOVER := Color(0.18, 0.27, 0.37, 0.98)
const BTN_PRESSED := Color(0.26, 0.20, 0.10, 0.98)

const FONT_BODY := 16
const FONT_SMALL := 15
const FONT_HEAD := 20
const FONT_BIG := 24

static var _theme: Theme = null


static func get_theme() -> Theme:
	if _theme == null:
		_theme = build()
	return _theme


static func box(bg: Color, edge: Color, margin: int = 8, radius: int = 4, edge_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(edge_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_BODY
	# Plain labels: cream on navy.
	t.set_color("font_color", "Label", CREAM)
	t.set_font_size("font_size", "Label", FONT_BODY)
	t.set_stylebox("panel", "PanelContainer", box(NAVY, NAVY_EDGE, 8, 4, 1))
	t.set_stylebox("panel", "Panel", box(NAVY, NAVY_EDGE, 8, 4, 1))
	# Buttons: brass edge, grey when disabled.
	t.set_stylebox("normal", "Button", box(BTN_BG, NAVY_DIM, 6, 3, 1))
	t.set_stylebox("hover", "Button", box(BTN_HOVER, BRASS, 6, 3, 1))
	t.set_stylebox("pressed", "Button", box(BTN_PRESSED, BRASS, 6, 3, 1))
	t.set_stylebox("focus", "Button", box(BTN_HOVER, BRASS, 6, 3, 2))
	t.set_stylebox("disabled", "Button", box(Color(0.09, 0.10, 0.12, 0.85), Color(0.35, 0.35, 0.33), 6, 3, 1))
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", BRASS)
	t.set_color("font_pressed_color", "Button", BRASS)
	t.set_color("font_focus_color", "Button", CREAM)
	t.set_color("font_disabled_color", "Button", GREY)
	t.set_font_size("font_size", "Button", FONT_BODY)
	# Bars.
	t.set_stylebox("background", "ProgressBar", box(BAR_BG, NAVY_DIM, 0, 2, 1))
	t.set_stylebox("fill", "ProgressBar", box(BRASS, BRASS, 0, 2, 0))
	t.set_color("font_color", "ProgressBar", CREAM)
	t.set_font_size("font_size", "ProgressBar", FONT_SMALL)

	# Type variations.
	t.set_type_variation("Head", "Label")
	t.set_color("font_color", "Head", BRASS)
	t.set_font_size("font_size", "Head", FONT_HEAD)
	t.set_type_variation("Big", "Label")
	t.set_color("font_color", "Big", CREAM)
	t.set_font_size("font_size", "Big", FONT_BIG)
	t.set_type_variation("Small", "Label")
	t.set_color("font_color", "Small", CREAM_DIM)
	t.set_font_size("font_size", "Small", FONT_SMALL)
	t.set_type_variation("Warn", "Label")
	t.set_color("font_color", "Warn", WARN)
	t.set_type_variation("Danger", "Label")
	t.set_color("font_color", "Danger", DANGER)
	t.set_type_variation("Good", "Label")
	t.set_color("font_color", "Good", GOOD)

	# Paper: the chart, the auction and the sheet.
	t.set_type_variation("PaperPanel", "PanelContainer")
	t.set_stylebox("panel", "PaperPanel", box(PAPER, PAPER_EDGE, 10, 4, 2))
	t.set_type_variation("InkLabel", "Label")
	t.set_color("font_color", "InkLabel", INK)
	t.set_font_size("font_size", "InkLabel", FONT_BODY)
	t.set_type_variation("InkHead", "Label")
	t.set_color("font_color", "InkHead", INK)
	t.set_font_size("font_size", "InkHead", FONT_HEAD)
	t.set_type_variation("InkSmall", "Label")
	t.set_color("font_color", "InkSmall", INK_DIM)
	t.set_font_size("font_size", "InkSmall", FONT_SMALL)
	t.set_type_variation("PaperButton", "Button")
	t.set_stylebox("normal", "PaperButton", box(PAPER_BTN, PAPER_EDGE, 6, 3, 1))
	t.set_stylebox("hover", "PaperButton", box(PAPER_BTN_HOVER, INK, 6, 3, 1))
	t.set_stylebox("pressed", "PaperButton", box(Color(0.74, 0.66, 0.50), INK, 6, 3, 1))
	t.set_stylebox("focus", "PaperButton", box(PAPER_BTN_HOVER, INK, 6, 3, 2))
	t.set_stylebox("disabled", "PaperButton", box(Color(0.80, 0.78, 0.72), GREY, 6, 3, 1))
	t.set_color("font_color", "PaperButton", INK)
	t.set_color("font_hover_color", "PaperButton", INK)
	t.set_color("font_pressed_color", "PaperButton", INK)
	t.set_color("font_focus_color", "PaperButton", INK)
	t.set_color("font_disabled_color", "PaperButton", GREY)
	t.set_font_size("font_size", "PaperButton", FONT_BODY)
	# Tabs on the paper sheet.
	t.set_stylebox("panel", "TabContainer", box(PAPER, PAPER_EDGE, 10, 3, 1))
	t.set_stylebox("tab_selected", "TabContainer", box(PAPER_BTN_HOVER, PAPER_EDGE, 10, 3, 1))
	t.set_stylebox("tab_unselected", "TabContainer", box(PAPER_BTN, PAPER_EDGE, 10, 3, 1))
	t.set_stylebox("tab_hovered", "TabContainer", box(PAPER_BTN_HOVER, INK_DIM, 10, 3, 1))
	t.set_color("font_selected_color", "TabContainer", INK)
	t.set_color("font_unselected_color", "TabContainer", INK_DIM)
	t.set_color("font_hovered_color", "TabContainer", INK)
	t.set_font_size("font_size", "TabContainer", FONT_BODY)
	return t


static func label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func wrap_label(text: String, variation: String = "", width: float = 0.0) -> Label:
	var l := label(text, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if width > 0.0:
		l.custom_minimum_size = Vector2(width, 0)
	return l


static func plate(width: float, variation: String = "") -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(width, 0)
	if variation != "":
		p.theme_type_variation = variation
	return p


static func with_article(name: String) -> String:
	## "an albacore", "a yellowfin": the article for a fish or other common noun.
	var first: String = name.substr(0, 1).to_lower()
	return ("an " if first in ["a", "e", "i", "o", "u"] else "a ") + name


static func yen(v: float) -> String:
	## Whole yen with thousands separators, e.g. Y25,000 shown as the yen sign.
	var n: int = int(round(v))
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-\u00a5" if n < 0 else "\u00a5") + out


static func pct(v: float) -> String:
	return "%d%%" % int(round(clampf(v, 0.0, 1.0) * 100.0))


static func hit_rect(c: Control) -> Rect2:
	## Screen rect of a control. Under the UI's CanvasLayer the local rect is already in screen
	## pixels, so it is used when the control is not in the tree (for example in a headless test).
	if c.is_inside_tree():
		return c.get_global_rect()
	return Rect2(c.position, c.size)


static func hit(c: Control, p: Vector2) -> bool:
	return c.visible and hit_rect(c).has_point(p)


static func viewport_size(c: Control) -> Vector2:
	if c.is_inside_tree():
		return c.get_viewport_rect().size
	return Vector2(1280.0, 800.0)


static func prop(obj, name: String):
	## Null-safe property read for objects owned by other workers (main, rig, orders, sailors).
	if obj == null:
		return null
	return obj.get(name)
