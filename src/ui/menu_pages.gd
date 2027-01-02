extends RefCounted
## Layout lives in the project's 1280 × 720 logical canvas.
const MenuStyle = preload("res://src/ui/menu_skin.gd")
const GOLD = MenuStyle.GOLD
const SUB = MenuStyle.MUTED
const RIGHT = HORIZONTAL_ALIGNMENT_RIGHT

static func build(h):
	var dock = h.dock
	h.add_button(dock,"Start","НАЧАТЬ БОЙ",Rect2(0,0,350,62),h.play,"Пробел","play",true,21)
	h.add_button(dock,"Modes","Показы и тренировки",Rect2(0,0,350,52),h.toggle_modes,"R","modes")
	h.add_button(dock,"Kit","Экипировка",Rect2(0,0,350,52),h.toggle_kit,"K","kit")
	h.add_button(dock,"Options","Настройки",Rect2(0,0,350,52),h.toggle_preferences,"O","options")
	h.add_button(dock,"Help","Управление",Rect2(0,0,350,52),h.toggle_help,"F1","help")
	h.add_button(dock,"Camera","Камера",Rect2(0,0,216,50),h.toggle_views,"","camera")
	h.add_button(dock,"Sound","Звук вкл.",Rect2(0,0,193,50),h.sound,"M","sound",false,15)
	h.add_button(dock,"Pause","Пауза",Rect2(0,0,180,52),h.play,"","",true,19)
	h.add_button(dock,"Rate","1×",Rect2(0,0,94,52),h.speed)
	h.add_button(dock,"Shot","Снимок",Rect2(0,0,108,52),h.screen)
	h.add_button(dock,"SkipRest","Пропустить перерыв",Rect2(0,0,290,48),h.game.motion_layer.skip_break,"Enter")
	h.add_button(dock,"Leave","Завершить показ",Rect2(0,0,238,48),h.restart,"Esc")
	h.add_button(dock,"Restart","В главное меню",Rect2(0,0,236,48),h.request_exit,"","back")
	h.add_button(dock,"Return","Показать меню",Rect2(0,0,214,44),h.show_interface,"H")
	h.add_button(dock,"QuickStyle","",Rect2(0,0,350,46),h.toggle_kicks,"L")
	h.add_button(dock,"NextPose","Следующая поза",Rect2(0,0,236,48),h.game.preview_victory,"P")
	h.buttons.Camera.tooltip_text="Выбрать ракурс и изменить масштаб"
	h.buttons.Shot.tooltip_text="Сохранить кадр без интерфейса (V)"
	h.buttons.Rate.tooltip_text="Изменить скорость боя"
	h.buttons.QuickStyle.tooltip_text="Меняется техника Шихо. Рокки сохраняет свои приёмы."
	modes(h)
	settings(h)
	camera(h)
	equipment(h)
	help_page(h)
	var confirm=page(h,"Confirm","Выйти из боя?",464,222)
	MenuStyle.label(confirm,"Текущий бой будет прерван.",Rect2(24,78,420,32),17)
	MenuStyle.label(confirm,"Настройки сохранятся.",Rect2(24,108,420,26),15,SUB)
	h.add_button(confirm,"Cancel","Остаться",Rect2(24,151,195,48),h.close_panels)
	h.add_button(confirm,"ConfirmExit","Выйти в меню",Rect2(229,151,211,48),h.restart,"","",true,17)

static func page(h,id,title,w,height) -> Panel:
	var panel=Panel.new()
	h.overlay.add_child(panel)
	h.pages[id]=panel
	panel.name=id
	panel.size=Vector2(w,height)
	panel.mouse_force_pass_scroll_events=false
	var body=MenuStyle.box(MenuStyle.PANEL,16)
	body.shadow_color=Color("05091066")
	body.shadow_size=20
	body.shadow_offset=Vector2(1,8)
	panel.add_theme_stylebox_override("panel",body)
	var accent=ColorRect.new()
	accent.color=GOLD
	accent.position=Vector2(24,27)
	accent.size=Vector2(5,24)
	panel.add_child(accent)
	MenuStyle.label(panel,title,Rect2(42,14,w-152,48),25,MenuStyle.PAPER,HORIZONTAL_ALIGNMENT_LEFT,true)
	h.add_button(panel,"Close"+id,"Назад",Rect2(w-113,17,89,42),h.close_panels,"","",false,15).tooltip_text="Закрыть (Esc)"
	panel.hide()
	return panel

