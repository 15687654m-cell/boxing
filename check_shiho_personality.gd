extends SceneTree
## Regression checks for dynamic Shiho dialogue, voice setup and reply parsing.
var errors := 0

func verify(ok:bool,label:String)->void:
	if not ok:
		printerr("FAIL: ",label)
		errors+=1

func _initialize()->void:
	run.call_deferred()

func run()->void:
	var bout=load("res://Match.tscn").instantiate()
	root.add_child(bout)
	await process_frame
	var ai=bout.shiho_ai
	verify(ai!=null and ai is Node,"Shiho agent is installed as a node")
	if ai==null:
		bout.queue_free()
		quit(1)
		return
	ai.enabled=false
	var fixture={"message":{"role":"assistant","thinking":"Хорошо, мне нужно придумать ответ.","content":"{\\\"line\\\":\\\"Наконец-то ты открылся, Рокки!\\\"}"}}
	verify(ai.extract_reply(fixture)=="Наконец-то ты открылся, Рокки!","only the structured final line is parsed; thinking is ignored")
	verify(ai.extract_reply({"message":{"content":"Хорошо, мне нужно создать новую реплику."}}).is_empty(),"unstructured reasoning text is never shown")
	verify(ai.extract_reply({"message":{"content":"{\\\"line\\\":\\\"Сначала проверю, что сказать.\\\"}"}}).is_empty(),"reasoning inside a structured field is rejected")
	verify(ai.extract_reply({"message":{"content":42}}).is_empty(),"non-text Ollama content is rejected")
	ai._queue_reply("Шихо попала по Рокки.",false)
	ai._queue_reply("Рокки заблокировал удар.",false)
	verify(ai.queued_event=="Рокки заблокировал удар." and not ai.queued_force,"newer routine event replaces stale queued event")
	ai._queue_reply("Бой завершён: Шихо победила.",true)
	ai._queue_reply("Шихо уклонилась.",false)
	verify(ai.queued_event=="Бой завершён: Шихо победила." and ai.queued_force,"forced result event cannot be replaced by routine event")
	ai.reset()
	bout.phase="rest"
	ai._queue_reply("Устаревшая реплика из прошлого раунда.",false)
	ai._flush_queued_reply()
	verify(ai.queued_event.is_empty() and not ai.pending_request,"stale dialogue is discarded outside the live round")
	ai.reset()
	verify(ai.queued_event.is_empty() and not ai.queued_force,"queued dialogue is cleared between matches")
	verify(ai.model=="qwen3:4b","free local Qwen model is selected by default")
	verify(ai.API_URL.begins_with("http://127.0.0.1"),"AI endpoint stays on the local machine")
	bout.phase="live"
	ai.reset()
	var dominance=ai.dominance
	var aggression=ai.aggression
	ai.on_her_hit(7.1,"body")
	verify(ai.dominance>dominance,"dominance rises after Shiho lands a hit")
	verify(ai.aggression>aggression,"aggression adapts after an exchange")
	verify(not ai.pending_request,"disabled test does not send requests")
	ai.reset()
	dominance=ai.dominance
	aggression=ai.aggression
	ai.on_her_hurt(7.0,"body")
	verify(ai.dominance<dominance,"dominance falls when Shiho is hit")
	verify(ai.aggression>aggression,"aggression rises when Shiho is hit")
	ai.reset()
	ai.on_rocky_falls()
	verify(ai.dominance>.7,"dominance rises after Rocky is knocked down")
	ai.reset()
	ai.on_shiho_falls()
	verify(ai.dominance<.4,"dominance falls after Shiho is knocked down")
	ai.reset()
	verify(ai.history.is_empty(),"recent generated lines are cleared between matches")
	bout.queue_free()
	await process_frame
	print("SHIHO AI CHECKS — ",errors," errors")
	quit(1 if errors else 0)
