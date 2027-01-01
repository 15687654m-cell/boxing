extends Node3D
## Live decisions and contacts use the physics clock. The paired players
## handle rehearsals, tie-ups, rope sequences, falls and between-round poses.
signal heavy_hit

const Dynamics = preload("res://src/physics/impact_motion.gd")
const Roo=preload("res://src/fighters/rocky/roo_exchange.gd")
const ROO_DRILLS=["RooPost","H_Jab","RooPush"]
const DEMO_CLIPS = ["R_Body","Clinch","H_Cross","Rest","R_Probe","R_OneTwo","R_Hook","H_Uppercut"]
const DRILLS = [
	"H_DuckLeft","R_DuckRight","H_BodyHookLeft","R_BodyHookRight",
	"R_DuckLeft","H_DuckRight","R_BodyHookLeft","H_BodyHookRight",
	"H_Jab","R_Jab","H_Cross","R_Cross","H_Hook","R_Hook","H_Body","R_Body","H_Uppercut","R_Uppercut","H_Double","R_Double","H_OneTwo","R_OneTwo"]
var practice=false
var program=DEMO_CLIPS
const PATH_BOXER := NodePath("Formation/Boxer")
const PATH_BOXER_PLAYER := NodePath("Formation/Boxer/AnimationPlayer")
const PATH_ROCKY_PLAYER := NodePath("Formation/Rocky/AnimationPlayer")
const Motion = preload("res://src/animation/data/motion.gd")
const SPEEDS = [1.0, 0.5, 0.25, 1.5, 2.0]
const CAREER_PATH = "user://boxing_career.cfg"
var kit
var capture_layer=preload("res://src/animation/capture/capture_motion.gd").new()
var lighting
var record_sample=0
var victory_id=-1
var preview=false
var motion_layer
var contacts
var combat
var walk
var ropes
var series
var boxing
var vision
var opening_health=[100.,100.]
var opening_hits=[0,0]
var fighters = ["Шихо", "Рокки"]
const LOW_COST = ["Jab", "Probe", "Slip", "Cover", "Pull"]
const COMBOS = ["Double", "HighLow", "Inside", "Pressure", "OneTwo", "Rush", "Pivot", "Flurry"]
const SINGLE = ["BodyHookLeft","BodyHookRight", "Hook", "Uppercut", "Body", "Cross", "Jab"]
const EVASIONS = ["DuckLeft","DuckRight", "Slip", "Roll", "Pull", "Sway"]
const BLOCKS = ["Probe", "Cover", "Inside", "Pressure"]

@export_range(7,60,1) var rest_seconds: int = 60
@export_range(10, 180, 5) var round_seconds: int = 180
@export_range(1,12,1) var max_rounds:int=12:
	set(value):max_rounds=clampi(value,1,12)
@export_range(0.1, 3.0, 0.01) var damage_scale: float = 0.16
## Percent chance per streak of two clean hits by a rope. One series at most per round.
@export_range(0.,100.,.1) var rope_series_chance:float=3.
@export var random_seed: int = 0
@export_enum("Классика", "Атакующий", "Контрпанчер", "Аутфайтер") var style_shiho: String = "Классика"
@export_enum("Классика", "Атакующий", "Контрпанчер", "Аутфайтер") var style_rocky: String = "Классика"
@export_range(0.0,1.35,.05) var reaction_strength: float = 1.0
@export_range(0.0,.22,.01) var floor_restitution: float = .12
@export_range(.75,1.45,.05) var transition_scale: float = 1.0
var dynamics = []
var demo = false
var demo_index = 0
var pose_updated = false
@onready var pair = $Formation
@onready var players = [get_node(PATH_BOXER_PLAYER), get_node(PATH_ROCKY_PLAYER)]
@onready var camera = $Spectator
@onready var hud = $Interface
@onready var audio = $Sounds
@onready var secondary = get_node(PATH_BOXER)
var rng = RandomNumberGenerator.new()
var brain = preload("res://src/match/fighter_brain.gd").new()
var shiho_ai
var pose_prev: Array = [[], []]
var pose_curr: Array = [[], []]
var pose_blended := false
var health = [100.0, 100.0]
var stamina = [100.0, 100.0]
var wins = [0, 0]
var hits = [0, 0]
## Persistent recovery multipliers: Shiho (0) and Rocky (1).
var recovery_efficiency: Array[float] = [1.0, 1.0]
var career_bouts: int = 0
var career_penalty_applied := false
var fell = [false, false]
var phase = "ready"
var paused = false
var speed_index = 0
var light_scale=1.
var remaining = 180.0
var round_id = 1
var winner = -1
var loser = -1
var knockout = false
var current = ""
var moves=preload("res://src/animation/angle_moves.gd").new()
var clip_time = 0.0
var clip_rate = 1.0
var phase_time = 0.0
var age = 0.0
var event_index = 0
var next_attacker = -1
var opponent_can_reply = false
var previous = ["", ""]
var anchor = Vector3.ZERO
var angle_start = 0.0
var distance_between = 1.85
var previous_gap = 1.85
var transition_duration = 0.0
var manual_bank=0.
var bar_service
var active_speed: float:
	get: return SPEEDS[speed_index]

