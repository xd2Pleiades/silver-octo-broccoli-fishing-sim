class_name CrewBubbles
extends Control
## Speech bubbles above heads. Positions come from main.crew_view.head_position(sailor) and
## main.rig.camera. With no crew view or no camera nothing is shown. Mouse passes through.

const BUBBLE_W := 260.0
const GAP := 14.0

var _bubbles: Dictionary = {}    # instance id -> PanelContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func sync(main, game) -> void:
	var view = UITheme.prop(main, "crew_view")
	var rig = UITheme.prop(main, "rig")
	var cam = UITheme.prop(rig, "camera")
	var used: Dictionary = {}
	if view != null and cam != null and game != null and view.has_method("head_position"):
		for s in game.sailors:
			if String(s.speech_bubble) == "" or float(s.speech_t) <= 0.0:
				continue
			var head = view.head_position(s)
			var sp: Vector2
			if head is Vector3:
				if cam.is_position_behind(head):
					continue
				sp = cam.unproject_position(head)
			elif head is Vector2:
				sp = head
			else:
				continue
			var key: int = s.get_instance_id()
			var b: PanelContainer = _bubble_for(key)
			(b.get_child(0) as Label).text = String(s.speech_bubble)
			b.reset_size()
			var sz: Vector2 = b.get_combined_minimum_size()
			b.size = sz
			b.position = sp - Vector2(sz.x * 0.5, sz.y + GAP)
			b.visible = true
			used[key] = true
	for key in _bubbles.keys():
		if not used.has(key):
			(_bubbles[key] as PanelContainer).visible = false


func _bubble_for(key: int) -> PanelContainer:
	if _bubbles.has(key):
		return _bubbles[key]
	var b := PanelContainer.new()
	b.theme_type_variation = "PaperPanel"
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = UITheme.wrap_label("", "InkLabel", BUBBLE_W)
	b.add_child(l)
	add_child(b)
	_bubbles[key] = b
	return b
