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
	var fixture={"output":[{"type":"message","content":[{"type":"output_text","text":"Наконец-то ты открылся, Рокки."}]}]}
	verify(ai.extract_reply(fixture)=="Наконец-то ты открылся, Рокки.","Responses API text is parsed")
	bout.phase="live"
	ai.reset()
	var dominance=ai.dominance
	var aggression=ai.aggression
	ai.on_her_hit(7.1,"body")
	verify(ai.dominance>dominance,"dominance rises after Shiho lands a hit")
	verify(ai.aggression>aggression,"aggression adapts after an exchange")
	verify(not ai.pending_request,"offline test does not send requests")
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
