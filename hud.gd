extends Control
## Vector HUD: independent of 3D resolution. All spectator input is routed here.
const HEAVY = preload("res://OpenSans-ExtraBoldItalic.res")
const BODY = preload("res://OpenSans-Bold.res")
const INK = Color("181518")
const AMBER = Color("ffbe56")
const PAPER = Color("fff8eb")
const TEAM = [Color("ff9c32"), Color("fb4d51")]

var locker:Panel
var swatches=[[],[]]
var breath_label
var kit_names=[]
var game
var buttons = {}
var view_panel: Panel
var preferences: Panel
var zoom_slider: HSlider
var breath_slider: HSlider
var reaction_slider: HSlider
var impact_slider: HSlider
var impact_label: Label
var tissue_label: Label
var tissue_slider: HSlider
var light_label: Label
var light_slider: HSlider
var ui_visible = true
var dragging = false
var touches = {}
var toast = ""
var toast_time = 0.0
var capture = false
var shiho_line = ""
var shiho_line_time = 0.0

func style(color, radius=8):
	var box = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_border_width_all(1)
	box.border_color = Color(1,1,1,.13)
	box.shadow_color = Color(0,0,0,.2)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0,3)
	return box

func button(where,id,button_caption,w,action,gold=false):
	var b = Button.new()
	b.name = id
	b.text = button_caption
	b.size = Vector2(w,52 if not gold else 59)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",HEAVY if gold else BODY)
	b.add_theme_font_size_override("font_size",22 if gold else 16)
	for state in ["normal","hover","pressed","focus"]:
		var back = AMBER if gold else Color("19171bec")
		if state=="hover": back = back.lightened(.14)
		if state=="pressed": back = back.darkened(.1)
		b.add_theme_stylebox_override(state, style(back))
	for color_name in ["font_color","font_hover_color","font_pressed_color"]:
		b.add_theme_color_override(color_name,INK if gold else PAPER)
	where.add_child(b)
	b.pressed.connect(action)
	b.pressed.connect(func():game.audio.action(id))
	buttons[id] = b
	return b

func panel(dimensions):
	var p = Panel.new()
	p.size = dimensions
	p.add_theme_stylebox_override("panel",style(Color("171519fb"),12))
	add_child(p)
	p.hide()
	return p

func caption(where,text,y):
	var label = Label.new()
	label.position = Vector2(19,y)
	label.add_theme_font_override("font",BODY)
	label.add_theme_font_size_override("font_size",15)
	label.add_theme_color_override("font_color",AMBER)
	label.text = text
	where.add_child(label)
	return label

func slider(where,y,start,stop,value,action):
	var bar = HSlider.new()
	where.add_child(bar)
	bar.position = Vector2(19,y)
	bar.size = Vector2(where.size.x-38,27)
	bar.min_value = start
	bar.max_value = stop
	bar.value = value
	bar.focus_mode = Control.FOCUS_NONE
	bar.value_changed.connect(action)
	return bar

func show_shiho_line(line: String, duration: float = 4.0) -> void:
	shiho_line = line
	shiho_line_time = duration
	queue_redraw()

func clear_shiho_line() -> void:
	shiho_line = ""
	shiho_line_time = 0.0
	queue_redraw()

