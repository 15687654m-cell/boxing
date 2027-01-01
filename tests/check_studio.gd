extends SceneTree
var errors=0
var b
var during=false
func _initialize():go.call_deferred()
func verify(ok,reason):
	if ok:return
	if errors<10:printerr("FAIL ",reason)
	errors+=1
func go():
	b=load("res://scenes/Match.tscn").instantiate()
	b.random_seed=293
	root.add_child(b)
	b.use_manual_clock()
	b.audio.enabled=false
	await process_frame
	var c=b.capture_layer
	var h=b.hud
	var v=b.get_viewport()
	var count=0
	for i in 3:
		h.buttons.Quality.pressed.emit()
		verify(b.kit.quality==(i+2)%3 and v.msaa_3d==[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][b.kit.quality],"quality")
		var energy=b.get_node("Sun").light_energy
		b.lighting.adjust(b)
		verify(b.get_node("Sun").light_energy==energy,"lighting stable")
	for bank in c.Tape.BANK:
		count+=bank.size()
		for row in bank:verify(row.size()==24,"joint table width")
	print(count," samples from ",c.Tape.NAMES)
	verify(count>1900,"recorded motion")
	b.hud.buttons.Study.pressed.emit()
	var prev=[]
	var peak=0.
	var fast=0
	var last=[]
	var min_gap=100.
	var swing_speed=0.
	for frame in 800:
		if b.phase!="study":break
		b.advance_frame(1./60)
		if frame==201:
			b.toggle_play()
			var t=b.phase_time
			var mark=b.dynamics[0].hands[1].global_transform
			for i in 25:b.advance_frame(1./60)
			verify(t==b.phase_time and mark==b.dynamics[0].hands[1].global_transform,"study pause")
			b.toggle_play()
		if b.phase!="study":break
		var hands=[]
		for d in b.dynamics:
			for hand in d.hands:
				var p=hand.global_position
				verify(p.is_finite() and p.y>.38 and p.y<2.1,"wrist height")
				hands.append(p)
		for a in [0,1]:
			for k in [2,3]:
				min_gap=minf(min_gap,hands[a].distance_to(hands[k]))
		if not prev.is_empty():
			for j in 4:
				var dx=hands[j].distance_to(prev[j])
				if dx>peak:
					peak=dx
					fast=frame
		prev=hands
		if frame%70==0:await process_frame
	print("Study max hand step ",peak," at ",fast,". Minimum gap ",min_gap)
	verify(b.phase=="ready" and b.hits==[0,0] and b.health==[100.,100.],"study end")
	verify(peak<.181,"motion continuity")
	verify(min_gap>.145,"study no contact")
	for i in 2:
		verify(c.peak[i]>.21 and c.used[i].has(2) and c.used[i].has(4),"two shadowboxing captures")
		c.used[i].clear()
		c.peak[i]=0.
	b.toggle_demo(true)
	var z=0
	peak=0.
	prev=[]
	for frame in 4100:
		if not b.demo:break
		b.advance_frame(1./60.)
		if b.phase!="live":continue
		var hands=[]
		for d in b.dynamics:
			for hand in d.hands:hands.append(hand.global_position)
		if not prev.is_empty():
			for j in 4:
				var dx=hands[j].distance_to(prev[j])
				if dx>peak:
					peak=dx
					z=b.moves.code+" "+str(b.clip_time)
		prev=hands
		if frame%120==0:await process_frame
	print("Match max hand step ",peak," at ",z,". Motion layers ",c.used,". Change ",c.peak,". Max contact shift ",c.max_contact_shift)
	for i in 2:
		verify(c.peak[i]>.06 and c.used[i].size()==5,"five tapes used in live boxing")
	verify(c.max_contact_shift<.009,"preserved hit timing and position")
	verify(peak<.22,"no wrist jumps at 60 fps")
	h.buttons.Mocap.pressed.emit()
	for i in 30:b.advance_frame(1./60.)
	verify(c.influence==0.,"off")
	h.buttons.Mocap.pressed.emit()
	for i in 30:b.advance_frame(1./60.)
	verify(c.influence==1.,"on")
	b.queue_free()
	await process_frame
	print("STUDIO — ",errors," errors")
	quit(1 if errors else 0)