func _ready():
	# The camera is driven from _process, so engine interpolation would lag it.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in 2:
		dynamics.append(Dynamics.new(pair.get_child(i),i))
		# Cubic sampling preserves the exact keyed contacts at the 30 Hz source rate.
		for name_key in players[i].get_animation_list():
			var anim = players[i].get_animation(name_key)
			for track_index in anim.get_track_count():
				if anim.track_get_type(track_index) in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D]:
					anim.track_set_interpolation_type(track_index,Animation.INTERPOLATION_CUBIC)
	if random_seed:
		rng.seed = random_seed
	else:
		rng.randomize()
	load_career()
	shiho_ai=preload("res://src/fighters/rapi/shiho_personality.gd").new()
	shiho_ai.setup(self)
	combat=preload("res://src/combat/live_combat.gd").new(self)
	contacts=preload("res://src/combat/contact_solver.gd").new(self)
	walk=preload("res://src/animation/ring_walk.gd").new(self)
	ropes=preload("res://src/arena/ring_ropes.gd").new(self)
	series=preload("res://src/combat/rope_series.gd").new(self)
	boxing=preload("res://src/animation/boxing_motion.gd").new(self)
	vision=preload("res://src/animation/eye_contact.gd").new(self)
	motion_layer=preload("res://src/animation/ringside_motion.gd").new(self)
	kit=preload("res://src/equipment/kit.gd").new(self)
	lighting=preload("res://src/arena/finish.gd").new()
	lighting.name="StudioLight"
	add_child(lighting)
	lighting.setup(self)
	adjust_light()
	hud.connect_controls(self)
	reset_match()
	var mat=StaticBody3D.new()
	mat.name="ContactPlane"
	mat.collision_layer=16
	mat.collision_mask=8|32
	var shape=CollisionShape3D.new()
	shape.shape=WorldBoundaryShape3D.new()
	mat.add_child(shape)
	add_child(mat)
	for i in 2:
		var rig=preload("res://src/physics/active_rig.gd").new()
		rig.name=["BoxerDrives","RockyDrives"][i]
		add_child(rig)
		dynamics[i].motors=rig
		rig.setup(self,dynamics[i])
	secondary.sync_pose()
	var appearance = preload("res://src/fighters/rapi/rapi_match.gd").new()
	appearance.name = "Rapi"
	add_child(appearance)
	bar_service = preload("res://src/arena/npcs/bar_service.gd").new()
	bar_service.name = "BarService"
	$NewRing.add_child(bar_service)
	camera.update_view(self, 2.0)
	hud.refresh(self)

func adjust_light():
	$Sun.light_color = Color("fff0da")
	$Bounce.light_energy=.165*light_scale
	$Bounce.light_specular=.12
	var env=$World.environment
	env.background_color=Color("314354")
	env.ambient_light_color=Color("e1e9fa")
	env.ambient_light_energy=.43*light_scale
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.
	env.tonemap_white=4.2
	lighting.adjust(self)

func load_career():
	var config=ConfigFile.new()
	if config.load(CAREER_PATH)==OK:
		# Migrate the first version's Shiho-only value; Rocky starts fully recovered.
		var old_shiho=float(config.get_value("career","shiho_recovery_efficiency",1.0))
		recovery_efficiency[0]=clampf(float(config.get_value("career","shiho_recovery_efficiency",old_shiho)),.25,1.0)
		recovery_efficiency[1]=clampf(float(config.get_value("career","rocky_recovery_efficiency",1.0)),.25,1.0)
		career_bouts=maxi(0,int(config.get_value("career","completed_bouts",0)))

func save_career():
	# Headless CI must not write into a player's local career save.
	if DisplayServer.get_name()=="headless":return
	var config=ConfigFile.new()
	if config.load(CAREER_PATH)!=OK:config=ConfigFile.new()
	config.set_value("career","shiho_recovery_efficiency",recovery_efficiency[0])
	config.set_value("career","rocky_recovery_efficiency",recovery_efficiency[1])
	config.set_value("career","completed_bouts",career_bouts)
	var error=config.save(CAREER_PATH)
	if error!=OK:push_warning("Could not save boxing career: %s"%error)