static func modes(h):
	var p=page(h,"Modes","Показы и тренировки",496,476)
	var actions=[
		["Demo","Демонстрационный бой","D",h.demo.bind(false,false)],
		["Training","Приёмы обоих бойцов","T",h.demo.bind(true,false)],
		["RockyTraining","Приёмы Рокки","Shift + T",h.demo.bind(true,true)],
		["Study","Бой с тенью","B",h.study],
		["Victory","Победные позы Шихо","P",h.victory]
	]
	for i in actions.size():
		var a=actions[i]
		h.add_button(p,a[0],a[1],Rect2(24,81+65*i,448,56),a[3],a[2],"play",false,17)
	MenuStyle.label(p,"Пробел — пауза. Esc — закончить показ.",Rect2(24,414,448,34),15,SUB)

static func slider(h,where,id,title,y,low,high,initial,action,increment=1) -> HSlider:
	var span=where.size.x-48
	MenuStyle.label(where,title,Rect2(24,y,span-88,28),16)
	h.readout[id]=MenuStyle.label(where,"",Rect2(span-60,y,84,28),16,GOLD,RIGHT)
	var bar=HSlider.new()
	bar.name=id
	bar.position=Vector2(24,y+29)
	bar.size=Vector2(span,32)
	bar.focus_mode=Control.FOCUS_ALL
	bar.min_value=low
	bar.max_value=high
	bar.step=increment
	bar.value=initial
	bar.tooltip_text=title
	bar.mouse_force_pass_scroll_events=false
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		var track=MenuStyle.box(Color("43536a") if state=="slider" else GOLD,4,Color.TRANSPARENT,0)
		track.content_margin_top=3
		track.content_margin_bottom=3
		bar.add_theme_stylebox_override(state,track)
	bar.add_theme_stylebox_override("focus",MenuStyle.box(Color.TRANSPARENT,6,MenuStyle.PAPER,2))
	where.add_child(bar)
	bar.value_changed.connect(action)
	h.percent(id,bar.value)
	return bar

static func choice(h,parent,id,title,hotkey,y,action):
	var b=h.add_button(parent,id,title,Rect2(24,y,parent.size.x-48,50),action,hotkey)
	h.readout[id]=MenuStyle.label(b,"",Rect2(b.size.x-230,0,166,50),15,GOLD,RIGHT)

static func settings(h):
	var p=page(h,"Options","Настройки",520,552)
	h.preferences=p
	for i in 3:
		var tab=h.add_button(p,"Tab%d"%i,["Бой","Экран","Звук"][i],Rect2(24+160*i,78,152,45),h.switch_tab.bind(i))
		tab.toggle_mode=true
		var group=Control.new()
		group.name="Group%d"%i
		group.position=Vector2(0,141)
		group.size=Vector2(520,387)
		group.mouse_filter=Control.MOUSE_FILTER_IGNORE
		p.add_child(group)
		h.groups.append(group)
	var fight=h.groups[0]
	choice(h,fight,"Technique","Техника Шихо","L",0,h.toggle_kicks)
	h.buttons.Technique.tooltip_text=h.buttons.QuickStyle.tooltip_text
	choice(h,fight,"Mocap","Записанные движения","N",59,h.change_mocap)
	choice(h,fight,"Contacts","Зоны попаданий","F2",118,h.toggle_contacts)
	h.impact_slider=slider(h,fight,"Impact","Реакция на удар",185,0,135,roundi(h.game.reaction_strength*100.),h.impact_changed)
	h.tissue_slider=slider(h,fight,"Tissue","Инерция тела Шихо",257,0,200,roundi(h.game.secondary.chest_response*100.),h.tissue_changed,5)
	MenuStyle.label(fight,"Выбор техники не меняет приёмы Рокки.",Rect2(24,347,472,32),15,SUB)
	var display=h.groups[1]
	choice(h,display,"Quality","Графика","G",0,h.change_quality)
	choice(h,display,"Marks","Следы крови","J",59,h.toggle_marks)
	choice(h,display,"Wear","Пот и синяки","U",118,h.toggle_wear)
	choice(h,display,"Fullscreen","Полный экран","F",177,h.fullscreen)
	h.light_slider=slider(h,display,"Light","Освещение",245,65,130,roundi(h.game.light_scale*100.),h.light_changed)
	h.add_button(display,"Hide","Скрыть интерфейс",Rect2(24,329,472,50),h.toggle_hud,"H")
	var audio=h.groups[2]
	choice(h,audio,"Master","Звук","M",0,h.sound)
	h.breath_slider=slider(h,audio,"Breathing","Дыхание и усилия",74,0,100,roundi(h.game.audio.voice_level*100.),h.breath_changed)
	h.reaction_slider=slider(h,audio,"Reaction","Голос при попадании",157,0,100,roundi(h.game.audio.reaction_level*100.),h.reaction_changed)
	h.music_slider=slider(h,audio,"Music","Музыка главного меню",240,0,100,roundi(h.game.kit.score*100.),h.music_changed)
	h.audio_note=MenuStyle.label(audio,"",Rect2(24,347,472,32),15,SUB)
	h.switch_tab(0)

