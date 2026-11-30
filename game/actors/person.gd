extends CharacterBody3D
const Finish = preload("res://actors/finish.gd")
const Atlas = preload("res://world/atlas.gd")
const SKINS = [preload("res://assets/courier.glb"),preload("res://assets/resident.glb"),preload("res://assets/worker.glb"),preload("res://assets/officer.glb")]
const READER = preload("res://assets/reader.glb")
const RAILWORKER = preload("res://assets/railworker.glb")
var fall_left := 0.0
var fall_tilt := 0.0
var slide := Vector3.ZERO
var idle_phase := 0.0
var head: Node3D
static var feature_meshes := {}
var eyes: Array[Node3D] = []
var mouth: Node3D
var brows: Array[Node3D] = []
var expression := 0.0
var talk_time := 0.0
var blink_clock := 0.0
var rig: Node3D
var limbs: Array[Node3D] = []
var pace := 0.0
var stagger := 0.0
var fright := 0.0
var gait := 1.0
var waypoint := 0
var circuit := PackedVector3Array()
var wait_time := 0.0
var role := 0

func setup(kind: int, p: Vector3) -> void:
	role = clampi(kind,0,SKINS.size()-1)
	position = p
	var model: PackedScene = SKINS[role]
	if posmod(floori(p.x)+floori(p.z),2)==1:
		if role==1: model=READER
		if role==2: model=RAILWORKER
	rig = model.instantiate()
	if role!=0: add_to_group("pedestrians")
	var variation := fmod(absf(p.x*1.73+p.z*.91),1.0)
	if role!=0:
		rig.scale=Vector3(.94+variation*.12,.95+variation*.10,.94+variation*.12)
	add_child(rig)
	Finish.dress(rig)
	head = rig.find_child("Head",true,false)
	build_face()
	Finish.contact(self,.42,.34)
	for key in ["ArmL","ArmR","LegL","LegR"]:
		limbs.append(rig.find_child(key,true,false))
	var shape := CapsuleShape3D.new()
	shape.radius = .30
	shape.height = 1.69
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = .85
	add_child(col)
	floor_snap_length = .22
	var cell := Atlas.cell(p)
	var base := Vector3(cell.x*Atlas.BLOCK,0,cell.y*Atlas.BLOCK)
	for offset in [Vector3(9,0,10),Vector3(63,0,10),Vector3(63,0,63),Vector3(9,0,63)]:
		circuit.append(base+offset)
	waypoint = 0
	for i in circuit.size():
		if p.distance_squared_to(circuit[i])<p.distance_squared_to(circuit[waypoint]): waypoint=i
	gait = 1.0+fmod(absf(p.x+p.z),4)*.11

func walk(direction: Vector3, speed: float, dt: float, turn := true) -> void:
	var movement := direction.limit_length(1)*speed
	velocity.x = move_toward(velocity.x,movement.x,dt*25)
	velocity.z = move_toward(velocity.z,movement.z,dt*25)
	velocity.y = maxf(-24,velocity.y-20*dt)
	move_and_slide()
	if turn and direction.length_squared()>.01:
		rotation.y = lerp_angle(rotation.y,atan2(-direction.x,-direction.z),minf(1,dt*11))
	var moving := Vector2(velocity.x,velocity.z).length()
	pace += dt*(3+moving*2)
	for i in limbs.size():
		if is_instance_valid(limbs[i]):
			limbs[i].rotation.z=sin(idle_phase*3)*.18-.33 if i==1 and talk_time>0 else 0.0
			var swing: float = sin(pace)*minf(.70,moving*.16)*[1,-1,-1,1][i]
			limbs[i].rotation.x = lerpf(limbs[i].rotation.x,swing,minf(1.0,dt*12.0))
	idle_phase += dt
	animate_face(dt)
	rig.position.y = absf(cos(pace))*minf(.036,moving*.008) + sin(idle_phase*2.1)*.004
	if is_instance_valid(head):
		head.rotation.x=sin(idle_phase*5.6)*.06 if talk_time>0 else sin(pace)*minf(.03,moving*.004)
		head.rotation.y = lerpf(head.rotation.y,sin(idle_phase*.8)*.16 if moving<.2 else 0.0,minf(1.0,dt*3.0))
	rig.rotation.z = move_toward(rig.rotation.z,-.48 if stagger>0 else 0.0,dt*3)

func knock_down(direction: Vector3, speed: float) -> bool:
	if fall_left>0 or speed<4: return false
	fall_left=2.6
	stagger=fall_left
	fright=6.0
	talk_time=0
	wait_time=0
	slide=direction.slide(Vector3.UP).normalized()*clampf(speed*.48,2.3,8.5)
	rotation.y=atan2(-slide.x,-slide.z)
	return true

func recover_from_impact(dt: float) -> void:
	fall_left=maxf(0.0,fall_left-dt)
	slide=slide.move_toward(Vector3.ZERO,dt*6.0)
	velocity=Vector3(slide.x,maxf(-20,velocity.y-dt*20),slide.z)
	move_and_slide()
	fall_tilt=move_toward(fall_tilt,1.43 if fall_left>.75 else 0.0,dt*(5.1 if fall_left>.75 else 2.5))
	rig.rotation.x=-fall_tilt
	rig.position.y=sin(fall_tilt)*.20
	for i in limbs.size():
		limbs[i].rotation.x=fall_tilt*([-.62,-.83,.28,-.22][i])
	animate_face(dt)

