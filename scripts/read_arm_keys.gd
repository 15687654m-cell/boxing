extends SceneTree
# Dump native keys in source frame order for the offline provenance check.
func _initialize():
	var bank:AnimationLibrary=load("res://assets/BoxingArms.res")
	for name in bank.get_animation_list():
		var a=bank.get_animation(name)
		var frames=[]
		for n in a.track_get_key_count(0):
			var row=[]
			for i in a.get_track_count():
				var p=a.track_get_key_value(i,n)
				row.append([p.x,p.y,p.z])
			frames.append(row)
		print("ARM_KEYS ",JSON.stringify([a.get_meta("source"),a.get_meta("sha256"),a.step,frames]))
	quit()