func apply_career_penalty():
	if career_penalty_applied or preview or demo or practice:return
	career_penalty_applied=true
	for i in 2:
		var loss=rng.randf_range(.05,.09)
		recovery_efficiency[i]=maxf(.25,recovery_efficiency[i]*(1.0-loss))
	career_bouts+=1
	save_career()

func reset_match():
	if bar_service:
		bar_service.reset()
	career_penalty_applied=false
	get_tree().call_group("sweat","queue_free")
	if shiho_ai != null:shiho_ai.reset()
	camera.kick=0.
	kit.clear()
	preview=false
	motion_layer.clear()
	demo = false
	practice=false
	program=DEMO_CLIPS
	demo_index = 0
	wins = [0, 0]
	hits = [0, 0]
	previous = ["",""]
	brain.reset()
	paused = false
	audio.reset()
	speed_index = 0
	round_id = 1
	age = 0.0
	reset_round()
	state("ready")
	switch_motion("Stance", 0.0)

func reset_round(returned=false):
	combat.reset()
	contacts.reset()
	walk.reset()
	ropes.reset()
	series.clear()
	boxing.reset()
	vision.reset()
	remaining = round_seconds
	if not returned:
		health = [100.0, 100.0]
		stamina = [100.0, 100.0]
	opening_health=health.duplicate()
	opening_hits=hits.duplicate()
	fell = [false, false]
	knockout = false
	winner = -1
	loser = -1
	next_attacker = rng.randi_range(0, 1)
	opponent_can_reply = false
	pair.transform = Transform3D.IDENTITY
	distance_between = 1.85

	motion_layer.rest_drives()
	if not returned:secondary.restart()
	for dyn in dynamics:
		dyn.reset()
		dyn.gain = reaction_strength
	_forget_pose_blend()
	_reset_body_interpolation()

func state(value):
	if value!="live":
		combat.active=false
		series.interrupt()
	phase = value
	phase_time = 0.0

func start_round():
	if bar_service:
		bar_service.begin_round(bar_service.rng.randi_range(0, 99) if not demo and not practice else 100)
	var returned=phase=="break"
	var heading=pair.rotation.y
	var last=[]
	if returned:
		for dyn in dynamics:last.append([dyn.shown_pose.duplicate(),dyn.shown_hands.duplicate()])
	reset_round(returned)
	series.new_round()
	if returned:
		pair.rotation.y=heading
		for i in 2:
			dynamics[i].shown_pose.assign(last[i][0])
			dynamics[i].shown_hands.assign(last[i][1])
	state("intro")
	switch_motion("Guard", 0.32 if round_id == 1 else 0.29)
	audio.cue("bell",1.,.54)
	if not demo and not practice and shiho_ai != null:shiho_ai.on_round_start(round_id)
	_reset_body_interpolation()

func toggle_play():
	if phase in ["ready", "end"]:
		if phase == "end":
			reset_match()
		start_round()
	else:
		paused = not paused
		audio.set_paused(paused)
	hud.refresh(self)

func toggle_study():
	if phase=="study":
		reset_match()
		hud.show_interface()
		return
	if phase not in ["ready","end"]:return
	reset_match()
	state("study")
	record_sample=0
	switch_motion("Guard",.28,Motion.BOOK.Guard.duration/capture_layer.STUDY_TIME)
	hud.close_panels()
	hud.show_interface()

func toggle_demo(technique=false,roo_drills=false):
	if demo:
		reset_match()
		hud.refresh(self)
		return
	if phase not in ["ready","end"]: return
	reset_match()
	demo = true
	practice=technique
	program=ROO_DRILLS if roo_drills else (DRILLS if practice else DEMO_CLIPS)
	if camera.mode<7:camera.choose(0)
	hud.zoom_slider.value = 100
	hud.close_panels()
	hud.show_interface()
	start_round()
	if not practice:
		# Enter the closing seconds of a tiring round in the spectator demo.
		health=[40.,44.]
		stamina=[32.,39.]

func pick(values):
	return values[rng.randi_range(0, values.size()-1)]

