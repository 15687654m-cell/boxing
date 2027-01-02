extends Control
## Spectator HUD and menu controller. The game clock is owned by Bout.
const MenuStyle = preload("res://src/ui/menu_skin.gd")
const Pages = preload("res://src/ui/menu_pages.gd")
const Score = preload("res://src/ui/scoreboard.gd")
const HEAVY = MenuStyle.HEAVY
const BODY = MenuStyle.BODY
const AMBER = MenuStyle.GOLD
const PAPER = MenuStyle.PAPER

var game
var stage = Control.new()
var dock = Control.new()
var overlay = ColorRect.new()
var buttons = {}
var pages = {}
var groups = []
var readout = {}
var audio_note:Label
var active_page = ""
var active_tab = 0
var paused_for_menu = false
var keyboard_navigation = false
var origin_focus:Control
var ui_visible = true
var locker:Panel
var preferences:Panel
var view_panel:Panel
var swatches=[[],[]]
var kit_names=[]
var zoom_slider:HSlider
var breath_slider:HSlider
var reaction_slider:HSlider
var music_slider:HSlider
var impact_slider:HSlider
var tissue_slider:HSlider
var light_slider:HSlider
var dragging = false
var touches = {}
var toast = ""
var toast_time = 0.0
var capture = false
var shiho_line = ""
var shiho_line_time = 0.0
var save_timer = Timer.new()
var home_layout = false

func connect_controls(bout):
	game=bout
	stage.mouse_filter=MOUSE_FILTER_IGNORE
	dock.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(stage)
	stage.add_child(dock)
	stage.add_child(overlay)
	overlay.color=Color("05091066")
	overlay.mouse_force_pass_scroll_events=false
	overlay.gui_input.connect(backdrop_input)
	overlay.hide()
	save_timer.one_shot=true
	save_timer.wait_time=.25
	add_child(save_timer)
	save_timer.timeout.connect(game.kit.save)
	Pages.build(self)
	update_options()
	refresh_kit()
	resized.connect(layout)
	layout()

func _exit_tree():
	flush_settings()

func flush_settings():
	if is_instance_valid(game) and game.kit and not save_timer.is_stopped():
		save_timer.stop()
		game.kit.save()

func add_button(where,id,title,rect:Rect2,action,key="",icon="",primary=false,pts=16):
	var b=Button.new()
	b.name=id
	b.text=title
	b.position=rect.position
	b.size=rect.size
	MenuStyle.format_button(b,primary,icon,key,pts)
	where.add_child(b)
	b.pressed.connect(action)
	b.pressed.connect(button_feedback.bind(id))
	buttons[id]=b
	return b

func button_feedback(id):
	game.audio.action(id)
	if not keyboard_navigation:get_viewport().gui_release_focus()
	refresh(game)

func arrange(id,x,y,w=-1):
	var b=buttons[id]
	b.position=Vector2(x,y)
	if w>0:
		b.size.x=w
		var hint=b.get_node_or_null("Key")
		if hint:hint.position.x=w-hint.size.x-13

func layout():
	if not is_instance_valid(game) or buttons.is_empty() or size.x<=0 or size.y<=0:return
	var factor=minf(1.,minf(size.x/1280.,size.y/720.))
	stage.scale=Vector2.ONE*factor
	stage.size=size/factor
	dock.size=stage.size
	overlay.size=stage.size
	var w=stage.size.x
	var middle=w*.5
	var y=stage.size.y-74.
	var top=roundf((stage.size.y-720.)*.5)
	for id in pages:
		var p=pages[id]
		p.position=((stage.size-p.size)*.5).round()
		if id not in ["Help","Confirm"]:p.position.x=36
	home_layout=game.phase=="ready"
	if home_layout:
		arrange("QuickStyle",48,top+219)
		arrange("Start",48,top+280)
		arrange("Modes",48,top+354)
		arrange("Kit",48,top+416,350)
		arrange("Options",48,top+478,350)
		arrange("Help",48,top+540,350)
		arrange("Camera",w-449,y-6)
		arrange("Sound",w-223,y-6)
	else:
		arrange("Camera",24,y)
		arrange("Kit",250,y,206)
		arrange("Pause",middle-175,y,163)
		arrange("Rate",middle-4,y,77)
		arrange("Shot",middle+81,y,94)
		arrange("Start",middle-175,y-7)
		arrange("Sound",w-427,y)
		arrange("Options",w-224,y,200)
		arrange("Help",w-374,y-68,350)
		arrange("SkipRest",middle-145,y-66)
		arrange("Restart",middle-118,y-66)
		arrange("Leave",middle-119,y-66)
		arrange("NextPose",middle-118,y-124)
	arrange("Return",w-238,y)
	frame_preview()
	queue_redraw()

