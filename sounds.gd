extends Node
const SAMPLES = preload("res://Samples.scn")
const RESPONSES = preload("res://Reactions.scn")
const SOFT = [12,13,9,1]
const HEAVY = [10,11,14,6]
const SHORT = [9,10,12,13,7]
signal reaction_started(sample_id: int)
signal cue_started(cue_name: String, gain: float, pitch: float)
var music=AudioStreamPlayer.new()
var music_level=.25
var menu=true
var has_output=DisplayServer.get_name()!="headless"
var muted = false
var previous_mitt=-1
var last_sigh=-9.0
var laughter=false

func music_tick(dt,at_menu):
	menu=at_menu
	if not has_output:return
	var target=music_level*.30 if enabled and not muted and menu else 0.
	if target>.0001 and not music.playing:music.play()
	var level=move_toward(db_to_linear(music.volume_db),target,dt*.41)
	music.volume_db=linear_to_db(maxf(.00001,level))
	if target==0 and level<.0001:music.stop()

func recovery(age):
	if age-last_sigh<3.6 or pending>=0 or active_voice():return
	last_sigh=age
	cue("breath%d"%randi_range(0,3),1.,.94)

func result(winner):
	if winner==0 and not laughter:
		laughter=true
		cue("win%d"%randi_range(0,2),1.,.88)

var last_impact=""
var last_take={}
var roo_cooldown=0.
var animal=AudioStreamPlayer.new()

func take(prefix:String,first:int,count:int)->String:
	var n=randi_range(first,first+count-1)
	if last_take.get(prefix,-1)==n:n=first+(n-first+1)%count
	last_take[prefix]=n
	return prefix+str(n)

func effort(speed):
	if roo_cooldown>0. or muted or not enabled or voice_level<=.001:return
	if randf()<.26:
		cue(take("rooMove",0,8),speed,voice_level*.34)
		roo_cooldown=2.2

func punch(power,block,defender,speed):
	if block:
		var name_key=take("mitt",0,3)
		previous_mitt=last_take.mitt
		sounds.guard=sounds[name_key]
		cue("guard",speed,.61)
		return
	var heavy=power>=5.4
	if defender==1:
		last_impact=take("pillow",1,2) if heavy else take("pillow",0,3)
	else:
		last_impact=take("leather",6 if heavy else 0,6)
	sounds.hit=sounds[last_impact]
	cue("hit",speed,clampf(.66+power*.035,.71,.99))
	if defender==1 and reaction_level>.001 and not muted and enabled:
		roo_cooldown=1.35
		cue(take("rooHit",1,6) if heavy else take("rooHit",0,9),speed,reaction_level*(.64 if heavy else .45))

var voice_level = .52
var reaction_level = .86
var pool = []
var sounds = {}
var index = 0
var enabled = true
var reactions = []
var voice = AudioStreamPlayer.new()
var pending = -1
var previous = -1
var delay = 0.0
var intensity = 1.0
var voice_scale = 1.0
var voice_clock = 0.0
var voice_length = 0.0

func _ready():
	var bank = SAMPLES.instantiate()
	add_child(bank)
	for cue_name in ["step","hop","swing","hit","guard","thud","bell","end","inhale","exhale","power","jab"]:
		sounds[cue_name] = bank.get_resource(cue_name)
	for i in 14:
		var source = AudioStreamPlayer.new()
		add_child(source)
		pool.append(source)
	var takes = RESPONSES.instantiate()
	add_child(takes)
	for i in 9: reactions.append(takes.get_resource("hit%d"%i))
	var extra=preload("res://Ringside.scn").instantiate()
	add_child(extra)
	for key in extra.get_resource_list():sounds[key]=extra.get_resource(key)
	var impacts=preload("res://Impacts.scn").instantiate()
	add_child(impacts)
	for key in impacts.get_resource_list():sounds[key]=impacts.get_resource(key)
	animal.name="RockyVoice"
	add_child(animal)
	for i in 6:reactions.append(sounds["hurt%d"%i])
	sounds["swing"]=sounds["whoosh"]
	voice.name = "BoxerVoice"
	music.name="MenuMusic"
	music.stream=sounds.menu
	music.volume_db=-80.
	add_child(music)
	add_child(voice)