func enter_clinch():
	var initiator=next_attacker if absf(health[0]-health[1])<12. else (0 if health[0]<health[1] else 1)
	# Use the paired action only when the retreat and the full tail fit.
	# Keep conventional clinches at the ropes and in the regular demo.
	var style=0
	var forward=pair.basis.x
	var end=walk.limit(pair.position+forward*2.15)
	var rear=walk.limit(pair.position-forward*1.48)
	if end.distance_to(pair.position+forward*2.15)<.01 and rear.distance_to(pair.position-forward*1.48)<.01:
		if motion_layer.ties%3==0:style=Roo.PUSH
		elif initiator==1 or motion_layer.ties%3==1:style=Roo.POST
	motion_layer.begin_clinch(1 if style else initiator,style)

func select_exchange():
	if demo:
		if demo_index == program.size():
			reset_match()
			return
		var demo_clip = program[demo_index]
		demo_index += 1
		if demo_clip in ["RooPost","RooPush"]:
			motion_layer.begin_clinch(1,Roo.POST if demo_clip=="RooPost" else Roo.PUSH)
			return
		if demo_clip=="Clinch":
			motion_layer.begin_clinch(0)
			return
		if demo_clip=="Rest":
			decide()
			return
		switch_motion(demo_clip,.255,.95)
		return
	if combat.enabled and not series.active:
		combat.begin()
		return
	if series.exchange():return
	if distance_between<=2.13 and motion_layer.wants_clinch():
		enter_clinch()
		return
	if walk.wants_steps():
		# Watch, circle and choose a new line before the next exchange.
		var stride=Motion.BOOK.Guard.duration/walk.travel_time
		switch_motion("Guard",.29*stride,stride)
		return
	var i = next_attacker
	if stamina[i] < 15 and stamina[1-i] > 29:
		i = 1-i
	var choice = brain.choose(self, i)
	var code = ("H_" if i == 0 else "R_") + choice
	var pace = rng.randf_range(.94, 1.09) * (.87 + .13 * stamina[i] / 100.0)
	if opponent_can_reply:
		pace *= 1.08
	opponent_can_reply = false
	next_attacker = 1-i if rng.randf() < .79 else i
	# Allow more time to regain the starting distance after close exchanges.
	var gap_delta = absf(distance_between - Motion.BOOK[moves.base(code)].root[0][3])
	switch_motion(code, clampf(.18 + gap_delta*.26,.18,.285), pace)

func switch_motion(code, blend=.18, rate=1.0):
	combat.active=false
	walk.begin()
	code=moves.begin(code,Motion.BOOK)
	current = code
	boxing.begin(code,moves.events)
	event_index = 0
	clip_time = 0.0
	clip_rate = rate
	previous_gap = distance_between
	transition_duration = blend*transition_scale
	motion_layer.transition(transition_duration)
	anchor = pair.position
	angle_start = pair.rotation.y
	if phase=="down":walk.prepare_fall()
	for i in 2:
		var player = players[i]
		dynamics[i].steps.begin(code,{"id":Motion.BOOK[code].id,"events":moves.events})
		dynamics[i].capture_transition(transition_duration)
		if not code.begins_with("Down_"):
			dynamics[i].falling = false
			dynamics[i].actor.transform = Transform3D.IDENTITY
		if player.current_animation == code:
			player.stop(true)
		player.play(code, 0.0)
		player.advance(0.0)
	pose_updated = true
	apply_travel()

func apply_travel(dt=0.):
	if phase in ["clinch","break"]:
		motion_layer.travel()
		return
	var keys = Motion.BOOK[current].root
	var p = minf(boxing.sample_time(clip_time) * Motion.RATE, keys.size()-1)
	var a = floori(p)
	var one = keys[a]
	var two = keys[mini(a+1, keys.size()-1)]
	var fraction = p-a
	var pos = Vector3(lerpf(one[0],two[0],fraction),0,lerpf(one[1],two[1],fraction))
	var gap = lerpf(one[3],two[3],fraction)
	var weight = smoothstep(0.,transition_duration,clip_time) if transition_duration>0.0 else 1.0
	if phase=="live" and not demo:
		walk.move(dt,gap,weight)
		return
	if phase=="down":
		pair.position=walk.landing(pos,clip_time)
	elif demo or phase in ["study","ready"]:
		var progress=p/(keys.size()-1)
		pair.position=(anchor.lerp(Vector3.ZERO,smoothstep(.02,.98,progress)*.54)+pos.rotated(Vector3.UP,angle_start)).limit_length(.93)
	else:
		pair.position=anchor+pos.rotated(Vector3.UP,angle_start)
	pair.rotation.y = angle_start + lerp_angle(one[2], two[2], fraction)
	distance_between = lerpf(previous_gap,gap,weight)

