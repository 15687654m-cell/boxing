extends SceneTree
## Capture the actual fight renderer, without sound or HUD. See scripts/record-fixes.sh.
const STEP=1./60.
const FRAMES=72
var game
var target_dir=OS.get_environment("BOXING_FRAMES")
var frame_number=0

func _initialize():
	run.call_deferred()

func setup(gap:float):
	game.rng.seed=39284
	game.reset_match()
	game.start_round()
	game.advance_frame(1.)
	var c=game.combat
	c.clear_actions()
	c.wait.fill(12.)
	c.grab_after=game.age+12.
	var w=game.walk
	w.pos=[Vector3.LEFT*gap*.5,Vector3.RIGHT*gap*.5]
	w.vel.fill(Vector3.ZERO)
	w.delta.fill(Vector3.ZERO)
	w.advance.fill(0.)
	w.side.fill(0.)
	w.change.fill(9.)
	w.frame()
	if c.captured:c.pose_driver.reset_contacts()
	else:c.pose_driver.steps.reset(game)
	game.advance_frame(.16)
	w.pos=[Vector3.LEFT*gap*.5,Vector3.RIGHT*gap*.5]
	w.vel.fill(Vector3.ZERO)
	w.delta.fill(Vector3.ZERO)
	w.frame()
	game.hud.hide()

func position_camera(section:int,progress:float):
	var camera=game.camera
	var focus=Vector3(0.,1.355,0.)
	var offset=Vector3(.32-.58*progress,.16,2.40)
	camera.fov=31.
	match section:
		1:
			offset=Vector3(-.61+.35*progress,.19,-2.30)
		2:
			focus=Vector3(.34,1.55,0.)
			offset=Vector3(-.61+.28*progress,.07,1.62)
		3:
			focus=Vector3(0.,.99,0.)
			offset=Vector3(.6-progress*.9,.20,4.52)
	camera.global_position=game.pair.global_transform*(focus+offset)
	camera.look_at(game.pair.global_transform*focus,Vector3.UP)
	camera.walls(game)

func run():
	if target_dir.is_empty():
		printerr("Set BOXING_FRAMES to an existing output directory")
		quit(1)
		return
	game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=39284
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	game.kit.boxer_kicks=true
	game.kit.quality=2
	game.lighting.adjust(game)
	root.msaa_3d=Viewport.MSAA_DISABLED
	root.scaling_3d_scale=1.
	for light in game.find_children("*","Light3D",true,false):light.shadow_enabled=false
	await process_frame
	for section in 4:
		setup(1.075 if section==3 else 1.01)
		var c=game.combat
		var rocky=game.dynamics[1]
		for f in FRAMES:
			if section==0:
				if f==5:c.start(0,"jab",1)
				if f==36:c.start(0,"cross",0)
			elif section==1:
				if f==6:c.start(1,"paw",0)
				if f==38:c.start(1,"rake",1)
			elif section==2:
				# Controlled, mirrored impact impulses. Do not edit the score.
				if f in [6,38]:rocky.contact("hook",1 if f==6 else -1,7.,false)
			elif f==7:c.start(0,"roundhouse",0)
			game.advance_frame(STEP)
			game.hud.hide()
			position_camera(section,float(f)/float(FRAMES))
			await process_frame
			await RenderingServer.frame_post_draw
			var capture=root.get_texture().get_image()
			if capture.save_jpg(target_dir.path_join("%04d.jpg"%frame_number),.95)!=OK:
				printerr("Cannot save video frame ",frame_number)
				quit(1)
				return
			frame_number+=1
		print("Recorded section ",section+1," — ",frame_number," frames, contacts ",game.contacts.serial)
	game.queue_free()
	await process_frame
	quit(0)