func cue(tag, speed=1.0, gain=1.0):
	if muted or not enabled or not sounds.has(tag): return
	var breath = tag.begins_with("breath") or tag.begins_with("win") or tag in ["inhale","exhale","power","jab"]
	if breath and (voice_level <= .001 or active_voice() or pending != -1): return
	var is_roo=tag.begins_with("rooHit") or tag.begins_with("rooMove")
	var source=animal if is_roo else pool[index]
	if is_roo:animal.stop()
	else:index=(index+1)%pool.size()
	source.stream = sounds[tag]
	source.volume_db = linear_to_db((voice_level if breath else 1.0)*gain)
	source.pitch_scale = 1.0 if tag in ["bell","end"] else randf_range(.961,1.051)*pow(speed,.19)
	if has_output:source.play()
	cue_started.emit(tag,db_to_linear(source.volume_db),source.pitch_scale)

# Called only for successful, unblocked blows to Shiho.
func struck(kind, power):
	if muted or not enabled or reaction_level <= .001: return
	var options = (SOFT if kind=="jab" else (HEAVY if kind=="body" or power>=7.0 else SHORT)).duplicate()
	options.erase(previous)
	pending = options.pick_random()
	delay = .081 if kind=="body" else .053
	intensity = clampf(.44+power*.055,.58,.93)

func step(dt, speed):
	roo_cooldown=maxf(0.,roo_cooldown-dt)
	if pending < 0: return
	delay -= dt
	if delay > 0.000001: return
	var sample_id = pending
	pending = -1
	if muted or not enabled or reaction_level <= .001: return
	previous = sample_id
	# Only one vocal performance can play at a time.
	voice.stop()
	voice.stream = reactions[sample_id]
	voice_scale = randf_range(.975,1.025)*clampf(pow(speed,.125),.86,1.08)
	voice.pitch_scale = voice_scale
	voice.volume_db = linear_to_db(reaction_level*intensity)
	voice_length = voice.stream.get_length()
	voice_clock = 0.0
	if has_output:voice.play()
	cue_started.emit("voice%d" % sample_id,db_to_linear(voice.volume_db),voice.pitch_scale)
	reaction_started.emit(sample_id)

# Offline pose capture uses the bout clock. Real playback uses the audio device.
func active_voice():
	return voice.playing if has_output else voice_length>0. and voice_clock<voice_length

func mouth(dt):
	if not active_voice() or voice_length<=0: return 0.0
	voice_clock += dt*voice_scale
	var p = voice_clock/voice_length
	return smoothstep(.0,.13,p)*(1.0-smoothstep(.38,.99,p))*(.72+.19*sin(13.0*p))

func change_reactions(value):
	if value<=.001:animal.stop()
	reaction_level = value
	if value <= .001:
		voice.stop()
		voice_length=0.
		pending = -1
	elif voice.playing:
		voice.volume_db = linear_to_db(value*intensity)

func set_paused(value):
	voice.stream_paused = value
	animal.stream_paused=value
	for source in pool:
		source.stream_paused = value

func reset():
	roo_cooldown=0.
	animal.stop()
	animal.stream_paused=false
	last_impact=""
	last_take.clear()
	laughter=false
	last_sigh=-9.
	music.stop()
	music.volume_db=-80.
	pending = -1
	voice.stop()
	voice.stream_paused = false
	voice_length = 0.0
	for source in pool:
		source.stop()
		source.stream_paused = false

func _exit_tree():
	reset()
	music.stream=null
	animal.stream=null
	voice.stream=null
	for source in pool:
		source.stream=null
