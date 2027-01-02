extends SceneTree
## Exercise the same scene, controls and configuration codec used in the game.
var game
var h
var errors=0
var checks=0

func _initialize():
	run.call_deferred()

func verify(ok,reason):
	checks+=1
	if ok:return
	if errors<30:printerr("FAIL menu ",reason)
	errors+=1

func press(id):
	var b=h.buttons[id]
	verify(b.is_visible_in_tree() and not b.disabled,"available "+id)
	b.pressed.emit()

func key(code,shift=false):
	var e=InputEventKey.new()
	e.physical_keycode=code
	e.pressed=true
	e.shift_pressed=shift
	h._input(e)

func click_at(point):
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=point
		event.global_position=point
		event.pressed=down
		root.push_input(event,true)

func inspect_layout(label):
	var bounds=h.get_global_rect()
	var controls=[]
	h.focus_items(h.stage,controls)
	for i in controls.size():
		var node=controls[i]
		var rect=node.get_global_rect()
		verify(bounds.grow(.5).encloses(rect),"%s off screen %s %s"%[label,node.name,rect])
		if h.overlay.visible:
			verify(h.pages[h.active_page].get_global_rect().grow(.5).encloses(rect),"%s outside panel %s"%[label,node.name])
		for j in i:
			var other=controls[j]
			verify(not rect.intersects(other.get_global_rect()),"%s overlap %s / %s"%[label,node.name,other.name])
		if node is Button:
			var font=node.get_theme_font("font")
			var pts=node.get_theme_font_size("font_size")
			var full=font.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x
			var width=node.size.x-node.get_theme_stylebox("normal").get_minimum_size().x
			verify(width+1.>=full,"%s cut text %s %s / %s"%[label,node.text,full,width])
			for c in node.text:verify(font.has_char(c.unicode_at(0)),"missing glyph "+c)
	for entry in h.readout.values():
		if entry.is_visible_in_tree():
			verify(entry.get_minimum_size().x<=entry.size.x+1.,"value "+entry.text)

func check_settings():
	var k=game.kit
	var old=k.settings_file()
	press("Options")
	inspect_layout("options")
	press("Technique")
	verify(not k.boxer_kicks and h.readout.Technique.text=="Бокс","boxing")
	press("Mocap")
	verify(not k.motion_on,"motion off")
	press("Contacts")
	verify(game.contacts.viewer.visible,"contacts shown")
	key(KEY_F2)
	verify(not game.contacts.viewer.visible,"contacts hidden")
	h.impact_slider.value=45
	h.tissue_slider.value=100
	verify(is_equal_approx(game.dynamics[0].gain,.45) and h.readout.Impact.text=="45 %","impact readout")
	verify(is_equal_approx(game.secondary.chest_response,1.),"secondary motion")
	press("Tab1")
	inspect_layout("display")
	press("Quality")
	press("Marks")
	press("Wear")
	h.light_slider.value=95
	verify(k.quality==2 and not k.visible_cuts and not k.ringside_detail,"display toggles")
	verify(is_equal_approx(game.light_scale,.95),"light")
	press("Tab2")
	inspect_layout("sound")
	press("Master")
	h.breath_slider.value=18
	h.reaction_slider.value=53
	h.music_slider.value=41
	verify(game.audio.muted and h.readout.Master.text=="Выкл.","mute")
	verify(is_equal_approx(game.audio.music_level,.41) and h.readout.Music.text=="41 %","music")
	var copy=ConfigFile.new()
	verify(copy.parse(k.settings_file().encode_to_text())==OK,"configuration text")
	k.load_settings(old)
	verify(not game.audio.muted and k.boxer_kicks and game.reaction_strength==1.,"defaults restored")
	k.load_settings(copy)
	verify(game.audio.muted and not k.boxer_kicks and not k.motion_on and not k.visible_cuts and not k.ringside_detail,"saved toggles")
	verify(is_equal_approx(game.audio.voice_level,.18) and is_equal_approx(game.audio.reaction_level,.53),"saved voices")
	verify(is_equal_approx(game.reaction_strength,.45) and is_equal_approx(game.audio.music_level,.41),"saved levels")
	press("Master")
	press("CloseOptions")
	verify(not h.overlay.visible and not game.audio.muted and h.buttons.Sound.text=="Звук вкл.","close sound")
	key(KEY_L)
	verify(k.boxer_kicks and "Кикбоксинг" in h.buttons.QuickStyle.text,"quick style sync")
	key(KEY_N)
	key(KEY_J)
	key(KEY_U)