func apply_event(event):
	var sound = event[1]
	if sound in ["step","hop"]:
		# Foot planting owns the sound in live play. Paired fall and win
		# clips use their own recorded support markers.
		if phase not in ["live","ready","intro","break","clinch","study"]:
			audio.footstep(int(sound=="hop"),.52,active_speed)
		return
	if sound == "thud":
		# Actual contact with the mat schedules this cue.
		return
	if sound == "miss":
		audio.air_pass(active_speed,moves.duck)
		if not demo and not practice and shiho_ai != null:
			if int(event[2])==0:shiho_ai.on_her_miss()
			else:shiho_ai.on_her_dodge()
		series.interrupt()
		next_attacker = 1-int(event[2])
		opponent_can_reply = true
	elif sound == "hit" or sound == "guard":
		contacts.queue_strike(series.punch(event) if series.striking else event)
	elif sound == "swing":
		var i = int(Motion.BOOK[current].id)
		if i==1:audio.effort(active_speed)
		if i >= 0:
			stamina[i] = maxf(0,stamina[i] - rng.randf_range(7.5,11.0))
	else:
		if sound in ["power","jab","exhale"]:
			secondary.exhale = 0.76
	if sound != "miss":
		if sound not in ["hit","guard"]:audio.cue(sound,active_speed,.64 if sound=="swing" else 1.0)

func register_contact(event,at=Vector3.INF,part=-1,inward=Vector3.ZERO,skin_bone=-1):
	var i = int(event[2])
	var b = 1-i
	var block = event[1] == "guard"
	var impulse=event[3]*rng.randf_range(.91,1.12)
	var value=impulse*(1. if demo else damage_scale)
	walk.hit(b,event[3],block,inward)
	boxing.impact(b,event[3],event[4],event[5],block)
	var in_series=series.in_combo(event)
	# A series has a single outcome after the last swing. Never let the
	# ordinary low-health lottery interrupt a combination at the ropes.
	if not block:
		if in_series:series.last_hit=event
		if combat.active and combat.actions[i] != null:
			value *= combat.actions[i].damage_multiplier
		health[b]=maxf(1. if in_series else 0.,health[b]-value)
		# Use the confirmed impulse before the round's damage multiplier.
		if impulse > 6.0:
			heavy_hit.emit()
	var cost=4.0 if block else (7.7 if event[4]=="body" else 2.35)
	# Live actions include their own wind-up and recovery costs.
	if combat.active:cost=1.1 if block else (4.2 if event[4]=="body" else 1.8)
	stamina[b] = maxf(0.0,stamina[b]-cost)
	dynamics[b].contact(event[4],event[5],event[3],block,at,part,inward)
	audio.punch(event[3],block,b,active_speed)
	if not demo and not practice and shiho_ai != null:
		if block:
			if i==0:shiho_ai.on_her_strike_blocked()
			elif b==0:shiho_ai.on_her_block()
		else:
			if i==0:shiho_ai.on_her_hit(event[3],event[4])
			if b==0:shiho_ai.on_her_hurt(event[3],event[4])
	if not block:
		audio.accent(event[4],event[3],active_speed)
		if event[4]!="body" and event[3]>=3.0 and at.is_finite():spray_sweat(at,event[3])
		kit.hit(b,event[4],event[5],event[3],at,skin_bone)
		if b==0:
			var axis=Vector3(-1.,.66 if event[4]=="up" else -.06,event[5]*(.81 if event[4]=="hook" else .14))
			axis=pair.global_basis.orthonormalized()*axis.normalized()
			if not inward.is_zero_approx():axis=axis.lerp(inward,.45).normalized()
			if event[4]=="body" and part in [-1,1]:secondary.body_hit(at,inward,reaction_strength*event[3]/6.)
			secondary.chains.struck(axis,reaction_strength*event[3]/6.)
	camera.kick = .002 if block else .009
	if block:
		next_attacker = b
		opponent_can_reply = true
	else:
		hits[i] += 1
		if b == 0:
			secondary.blink = 1.0
			secondary.flinch=clampf(impulse*.17,.32,1.)
			audio.struck(event[4],event[3])
	if practice:health[b]=maxf(health[b],1.)
	var scripted_fall = demo and not practice and current in ["R_Hook","H_Uppercut"]
	var ordinary_fall=not block and not demo and not in_series and (health[b]<=0 or (not fell[b] and health[b]<30 and impulse>4.75 and rng.randf()<.61))
	if ordinary_fall or (scripted_fall and not block):
		begin_fall(b,event)

