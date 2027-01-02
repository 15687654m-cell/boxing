extends RefCounted
## Drawing only. These overlays do not own any input or game state.
const MenuStyle=preload("res://src/ui/menu_skin.gd")
const HEAVY=MenuStyle.HEAVY
const BODY=MenuStyle.BODY
const AMBER=MenuStyle.GOLD
const PAPER=MenuStyle.PAPER
const MUTED=MenuStyle.MUTED
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const LEFT=HORIZONTAL_ALIGNMENT_LEFT
const RIGHT=HORIZONTAL_ALIGNMENT_RIGHT
const TILE=Color("0d1624ed")
const DRILLS={
	"Jab":"Джеб", "Cross":"Кросс", "Hook":"Боковой удар", "Body":"Удар по корпусу",
	"Uppercut":"Апперкот", "Double":"Двойной джеб", "OneTwo":"Джеб и кросс",
	"RooPost":"Захват передними лапами", "RooPush":"Отталкивание"
}

static func words(h,text,x,y,width,pts,align=CENTER,ink=PAPER,font=BODY):
	var pos=Vector2(x,y)
	h.draw_string_outline(font,pos,text,align,width,pts,3,Color("00000046"))
	h.draw_string(font,pos,text,align,width,pts,ink)

static func gradient(h,rect:Rect2,start:Color,finish:Color,horizontal=false):
	var a=rect.position
	var b=rect.end
	h.draw_polygon(PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),
		PackedColorArray([start,finish if horizontal else start,finish,start if horizontal else finish]))

static func duration(seconds):
	var t=ceili(maxf(0.,seconds))
	return "%d:%02d"%[floori(t/60.),t%60]

static func home(h,g,area):
	var y=roundf((area.y-720.)*.5)
	var shade=Color("080f1cee")
	h.draw_rect(Rect2(0,0,295,area.y),shade)
	gradient(h,Rect2(295,0,395,area.y),shade,Color("080f1c00"),true)
	gradient(h,Rect2(0,area.y-152,area.x,152),Color("080f1c00"),Color("080f1ca0"))
	for i in 3:
		var x=49+i*12
		h.draw_colored_polygon(PackedVector2Array([Vector2(x,y+100),Vector2(x+8,y+78),
			Vector2(x+16,y+78),Vector2(x+8,y+100)]),AMBER)
	words(h,"RINGSIDE",100,y+99,190,23,LEFT,AMBER,HEAVY)
	h.draw_line(Vector2(230,y+90),Vector2(398,y+90),Color("ffffff55"),1.)
	words(h,g.fighters[0].to_upper(),48,y+158,150,41,LEFT,PAPER,HEAVY)
	words(h,"/",185,y+157,42,37,CENTER,AMBER,HEAVY)
	words(h,g.fighters[1].to_upper(),221,y+158,177,41,RIGHT,PAPER,HEAVY)
	var unit="раунд" if g.max_rounds==1 else ("раунда" if g.max_rounds in [2,3,4] else "раундов")
	var details="%d %s по %s    ·    Перерыв %s"%[g.max_rounds,unit,duration(g.round_seconds),duration(g.rest_seconds)]
	words(h,details,48,y+194,360,15,LEFT,MUTED)
	words(h,"Бойцы сражаются сами. Ты управляешь камерой.",48,y+628,465,15,LEFT,MUTED)

static func corners(h,g,area):
	var span=295.
	for i in 2:
		var side=1-2*i
		var edge=26. if i==0 else area.x-26.
		var x=edge if i==0 else edge-span
		var align=LEFT if not i else RIGHT
		h.draw_colored_polygon(PackedVector2Array([Vector2(edge,21),Vector2(edge+side*span,21),
			Vector2(edge+side*(span-18),94),Vector2(edge,94)]),TILE)
		h.draw_rect(Rect2(edge if not i else edge-5,21,5,73),g.kit.corner_color(i))
		words(h,g.fighters[i].to_upper(),x+22,56,span-44,25,align,PAPER,HEAVY)
		words(h,"Попадания   %d"%g.hits[i],x+22,80,span-44,14,align,MUTED)
		var points=edge+side*221.
		words(h,"РАУНДЫ",points-40,46,80,11,CENTER,AMBER)
		words(h,str(g.wins[i]),points-40,78,80,25,CENTER,PAPER,HEAVY)
	var mid=area.x*.5
	var rest=g.phase=="break"
	var label="РАУНД  %d / %d"%[g.round_id,g.max_rounds]
	if g.demo:label="ПРИЁМЫ" if g.practice else "ПОКАЗ"
	if g.series.striking:label="У КАНАТОВ"
	if g.phase=="study":label="БОЙ С ТЕНЬЮ"
	if g.phase=="clinch":label="КЛИНЧ"
	if rest:label="ПЕРЕРЫВ"
	var digits=duration(g.motion_layer.length-g.phase_time if rest else g.remaining)
	if g.phase=="study":digits=duration(g.capture_layer.STUDY_TIME-g.phase_time)
	if g.demo and not rest:digits="%d / %d"%[maxi(1,g.demo_index),g.program.size()]
	if g.preview:
		label="ПОЗА"
		digits="%d / 3"%(g.victory_id+1)
	h.draw_colored_polygon(PackedVector2Array([Vector2(mid-103,14),Vector2(mid+103,14),
		Vector2(mid+84,99),Vector2(mid-84,99)]),TILE)
	words(h,label,mid-84,42,168,15,CENTER,AMBER)
	words(h,digits,mid-84,83,168,37,CENTER,PAPER,HEAVY)

