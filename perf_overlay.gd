extends CanvasLayer
## FPS and load on screen. F3 or a three-finger tap shows and hides it.
var label := Label.new()
var timer := 0.0

func _ready() -> void:
	layer = 100
	visible = false
	label.position = Vector2(12, 98)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)

func _input(event: InputEvent) -> void:
	var key: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3
	var tap: bool = event is InputEventScreenTouch and event.pressed and event.index == 2
	if key or tap:
		visible = not visible

func _process(delta: float) -> void:
	timer -= delta
	if timer > 0.0 or not visible:
		return
	timer = 0.25
	label.text = "FPS %d\nскрипты %.1f мс · физика %.1f мс\nвызовы отрисовки %d · объекты %d\nтреугольники %d" % [
		Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