func connect_controls(bout):
	game = bout
	button(self,"Camera","Автокамера",189,toggle_views)
	button(self,"Start","НАЧАТЬ БОЙ",254,game.toggle_play,true)
	button(self,"Demo","Демо   D",117,game.toggle_demo)
	button(self,"SkipRest","Пропустить   Enter",196,game.motion_layer.skip_break)
	button(self,"Pause","Пауза",132,game.toggle_play)
	button(self,"Rate","1×",86,speed)
	button(self,"Shot","Кадр",89,screen)
	button(self,"Sound","Звук вкл.",114,sound)
	button(self,"Options","Настройки",139,toggle_preferences)
	button(self,"Return","Показать меню",169,show_interface)
	button(self,"Kit","Экипировка",140,toggle_kit)
	build_kit()
	view_panel = panel(Vector2(290,510))
	caption(view_panel,"РАКУРС",15)
	for i in 9:
		var option = button(view_panel,"View"+str(i),str(i+1)+"    "+game.camera.names[i],254,select_view.bind(i))
		option.size.y = 37
		option.position = Vector2(18,48+40*i)
		option.alignment = HORIZONTAL_ALIGNMENT_LEFT
		option.add_theme_constant_override("h_separation",10)
	caption(view_panel,"Приближение",419)
	zoom_slider = slider(view_panel,449,67,147,100,zoom_changed)
	zoom_slider.step=0.0
	preferences = panel(Vector2(330,618))
	caption(preferences,"НАСТРОЙКИ",9)
	breath_label=caption(preferences,"Дыхание бойцов",35)
	breath_slider = slider(preferences,54,0,100,52,breath_changed)
	caption(preferences,"Голос после попадания",80)
	reaction_slider = slider(preferences,99,0,100,86,reaction_changed)
	caption(preferences,"Музыка меню",125)
	slider(preferences,144,0,100,game.kit.score*100.,music_changed)
	impact_label=caption(preferences,"",170)
	impact_slider=slider(preferences,189,0,135,game.reaction_strength*100.,impact_changed)
	impact_changed(impact_slider.value)
	tissue_label=caption(preferences,"",215)
	tissue_slider=slider(preferences,234,0,200,roundi(game.secondary.chest_response*100.),tissue_changed)
	tissue_slider.step=5
	tissue_slider.tooltip_text="Движение груди и живота при шагах и ударах. 150 % — по умолчанию, 200 % — максимум."
	tissue_label.text="Инерция тела Шихо   %d %%"%int(tissue_slider.value)
	light_label=caption(preferences,"",260)
	light_slider=slider(preferences,279,65,130,game.light_scale*100.,light_changed)
	light_label.text="Освещение   %d %%"%int(light_slider.value)
	button(preferences,"Quality","",294,change_quality).position=Vector2(18,315)
	button(preferences,"Mocap","",294,change_mocap).position=Vector2(18,357)
	button(preferences,"Marks","",294,toggle_marks).position=Vector2(18,399)
	button(preferences,"Wear","",294,toggle_wear).position=Vector2(18,441)
	button(preferences,"Fullscreen","На весь экран     F",294,fullscreen).position=Vector2(18,482)
	update_options()
	button(preferences,"Hide","Скрыть интерфейс     H",294,toggle_hud).position=Vector2(18,524)
	button(preferences,"Restart","Сначала",294,restart).position=Vector2(18,566)
	for key in ["Quality","Mocap","Marks","Wear","Fullscreen","Hide","Restart"]:buttons[key].size.y=38
	layout()
	resized.connect(layout)

func toggle_marks():
	game.kit.visible_cuts=not game.kit.visible_cuts
	game.kit.face_marks(0.)
	game.kit.save()
	update_options()
	toast=buttons.Marks.text
	toast_time=1.6

func toggle_wear():
	game.kit.ringside_detail=not game.kit.ringside_detail
	game.kit.update(0.)
	game.kit.save()
	update_options()
	toast=buttons.Wear.text
	toast_time=1.6

func update_options():
	buttons.Wear.text="Пот и синяки   ·   "+("Усил." if game.kit.ringside_detail else "Обыч.")+"   U"
	buttons.Marks.text="Следы крови   ·   "+("Вкл." if game.kit.visible_cuts else "Выкл.")+"   J"
	buttons.Quality.text="Графика    ·    "+game.lighting.modes[game.kit.quality]+"    G"
	buttons.Mocap.text="Мокап в бою    ·    "+("Вкл." if game.kit.motion_on else "Выкл.")+"    N"

func change_quality():
	game.kit.quality=(game.kit.quality+1)%3
	game.lighting.adjust(game)
	game.kit.save()
	update_options()
	toast=buttons.Quality.text
	toast_time=1.6

func change_mocap():
	game.kit.motion_on=not game.kit.motion_on
	game.kit.save()
	update_options()
	toast=buttons.Mocap.text
	toast_time=1.6