func spray_sweat(at,force):
	var drop=SphereMesh.new()
	drop.radius=.006
	drop.height=.012
	drop.radial_segments=6
	drop.rings=3
	var water=StandardMaterial3D.new()
	water.albedo_color=Color(.85,.93,1.,.75)
	water.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	water.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material=water
	var spray=CPUParticles3D.new()
	spray.mesh=drop
	spray.one_shot=true
	spray.explosiveness=.95
	spray.amount=int(clampf(force*6.,12.,40.))
	spray.lifetime=.45
	spray.direction=Vector3.UP
	spray.spread=75.
	spray.initial_velocity_min=.5
	spray.initial_velocity_max=1.6
	spray.gravity=Vector3(0,-6.,0)
	spray.speed_scale=active_speed
	spray.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	spray.add_to_group("sweat")
	add_child(spray)
	spray.global_position=at
	spray.finished.connect(spray.queue_free)
	spray.emitting=true

func begin_fall(b,event):
	if series.active:series.clear()
	if phase=="clinch":
		motion_layer.release_grip()
	loser = b
	if not demo and not practice and not preview and shiho_ai != null:
		if b==1:shiho_ai.on_rocky_falls()
		else:shiho_ai.on_shiho_falls()
	knockout = not demo and health[b] <= 0
	fell[b] = true
	state("down")
	dynamics[b].start_fall(event[4],event[5],event[3],floor_restitution)
	switch_motion("Down_"+str(b),.167)
	var down = Motion.BOOK[current]
	var k = down.root[roundi(3.84*Motion.RATE)]
	var at_push=walk.landing(Vector3(k[0],0,k[1]),3.84)
	dynamics[b].arms.pin(global_transform * Transform3D(Basis(Vector3.UP,angle_start),at_push))
	# Don't expose the raw Down animation during the contact frame.
	for d in dynamics:d.restore_pose()

func preview_victory():
	if phase not in ["end","ready"]:return
	reset_match()
	winner=0
	preview=true
	state("end")
	switch_motion("Win_0",.3)
	begin_victory()
	hud.close_panels()

func begin_victory():
	victory_id=(victory_id+1)%3
	var d=dynamics[0]
	d.capture_transition(.46)
	d.falling=false
	d.steps.begin("Guard",Motion.BOOK.Guard)
	players[0].play("Guard",0.)
	players[0].advance(0.)

func begin_animal_victory():
	# Rocky has a character-specific Win_1 animation in his own AnimationPlayer.
	# Reuse it instead of retargeting the human celebration onto the kangaroo rig.
	var d=dynamics[1]
	d.capture_transition(.46)
	d.falling=false
	players[1].play("Win_1",0.)
	players[1].advance(0.)

func decide():
	series.clear()
	if phase=="clinch":motion_layer.release_grip()
	# Score only this round. Carried damage from an earlier round cannot
	# award the same advantage again.
	var taken=[opening_health[0]-health[0],opening_health[1]-health[1]]
	var landed=[hits[0]-opening_hits[0],hits[1]-opening_hits[1]]
	if knockout:
		# The final animation sample has not gone through floor IK yet. Keep
		# both last solved poses; only the winner may animate after this point.
		for d in dynamics:d.restore_pose()
		pose_updated=false
		winner = 1-loser
	elif absf(taken[0]-taken[1])>=.001:
		winner=0 if taken[0]<taken[1] else 1
	elif landed[0]!=landed[1]:
		winner=0 if landed[0]>landed[1] else 1
	else:
		winner=-1
	if winner>=0:wins[winner]+=1
	# A KO always takes priority. At the final bell use all scored rounds.
	if knockout:
		state("end")
		if winner==1:begin_animal_victory()
	elif not demo and round_id>=max_rounds:
		winner=-1 if wins[0]==wins[1] else (0 if wins[0]>wins[1] else 1)
		state("end")
		switch_motion("Guard" if winner<0 else "Win_"+str(winner),.29)
	else:
		state("break")
		motion_layer.begin_break()
	audio.cue("end",1.,.62)
	if phase == "end":
		if not demo and not practice and not preview and shiho_ai != null:shiho_ai.on_match_end(winner)
		if winner==0:begin_victory()
		apply_career_penalty()
		hud.show_interface()
		audio.result(winner)