static func drill(g):
	if g.demo_index<1 or g.demo_index>g.program.size():return ""
	var code=g.program[g.demo_index-1]
	if code in DRILLS:return g.fighters[1]+"   ·   "+DRILLS[code]
	if g.moves.key in g.moves.LABEL and g.moves.actor>=0:
		return g.fighters[g.moves.actor]+"   ·   "+g.moves.LABEL[g.moves.key]
	var name_key=code.substr(2)
	if name_key not in DRILLS:return ""
	return g.fighters[int(code.begins_with("R_"))]+"   ·   "+DRILLS[name_key]

static func strip(h,text,center,y,limit,ink=AMBER):
	var width=minf(limit,BODY.get_string_size(text,LEFT,-1,16).x+38.)
	h.draw_rect(Rect2(center-width*.5,y-25,width,37),TILE)
	words(h,text,center-width*.5+9,y,width-18,16,CENTER,ink)

static func status(h,g,area):
	var mid=area.x*.5
	var banner=""
	var subtitle=""
	var rest=g.phase=="break"
	if g.paused:
		banner="ПАУЗА"
	elif g.phase=="intro":
		banner=("ПРИЁМЫ" if g.practice else "ПОКАЗ") if g.demo else "РАУНД "+str(g.round_id)
		if not g.demo:subtitle="Раунд  %s   ·   Перерыв  %s"%[duration(g.round_seconds),duration(g.rest_seconds)]
	elif g.phase=="down" and g.phase_time>.6:
		banner="НОКАУТ" if g.knockout else "НОКДАУН"
		subtitle=g.fighters[g.loser]
		if not g.knockout:subtitle+="   ·   Счёт %d"%clampi(int(g.phase_time),1,8)
	elif rest:
		var back=g.phase_time>=g.motion_layer.exit_time
		banner="РАУНД %d"%(g.round_id+1) if back else "РАУНД %d ЗАВЕРШЁН"%g.round_id
		var result="Ничья в раунде" if g.winner<0 else "Победа в раунде   ·   "+g.fighters[g.winner]
		subtitle=("Выход на ринг" if back else result)+"   ·   %d — %d"%g.wins
		if not g.demo and not back:
			var first=roundi(g.motion_layer.REGAIN*g.recovery_efficiency[0])
			var second=roundi(g.motion_layer.REGAIN*g.recovery_efficiency[1])
			subtitle+="   ·   Восстановление   Шихо +%d %%   Рокки +%d %%"%[first,second]
	elif g.phase=="end" and not g.preview:
		banner="НИЧЬЯ" if g.winner<0 else g.fighters[g.winner].to_upper()
		subtitle=("Равный счёт" if g.winner<0 else "Победа нокаутом" if g.knockout else "Победа по очкам")+"   ·   %d — %d"%g.wins
	if h.toast_time>0:strip(h,h.toast,mid,142,area.x-42)
	elif banner:
		words(h,banner,0,158,area.x,42,CENTER,PAPER,HEAVY)
		if subtitle:strip(h,subtitle,mid,193,area.x-32)
	elif g.practice:
		var technique=drill(g)
		if technique:strip(h,technique,mid,142,area.x-42)
	if h.shiho_line_time>0 and g.phase!="study":
		strip(h,"ШИХО   ·   "+h.shiho_line,mid,area.y-244.,area.x-42,PAPER)

static func draw_hud(h,g,area):
	if h.overlay.visible:return
	if g.phase=="ready":
		home(h,g,area)
		if h.toast_time>0:strip(h,h.toast,area.x*.68,77,area.x-459.)
	else:
		gradient(h,Rect2(0,0,area.x,157),Color("050910ab"),Color("05091000"))
		gradient(h,Rect2(0,area.y-165,area.x,165),Color("05091000"),Color("050910b3"))
		corners(h,g,area)
		status(h,g,area)
	if g.camera.mode==3 and not g.paused and not g.demo and g.phase not in ["study","end","break"]:
		var x=area.x*.69 if g.phase=="ready" else area.x*.5
		strip(h,"WASD   Полёт     ·     Q / E   Высота     ·     Shift   Быстрее     ·     1   Автокамера",x,area.y-112.,area.x*.6,PAPER)
