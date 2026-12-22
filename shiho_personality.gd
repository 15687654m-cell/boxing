extends Node
## Context-driven Shiho dialogue. Text is generated locally by Ollama; no taunt lines or cloud API are used.
const API_URL="http://127.0.0.1:11434/api/chat"
var model := "qwen3:4b"
const INSTRUCTIONS="Ты — Шихо, взрослая вымышленная боксёрша. Ты дерзкая, жестокая в спортивном соперничестве, самоуверенная, язвительная и любишь психологически доминировать над Рокки. Ты можешь естественно материться. Всегда говори по-русски от первого лица, как живая участница боя. Учитывай только переданный контекст события и текущее состояние матча. Каждый раз придумай новую, уместную реплику; не используй шаблонные списки, не повторяй последние реплики, не пересказывай описание события. Одна короткая фраза, обычно 6–18 слов. Не упоминай ИИ, API, настройки или то, что ты персонаж. Рокки — зверь и не разговаривает; обращайся к нему напрямую, но не пиши за него. Не выводи рассуждения, план, анализ, объяснения или описание выбора реплики. Верни строго JSON-объект вида {\\\"line\\\":\\\"только произносимая фраза\\\"}; внутри line должна быть только реплика Шихо."
var game
var dominance := 0.52
var aggression := 0.78
var cooldown := 0.0
var quiet_time := 0.0
var pending_request := false
var queued_event := ""
var queued_force := false
var enabled := true
var muted := false
var paused := false
var voice_id := ""
var history: Array[String] = []
var http: HTTPRequest

func _ready():
	_create_http_request()
	if DisplayServer.get_name()!="headless":
		var voices=DisplayServer.tts_get_voices_for_language("ru")
		if not voices.is_empty():voice_id=voices[0]
		else:push_warning("No Russian system TTS voice is installed.")

func _create_http_request():
	http=HTTPRequest.new()
	http.timeout=45.0
	http.body_size_limit=65536
	add_child(http)
	http.request_completed.connect(_on_response)

func setup(owner):
	game=owner
	var configured=OS.get_environment("SHIHO_OLLAMA_MODEL").strip_edges()
	if not configured.is_empty():model=configured

func reset():
	if pending_request and is_instance_valid(http):
		# Disconnect before cancelling so the previous match cannot complete a new reply.
		http.request_completed.disconnect(_on_response)
		http.cancel_request()
		http.queue_free()
		_create_http_request()
	pending_request=false
	queued_event=""
	queued_force=false
	dominance=.52
	aggression=.78
	cooldown=0.0
	quiet_time=0.0
	history.clear()
	if DisplayServer.get_name()!="headless":DisplayServer.tts_stop()
	if game!=null and is_instance_valid(game.hud):game.hud.clear_shiho_line()

func set_muted(value):
	muted=value
	if muted and DisplayServer.get_name()!="headless":DisplayServer.tts_stop()

func set_paused(value):
	paused=value
	if paused and DisplayServer.get_name()!="headless":DisplayServer.tts_stop()

func tick(dt:float):
	cooldown=maxf(0.0,cooldown-dt)
	if not pending_request and not queued_event.is_empty():
		_flush_queued_reply()
		if pending_request:return
	if game==null or game.phase!="live" or game.demo or game.practice:return
	quiet_time+=dt
	if quiet_time>=17.0 and cooldown<=0.0:
		quiet_time=0.0
		_request_reply("Долгое затишье между обменами ударами. Шихо сама начинает психологически давить на Рокки.")

func on_round_start(round_number:int):
	cooldown=0.0
	quiet_time=0.0
	_request_reply("Начался раунд %d. Шихо выходит против Рокки и первой задаёт тон."%round_number,true)

func on_her_hit(power:float,kind:String):
	dominance=clampf(dominance+.105,0.0,1.0)
	aggression=clampf(aggression+.018,0.0,1.0)
	quiet_time=0.0
	_request_reply("Шихо чисто попала по Рокки. Сила удара %.1f; зона: %s."%[power,kind])

func on_her_hurt(power:float,kind:String):
	dominance=clampf(dominance-.19,0.0,1.0)
	aggression=clampf(aggression+.14,0.0,1.0)
	quiet_time=0.0
	_request_reply("Рокки попал по Шихо. Сила %.1f; зона: %s. Шихо разозлилась."%[power,kind],power>=5.8)

func on_her_block():
	dominance=clampf(dominance+.045,0.0,1.0)
	quiet_time=0.0
	_request_reply("Шихо успешно заблокировала удар Рокки.")

func on_her_strike_blocked():
	dominance=clampf(dominance-.035,0.0,1.0)
	quiet_time=0.0
	_request_reply("Рокки заблокировал атаку Шихо.")

func on_her_dodge():
	dominance=clampf(dominance+.075,0.0,1.0)
	quiet_time=0.0
	_request_reply("Шихо уклонилась от удара Рокки.")

func on_her_miss():
	dominance=clampf(dominance-.055,0.0,1.0)
	aggression=clampf(aggression+.075,0.0,1.0)
	quiet_time=0.0
	_request_reply("Шихо промахнулась по Рокки.")

