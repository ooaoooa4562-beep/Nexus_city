extends Node3D
const Atlas = preload("res://world/atlas.gd")
const Batch = preload("res://world/batch.gd")
const WALL_TINT := ["edcfb9","c6dede","d5af91","9bb7c0","e3bc96","b3c9c3"]
const ACCENTS := ["50958e","c47750","63919b","bb775d"]
var blocks := {}
var queue: Array[Vector2i] = []
var focus := Vector2i(999,999)
var radius := 2
var surfaces := StandardMaterial3D.new()
var painted := StandardMaterial3D.new()
var environment := Environment.new()
var sun := DirectionalLight3D.new()
var rain := CPUParticles3D.new()
var hour := 8.2
var weather := 0
var climate_time := 0.0
var climate_step := 0.0
var room: Node3D
var interior := ""
var effects := true

func _ready() -> void:
	surfaces.vertex_color_use_as_albedo = true
	painted.vertex_color_use_as_albedo = true
	painted.albedo_texture = preload("res://assets/facade.png")
	painted.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("57849a")
	sky_mat.sky_horizon_color = Color("edc5ac")
	sky_mat.ground_horizon_color = Color("d7ad97")
	sky.sky_material = sky_mat
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c3cdd0")
	environment.fog_enabled = true
	environment.fog_density = 0.003
	var env := WorldEnvironment.new()
	env.environment = environment
	add_child(env)
	add_child(sun)
	sun.light_color = Color("ffdec2")
	sun.directional_shadow_max_distance = 70
	var ground := StaticBody3D.new()
	add_child(ground)
	box_shape(ground,Vector3(0,-.4,0),Vector3(1170,.8,1170))
	var floor_batch := Batch.new()
	floor_batch.box(Vector3(0,-.43,0),Vector3(1170,.8,1170),Color("475256"))
	floor_batch.install(self,surfaces)
	var hills := Batch.new()
	for i in 56:
		var a := TAU*i/56.0
		var p := Vector3(cos(a),0,sin(a))*(735+50*sin(i*17))
		hills.crown(p,115+35*cos(i),50+42*sin(i*5),Color("918e97"))
	hills.install(self,surfaces)
	configure_rain()
	update_climate(0)

func configure_rain() -> void:
	rain.amount = 160
	rain.lifetime = .65
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(9,2,9)
	rain.direction = Vector3(-.15,-1,0)
	rain.spread = 4
	rain.initial_velocity_min = 14
	rain.initial_velocity_max = 19
	rain.local_coords = false
	var drop := BoxMesh.new()
	drop.size = Vector3(.018,.28,.018)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("9eb9cb")
	drop.material = mat
	rain.mesh = drop
	rain.emitting = false
	add_child(rain)

func update_climate(dt: float) -> void:
	hour = fmod(hour+dt/45.0,24.0)
	climate_time += dt
	if climate_time >= 100:
		climate_time = 0
		weather = (weather+1)%3
	climate_step -= dt
	if climate_step > 0: return
	climate_step = .5
	var daylight := clampf(sin((hour-6)/24.0*TAU)*1.3,0,1)
	sun.rotation_degrees = Vector3(-18-daylight*42, hour*15,0)
	sun.light_energy = lerpf(.06,1.0,daylight)*(1 if weather==0 else .66)
	environment.ambient_light_energy = lerpf(.42,.95,daylight)
	var sky_mat: ProceduralSkyMaterial = environment.sky.sky_material
	sky_mat.sky_top_color = Color("17283e").lerp(Color("6197ad") if weather==0 else Color("80919b"),daylight)
	environment.fog_light_color = Color("25344d").lerp(Color("e5c1a6") if weather==0 else Color("9caab1"),daylight)
	sky_mat.sky_horizon_color = environment.fog_light_color
	sky_mat.ground_horizon_color = environment.fog_light_color
	environment.fog_density = [.003,.010,.008][weather]
	rain.emitting = weather==2 and interior.is_empty() and effects