func simulate(dt):
	age += dt
	phase_time += dt
	audio.step(dt,active_speed)
	if phase=="live" and not demo and not practice and shiho_ai != null:shiho_ai.tick(dt)
	if phase=="down" and not knockout and phase_time-dt<3.12 and phase_time>=3.12:
		audio.cue(audio.take("shift",0,3),active_speed,.22)
	for dyn in dynamics:
		if dyn.tick(dt):
			audio.cue(audio.take("mat",0,3),active_speed,clampf(dyn.floor_speed*.077,.12,.34))
			audio.cue("thud",active_speed,clampf(.21+dyn.floor_speed*.196,.55,1.03))
			camera.kick = .012
	if phase in ["live","clinch","down"]:
		for i in 2:
			var recovery=3.4 if phase=="clinch" else 4.46
			if phase=="live" and current=="Guard":recovery=6.15
			if combat.active:recovery=1.05 if combat.attacking(i) else 5.85
			if phase=="live" and Motion.BOOK[current].id==i:recovery=1.05
			stamina[i]=minf(100.,stamina[i]+dt*recovery)
		remaining=maxf(0.,remaining-dt)
		if not demo:
			if remaining<.000001:
				remaining=0.
				if phase!="down":
					decide()
					return
	if phase=="study":
		if phase_time>=capture_layer.STUDY_TIME:
			reset_match()
			return
		var accents=[.47,1.08,1.72,2.38,3.04,3.72,4.35,5.04,5.63]
		if record_sample<18:
			var moment=accents[record_sample%9]+(6.2 if record_sample>=9 else 0.)
			if phase_time>=moment:
				audio.cue("swing",active_speed,.38)
				record_sample+=1
	if combat.active:
		combat.tick(dt)
		pose_updated=true
		return
	if phase == "intro" and phase_time >= .83:
		combat.enabled=not demo and not practice
		state("live")
		select_exchange()
		return
	if phase in ["clinch","break"] and motion_layer.tick(dt):return
	var old = current
	var entry = Motion.BOOK[current]
	if phase != "end" or not knockout:
		var before = clip_time
		clip_time = dynamics[loser].fall_pose_time(phase_time) if phase=="down" else clip_time+dt*clip_rate
		clip_time = minf(entry.duration,clip_time)
		if clip_time > before:
			var track_step=boxing.sample_time(clip_time)-boxing.sample_time(before)
			for i in 2:
				if phase=="end" and winner==0 and i==0:continue
				players[i].advance(track_step)
			pose_updated = true
		apply_travel(dt)
		while event_index < moves.events.size() and float(moves.events[event_index][0]) <= clip_time:
			var ev = moves.events[event_index]
			event_index += 1
			apply_event(ev)
			if old != current: return
	if phase == "down" and knockout and phase_time >= 2.17:
		decide()
	elif clip_time >= entry.duration-.000001:
		match phase:
			"ready": switch_motion("Stance",.32)
			"live": select_exchange()
			"down":
				if remaining<=0. and not demo:
					decide()
					return
				stamina[loser] = maxf(stamina[loser],32.)
				if loser==0:audio.recovery(age)
				next_attacker = loser
				state("live")
				select_exchange()

func pose_frame(elapsed):
	boxing.clock(elapsed)
	var celebrating=phase=="end" and winner==0
	var animal_celebrating=phase=="end" and winner==1 and knockout
	if celebrating:
		players[0].seek(fposmod(phase_time,Motion.BOOK.Guard.duration),true)
	if animal_celebrating:
		players[1].seek(fposmod(phase_time,Motion.BOOK.Win_1.duration),true)
	if combat.active:
		pose_updated=false
		combat.pose(elapsed)
	elif pose_updated or celebrating or animal_celebrating:
		var actors=dynamics
		if knockout and celebrating:actors=[dynamics[0]]
		elif animal_celebrating:actors=[dynamics[1]]
		# Pose both shoulders first. The grip on the other shoulder then uses this same frame.
		for dyn in actors:
			if celebrating and dyn.id==0:
				dyn.pose_body(phase_time)
				motion_layer.poses.celebrate(dyn)
				continue
			if animal_celebrating and dyn.id==1:
				dyn.pose_body(phase_time)
				dyn.remember()
				continue
			dyn.pose_body(clip_time)
			motion_layer.carry(dyn,elapsed)
			dyn.steps.apply(clip_time,elapsed)
			motion_layer.posture(dyn,elapsed)
			capture_layer.apply(dyn,self)
			walk.place(dyn)
			boxing.body(dyn)
			moves.body(dyn,self)
			if series.striking:series.lean(dyn)
			ropes.press(dyn,elapsed)
		vision.track(elapsed)
		for dyn in actors:
			motion_layer.hands(dyn)
			boxing.hands(dyn)
			if series.striking:series.brace(dyn)
			boxing.support(dyn,elapsed)
			ropes.edge_fit(dyn,elapsed)
			dyn.finish_pose(clip_time,elapsed,false)
		pose_updated = false
		contacts.solve(elapsed)
		series.watch()
	if phase=="break":audio.seat_motion(motion_layer.poses.seating,active_speed)
	ropes.update(elapsed)
	secondary.mood(self,elapsed)
	secondary.follow(elapsed,age,stamina[0],knockout and loser==0,audio.mouth(elapsed / (1.0 if phase in ["ready","end"] else active_speed)),phase=="end" and winner==0,phase in ["live","clinch","study"])