func light_changed(value):
	light_label.text="Освещение   %d %%"%int(value)
	game.light_scale=value*.01
	game.adjust_light()
	game.kit.save()

func music_changed(value):
	game.kit.score=value*.01
	game.audio.music_level=game.kit.score
	game.kit.save()

func build_kit():
	locker=panel(Vector2(448,383))
	caption(locker,"ЭКИПИРОВКА    /    K",17)
	var close=button(locker,"CloseKit","×",40,close_panels)
	close.size.y=35
	close.position=Vector2(390,10)
	var clothes=button(locker,"Outfit","Снять одежду",412,toggle_outfit)
	clothes.position=Vector2(18,54)
	clothes.size.y=42
	clothes.tooltip_text="Обе перчатки остаются на месте"
	for i in 2:
		var y=110+82*i
		kit_names.append(caption(locker,"",y))
		for k in game.kit.COLORS.size():
			var pick=button(locker,"Dye%d_%d"%[i,k],"",44,paint.bind(i,k))
			pick.size.y=42
			pick.position=Vector2(19+k*52,y+29)
			pick.tooltip_text=game.kit.NAMES[k]
			swatches[i].append(pick)
	var training=button(locker,"Training","Приёмы    T",207,game.toggle_demo.bind(true))
	training.position=Vector2(18,281)
	training.size.y=43
	var study=button(locker,"Study","Бой с тенью    B",195,game.toggle_study)
	study.position=Vector2(235,281)
	study.size.y=43
	study.tooltip_text="Показ записей захвата движений CMU"
	var note=caption(locker,"8  ·  Глазами Шихо       9  ·  Глазами Рокки",341)
	note.add_theme_color_override("font_color",PAPER)
	refresh_kit()

func refresh_kit():
	var model = game.get_node_or_null("Rapi")
	buttons.Outfit.disabled = model == null or model.outfit == null
	buttons.Outfit.text = "Снять одежду" if buttons.Outfit.disabled or model.outfit.visible else "Надеть одежду"
	for i in 2:
		var selection=game.kit.picks[i]
		var shade=game.kit.NAMES[selection] if selection>=0 else "Оригинал"
		kit_names[i].text=["Перчатки Шихо","Перчатки Рокки"][i]+"    /    "+shade
		for state in ["normal","hover","pressed"]:
			for k in swatches[i].size():
				var col=Color(game.kit.COLORS[k])
				var swatch=style(col.lightened(.13) if state=="hover" else col,10)
				var active=selection==k
				swatch.set_border_width_all(3 if active else 1)
				swatch.border_color=PAPER if active else Color(1.,1.,1.,.28)
				var pick=swatches[i][k]
				pick.text="●" if active else ""
				pick.add_theme_stylebox_override(state,swatch)
				for key in ["font_color","font_hover_color","font_pressed_color"]:
					pick.add_theme_color_override(key,INK if col.get_luminance()>.43 else PAPER)

func paint(index,color):
	if index not in [0,1]:return
	game.kit.tint(index,color)
	refresh_kit()

func toggle_kit():
	preferences.hide()
	view_panel.hide()
	locker.visible=not locker.visible
	refresh_kit()

func layout():
	if not is_instance_valid(game): return
	var x = size.x
	var y = size.y - 84.0
	buttons.SkipRest.position=Vector2(x*.5-98,y-79)
	buttons.Camera.position = Vector2(20,y)
	buttons.Start.position = Vector2(x*.5-190,y-4)
	buttons.Demo.position = Vector2(x*.5+74,y)
	buttons.Pause.position = Vector2(x*.5-157,y)
	buttons.Rate.position = Vector2(x*.5-17,y)
	buttons.Shot.position = Vector2(x*.5+77,y)
	buttons.Kit.position=Vector2(x-402,y)
	buttons.Kit.size.x=132
	buttons.Sound.position = Vector2(x-263,y)
	buttons.Sound.size.x=108
	buttons.Options.size.x=128
	locker.position=Vector2(x-468,y-397)
	buttons.Options.position = Vector2(x-148,y)
	buttons.Return.position = Vector2(x-207,y)
	view_panel.position = Vector2(20,y-520)
	preferences.position = Vector2(x-350,y-627)
	queue_redraw()