func ai(target: Vector3, wanted: bool, dt: float) -> void:
	stagger = maxf(0,stagger-dt)
	fright = maxf(0,fright-dt)
	wait_time -= dt
	if fall_left>0.0 or fall_tilt>0.0:
		recover_from_impact(dt)
		return
	if stagger>0 or wait_time>0:
		walk(Vector3.ZERO,0,dt)
		return
	if circuit.is_empty():
		walk(Vector3.ZERO,0.0,dt)
		return
	waypoint = posmod(waypoint,circuit.size())
	var dest := circuit[waypoint]
	var speed := gait
	if role==3 and wanted:
		var route := Atlas.route(Vector2(position.x,position.z),Vector2(target.x,target.z))
		dest = target
		if position.distance_to(target)>20:
			for i in range(1,route.size()):
				var v := Vector3(route[i].x,position.y,route[i].y)
				if v.distance_to(position)>3:
					dest = v
					break
		speed = 4.8
	elif fright>0:
		dest = position+(position-target).normalized()*9
		speed = 4.1
	elif Vector2(dest.x-position.x,dest.z-position.z).length()<1.5:
		waypoint = (waypoint+1)%circuit.size()
		wait_time = 2.4 if role==2 else .2
	var heading := dest-position
	heading.y = 0
	walk(heading.normalized(),speed,dt)

# Small facial meshes keep the existing mobile-compatible character assets.
func facial_part(parent: Node3D, p: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if not feature_meshes.has(tint):
		var mesh := SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 6
		mesh.radius = .5
		mesh.height = 1.0
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = .72
		mesh.material = mat
		feature_meshes[tint]=mesh
	node.mesh=feature_meshes[tint]
	node.visibility_range_end=16
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = p
	node.scale = dimensions
	parent.add_child(node)
	return node

func build_face() -> void:
	var skin := Color(["bb795d","825646","dfb094","b98165"][role])
	var face_root := Node3D.new()
	head.add_child(face_root)
	face_root.position.y=-1.43
	for side in [-1.0,1.0]:
		var eye := Node3D.new()
		eye.position = Vector3(side*.055,1.565,-.126)
		face_root.add_child(eye)
		facial_part(eye,Vector3.ZERO,Vector3(.039,.021,.016),Color("dedbd4"))
		facial_part(eye,Vector3(0,0,-.008),Vector3(.015,.017,.008),Color("59473a"))
		facial_part(eye,Vector3(0,0,-.012),Vector3(.007,.010,.004),Color("202126"))
		eyes.append(eye)
		brows.append(facial_part(face_root,Vector3(side*.055,1.591,-.126),Vector3(.044,.008,.013),Color("493631")))
		facial_part(face_root,Vector3(side*.135,1.545,.005),Vector3(.037,.067,.039),skin)
	facial_part(face_root,Vector3(0,1.537,-.132),Vector3(.027,.058,.038),skin)
	facial_part(face_root,Vector3(0,1.516,-.151),Vector3(.035,.022,.027),skin)
	for side in [-1.0,1.0]:
		facial_part(face_root,Vector3(side*.022,1.516,-.137),Vector3(.019,.018,.023),skin)
		facial_part(face_root,Vector3(side*.085,1.532,-.106),Vector3(.065,.045,.035),skin)
		facial_part(face_root,Vector3(side*.135,1.545,-.012),Vector3(.016,.035,.017),skin.darkened(.22))
	mouth = facial_part(face_root,Vector3(0,1.493,-.125),Vector3(.052,.012,.015),skin.darkened(.48))
	blink_clock = 2.0 + fmod(absf(position.x+position.z),3.0)

func animate_face(dt: float) -> void:
	blink_clock -= dt
	if blink_clock < -.16:
		blink_clock = 3.0 + sin(idle_phase)*.8
	var blink := 1.0
	if blink_clock < 0.0:
		blink = maxf(.06,absf(blink_clock+.08)/.08)
	for eye in eyes:
		eye.scale.y = blink
	talk_time = maxf(0.0,talk_time-dt)
	var target_expression := 1.0 if fright>0.0 else (-1.0 if stagger>0.0 else (.35 if talk_time>0.0 else 0.0))
	expression = lerpf(expression,target_expression,minf(1.0,dt*6.0))
	for i in brows.size():
		brows[i].position.y = 1.591+expression*.012
		brows[i].rotation.z = expression*.24*(1.0 if i==0 else -1.0)
	for eye in eyes:
		eye.scale.y *= clampf(1.0+expression*.18,.7,1.2)
	if is_instance_valid(mouth):
		var opening := .012+maxf(expression,0.0)*.008
		if talk_time>0.0:
			opening += absf(sin(idle_phase*17.0)*cos(idle_phase*7.0))*.025
		mouth.scale.y = lerpf(mouth.scale.y,opening,minf(1.0,dt*18.0))