# Combat, IK and the Jolt bodies use the same fixed physics clock. A fast
# playback tick can contain two pose solves. Sample every pending strike
# before continuing so a blocked glove cannot travel past the guard.
func _physics_process(dt):
	if pose_blended:
		_restore_pose_snapshots()
		pose_blended = false
	if paused:return
	var elapsed=dt*(1. if phase in ["ready","end"] else active_speed)
	bar_service.tick(elapsed, phase)
	var left=elapsed
	var span=0.
	while left>.00000001:
		var step=minf(1./120.,left)
		simulate(step)
		left-=step
		span+=step
		if span>=1./60.-.00000001 or not contacts.pending.is_empty() or left<=.00000001:
			pose_frame(span)
			kit.update(span)
			span=0.
	_capture_pose_snapshots()
	if phase=="live" and stamina[0]<42. and clip_time<.086:audio.recovery(age)

# Camera and interface continue to respond at display rate, even on pause.
func _process(dt):
	if is_physics_processing() and not paused:
		_blend_pose_snapshots(Engine.get_physics_interpolation_fraction())
		pose_blended = true
	var real_time=minf(.1,dt)
	get_tree().call_group("sweat","set","speed_scale",0. if paused else active_speed)
	audio.music_tick(real_time,phase=="ready")
	if paused:kit.update(0.)
	lighting.shadows(self)
	camera.update_view(self,real_time)
	hud.refresh(self)

# Bone poses are written on the physics tick. Blend them for the rendered frame,
# then put the authoritative pose back before the next solve.
func _capture_pose_snapshots():
	for i in 2:
		var rig: Skeleton3D = dynamics[i].rig
		var count := rig.get_bone_count()
		var curr: Array = pose_curr[i]
		var prev: Array = pose_prev[i]
		if curr.size() != count:
			curr.resize(count)
			prev.resize(count)
			for j in count:
				var bone_transform := rig.get_bone_pose(j)
				curr[j] = bone_transform
				prev[j] = bone_transform
			continue
		for j in count:
			prev[j] = curr[j]
			curr[j] = rig.get_bone_pose(j)

func _restore_pose_snapshots():
	for i in 2:
		var curr: Array = pose_curr[i]
		if curr.is_empty():
			continue
		var rig: Skeleton3D = dynamics[i].rig
		for j in mini(curr.size(), rig.get_bone_count()):
			rig.set_bone_pose(j, curr[j])
		if i == 0:
			for k in 2:
				secondary.transfer.arm(k, dynamics[0].hands[k].transform)

func _blend_pose_snapshots(fraction: float):
	var weight := clampf(fraction, 0.0, 1.0)
	for i in 2:
		var curr: Array = pose_curr[i]
		var prev: Array = pose_prev[i]
		if curr.is_empty():
			continue
		var rig: Skeleton3D = dynamics[i].rig
		for j in mini(curr.size(), rig.get_bone_count()):
			rig.set_bone_pose(j, (prev[j] as Transform3D).interpolate_with(curr[j], weight))
		var actor_to_local: Transform3D = dynamics[i].actor.get_global_transform_interpolated().affine_inverse()
		for k in 2:
			var glove: Transform3D = actor_to_local*dynamics[i].hands[k].get_global_transform_interpolated()
			dynamics[i].arms.render_wrist(k,glove)
			if i == 0:
				secondary.transfer.arm(k,glove)

func _forget_pose_blend():
	pose_prev = [[], []]
	pose_curr = [[], []]
	pose_blended = false

func _reset_body_interpolation():
	reset_physics_interpolation()
	pair.reset_physics_interpolation()
	camera.reset_physics_interpolation()
	for dyn in dynamics:
		dyn.actor.reset_physics_interpolation()
		for hand in dyn.hands:
			hand.reset_physics_interpolation()

# Offline replay drives the same two callbacks with a synthetic frame clock.
func use_manual_clock():
	set_physics_process(false)
	set_process(false)
	manual_bank=0.
	get_tree().set_physics_interpolation_enabled(false)

func advance_frame(seconds:float):
	var step=1./Engine.physics_ticks_per_second
	if not paused:
		manual_bank+=seconds
		while manual_bank>=step-.00000001:
			manual_bank-=step
			_physics_process(step)
	_process(seconds)