static func box_shape(body: StaticBody3D, p: Vector3, size3: Vector3) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size3
	col.shape = shape
	col.position = p
	body.add_child(col)

func stream(p: Vector3, immediate := false) -> void:
	if not interior.is_empty(): return
	rain.position = p + Vector3.UP*6
	var next := Atlas.cell(p)
	if next != focus:
		focus = next
		queue.clear()
		for key: Vector2i in blocks.keys():
			if absi(key.x-focus.x)>radius or absi(key.y-focus.y)>radius:
				blocks[key].queue_free()
				blocks.erase(key)
		for x in range(-radius,radius+1):
			for z in range(-radius,radius+1):
				var id := focus+Vector2i(x,z)
				if absi(id.x*2+1)>=Atlas.EDGE*2 or absi(id.y*2+1)>=Atlas.EDGE*2: continue
				if not blocks.has(id): queue.append(id)
		queue.sort_custom(func(a: Vector2i,b: Vector2i)->bool: return a.distance_squared_to(focus)<b.distance_squared_to(focus))
	for i in (queue.size() if immediate else mini(2,queue.size())):
		var id: Vector2i = queue.pop_front()
		blocks[id] = make_block(id)

func make_block(id: Vector2i) -> Node3D:
	var block := StaticBody3D.new()
	block.position = Vector3(id.x*Atlas.BLOCK,0,id.y*Atlas.BLOCK)
	add_child(block)
	var detail := Batch.new()
	var walls := Batch.new()
	var far := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = (id.x+17)*7717+(id.y+22)*391
	var accent := Color(ACCENTS[int(id.x>=0)+2*int(id.y<0)])
	detail.box(Vector3(36,.055,36),Vector3(58,.11,58),Color("c2b9a6"))
	for i in 6:
		var pos := i*12+6.0
		detail.box(Vector3(pos,.019,0),Vector3(4,.02,.11),Color("e0b77b"))
		detail.box(Vector3(0,.019,pos),Vector3(.11,.02,4),Color("e0b77b"))
	for i in 7:
		detail.box(Vector3(-4.5+i*1.5,.022,8.2),Vector3(.7,.015,2),Color("d5cdb9"))
		detail.box(Vector3(8.2,.022,-4.5+i*1.5),Vector3(2,.015,.7),Color("d5cdb9"))
	var place := ""
	for key in Atlas.PLACES:
		if Atlas.PLACES[key][0] == id: place = key
	for lot in 4:
		var x: float = [24,50,24,50][lot]
		var z: float = [26,26,50,50][lot]
		var w := rng.randf_range(15,21)
		var d := rng.randf_range(15,22)
		var h := rng.randf_range(7,18)
		if id.x>=0 and id.y<0: h += rng.randf_range(4,31)
		var named := not place.is_empty() and lot==0
		if named:
			x = 28
			z = 24
			w = 24
			d = 20
			h = 9.5
		var tint := Color(WALL_TINT[rng.randi()%WALL_TINT.size()])
		var center := Vector3(x,h*.5,z)
		var dim := Vector3(w,h,d)
		walls.box(center,dim,tint,true)
		far.box(center,dim,tint.darkened(.18))
		box_shape(block,center,dim)
		var occ := OccluderInstance3D.new()
		var shape := BoxOccluder3D.new()
		shape.size = dim*.94
		occ.occluder = shape
		occ.position = center
		block.add_child(occ)
		detail.box(Vector3(x,h+.16,z),Vector3(w+.7,.32,d+.7),accent)
		detail.box(Vector3(x,h+1.1,z),Vector3(w*.53,1.9,d*.58),tint.darkened(.14))
		detail.box(Vector3(x,2.9,z-d*.5-.4),Vector3(w*.95,.24,1.3),accent)
		if named:
			detail.box(Vector3(30,1.25,13.93),Vector3(2.15,2.5,.18),Color("244755"))
			sign_text(block,Atlas.PLACES[place][2],Vector3(28,4.6,13.86),.042)
			detail.box(Vector3(28,4.6,13.97),Vector3(21,2.0,.16),Color("264750"))
			if place=="mast" or place=="radio":
				for tier in 5:
					detail.box(Vector3(x,h+2.0+tier*2,z),Vector3(.5,2,.5),Color("b35745") if tier%2==0 else Color("e7d6bd"))
				detail.box(Vector3(x,h+10,z),Vector3(3,.15,.2),Color("e9c7a1"))
	for tree_pos in [Vector3(10,0,18),Vector3(62,0,52),Vector3(42,0,63)]:
		detail.box(tree_pos+Vector3.UP*1.6,Vector3(.36,3.2,.36),Color("886f59"))
		detail.crown(tree_pos+Vector3.UP*2.2,2.3,3.8,Color("608b77"))
		detail.crown(tree_pos+Vector3.UP*3.6,1.75,2.9,Color("78a28b"))
	detail.box(Vector3(9,2.9,9),Vector3(.17,5.8,.17),Color("576568"))
	detail.box(Vector3(8.15,5.72,9),Vector3(1.9,.22,.42),Color("efe0b5"))
	var near_geo := walls.install(block,painted)
	near_geo.visibility_range_end = 132
	var distant := far.install(block,surfaces)
	distant.visibility_range_begin = 132
	var trim := detail.install(block,surfaces)
	trim.visibility_range_end = 170
	return block