func toggle_views():
	locker.hide()
	preferences.hide()
	view_panel.visible = not view_panel.visible
	refresh(game)

func toggle_preferences():
	locker.hide()
	view_panel.hide()
	preferences.visible = not preferences.visible
	refresh(game)

func close_panels():
	locker.hide()
	view_panel.hide()
	preferences.hide()

func select_view(index):
	game.camera.choose(index)
	close_panels()

func toggle_outfit():
	var model = game.get_node_or_null("Rapi")
	if model:
		model.toggle_outfit()
	refresh_kit()

func speed():
	game.speed_index = (game.speed_index+1)%game.SPEEDS.size()

func sound():
	game.audio.muted = not game.audio.muted
	if game.audio.muted:
		game.audio.reset()
		game.audio.set_paused(game.paused)

func zoom_changed(value):
	game.camera.zoom = value/100.0

func breath_changed(value):
	game.audio.voice_level = value/100.0

func impact_changed(value):
	impact_label.text="Реакция на удар   %d %%"%int(value)
	game.reaction_strength=value*.01
	for driver in game.dynamics:driver.gain=game.reaction_strength

func tissue_changed(value):
	tissue_label.text="Инерция тела Шихо   %d %%"%int(value)
	game.secondary.chest_response=value*.01
	game.secondary.apply_tissue()
	game.secondary.sync_pose()
	game.kit.update(0.)
	game.kit.save()

func reaction_changed(value):
	game.audio.change_reactions(value/100.0)

func restart():
	game.reset_match()
	select_view(0)
	zoom_slider.value = 100

func toggle_hud():
	ui_visible = not ui_visible
	close_panels()
	refresh(game)

func show_interface():
	ui_visible = true
	refresh(game)

func fullscreen():
	var was_full = DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if was_full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	close_panels()

func screen():
	if capture or DisplayServer.get_name()=="headless": return
	capture = true
	close_panels()
	visible = false
	await RenderingServer.frame_post_draw
	var frame = get_viewport().get_texture().get_image()
	var path = "user://Boxing-%d-%d.png" % [int(Time.get_unix_time_from_system()),Time.get_ticks_msec()]
	var result = frame.save_png(path)
	visible = true
	toast = ProjectSettings.globalize_path(path) if result == OK else "Не удалось сохранить кадр"
	toast_time = 3.2
	capture = false

func _input(event):
	if not is_instance_valid(game): return
	if event is InputEventKey and event.pressed and not event.echo:
		var code = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if game.camera.mode==3 and code in [KEY_D,KEY_S]:return
		if code>=KEY_1 and code<=KEY_9:
			select_view(code-KEY_1)
		else:
			match code:
				KEY_ENTER,KEY_KP_ENTER: game.motion_layer.skip_break()
				KEY_SPACE: game.toggle_play()
				KEY_D: game.toggle_demo()
				KEY_T: game.toggle_demo(true,event.shift_pressed)
				KEY_C: select_view((game.camera.mode+1)%9)
				KEY_P: game.preview_victory()
				KEY_B: game.toggle_study()
				KEY_F2:
					toast="Хитбоксы   ·   Удар — оранжевый, защита — зелёный, цель — голубой" if game.contacts.toggle_view() else "Хитбоксы скрыты"
					toast_time=2.8
				KEY_G: change_quality()
				KEY_J: toggle_marks()
				KEY_U: toggle_wear()
				KEY_N: change_mocap()
				KEY_K: toggle_kit()
				KEY_M: sound()
				KEY_H: toggle_hud()
				KEY_F: fullscreen()
				KEY_S: speed()
				KEY_V: screen()
				KEY_ESCAPE:
					if not (view_panel.visible or locker.visible or preferences.visible):
						if game.demo:game.toggle_demo()
						elif game.phase=="study":game.toggle_study()
					close_panels()
					show_interface()
				_: return
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT] and not event.pressed:
		dragging = false
	if event is InputEventScreenTouch and not event.pressed:
		touches.erase(event.index)