func frame_preview():
	# For a side panel, make space for the far fighter without rotating the
	# user's view. Free flight, first-person and overhead views are untouched.
	var side=active_page in ["Kit","Options","Modes"]
	overlay.color=Color("0509100d") if side else Color("05091066")
	game.camera.h_offset=0.
	if side and game.camera.mode in [0,1] and stage.size.y>0.:
		var margin=pages[active_page].position.x+pages[active_page].size.x+76.
		var shift=.28+(margin-stage.size.x*.5)/stage.size.y
		game.camera.h_offset=-clampf(shift*3.35,0.,1.02)

func backdrop_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		overlay.accept_event()
		close_panels()

func switch_tab(index):
	active_tab=index
	for i in groups.size():
		groups[i].visible=i==index
		buttons["Tab%d"%i].set_pressed_no_signal(i==index)

func toggle_page(id):
	if active_page==id:
		close_panels()
		return
	if active_page.is_empty():
		origin_focus=get_viewport().gui_get_focus_owner()
	ui_visible=true
	dragging=false
	touches.clear()
	active_page=id
	frame_preview()
	overlay.show()
	dock.hide()
	for entry in pages:pages[entry].visible=entry==id
	# Camera changes can be watched live. Never undo the player's own pause.
	if id!="Camera" and game.phase not in ["ready","end"] and not game.paused:
		paused_for_menu=true
		game.toggle_play()
	elif id=="Camera":
		resume_after_menu()
	if id=="Kit":refresh_kit()
	update_options()
	refresh(game)
	if keyboard_navigation:
		var first={"Camera":"View"+str(game.camera.mode),"Kit":"Dye0_"+str(game.kit.picks[0]),
			"Options":"Tab"+str(active_tab),"Help":"CloseHelp","Modes":"Demo","Confirm":"Cancel"}
		buttons[first[id]].grab_focus()

func resume_after_menu():
	if paused_for_menu:
		paused_for_menu=false
		if game.paused and game.phase not in ["ready","end"]:game.toggle_play()

func close_panels():
	flush_settings()
	for p in pages.values():p.hide()
	active_page=""
	frame_preview()
	overlay.hide()
	dock.show()
	resume_after_menu()
	dragging=false
	touches.clear()
	refresh(game)
	if keyboard_navigation and is_instance_valid(origin_focus) and origin_focus.is_visible_in_tree():
		origin_focus.grab_focus()
	origin_focus=null

func toggle_kit():toggle_page("Kit")
func toggle_views():toggle_page("Camera")
func toggle_preferences():toggle_page("Options")
func toggle_help():toggle_page("Help")

func toggle_modes():
	if game.phase in ["ready","end"]:toggle_page("Modes")

func request_exit():
	if game.phase=="end" or game.demo or game.phase=="study":restart()
	else:toggle_page("Confirm")

func play():
	close_panels()
	game.toggle_play()

func demo(technique=false,rocky=false):
	if not game.demo and game.phase not in ["ready","end"]:return
	close_panels()
	game.toggle_demo(technique,rocky)
	refresh(game)

func study():
	if game.phase not in ["ready","end","study"]:return
	close_panels()
	game.toggle_study()
	refresh(game)

func victory():
	if game.phase not in ["ready","end"]:return
	close_panels()
	game.preview_victory()
	refresh(game)

func restart():
	game.reset_match()
	select_view(0)
	reset_zoom()
	show_interface()

func toggle_hud():
	ui_visible=not ui_visible
	close_panels()

func show_interface():
	ui_visible=true
	refresh(game)

func select_view(index):
	game.camera.choose(index)
	close_panels()

func reset_zoom():
	zoom_slider.value=100
	zoom_changed(100)

func speed():
	if game.phase not in ["ready","end"]:
		game.speed_index=(game.speed_index+1)%game.SPEEDS.size()
		refresh(game)

