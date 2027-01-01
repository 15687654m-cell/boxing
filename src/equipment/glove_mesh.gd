extends RefCounted
## Reflect the shell at load time. The Compatibility renderer shades the
## negative-scale hand as a back face with a two-sided leather material.
## Keep UV islands (including the independent FBX mask) and the original
## resource intact. Both hand nodes use proper rotations afterwards.
static func right_hand(source: Mesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			points[i].x *= -1.
			normals[i].x *= -1.
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		if arrays[Mesh.ARRAY_TANGENT] != null:
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			for i in range(0,tangents.size(),4):
				tangents[i] *= -1.
				tangents[i+3] *= -1.
			arrays[Mesh.ARRAY_TANGENT] = tangents
		var order := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			order = arrays[Mesh.ARRAY_INDEX]
		else:
			order.resize(points.size())
			for i in points.size():order[i] = i
		for i in range(0,order.size(),3):
			var second := order[i+1]
			order[i+1] = order[i+2]
			order[i+2] = second
		arrays[Mesh.ARRAY_INDEX] = order
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(surface,source.surface_get_material(surface))
	return result
