extends SceneTree
## Capture the actual menus at play resolution. Never use a player's save data.
var game
var target_dir=OS.get_environment("BOXING_MENU_DIR")
var failed=false

func _initialize():
	run.call_deferred()

func snap(id):
	game.hud.refresh(game)
	await process_frame
	await RenderingServer.frame_post_draw
	var frame=root.get_texture().get_image()
	if frame.save_png(target_dir.path_join(id+".png"))!=OK:
		printerr("Cannot save menu view ",id)
		failed=true
	print("Menu ",id," ",frame.get_size())

func run():
	create_timer(50.).timeout.connect(func():
		printerr("FAIL menu replay timed out")
		quit(1))
	if target_dir.is_empty() or DisplayServer.get_name()=="headless":
		quit(1)
		return
	game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=39284
	root.add_child(game)
	game.use_manual_clock()
	game.kit.volatile_run=true
	game.audio.enabled=false
	game.kit.quality=2
	game.lighting.adjust(game)
	game.hud.update_options()
	root.scaling_3d_scale=1.
	root.msaa_3d=Viewport.MSAA_2X
	await process_frame
	for i in 12:game.advance_frame(.05)
	var h=game.hud
	await snap("01-home")
	h.buttons.Modes.pressed.emit()
	await snap("02-modes")
	h.close_panels()
	h.buttons.Options.pressed.emit()
	for i in 3:
		h.buttons["Tab%d"%i].pressed.emit()
		await snap(["03-fight","04-display","05-audio"][i])
	h.close_panels()
	h.buttons.Kit.pressed.emit()
	await snap("06-kit")
	# Check the actual projected positions, not just the panel's own size.
	var palette=h.locker.get_global_rect()
	for i in 2:
		for hand in game.dynamics[i].hands:
			var wrist=game.camera.unproject_position(hand.global_position)
			print("Preview ",game.fighters[i]," ",wrist," panel edge ",palette.end.x)
			if not root.get_visible_rect().has_point(wrist) or palette.has_point(wrist):
				printerr("FAIL glove hidden by menu or outside frame")
				failed=true
	h.close_panels()
	h.buttons.Camera.pressed.emit()
	await snap("07-camera")
	h.close_panels()
	h.buttons.Help.pressed.emit()
	await snap("08-help")
	h.close_panels()
	h.buttons.Start.pressed.emit()
	for i in 45:game.advance_frame(.05)
	await snap("09-match")
	h.buttons.Pause.pressed.emit()
	await snap("10-pause")
	h.buttons.Restart.pressed.emit()
	await snap("11-confirm")
	h.buttons.ConfirmExit.pressed.emit()
	h.buttons.Training.pressed.emit()
	for i in 29:game.advance_frame(.05)
	await snap("12-training")
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