func show_shiho_line(line: String, duration: float = 4.0) -> void:
	shiho_line=line
	shiho_line_time=duration
	queue_redraw()

func clear_shiho_line() -> void:
	show_shiho_line("",0.)

func notify_user(message,duration=1.8):
	toast=message
	toast_time=duration
	queue_redraw()

func percent(id,value):
	readout[id].text="%d %%"%roundi(value)

func zoom_changed(value):
	percent("Zoom",value)
	game.camera.zoom=value/100.

func music_changed(value):
	percent("Music",value)
	game.kit.score=value*.01
	game.audio.music_level=game.kit.score
	save_timer.start()

func reaction_changed(value):
	percent("Reaction",value)
	game.audio.change_reactions(value*.01)
	save_timer.start()

func breath_changed(value):
	percent("Breathing",value)
	game.audio.voice_level=value*.01
	save_timer.start()

func impact_changed(value):
	percent("Impact",value)
	game.reaction_strength=value*.01
	for driver in game.dynamics:driver.gain=game.reaction_strength
	save_timer.start()

func tissue_changed(value):
	percent("Tissue",value)
	game.secondary.chest_response=value*.01
	game.secondary.apply_tissue()
	game.secondary.sync_pose()
	game.kit.update(0.)
	save_timer.start()

func light_changed(value):
	percent("Light",value)
	game.light_scale=value*.01
	game.adjust_light()
	save_timer.start()

func is_fullscreen():
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func update_options():
	var kit=game.kit
	var technique="Кикбоксинг" if kit.boxer_kicks else "Бокс"
	buttons.QuickStyle.text="Техника Шихо   ·   "+technique
	readout.Technique.text=technique
	readout.Wear.text="Подробно" if kit.ringside_detail else "Обычно"
	readout.Marks.text="Вкл." if kit.visible_cuts else "Выкл."
	readout.Quality.text=game.lighting.modes[kit.quality]
	readout.Mocap.text="Вкл." if kit.motion_on else "Выкл."
	readout.Contacts.text="Вкл." if game.contacts.viewer and game.contacts.viewer.visible else "Выкл."
	readout.Fullscreen.text="Вкл." if is_fullscreen() else "Выкл."
	readout.Master.text="Выкл." if game.audio.muted else "Вкл."
	audio_note.text="Звук выключен. Нажми M, чтобы включить." if game.audio.muted else "Музыка звучит только в главном меню."
	for i in 9:buttons["View"+str(i)].set_pressed_no_signal(i==game.camera.mode)

func save_option(id):
	update_options()
	if not overlay.visible:notify_user(buttons[id].text+"   ·   "+readout[id].text)
	game.kit.save()

func toggle_marks():
	game.kit.visible_cuts=not game.kit.visible_cuts
	game.kit.face_marks(0.)
	save_option("Marks")

func toggle_wear():
	game.kit.ringside_detail=not game.kit.ringside_detail
	game.kit.update(0.)
	save_option("Wear")

func toggle_kicks():
	game.kit.boxer_kicks=not game.kit.boxer_kicks
	save_option("Technique")

func change_quality():
	game.kit.quality=(game.kit.quality+1)%3
	game.lighting.adjust(game)
	save_option("Quality")

func change_mocap():
	game.kit.motion_on=not game.kit.motion_on
	save_option("Mocap")

func toggle_contacts():
	var showing=game.contacts.toggle_view()
	update_options()
	notify_user("Удар — оранжевый, защита — зелёный, цель — голубой" if showing else "Зоны попаданий скрыты",3.)

func sound():
	game.audio.muted=not game.audio.muted
	if game.audio.muted:
		game.audio.reset()
		game.audio.set_paused(game.paused)
	save_option("Master")
	refresh(game)

func fullscreen():
	if DisplayServer.get_name()=="headless":return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fullscreen() else DisplayServer.WINDOW_MODE_FULLSCREEN)
	update_options()

func toggle_outfit():
	var model=game.get_node_or_null("Rapi")
	if model and model.outfit:model.toggle_outfit()
	refresh_kit()