static func camera(h):
	var p=page(h,"Camera","Камера",396,650)
	h.view_panel=p
	for i in 9:
		var b=h.add_button(p,"View"+str(i),h.game.camera.names[i],Rect2(24,75+49*i,348,43),h.select_view.bind(i),str(i+1))
		b.toggle_mode=true
	h.zoom_slider=slider(h,p,"Zoom","Масштаб",523,67,147,h.game.camera.zoom*100.,h.zoom_changed,0)
	h.add_button(p,"ZoomReset","Сбросить масштаб",Rect2(24,589,348,41),h.reset_zoom)

static func equipment(h):
	var p=page(h,"Kit","Экипировка",548,614)
	h.locker=p
	var kit=h.game.kit
	for i in 2:
		var y=76+217*i
		MenuStyle.label(p,"Перчатки · "+h.game.fighters[i],Rect2(24,y,205,32),16)
		h.kit_names.append(MenuStyle.label(p,"",Rect2(232,y,292,32),15,GOLD,RIGHT))
		var k=0
		for row in kit.SWATCHES.size():
			var w=506./float(kit.SWATCHES[row])
			for j in kit.SWATCHES[row]:
				var rect=Rect2(roundf(24+j*w),y+38+row*42,floorf(w-6),36)
				var pick=h.add_button(p,"Dye%d_%d"%[i,k],"",rect,h.paint.bind(i,k))
				pick.tooltip_text=kit.names[k]
				var stripe=ColorRect.new()
				stripe.mouse_filter=Control.MOUSE_FILTER_IGNORE
				stripe.color=Color(kit.trims[k])
				stripe.position=Vector2(5,25)
				stripe.size=Vector2(rect.size.x-10,5)
				pick.add_child(stripe)
				h.swatches[i].append(pick)
				k+=1
	h.add_button(p,"Outfit","Снять одежду",Rect2(24,519,500,47),h.toggle_outfit)
	MenuStyle.label(p,"Шихо  ·  "+kit.pair_loader.status,Rect2(24,571,500,26),14,SUB)

static func help_page(h):
	var p=page(h,"Help","Управление",838,554)
	var rows=[
		["Пробел","Начать бой или поставить на паузу"],
		["Enter","Пропустить перерыв"],
		["S","Изменить скорость"],
		["R","Показы и тренировки"],
		["K","Экипировка"],
		["O","Настройки"],
		["M","Включить или выключить звук"],
		["V","Снимок без интерфейса"],
		["H","Скрыть или вернуть интерфейс"],
		["1 – 9","Выбрать ракурс"],
		["C","Следующая камера"],
		["Колесо","Изменить масштаб"],
		["Мышь","Удерживать кнопку для обзора"],
		["4","Свободный полёт"],
		["WASD","Движение в полёте"],
		["Q / E","Вниз и вверх"],
		["Shift","Ускорить полёт"],
		["F","Полный экран"]
	]
	for i in rows.size():
		var x=24 if i<9 else 431
		var y=80+(i%9)*42
		MenuStyle.label(p,rows[i][0],Rect2(x,y,82,35),15,GOLD)
		MenuStyle.label(p,rows[i][1],Rect2(x+83,y,314,35),15)
	MenuStyle.label(p,"Tab и стрелки — выбор. Enter — подтвердить. Esc — вернуться.",Rect2(24,466,790,28),15,SUB)
	MenuStyle.label(p,"В полёте D и S перемещают камеру. Используй кнопки на экране.",Rect2(24,495,790,28),15,SUB)