func on_rocky_falls():
	cooldown=0.0
	dominance=clampf(dominance+.24,0.0,1.0)
	quiet_time=0.0
	_request_reply("Рокки упал в нокдаун. Шихо стоит на ногах.",true)

func on_shiho_falls():
	cooldown=0.0
	dominance=clampf(dominance-.25,0.0,1.0)
	quiet_time=0.0
	_request_reply("Шихо оказалась в нокдауне после удара Рокки.",true)

func on_match_end(winner:int):
	cooldown=0.0
	var outcome="Бой завершился вничью." if winner<0 else ("Шихо победила." if winner==0 else "Рокки победил Шихо.")
	_request_reply(outcome+" Произнеси короткую заключительную реплику.",true)

func extract_reply(data:Dictionary)->String:
	var message=data.get("message",{})
	if not message is Dictionary:return ""
	var content=message.get("content","")
	if not content is String:return ""
	var open=content.find("{")
	var close=content.rfind("}")
	if open<0 or close<=open:return ""
	var answer=JSON.parse_string(content.substr(open,close-open+1))
	if not answer is Dictionary:return ""
	var line=answer.get("line","")
	if not line is String:return ""
	line=line.strip_edges()
	if line.is_empty() or line.length()>160 or line.contains("\n"):return ""
	var lowered=line.to_lower()
	for marker in ["мне нужно","нужно ответить","нужно создать","посмотрю на текущий контекст","событие:","пользователь","проверю","подожду","например,","как модель","в ответе","сначала"]:
		if lowered.contains(marker):return ""
	if line.contains("<think>") or line.contains("</think>"):return ""
	return line

func _queue_reply(event:String,force:bool=false):
	# Keep the newest ordinary event, but never let it replace an important forced event.
	if queued_event.is_empty() or force or not queued_force:
		queued_event=event
		queued_force=force

func _flush_queued_reply():
	if pending_request or queued_event.is_empty():return
	if not queued_force and (game==null or game.phase!="live" or game.demo or game.practice or game.preview):
		queued_event=""
		queued_force=false
		return
	if cooldown>0.0 and not queued_force:return
	var event=queued_event
	var force=queued_force
	queued_event=""
	queued_force=false
	_request_reply(event,force)

func _request_reply(event:String,force:bool=false):
	if not enabled or game==null or game.demo or game.practice or game.preview:return
	if pending_request or (cooldown>0.0 and not force):
		_queue_reply(event,force)
		return
	pending_request=true
	cooldown=4.2
	var recent=" | ".join(PackedStringArray(history))
	var prompt="Событие: %s\nРаунд: %d из %d. Фаза: %s. Здоровье Шихо: %.0f%%, Рокки: %.0f%%. Выносливость Шихо: %.0f%%, Рокки: %.0f%%. Доминирование Шихо: %.0f%%. Агрессия Шихо: %.0f%%. Последние реплики Шихо (не повторять): %s" % [event,game.round_id,game.max_rounds,game.phase,game.health[0],game.health[1],game.stamina[0],game.stamina[1],dominance*100.0,aggression*100.0,recent]
	var payload={"model":model,"messages":[{"role":"system","content":INSTRUCTIONS},{"role":"user","content":prompt}],"stream":false,"think":false,"format":"json","keep_alive":"10m","options":{"temperature":.94,"top_p":.91,"num_predict":96,"repeat_penalty":1.12}}
	var headers=PackedStringArray(["Content-Type: application/json"])
	var error=http.request(API_URL,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))
	if error!=OK:
		pending_request=false
		push_warning("Shiho local AI request could not start: %s"%error)
		_flush_queued_reply()

func _on_response(result:int,response_code:int,_headers:PackedStringArray,body:PackedByteArray):
	# A cancelled request from the previous match must not update the new match.
	if not pending_request:return
	pending_request=false
	if result!=HTTPRequest.RESULT_SUCCESS or response_code<200 or response_code>=300:
		push_warning("Shiho local AI request failed (HTTP %d). Check that Ollama is running and the model is installed."%response_code)
		_flush_queued_reply()
		return
	var parsed=JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		push_warning("Shiho local AI returned an invalid JSON response.")
		_flush_queued_reply()
		return
	var line=extract_reply(parsed).replace("\n"," ").strip_edges()
	if line.is_empty():
		_flush_queued_reply()
		return
	if line.length()>180:line=line.substr(0,180)
	history.append(line)
	if history.size()>4:history.pop_front()
	if game!=null and is_instance_valid(game.hud):
		var duration=clampf(3.8+line.length()*.045,4.0,9.0)
		game.hud.show_shiho_line(line,duration)
		_speak(line)
	_flush_queued_reply()

func _speak(line:String):
	if muted or paused or game==null or game.audio.muted or voice_id.is_empty() or DisplayServer.get_name()=="headless":return
	var volume=roundi(clampf(game.audio.voice_level,0.0,1.0)*100.0)
	DisplayServer.tts_speak(line,voice_id,volume,1.08,1.02,0,true)