func check_pages():
	inspect_layout("home")
	click_at(h.buttons.Options.get_global_rect().get_center())
	verify(h.active_page=="Options","real mouse opens settings")
	click_at(Vector2(1111,343))
	verify(not h.overlay.visible and not h.dragging,"outside click closes without drag")
	press("Help")
	inspect_layout("help")
	key(KEY_SPACE)
	verify(game.phase=="ready" and h.overlay.visible,"modal blocks start")
	key(KEY_ESCAPE)
	key(KEY_TAB)
	verify(root.gui_get_focus_owner()==h.buttons.Start,"keyboard starts on play")
	key(KEY_DOWN)
	var next=root.gui_get_focus_owner()
	verify(next!=null and next!=h.buttons.Start,"keyboard navigation")
	key(KEY_O)
	key(KEY_TAB)
	verify(h.preferences.is_ancestor_of(root.gui_get_focus_owner()),"keyboard stays in panel")
	key(KEY_ESCAPE)
	verify(root.gui_get_focus_owner()==next,"keyboard return focus")
	key(KEY_K)
	inspect_layout("gear")
	verify(game.camera.h_offset<0.,"make room for glove preview")
	press("Dye0_9")
	press("Dye1_26")
	verify(game.kit.picks==[9,26] and h.kit_names[1].text==game.kit.names[26],"gear labels")
	press("CloseKit")
	verify(game.camera.h_offset==0.,"restore camera offset")
	press("Camera")
	inspect_layout("camera")
	h.zoom_slider.value=112.
	verify(is_equal_approx(game.camera.zoom,1.12),"zoom")
	press("ZoomReset")
	verify(h.readout.Zoom.text=="100 %" and game.camera.zoom==1.,"zoom reset")
	press("View3")
	key(KEY_D)
	key(KEY_S)
	verify(game.phase=="ready" and game.camera.mode==3 and game.speed_index==0,"camera owns D and S")
	key(KEY_1)
	key(KEY_H)
	verify(not h.ui_visible and h.buttons.Return.is_visible_in_tree(),"hidden")
	key(KEY_K)
	verify(h.ui_visible and h.locker.is_visible_in_tree(),"open when hidden")
	key(KEY_ESCAPE)
	key(KEY_H)
	key(KEY_ESCAPE)
	verify(h.ui_visible,"Esc restores interface")

func check_modes():
	for id in ["Demo","Training","RockyTraining","Study","Victory"]:
		press("Modes")
		inspect_layout("modes")
		press(id)
		verify(not h.overlay.visible,"launch "+id)
		match id:
			"Study":verify(game.phase=="study","shadowboxing")
			"Victory":
				verify(game.preview,"preview")
				var before=game.victory_id
				press("NextPose")
				verify(game.victory_id!=before,"next pose")
			_:verify(game.demo and game.program.size()=={"Demo":8,"Training":22,"RockyTraining":3}[id],"demo "+id)
		inspect_layout(id)
		press("Leave")
		verify(game.phase=="ready" and not game.demo and not game.preview,"leave "+id)

func check_playback():
	press("Start")
	game.advance_frame(1.13)
	verify(game.phase=="live","started")
	inspect_layout("live")
	press("Options")
	var before=game.remaining
	game.advance_frame(.2)
	verify(game.paused and game.remaining==before and game.audio.suspended,"settings pause")
	key(KEY_ESCAPE)
	verify(not game.paused and not game.audio.suspended,"automatic resume")
	press("Pause")
	inspect_layout("paused")
	press("Kit")
	press("CloseKit")
	verify(game.paused,"manual pause preserved")
	press("Restart")
	inspect_layout("confirm")
	press("Cancel")
	verify(game.paused and game.remaining==before,"cancel exit")
	press("Rate")
	verify(game.active_speed==.5 and h.buttons.Rate.text=="0,5×","speed")
	press("Pause")
	press("Camera")
	verify(not game.paused,"view live")
	press("View8")
	verify(game.camera.mode==8 and not h.overlay.visible,"choose angle")
	key(KEY_ESCAPE)
	verify(game.paused,"Esc pauses")
	press("Restart")
	press("ConfirmExit")
	verify(game.phase=="ready" and not game.paused and not h.overlay.visible,"restart")
	verify(game.camera.mode==0 and game.active_speed==1.,"clean camera and speed")

func run():
	game=load("res://scenes/Match.tscn").instantiate()
	game.random_seed=781
	root.add_child(game)
	game.use_manual_clock()
	game.audio.enabled=false
	game.kit.volatile_run=true
	h=game.hud
	await process_frame
	await process_frame
	check_pages()
	check_settings()
	check_modes()
	check_playback()
	# The production HUD fills the viewport. Override both size and origin
	# in this fixture instead of shrinking it around the old window centre.
	h.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for resolution in [Vector2(1024,576),Vector2(1280,720),Vector2(1280,960),Vector2(1920,810)]:
		h.size=resolution
		h.position=Vector2.ZERO
		h.layout()
		verify(h.get_global_rect()==Rect2(Vector2.ZERO,resolution),"test canvas "+str(resolution))
		inspect_layout(str(resolution))
		for id in ["Options","Camera","Kit","Help","Modes"]:
			press(id)
			inspect_layout(id+str(resolution))
			h.close_panels()
	game.queue_free()
	await process_frame
	print("MENU ",checks," checks, ",errors," errors")
	quit(1 if errors else 0)