func _unhandled_input(event):
	if not is_instance_valid(game): return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
				close_panels()
				dragging = event.device != InputEvent.DEVICE_ID_EMULATION
			MOUSE_BUTTON_WHEEL_UP: zoom_slider.value += 6
			MOUSE_BUTTON_WHEEL_DOWN: zoom_slider.value -= 6
	elif event is InputEventMouseMotion and dragging:
		game.camera.drag(event.relative)
	elif event is InputEventScreenTouch and event.pressed:
		touches[event.index] = event.position
	elif event is InputEventScreenDrag and touches.has(event.index):
		if touches.size()==1:
			game.camera.drag(event.relative)
			touches[event.index] = event.position
		else:
			var pair = touches.values()
			var d = pair[0].distance_to(pair[1])
			touches[event.index] = event.position
			pair = touches.values()
			if d>5: zoom_slider.value *= pair[0].distance_to(pair[1])/d
	elif event is InputEventMagnifyGesture:
		zoom_slider.value *= event.factor

func refresh(bout):
	var starting = bout.phase in ["ready","end"]
	if not bout.paused:
		shiho_line_time = maxf(0.0, shiho_line_time-get_process_delta_time())
	for key in ["Camera","Sound","Options","Kit"]:
		buttons[key].visible = ui_visible
	buttons.Return.visible = not ui_visible
	buttons.SkipRest.visible=ui_visible and bout.phase=="break" and not bout.paused and not bout.motion_layer.skip and bout.phase_time<bout.motion_layer.exit_time and not locker.visible and not view_panel.visible and not preferences.visible
	buttons.Training.visible=starting or game.demo
	buttons.Study.visible=starting or game.phase=="study"
	buttons.Study.text="Завершить    B" if game.phase=="study" else "Бой с тенью    B"
	buttons.Training.size.x=207 if starting else 411
	buttons.Training.text="Закончить показ     T" if game.demo else "Приёмы    T"
	buttons.Start.visible = ui_visible and starting
	buttons.Demo.visible = ui_visible and starting
	for key in ["Pause","Rate","Shot"]:
		buttons[key].visible = ui_visible and not starting
	buttons.Start.text = "ЕЩЁ БОЙ" if bout.phase=="end" else "НАЧАТЬ БОЙ"
	buttons.Pause.text = "Продолжить" if bout.paused else "Пауза"
	buttons.Rate.text = str(bout.active_speed).trim_suffix(".0").replace(".",",")+"×"
	buttons.Sound.text = "Звук выкл." if bout.audio.muted else "Звук вкл."
	buttons.Camera.text = bout.camera.names[bout.camera.mode]+"   ▴"
	buttons.Demo.text="Демо" if bout.camera.mode==3 else "Демо   D"
	toast_time = maxf(0.0,toast_time-get_process_delta_time())
	queue_redraw()

func words(text,x,y,width,sz,align=HORIZONTAL_ALIGNMENT_CENTER,ink=PAPER,font=BODY):
	var p=Vector2(x,y)
	draw_string_outline(font,p,text,align,width,sz,4,Color(0,0,0,.53))
	draw_string(font,p,text,align,width,sz,ink)