func refresh_kit():
	var model=game.get_node_or_null("Rapi")
	buttons.Outfit.disabled=model==null or model.outfit==null
	buttons.Outfit.text="Снять одежду" if buttons.Outfit.disabled or model.outfit.visible else "Надеть одежду"
	for i in 2:
		var selection=game.kit.picks[i]
		kit_names[i].text=game.kit.names[selection]
		for k in swatches[i].size():
			var pick=swatches[i][k]
			var col=Color(game.kit.shells[k])
			var active=selection==k
			if pick.has_meta("selected") and pick.get_meta("selected")==active:continue
			pick.set_meta("selected",active)
			pick.text="•" if active else ""
			for state in ["normal","pressed","hover"]:
				var tint=col.lightened(.14) if state=="hover" else col
				pick.add_theme_stylebox_override(state,MenuStyle.box(tint,7,AMBER if active else Color("ffffff55"),3 if active else 1))
			for part in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
				pick.add_theme_color_override(part,MenuStyle.INK if col.get_luminance()>.43 else PAPER)

func paint(index,color):
	if index not in [0,1]:return
	game.kit.tint(index,color)
	refresh_kit()

func screen():
	if capture or DisplayServer.get_name()=="headless":return
	capture=true
	close_panels()
	hide()
	await RenderingServer.frame_post_draw
	var frame=get_viewport().get_texture().get_image()
	var file="Boxing-%d-%d.png"%[int(Time.get_unix_time_from_system()),Time.get_ticks_msec()]
	var result=frame.save_png("user://"+file)
	show()
	notify_user("Снимок сохранён в папке игры   ·   "+file if result==OK else "Не удалось сохранить снимок",3.2)
	capture=false

func refresh(bout):
	if home_layout!=(bout.phase=="ready"):layout()
	var home=home_layout
	var final_state=bout.phase=="end"
	var live=not home and not final_state
	var showing=bout.demo or bout.phase=="study" or bout.preview
	if not bout.paused:shiho_line_time=maxf(0.,shiho_line_time-get_process_delta_time())
	for id in ["Camera","Kit","Options","Sound"]:buttons[id].visible=ui_visible
	for id in ["Modes","QuickStyle"]:buttons[id].visible=ui_visible and home
	for id in ["Pause","Rate","Shot"]:buttons[id].visible=ui_visible and live
	buttons.Help.visible=ui_visible and (home or bout.paused)
	buttons.Start.visible=ui_visible and not live
	buttons.Restart.visible=ui_visible and not showing and (bout.paused or final_state)
	buttons.Leave.visible=ui_visible and showing
	buttons.NextPose.visible=ui_visible and bout.preview
	buttons.Return.visible=not ui_visible
	var can_skip=bout.phase=="break" and not bout.paused and not bout.motion_layer.skip and bout.phase_time<bout.motion_layer.exit_time
	buttons.SkipRest.visible=ui_visible and can_skip and not overlay.visible
	if can_skip:arrange("SkipRest",stage.size.x*.5-145,stage.size.y-(199 if showing else 140))
	buttons.Start.text="РЕВАНШ" if final_state and not bout.preview else "НАЧАТЬ БОЙ"
	buttons.Pause.text="Продолжить" if bout.paused else "Пауза"
	buttons.Rate.text=str(bout.active_speed).trim_suffix(".0").replace(".",",")+"×"
	buttons.Sound.text="Без звука" if bout.audio.muted else "Звук вкл."
	buttons.Camera.text=bout.camera.names[bout.camera.mode]
	if active_page=="Options":readout.Fullscreen.text="Вкл." if is_fullscreen() else "Выкл."
	toast_time=maxf(0.,toast_time-get_process_delta_time())
	queue_redraw()

func _draw():
	if game==null or not ui_visible or not is_instance_valid(stage):return
	draw_set_transform(Vector2.ZERO,0.,stage.scale)
	Score.draw_hud(self,game,stage.size)

func back():
	if overlay.visible:close_panels()
	elif not ui_visible:show_interface()
	elif game.demo or game.phase=="study" or game.phase=="end":restart()
	elif game.phase!="ready":play()
	else:get_viewport().gui_release_focus()

func focus_items(parent,list):
	for child in parent.get_children():
		if not child is Control or not child.is_visible_in_tree():continue
		if child is Button and not child.disabled or child is HSlider:
			list.append(child)
		else:
			focus_items(child,list)