func sign_text(parent: Node3D, value: String, p: Vector3, scale3: float) -> void:
	var label := Label3D.new()
	label.text = value
	label.position = p
	label.rotation.y = PI
	label.font_size = 30
	label.pixel_size = scale3
	label.outline_size = 0
	label.modulate = Color("ffdc9d")
	label.visibility_range_end = 90
	parent.add_child(label)

func open_room(place: String) -> Vector3:
	interior = place
	room = StaticBody3D.new()
	room.position = Vector3(1800,4,0)
	add_child(room)
	var art := Batch.new()
	var accent := Color(ACCENTS[Atlas.PLACES.keys().find(place)%4])
	for pair in [[Vector3(0,-.15,0),Vector3(14,.3,16)],[Vector3(0,2,-8),Vector3(14,4,.3)],[Vector3(0,2,8),Vector3(14,4,.3)],[Vector3(-7,2,0),Vector3(.3,4,16)],[Vector3(7,2,0),Vector3(.3,4,16)]]:
		art.box(pair[0],pair[1],Color("cfbba0") if pair[0].y < 0 else Color("708b88"))
		box_shape(room,pair[0],pair[1])
	art.box(Vector3(0,.7,-4),Vector3(8,1.4,1.5),accent)
	box_shape(room,Vector3(0,.7,-4),Vector3(8,1.4,1.5))
	art.box(Vector3(0,2.6,7.72),Vector3(9,1.35,.15),Color("294a51"))
	sign_text(room,Atlas.PLACES[place][2],Vector3(0,2.6,7.6),.022)
	for i in 5:
		art.box(Vector3(i*2.0-4,2.2,-7.69),Vector3(1.7,1.5,.25),accent.lightened(i*.09))
		art.box(Vector3(-5.5,1,3-i*1.5),Vector3(1.6,2,1.1),Color("ad896d"))
	art.install(room,surfaces)
	for x in [-4,4]:
		var light := OmniLight3D.new()
		light.position = Vector3(x,3.4,0)
		light.omni_range = 12
		light.light_energy = .9
		room.add_child(light)
	rain.emitting = false
	return room.position+Vector3(0,.2,4.5)

func close_room() -> Vector3:
	var p := Atlas.door(interior)
	room.queue_free()
	room = null
	interior = ""
	return p
