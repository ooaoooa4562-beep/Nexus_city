extends RefCounted

# Bake many static objects into one draw surface. Mirrored cross products match
# Godot's clockwise front faces. Static surface colours use the Compatibility palette.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var indices := PackedInt32Array()

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, uv_size := Vector2.ONE) -> void:
	var i := vertices.size()
	vertices.append_array(PackedVector3Array([a,b,c,d]))
	var normal := (c-a).cross(b-a).normalized()
	var col := tint
	for j in 4:
		normals.append(normal)
		colors.append(col)
	uvs.append_array(PackedVector2Array([Vector2(0,uv_size.y),uv_size,Vector2(uv_size.x,0),Vector2.ZERO]))
	indices.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))

func box(p: Vector3, s: Vector3, tint: Color, facade := false) -> void:
	var lo := p - s*0.5
	var hi := p + s*0.5
	var a := Vector3(lo.x,lo.y,lo.z)
	var b := Vector3(hi.x,lo.y,lo.z)
	var c := Vector3(hi.x,lo.y,hi.z)
	var d := Vector3(lo.x,lo.y,hi.z)
	var rise := Vector3.UP*s.y
	var uvx := Vector2(maxf(1,roundf(s.x/5.5)),maxf(1,roundf(s.y/3.4))) if facade else Vector2.ONE
	var uvz := Vector2(maxf(1,roundf(s.z/5.5)),uvx.y) if facade else Vector2.ONE
	quad(a,b,b+rise,a+rise,tint,uvx)
	quad(b,c,c+rise,b+rise,tint,uvz)
	quad(c,d,d+rise,c+rise,tint,uvx)
	quad(d,a,a+rise,d+rise,tint,uvz)
	quad(a+rise,b+rise,c+rise,d+rise,tint)

func crown(p: Vector3, radius: float, h: float, tint: Color) -> void:
	var tip := p+Vector3.UP*h
	for i in 7:
		var a := p+Vector3(cos(i*TAU/7.0),0,sin(i*TAU/7.0))*radius
		var b := p+Vector3(cos((i+1)*TAU/7.0),0,sin((i+1)*TAU/7.0))*radius
		quad(a,b,tip,tip,tint)

func install(parent: Node3D, material: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material
	parent.add_child(item)
	return item


func ellipsoid(p: Vector3, radii: Vector3, tint: Color, slices := 8) -> void:
	for level in 4:
		var a := level*PI/4-PI*.5
		var b := (level+1)*PI/4-PI*.5
		for j in slices:
			var t := j*TAU/slices
			var u := (j+1)*TAU/slices
			var p0 := p+radii*Vector3(cos(t)*cos(a),sin(a),sin(t)*cos(a))
			var p1 := p+radii*Vector3(cos(u)*cos(a),sin(a),sin(u)*cos(a))
			var p2 := p+radii*Vector3(cos(u)*cos(b),sin(b),sin(u)*cos(b))
			var p3 := p+radii*Vector3(cos(t)*cos(b),sin(b),sin(t)*cos(b))
			quad(p0,p1,p2,p3,tint.lightened(.025*level))

func beam(a: Vector3, b: Vector3, width: float, tint: Color) -> void:
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.FORWARD if absf(axis.z)<.8 else Vector3.RIGHT).normalized()*width*.5
	var front := axis.cross(side).normalized()*width*.5
	var corners := [side+front,-side+front,-side-front,side-front]
	for i in 4:
		var j := (i+1)%4
		quad(a+corners[j],a+corners[i],b+corners[i],b+corners[j],tint)