func navigate(code,reverse):
	var entries=[]
	focus_items(pages[active_page] if overlay.visible else dock,entries)
	if entries.is_empty():return
	entries.sort_custom(func(a,b):
		var ra=a.get_global_rect()
		var rb=b.get_global_rect()
		return ra.position.x<rb.position.x if is_equal_approx(ra.position.y,rb.position.y) else ra.position.y<rb.position.y)
	var current=get_viewport().gui_get_focus_owner()
	keyboard_navigation=true
	if current is HSlider and code in [KEY_LEFT,KEY_RIGHT]:
		current.value+=maxf(1.,current.step)*(-1 if code==KEY_LEFT else 1)
		return
	if current not in entries:
		if not overlay.visible and ui_visible:
			current=buttons.Start if buttons.Start.visible else buttons.Pause
		else:current=entries.back() if reverse else entries.front()
		current.grab_focus()
		return
	if code!=KEY_TAB:
		var direction={KEY_LEFT:SIDE_LEFT,KEY_UP:SIDE_TOP,KEY_RIGHT:SIDE_RIGHT,KEY_DOWN:SIDE_BOTTOM}[code]
		var neighbour=current.find_valid_focus_neighbor(direction)
		if neighbour in entries:
			neighbour.grab_focus()
			return
	var jump=-1 if reverse or code in [KEY_UP,KEY_LEFT] else 1
	entries[posmod(entries.find(current)+jump,entries.size())].grab_focus()

func handle_key(event):
	var code=event.physical_keycode if event.physical_keycode!=0 else event.keycode
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:return false
	if code in [KEY_TAB,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
		navigate(code,event.shift_pressed and code==KEY_TAB)
		return true
	if event.echo:return false
	if code==KEY_ESCAPE:
		back()
		return true
	if code in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		var focus=get_viewport().gui_get_focus_owner()
		if keyboard_navigation and focus is Button and focus.is_visible_in_tree() and not focus.disabled:
			focus.pressed.emit()
		elif not overlay.visible:
			if code==KEY_SPACE:play()
			else:game.motion_layer.skip_break()
		return true
	if active_page=="Confirm":return true
	if game.camera.mode==3 and code in [KEY_D,KEY_S]:return false
	if code>=KEY_1 and code<=KEY_9:
		select_view(code-KEY_1)
		return true
	match code:
		KEY_D:demo()
		KEY_T:demo(true,event.shift_pressed)
		KEY_C:select_view((game.camera.mode+1)%9)
		KEY_P:victory()
		KEY_B:study()
		KEY_F1:toggle_help()
		KEY_F2:toggle_contacts()
		KEY_O:toggle_preferences()
		KEY_R:toggle_modes()
		KEY_G:change_quality()
		KEY_J:toggle_marks()
		KEY_U:toggle_wear()
		KEY_N:change_mocap()
		KEY_K:toggle_kit()
		KEY_L:toggle_kicks()
		KEY_M:sound()
		KEY_H:toggle_hud()
		KEY_F:fullscreen()
		KEY_S:speed()
		KEY_V:screen()
		_:return false
	return true

func _input(event):
	if not is_instance_valid(game) or capture:return
	if event is InputEventKey and event.pressed and handle_key(event):
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		if event.pressed:
			keyboard_navigation=false
			get_viewport().gui_release_focus()
		elif event is InputEventScreenTouch:touches.erase(event.index)
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:dragging=false

func _unhandled_input(event):
	if not is_instance_valid(game) or capture or overlay.visible:return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
				dragging=event.device!=InputEvent.DEVICE_ID_EMULATION
			MOUSE_BUTTON_WHEEL_UP:zoom_slider.value+=6
			MOUSE_BUTTON_WHEEL_DOWN:zoom_slider.value-=6
	elif event is InputEventMouseMotion and dragging:
		game.camera.drag(event.relative)
	elif event is InputEventScreenTouch and event.pressed:
		touches[event.index]=event.position
	elif event is InputEventScreenDrag and touches.has(event.index):
		if touches.size()==1:
			game.camera.drag(event.relative)
			touches[event.index]=event.position
		else:
			var pair=touches.values()
			var distance=pair[0].distance_to(pair[1])
			touches[event.index]=event.position
			pair=touches.values()
			if distance>5:zoom_slider.value*=pair[0].distance_to(pair[1])/distance
	elif event is InputEventMagnifyGesture:
		zoom_slider.value*=event.factor
