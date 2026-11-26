extends RefCounted
# The GLB contains linear per-vertex pigments. Compatibility renders vertex
# colour in sRGB, so convert in the fragment stage for this renderer.
const PIGMENT := preload("res://actors/pigment.gdshader")
static var paint: ShaderMaterial
static var disks := {}

static func dress(rig: Node3D) -> void:
	if not paint:
		paint=ShaderMaterial.new()
		paint.shader=PIGMENT
	for surface in rig.find_children("*","MeshInstance3D",true,false):
		surface.material_override=paint

static func contact(parent: Node3D, wide: float, long: float) -> MeshInstance3D:
	if not disks.has(wide):
		var disk:=CylinderMesh.new()
		disk.top_radius=1
		disk.bottom_radius=1
		disk.height=.008
		disk.radial_segments=18
		disk.rings=0
		var mat:=StandardMaterial3D.new()
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color=Color(.075,.11,.13,.38)
		disk.material=mat
		disks[wide]=disk
	var instance:=MeshInstance3D.new()
	instance.mesh=disks[wide]
	instance.scale=Vector3(wide,1,long)
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.position.y=.10
	parent.add_child(instance)
	return instance