func _draw():
	if game==null or not ui_visible: return
	var mid = size.x*.5
	for j in 42:
		var f = j/42.0
		draw_rect(Rect2(0,j*3,size.x,3),Color(.035,.022,.033,.61*pow(1-f,1.42)))
		draw_rect(Rect2(0,size.y-4-j*4,size.x,4),Color(.032,.022,.04,.61*pow(1-f,1.6)))
	# Only the score and clock stay on screen. Wear and fatigue are read from the pose.
	var rest=game.phase=="break"
	var label="РАУНД  %d / %d"%[game.round_id,game.max_rounds]
	if game.demo:label="ТЕХНИКА" if game.practice else "ДЕМО"
	if game.demo and game.program==game.ROO_DRILLS and game.phase=="live" and game.demo_index>0:
		var names={"RooRise":"ВЫХОД В СТОЙКУ","R_Jab":"ДЖЕБ","R_OneTwo":"ДВОЙКА","H_Cross":"ОТВЕТ ШИХО","RooKick":"УДАР ЛАПАМИ","H_Jab":"ДЖЕБ ШИХО"}
		label=names.get(game.program[game.demo_index-1],label)
	if game.series.striking:label="У КАНАТОВ"
	if game.phase=="study":label="МОКАП"
	if game.phase=="clinch" and game.motion_layer.clinch.roo.style:
		label="ОТТАЛКИВАНИЕ" if game.motion_layer.clinch.roo.style==game.Roo.PUSH else "ЗАХВАТ"
	if rest:label="ПЕРЕРЫВ"
	var clock=ceili(maxf(0.,game.motion_layer.length-game.phase_time if rest else game.remaining))
	var digits="%d:%02d" % [floori(clock/60.),clock%60]
	if game.phase=="study":digits="0:%02d"%ceili(maxf(0.,game.capture_layer.STUDY_TIME-game.phase_time))
	if game.demo and not rest:digits="%d / %d"%[game.demo_index,game.program.size()]
	var panel_width=302.
	for i in 2:
		var mirror=1-2*i
		var edge=32. if i==0 else size.x-32.
		var x=edge if i==0 else edge-panel_width
		var align=HORIZONTAL_ALIGNMENT_LEFT if not i else HORIZONTAL_ALIGNMENT_RIGHT
		var glove=Color(game.kit.COLORS[game.kit.picks[i]])
		draw_colored_polygon(PackedVector2Array([Vector2(edge,22),Vector2(edge+mirror*panel_width,22),Vector2(edge+mirror*(panel_width-21),82),Vector2(edge,82)]),Color("16131bed"))
		draw_circle(Vector2(edge+20.*mirror,44),5.2,glove)
		words(game.fighters[i].to_upper(),x+35,52,panel_width-70,24,align,PAPER,HEAVY)
		words("ПОПАДАНИЯ   %d"%game.hits[i],x+35,72,panel_width-70,12,align,Color("d4cbd0"))
		var score_x=edge+mirror*244.
		words("РАУНДЫ",score_x-40,41,80,10,HORIZONTAL_ALIGNMENT_CENTER,AMBER)
		words(str(game.wins[i]),score_x-40,68,80,23,HORIZONTAL_ALIGNMENT_CENTER,PAPER,HEAVY)
	draw_colored_polygon(PackedVector2Array([Vector2(mid-81,16),Vector2(mid+81,16),Vector2(mid+62,92),Vector2(mid-62,92)]),Color("16131bf5"))
	words(label,mid-72,40,144,14,HORIZONTAL_ALIGNMENT_CENTER,AMBER)
	words(digits,mid-72,78,144,34,HORIZONTAL_ALIGNMENT_CENTER,PAPER,HEAVY)
	var banner=""
	var subtitle=""
	if game.paused:
		banner="ПАУЗА"
	elif game.phase=="ready" and game.camera.mode!=3 and not locker.visible and not view_panel.visible and not preferences.visible:
		words("Shift + T   Рокки   ·   B   Мокап   ·   D   Демо   ·   K   Форма   ·   4   Полёт   ·   8 / 9   Вид из глаз   ·   P   Победа",0,size.y-109,size.x,15)
	elif game.phase=="study" and game.camera.mode!=3:
		words("Захват движений   /   CMU   143_23   +   80_10        ·        B   Выход",0,size.y-105,size.x,15)
	elif game.phase=="intro":
		banner=("ТЕХНИКА" if game.practice else "ДЕМО") if game.demo else "РАУНД "+str(game.round_id)
		if game.demo: subtitle = "Esc   ·   Выйти из демо"
		else:subtitle="%d:%02d   ·   Отдых %d:%02d" % [floori(game.round_seconds/60.),game.round_seconds%60,floori(game.rest_seconds/60.),game.rest_seconds%60]
	elif game.phase=="down" and game.phase_time>.6:
		banner="НОКАУТ" if game.knockout else "НОКДАУН"
		subtitle=game.fighters[game.loser]
		if not game.knockout:subtitle+="   ·   Счёт %d"%clampi(int(game.phase_time),1,8)
	elif rest:
		var back=game.phase_time>=game.motion_layer.exit_time
		banner="РАУНД %d"%(game.round_id+1) if back else "РАУНД %d ЗАВЕРШЁН"%game.round_id
		var result="Раунд вничью" if game.winner<0 else "%s берёт раунд"%game.fighters[game.winner]
		subtitle=(result if not back else "К центру") + "   ·   %d — %d" % game.wins
		if not game.demo:subtitle+="   ·   судьи %d:%d"%game.cards
		if not game.demo and not back:
			var shiho_bonus=roundi(game.motion_layer.REGAIN*game.recovery_efficiency[0])
			var rocky_bonus=roundi(game.motion_layer.REGAIN*game.recovery_efficiency[1])
			var shiho_eff=roundi(game.recovery_efficiency[0]*100.)
			var rocky_eff=roundi(game.recovery_efficiency[1]*100.)
			subtitle+="   ·   Шихо +%d%% (%d%%) / Рокки +%d%% (%d%%)"%[shiho_bonus,shiho_eff,rocky_bonus,rocky_eff]
	elif game.phase=="end":
		banner="НИЧЬЯ" if game.winner<0 else game.fighters[game.winner].to_upper()
		subtitle=("Равный счёт" if game.winner<0 else "Победа нокаутом" if game.knockout else "Победа по очкам")+"   ·   %d — %d" % game.wins
		if not game.knockout and not game.preview and not game.demo:subtitle+="   ·   судьи %d:%d"%game.cards
	if view_panel.visible or locker.visible or preferences.visible:return
	if game.camera.mode==3 and not rest:
		words("WASD    Полёт      ·      Q / E    Вниз / вверх      ·      Shift    Быстрее      ·      ПКМ    Обзор      ·      1    Автокамера",0,size.y-105,size.x,15)
	if game.phase=="end" and game.winner==0 and game.preview:
		subtitle="Показ позы   %d / 3      ·      P   Дальше"%(game.victory_id+1)
	if toast_time>0:
		words(toast,0,131,size.x,15)
	elif banner!="":
		words(banner,0,155,size.x,44,HORIZONTAL_ALIGNMENT_CENTER,PAPER,HEAVY)
		if subtitle!="":
			var width=minf(maxf(454. if rest else 306.,BODY.get_string_size(subtitle,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28.),size.x-24.)
			draw_rect(Rect2(mid-width*.5,166,width,32),Color("181417da"))
			words(subtitle,mid-width*.5,189,width,16,HORIZONTAL_ALIGNMENT_CENTER,AMBER)
	if (rest or game.phase=="end") and not game.preview and not game.paused:
		var landed=[game.hits[0]-game.opening_hits[0],game.hits[1]-game.opening_hits[1]]
		var summary="Точные удары за раунд   ·   %s %d — %d %s" % [game.fighters[0],landed[0],landed[1],game.fighters[1]]
		draw_rect(Rect2(mid-224.,size.y-151.,448.,32.),Color("181417da"))
		words(summary,mid-224.,size.y-128.,448.,16,HORIZONTAL_ALIGNMENT_CENTER,PAPER)
	if shiho_line_time>0.0 and game.phase not in ["ready","study"] and size.x>0.0:
		var bubble_width=minf(680.0,size.x-40.0)
		var bubble_x=(size.x-bubble_width)*.5
		var bubble_y=maxf(105.0,size.y-163.0)
		draw_rect(Rect2(bubble_x,bubble_y,bubble_width,39.0),Color("171519ed"),true,10.0)
		draw_rect(Rect2(bubble_x,bubble_y,bubble_width,39.0),AMBER,false,1.3)
		words("ШИХО  ·  "+shiho_line,bubble_x+12.0,bubble_y+25.0,bubble_width-24.0,15,HORIZONTAL_ALIGNMENT_CENTER,PAPER)
