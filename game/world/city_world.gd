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
var painted := ShaderMaterial.new()
var water := ShaderMaterial.new()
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
var aircraft: Array[Node3D] = []
var flight_time := 0.0
var rail_path := Curve3D.new()
var rail_train: Node3D
var rail_distance := 0.0
var rail_manual := false
var rail_speed := 16.0
var rail_power := 0.0
var rail_reverse := false
var rail_stop := 0.0
var rail_door_open := 0.0
var rail_station_index := 0
var rail_stations: Array[float] = []
var signal_clock := 0.0
var signal_materials: Array[StandardMaterial3D] = []

func _ready() -> void:
	surfaces.vertex_color_use_as_albedo = true
	painted.shader=preload("res://world/facade.gdshader")
	painted.set_shader_parameter("facade",preload("res://assets/facade.png"))
	water.shader=preload("res://world/water.gdshader")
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
	environment.fog_sky_affect = .22
	environment.fog_density = 0.003
	var env := WorldEnvironment.new()
	env.environment = environment
	add_child(env)
	add_child(sun)
	sun.light_color = Color("ffdec2")
	sun.directional_shadow_max_distance = 70
	var ground := StaticBody3D.new()
	add_child(ground)
	var floor_batch := Batch.new()
	for segment in [Vector2(-505,160),Vector2(109,952)]:
		box_shape(ground,Vector3(segment.x,-.4,0),Vector3(segment.y,.8,1170))
		floor_batch.box(Vector3(segment.x,-.43,0),Vector3(segment.y,.8,1170),Color("475256"))
	box_shape(ground,Vector3(-396,-3.4,0),Vector3(58,.8,1170))
	floor_batch.box(Vector3(-396,-3.43,0),Vector3(58,.8,1170),Color("465e65"))
	floor_batch.install(self,surfaces)
	add_skyline()
	build_coast()
	create_aircraft()
	build_railway()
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
	update_signals(dt)
	update_aircraft(dt)
	update_train(dt)
	hour = fmod(hour+dt/45.0,24.0)
	climate_time += dt
	if climate_time >= 100:
		climate_time = 0
		weather = (weather+1)%3
	climate_step -= dt
	if climate_step > 0: return
	climate_step = .5
	var daylight := clampf(sin((hour-6)/24.0*TAU)*1.3,0,1)
	painted.set_shader_parameter("night",1-daylight)
	water.set_shader_parameter("night",1-daylight)
	sun.rotation_degrees = Vector3(-18-daylight*42, hour*15,0)
	sun.light_energy = lerpf(.06,.77,daylight)*(1 if weather==0 else .66)
	environment.ambient_light_energy = lerpf(.42,.81,daylight)
	var sky_mat: ProceduralSkyMaterial = environment.sky.sky_material
	sky_mat.sky_curve=.14
	sky_mat.sky_top_color = Color("17283e").lerp(Color("519fc9") if weather==0 else Color("80919b"),daylight)
	environment.fog_light_color = Color("25344d").lerp(Color("d3d6cd") if weather==0 else Color("9caab1"),daylight)
	sky_mat.sky_horizon_color = environment.fog_light_color
	sky_mat.ground_horizon_color = environment.fog_light_color
	sky_mat.energy_multiplier=1.12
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
	if id==Vector2i(-1,-1):
		preload("res://world/square.gd").build(self,block,detail)
		return block
	if id.x== -6:
		build_river_block(block,detail,id)
		return block
	if biome(id)=="beach": return block
	if id in [Vector2i(2,2),Vector2i(3,2),Vector2i(-2,3)]:
		build_green_space(block,detail,id)
		return block
	add_signals(block,id)
	var walls := Batch.new()
	var far := Batch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = (id.x+17)*7717+(id.y+22)*391
	var accent := Color(ACCENTS[int(id.x>=0)+2*int(id.y<0)])
	detail.box(Vector3(36,.055,36),Vector3(58,.11,58),Color("c2b9a6"))
	for slab in 12:
		var t:=7.0+slab*5
		detail.box(Vector3(t,.113,9),Vector3(.042,.006,4),Color("aaac9e"))
		detail.box(Vector3(9,.113,t),Vector3(4,.006,.042),Color("aaac9e"))
	detail.box(Vector3(36,.06,7.03),Vector3(58,.13,.23),Color("d8d2bc"))
	detail.box(Vector3(7.03,.06,36),Vector3(.23,.13,58),Color("d8d2bc"))
	for i in 6:
		var pos := i*12+6.0
		detail.box(Vector3(pos,.019,0),Vector3(4,.02,.11),Color("e0b77b"))
		detail.box(Vector3(0,.019,pos),Vector3(.11,.02,4),Color("e0b77b"))
	for i in 7:
		detail.box(Vector3(-4.5+i*1.5,.022,8.2),Vector3(.7,.015,2),Color("d5cdb9"))
		detail.box(Vector3(8.2,.022,-4.5+i*1.5),Vector3(2,.015,.7),Color("d5cdb9"))
	if id.x in [3,4,5] and id.y in [-7,-6]:
		build_airport(block,detail,id)
		detail.install(block,surfaces)
		return block
	var place := ""
	for key in Atlas.PLACES:
		if Atlas.PLACES[key][0] == id: place = key
	if place.is_empty() and biome(id) != "urban" and not (id.x in [-5,-4] and id.y in [3,4]):
		build_landscape(block, detail, id, rng)
		detail.install(block,surfaces)
		return block
	if id.x in [-5,-4] and id.y in [3,4]:
		build_harbor(block,detail,id)
		detail.install(block,surfaces)
		return block
	for lot in 4:
		var x: float = [24,50,24,50][lot]
		var z: float = [26,26,50,50][lot]
		var w := rng.randf_range(15,21)
		var d := rng.randf_range(15,22)
		var h := rng.randf_range(7,18)
		if id.x>=0 and id.y<0:
			var extra := rng.randf_range(4,31)
			if id.x<=2 and id.y>=-3: h+=extra
			else: h*=.65
		if id.y>=1 or id.x<0:
			h=3.5+float(lot%2)*2.0
			w*=.78
			d*=.78
		var named := not place.is_empty() and lot==0
		if id==Vector2i(0,-1) and lot==2: h=48
		if id==Vector2i(-1,0) and lot==3: h=32
		if named:
			x = 28
			z = 24
			w = 24
			d = 20
			h = 9.5
		var tint := Color(WALL_TINT[rng.randi()%WALL_TINT.size()])
		detail.quad(Vector3(x-w*.5,.12,z-d*.5),Vector3(x+w*.5,.12,z-d*.5),Vector3(x+w*.5+2,.12,z+d*.5+1.6),Vector3(x-w*.5+2,.12,z+d*.5+1.6),Color("aaab9b"))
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
		if not named and id.x in [-2,-1,0] and lot%2==1:
			# Belt courses, pilasters and a metal mansard along the old boulevards.
			for level in range(1,ceili(h/3.4)):
				detail.box(Vector3(x,level*3.4,z),Vector3(w+.24,.18,d+.24),Color("decbb4"))
			for edge in [-1,1]:
				detail.box(Vector3(x+edge*(w*.5-.24),h*.5,z-d*.5),Vector3(.62,h,.36),Color("dfc9ac"))
			detail.box(Vector3(x,h+.67,z),Vector3(w*.88,1.12,d*.85),Color("568177"))
		if named:
			detail.box(Vector3(30,1.25,13.93),Vector3(2.15,2.5,.18),Color("244755"))
			sign_text(block,Atlas.PLACES[place][2],Vector3(28,4.6,13.86),.042)
			detail.box(Vector3(28,4.6,13.97),Vector3(21,2.0,.16),Color("264750"))
			storefront(detail,x,14.0,accent)
			if place=="mast" or place=="radio":
				antenna(detail,Vector3(x,h+2,z),1.0 if place=="radio" else 1.6)
		else:
			var address := Atlas.building_id(id,lot)
			var entry := Vector3(x,0,z-d*.5-1.0)
			var entrances: Dictionary = block.get_meta("building_entrances", {})
			entrances[address]=entry+block.position
			block.set_meta("building_entrances",entrances)
			detail.box(entry+Vector3(0,1.15,.91),Vector3(1.55,2.3,.16),Color("324e55"))
		if not named and (h>22 or (lot==2 and id==Vector2i.ZERO)):
			var peak := 7.0 + h*.16
			var roof := Vector3(x,h+peak*.5,z)
			walls.box(roof,Vector3(w*.62,peak,d*.7),tint,true)
			far.box(roof,Vector3(w*.62,peak,d*.7),tint)
			box_shape(block,roof,Vector3(w*.62,peak,d*.7))
			detail.box(roof+Vector3.UP*peak*.5,Vector3(w*.65,.5,d*.73),accent)
			for rib in [-1,0,1]:
				detail.box(Vector3(x+rib*w*.3,h*.52,z-d*.5-.10),Vector3(.46,h*1.04,.30),tint.lightened(.25))
		elif not named and lot%2==0:
			storefront(detail,x,z-d*.5,accent)

	for tree_pos in [Vector3(10,0,18),Vector3(62,0,52),Vector3(42,0,63)]:
		detail.box(tree_pos+Vector3.UP*1.6,Vector3(.36,3.2,.36),Color("886f59"))
		box_shape(block,tree_pos+Vector3.UP*1.6,Vector3(.36,3.2,.36))
		detail.beam(tree_pos+Vector3.UP*1.6,tree_pos+Vector3(.9,3.45,.2),.22,Color("8f7358"))
		detail.ellipsoid(tree_pos+Vector3(.75,3.55,.1),Vector3(1.65,1.65,1.5),Color("74a376"))
		detail.ellipsoid(tree_pos+Vector3(-.65,3.75,0),Vector3(1.65,2,1.7),Color("629a7e"))
		detail.ellipsoid(tree_pos+Vector3(.02,4.65,-.1),Vector3(1.5,1.46,1.4),Color("87ab7b"))
	for seat in [Vector3(16,0,10.2),Vector3(57,0,61)]:
		box_shape(block,seat+Vector3.UP*.45,Vector3(2.15,.9,.60))
		detail.box(seat+Vector3.UP*.52,Vector3(2.15,.16,.60),Color("ac7754"))
		detail.box(seat+Vector3(0,.90,.22),Vector3(2.15,.29,.13),Color("c48c62"))
		for dx in [-.78,.78]: detail.box(seat+Vector3(dx,.29,0),Vector3(.16,.56,.44),Color("546567"))
	box_shape(block,Vector3(34,.5,9.2),Vector3(.74,1.1,.74))
	metal_pole(block,Vector3(9,2.9,9),Vector3(.22,5.8,.22))
	detail.box(Vector3(34,.5,9.2),Vector3(.65,.96,.65),Color("628c83"))
	detail.box(Vector3(34,1.06,9.2),Vector3(.74,.15,.74),Color("324f55"))
	detail.box(Vector3(9,2.9,9),Vector3(.17,5.8,.17),Color("576568"))
	detail.box(Vector3(8.15,5.72,9),Vector3(1.9,.22,.42),Color("efe0b5"))
	var near_geo := walls.install(block,painted)
	near_geo.visibility_range_end = 135
	var distant := far.install(block,surfaces)
	distant.custom_aabb = near_geo.get_aabb()
	distant.visibility_range_begin = 135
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
	var accent := Color(ACCENTS[posmod(place.hash(),4)])
	for pair in [[Vector3(0,-.15,0),Vector3(14,.3,16)],[Vector3(0,2,-8),Vector3(14,4,.3)],[Vector3(0,2,8),Vector3(14,4,.3)],[Vector3(-7,2,0),Vector3(.3,4,16)],[Vector3(7,2,0),Vector3(.3,4,16)]]:
		art.box(pair[0],pair[1],Color("cfbba0") if pair[0].y < 0 else Color("708b88"))
		box_shape(room,pair[0],pair[1])
	art.box(Vector3(0,.7,-4),Vector3(8,1.4,1.5),accent)
	box_shape(room,Vector3(0,.7,-4),Vector3(8,1.4,1.5))
	art.quad(Vector3(-7,4.24,-8),Vector3(-7,4.24,8),Vector3(7,4.24,8),Vector3(7,4.24,-8),Color("d1ccba"))
	for z in [-4,0,4]:
		art.box(Vector3(0,4.04,z),Vector3(4,.09,.27),Color("fff0c9"))
	if place=="nightclub":
		build_nightclub(art)
	elif place=="school":
		add_school_audio()
		art.box(Vector3(0,2.3,-7.5),Vector3(6,1.6,.15),Color("355b48"))
		for x in [-4.0,0.0,4.0]:
			for z in [-1.0,1.2]:
				var p := Vector3(x,.75,z)
				art.box(p,Vector3(1.7,.12,.8),Color("b8996b"))
				box_shape(room,p,Vector3(1.7,.12,.8))
				art.box(p+Vector3(0,-.35,.85),Vector3(.8,.12,.7),Color("537986"))
	elif place=="dealer":
		for x in [-4.5,4.5]:
			art.box(Vector3(x,.15,0),Vector3(3,.3,4.5),Color("aeb9bf"))
			art.box(Vector3(x,.75,0),Vector3(1.8,.6,3.9),Color("436b89"))
			art.box(Vector3(x,1.25,.2),Vector3(1.5,.5,1.8),Color("294653"))
	elif place=="airport":
		for i in 4:
			art.box(Vector3(-4.5+i*3.0,.55,1),Vector3(2.3,.15,.7),Color("506b80"))
			art.box(Vector3(-4.5+i*3.0,.95,1.3),Vector3(2.3,.65,.15),Color("506b80"))
		sign_text(room,"DEPARTURES / CHECK-IN",Vector3(0,3,-7.6),.025)
	elif place in ["radio","mast","archive","press"]:
		for x in [-2.3,0,2.3]:
			art.box(Vector3(x,1.49,-4.2),Vector3(1.55,.14,.75),Color("374d53"))
			art.box(Vector3(x,1.97,-4.53),Vector3(1.15,.76,.11),Color("36535a"))
			art.box(Vector3(x,1.97,-4.45),Vector3(.98,.55,.03),Color("82bcb7"))
			for fader in 4:
				art.box(Vector3(x-.4+fader*.20,1.58,-4),Vector3(.08,.05,.20),Color("e9ba7e"))
	elif place in ["shop","clinic","garage","armory"]:
		for level in 3:
			art.box(Vector3(4.8,.66+level*.76,-5.6),Vector3(3.6,.13,1),accent)
			for item in 5:
				art.box(Vector3(3.5+item*.58,.94+level*.76,-5.6),Vector3(.34,.49,.45),[Color("e5bf8c"),Color("aa755e"),Color("8db1aa")][(item+level)%3])
	elif not Atlas.PLACES.has(place):
		var category := Atlas.room_name(place)
		for i in 3:
			var p := Vector3(-4.5+i*4.5,.45,1.0)
			art.box(p,Vector3(2.0,.9,1.2),Color("94745b"))
			box_shape(room,p,Vector3(2.0,.9,1.2))
			art.box(p+Vector3(0,.55,0),Vector3(1.8,.15,1.1),accent)
		if category=="Жилой дом":
			art.box(Vector3(4.5,.5,-5.5),Vector3(2.8,1.0,3.0),Color("c9b8a0"))
		else:
			for i in 4: art.box(Vector3(4.8,.5+i*.7,-6),Vector3(2.8,.15,.8),accent)
	else:
		for i in 4:
			art.box(Vector3(4.7,.62+i*.44,-5.6),Vector3(2.6-i*.21,1.05,.99),Color("b28a67"))
	art.box(Vector3(0,2.6,7.72),Vector3(9,1.35,.15),Color("294a51"))
	sign_text(room,Atlas.room_name(place),Vector3(0,2.6,7.6),.022)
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

func storefront(art: RefCounted, x: float, front: float, accent: Color) -> void:
	var glass := Color("46747e")
	for side in [-1,1]:
		var dx: float = x+side*5.7
		art.box(Vector3(dx,1.65,front-.13),Vector3(6.4,2.55,.22),Color("d4cbb4"))
		art.box(Vector3(dx,1.7,front-.26),Vector3(5.94,2.13,.09),glass)
		art.box(Vector3(dx,1.7,front-.32),Vector3(.13,2.12,.07),Color("cebda1"))
		for stripe in 7:
			var col := accent if stripe%2==0 else Color("e8d9b9")
			var p := Vector3(dx-2.82+stripe*.94,2.98,front-.77)
			art.box(p,Vector3(.94,.16,1.5),col)
			art.box(p+Vector3(0,-.14,-.67),Vector3(.94,.22,.13),col)

func antenna(art: RefCounted,p: Vector3,factor: float) -> void:
	for level in 5:
		var a:=1.65-level*.28
		var b:=a-.28
		var low:=level*2.6
		var high:=low+2.6
		var col:=Color("d97655") if level%2==0 else Color("e6d6b4")
		for s in [[-1,-1],[1,-1],[1,1],[-1,1]]:
			var start:=Vector3(s[0]*a,low,s[1]*a)
			art.beam(p+start*factor,p+Vector3(s[0]*b,high,s[1]*b)*factor,.16*factor,col)
			art.beam(p+start*factor,p+Vector3(-s[0]*b,high,s[1]*b)*factor,.07*factor,col)
	art.box(p+Vector3.UP*14.5*factor,Vector3(.11,3.4*factor,.11),Color("f6c688"))

func build_harbor(block: StaticBody3D, art: RefCounted, id: Vector2i) -> void:
	var basin:=Batch.new()
	basin.box(Vector3(36,.14,36),Vector3(47,.09,47),Color.WHITE)
	basin.install(block,water)
	# A continuous quay lip separates the pedestrian promenade from the basin.
	for rail in [[Vector3(36,.36,12),Vector3(48,.72,.42)],[Vector3(36,.36,60),Vector3(48,.72,.42)],[Vector3(12,.36,36),Vector3(.42,.72,48)],[Vector3(60,.36,36),Vector3(.42,.72,48)]]:
		art.box(rail[0],rail[1],Color("a5aaa1"))
		box_shape(block,rail[0],rail[1])
	for i in 3:
		var x:=22+i*9.0
		art.box(Vector3(x,.43,34),Vector3(1.5,.48,28),Color("9b7963"))
		var p:=Vector3(x+2.9,.37,32+i*4)
		art.ellipsoid(p,Vector3(1.42,.69,4.6),Color("375b6b"))
		art.ellipsoid(p+Vector3.UP*.42,Vector3(1.32,.38,4.12),Color("c9986f"))
		art.box(p+Vector3(0,.93,.4),Vector3(1.87,1.18,2.1),Color("dfd4b8"))
		art.box(p+Vector3(0,1.12,-.69),Vector3(1.42,.47,.09),Color("588695"))
	var p:=Vector3(54,0,13)
	for dx in [-1.9,1.9]:
		art.beam(p+Vector3(dx,0,0),p+Vector3(dx*.35,15,0),.48,Color("c78251"))
	art.beam(p+Vector3(0,15,0),p+Vector3(-14,14,0),.55,Color("d39559"))
	art.beam(p+Vector3(0,18,0),p+Vector3(-14,14,0),.16,Color("8b7761"))
	art.beam(p+Vector3(0,14,0),p+Vector3(0,18,0),.30,Color("cc8a57"))
	art.box(p+Vector3(-13.7,11.8,0),Vector3(.07,4.2,.07),Color("405b65"))
	if id==Vector2i(-4,3):
		art.box(Vector3(50,2.45,11.60),Vector3(7.3,1.15,.18),Color("31545b"))
		for x in [47.1,52.9]: art.box(Vector3(x,1.10,11.60),Vector3(.15,2.2,.15),Color("656f6b"))
		sign_text(block,"ПРИЛИВ   /   БАССЕЙН  7",Vector3(50,2.47,11.48),.016)

func add_skyline() -> void:
	# Each proxy covers four blocks and is visible beyond the detailed stream.
	for cx in range(-4,4):
		for cz in range(-4,4):
			var lod:=Batch.new()
			var parent:=Node3D.new()
			parent.position=Vector3(cx*144,0,cz*144)
			add_child(parent)
			for x in 2:
				for z in 2:
					var id:=Vector2i(cx*2+x,cz*2+z)
					if id.x==-6 or id in [Vector2i(-1,-1),Vector2i(2,2),Vector2i(3,2),Vector2i(-2,3)]: continue
					if id.x in [-5,-4] and id.y in [3,4]: continue
					if biome(id) != "urban":
						var named := false
						for key in Atlas.PLACES:
							if Atlas.PLACES[key][0] == id: named = true
						if not named: continue
					var r:=RandomNumberGenerator.new()
					r.seed=(id.x+17)*7717+(id.y+22)*391
					for lot in 4:
						var w:=r.randf_range(15,21)
						var d:=r.randf_range(15,22)
						var h:=r.randf_range(7,18)
						if id.x>=0 and id.y<0:
							var extra := r.randf_range(4,31)
							if id.x<=2 and id.y>=-3: h+=extra
							else: h*=.65
						if id.y>=1 or id.x<0: h=3.5+float(lot%2)*2.0
						var tint:=Color(WALL_TINT[r.randi()%WALL_TINT.size()])
						var px: float=24+(lot%2)*26+x*72
						var pz: float=26+(lot/2)*24+z*72
						lod.box(Vector3(px,h*.5,pz),Vector3(w,h,d),tint.darkened(.12))
			if not lod.vertices.is_empty():
				var mesh:=lod.install(parent,surfaces)
				mesh.visibility_range_begin=203
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func biome(id: Vector2i) -> String:
	if id.x >= 5 and id.y >= 1: return "beach"
	if id.x <= -6 and id.y >= 0: return "wetland"
	if id.y <= -6: return "forest"
	if id.y >= 6: return "farm"
	return "urban"

func build_landscape(parent: Node3D, art: RefCounted, id: Vector2i, rng: RandomNumberGenerator) -> void:
	var zone := biome(id)
	var tint := Color("738b51")
	match zone:
		"beach": tint = Color("dfc79b")
		"wetland": tint = Color("596d49")
		"forest": tint = Color("486b43")
		"farm": tint = Color("9a8255")
	art.box(Vector3(36,.13,36),Vector3(56,.06,56),tint)
	if zone == "farm":
		for i in 12:
			art.box(Vector3(13+i*4,.19,36),Vector3(1.6,.12,43),Color("718a42"))
		return
	if zone == "beach":
		for i in 3:
			var spot := Vector3(16,.22,18+i*14)
			art.box(spot,Vector3(2.2,.06,1.1),Color(["df7759","4d9fc4","f0d08b"][i]))
			art.box(spot+Vector3(2,1.3,0),Vector3(.09,2.6,.09),Color("e8dfce"))
			art.ellipsoid(spot+Vector3(2,2.6,0),Vector3(2.6,.45,2.6),Color(["e4a14d","5b9eb4","df7759"][i]))
			box_shape(parent as StaticBody3D,spot+Vector3(2,1.3,0),Vector3(.12,2.6,.12))
	if zone == "beach" or zone == "wetland":
		var pond := Batch.new()
		pond.box(Vector3(43,.19,40),Vector3(30,.05,38),Color.WHITE)
		pond.install(parent,water)
	for i in (18 if zone == "forest" else 7):
		var p := Vector3(rng.randf_range(13,zone_edge(zone)),.18,rng.randf_range(13,59))
		var h := rng.randf_range(3.2,6.0)
		art.box(p+Vector3.UP*h*.5,Vector3(.35,h,.35),Color("80684c"))
		box_shape(parent as StaticBody3D,p+Vector3.UP*h*.5,Vector3(.35,h,.35))
		if zone == "beach":
			for j in 5:
				var a := TAU*j/5.0
				art.beam(p+Vector3.UP*h,p+Vector3(cos(a)*2.4,h-.7,sin(a)*2.4),.38,Color("608c4b"))
		else:
			art.ellipsoid(p+Vector3.UP*h,Vector3(1.8,2.2,1.8),Color("527c49"))

func zone_edge(zone: String) -> float:
	return 24.0 if zone in ["beach","wetland"] else 59.0

func add_signals(block: Node3D,id: Vector2i) -> void:
	var housing := Batch.new()
	for axis in 2:
		var base := Vector3(6.4,0,-6.4) if axis==0 else Vector3(-6.4,0,6.4)
		metal_pole(block,base+Vector3.UP*2.0,Vector3(.22,4.0,.22))
		housing.box(base+Vector3.UP*2.0,Vector3(.18,4.0,.18),Color("566168"))
		housing.box(base+Vector3.UP*3.8,Vector3(.46,1.12,.46),Color("20272b"))
		for lamp in 3:
			var node := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius=.14
			mesh.height=.28
			mesh.radial_segments=8
			mesh.rings=4
			node.mesh=mesh
			node.position=base+Vector3.UP*(4.14-lamp*.34)+(Vector3(-.25,0,0) if axis==0 else Vector3(0,0,-.25))
			var mat := StandardMaterial3D.new()
			node.material_override=mat
			node.set_meta("axis",axis)
			node.set_meta("lamp",lamp)
			node.add_to_group("traffic_lamps")
			block.add_child(node)
	housing.install(block,surfaces)

func update_signals(dt: float) -> void:
	signal_clock-=dt
	if signal_clock>0: return
	signal_clock=.2
	for node in get_tree().get_nodes_in_group("traffic_lamps"):
		if node.is_queued_for_deletion(): continue
		var phase := Atlas.signal_phase(Atlas.cell(node.get_parent().position+Vector3(.1,0,.1)))
		var axis := int(node.get_meta("axis"))
		var lamp := int(node.get_meta("lamp"))
		var active := 2 if phase==axis*3 else (1 if phase==axis*3+1 else 0)
		var mat: StandardMaterial3D=node.material_override
		var tint: Color=[Color("ff3428"),Color("ffb52c"),Color("32f075")][lamp]
		mat.albedo_color=tint if lamp==active else tint.darkened(.86)
		mat.emission_enabled=lamp==active
		mat.emission=tint
		mat.emission_energy_multiplier=1.5

func build_airport(block: Node3D, art: RefCounted, id: Vector2i) -> void:
	art.box(Vector3(36,.15,36),Vector3(72,.1,72),Color("697477"))
	art.box(Vector3(36,.22,26),Vector3(72,.04,24),Color("30383e"))
	for i in 6:
		art.box(Vector3(6+i*12,.25,26),Vector3(5,.025,.24),Color.WHITE)
	for z in [15.0,37.0]:
		art.box(Vector3(36,.25,z),Vector3(72,.025,.15),Color.WHITE)
	if id==Vector2i(3,-6):
		art.box(Vector3(36,4,55),Vector3(45,8,16),Color("9eafb5"))
		box_shape(block,Vector3(36,4,55),Vector3(45,8,16))
		art.box(Vector3(36,4,46.9),Vector3(42,4,.2),Color("426777"))
		sign_text(block,"NEXUS AIRPORT",Vector3(36,7,46.7),.04)
		art.box(Vector3(36,1.2,46.7),Vector3(3,2.4,.2),Color("243e48"))
	if id==Vector2i(5,-6):
		art.box(Vector3(55,8,55),Vector3(4,16,4),Color("c4c7bd"))
		art.box(Vector3(55,16,55),Vector3(8,3,8),Color("426777"))
		box_shape(block,Vector3(55,8,55),Vector3(4,16,4))

func create_aircraft() -> void:
	for i in 5:
		var craft := Node3D.new()
		craft.set_meta("helicopter",i==2 or i==4)
		if i>=3:
			craft.set_meta("parked",true)
			craft.position=Vector3(260+(i-3)*35,1.1,-410)
			craft.rotation.y=-PI/2
		add_child(craft)
		var art := Batch.new()
		if i==2 or i==4:
			art.ellipsoid(Vector3.ZERO,Vector3(1.5,1.5,3.1),Color("637b87"))
			art.ellipsoid(Vector3(0,.25,-.95),Vector3(1.35,.95,1.4),Color("263d4b"))
			for side in [-1.0,1.0]:
				art.beam(Vector3(side*.85,-.95,-1.3),Vector3(side*.85,-.95,1.6),.12,Color("343c42"))
				art.beam(Vector3(side*.85,-.95,0),Vector3(side*.5,-.4,0),.10,Color("343c42"))
			art.beam(Vector3(0,.2,1.2),Vector3(0,.6,4.5),.28,Color("637b87"))
			art.box(Vector3(0,1.2,0),Vector3(.3,.6,.3),Color("30383e"))
			var rotor := Node3D.new()
			rotor.name="Rotor"
			rotor.position.y=1.55
			craft.add_child(rotor)
			var blades := Batch.new()
			blades.box(Vector3.ZERO,Vector3(8,.07,.22),Color("333b40"))
			blades.box(Vector3.ZERO,Vector3(.22,.07,8),Color("333b40"))
			blades.install(rotor,surfaces)
		else:
			art.ellipsoid(Vector3.ZERO,Vector3(1.5,1.5,7.5),Color("e3e7e5"))
			art.ellipsoid(Vector3(0,.45,-2.8),Vector3(1.15,.5,.65),Color("263d4b"))
			for side in [-1.0,1.0]:
				for window in 7:
					art.box(Vector3(side*.72,.23,-1.8+window*.53),Vector3(.05,.22,.30),Color("344f60"))
			art.box(Vector3(0,-.15,.3),Vector3(12,.19,2.1),Color("c4d0d5"))
			art.box(Vector3(0,.1,5.2),Vector3(4,.15,1.5),Color("c4d0d5"))
			art.box(Vector3(0,1.2,5.1),Vector3(.22,2.2,1.7),Color("557e98"))
			for x in [-2.8,2.8]:
				art.ellipsoid(Vector3(x,-.65,.2),Vector3(.8,.8,1.7),Color("687b84"))
		art.install(craft,surfaces)
		aircraft.append(craft)

func update_aircraft(dt: float) -> void:
	flight_time+=dt
	for i in aircraft.size():
		var craft := aircraft[i]
		if craft.has_meta("piloted") or craft.has_meta("parked"):
			var parked_rotor := craft.get_node_or_null("Rotor") as Node3D
			if parked_rotor and craft.has_meta("piloted"): parked_rotor.rotation.y+=dt*32.0
			continue
		var angle := flight_time*(.12 if i==2 else .065)+i*TAU/3.0
		var radius := 180.0 if i==2 else 420.0
		craft.position=Vector3(270+cos(angle)*radius,65.0+i*22.0,-310+sin(angle)*radius)
		craft.rotation.y=-angle
		var rotor := craft.get_node_or_null("Rotor") as Node3D
		if rotor: rotor.rotation.y+=dt*32.0

func metal_pole(parent: Node3D,p: Vector3,dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position=p
	body.add_to_group("spark_metal")
	parent.add_child(body)
	box_shape(body,Vector3.ZERO,dimensions)

func build_nightclub(art: RefCounted) -> void:
	var palette := [Color("7548b8"),Color("318bb9"),Color("cb548e")]
	art.box(Vector3(0,.26,-5.8),Vector3(7,.5,2.6),Color("34304e"))
	box_shape(room as StaticBody3D,Vector3(0,.26,-5.8),Vector3(7,.5,2.6))
	for x in 6:
		for z in 4:
			art.box(Vector3(-2.5+x,.025,-1.7+z),Vector3(.94,.04,.94),palette[(x+z)%3])
	for side in [-1,1]:
		art.box(Vector3(side*5.7,.4,1),Vector3(1.4,.8,4),Color("513d69"))
		box_shape(room as StaticBody3D,Vector3(side*5.7,.4,1),Vector3(1.4,.8,4))
	sign_text(room,"NEXUS NIGHT CLUB",Vector3(0,3.2,-7.6),.035)
	for i in 3:
		var lamp := OmniLight3D.new()
		lamp.position=Vector3(-4+i*4,3.4,-2)
		lamp.light_color=palette[i]
		lamp.omni_range=8
		lamp.light_energy=1.1
		room.add_child(lamp)
		var pulse := lamp.create_tween().set_loops()
		pulse.tween_property(lamp,"light_energy",.45,1.1+i*.3)
		pulse.tween_property(lamp,"light_energy",1.25,1.1+i*.3)
	for i in 6:
		var dancer = preload("res://actors/person.gd").new()
		room.add_child(dancer)
		dancer.setup(1+i%2,Vector3(-2.4+(i%3)*2.4,.1,-1.3+floori(i/3.0)*2.0))
		var dance := dancer.create_tween().set_loops()
		dance.tween_property(dancer.rig,"rotation:z",.09,.42+i*.035)
		dance.tween_property(dancer.rig,"rotation:z",-.09,.42+i*.035)
		for j in dancer.limbs.size():
			var limb: Node3D = dancer.limbs[j]
			if not is_instance_valid(limb): continue
			var step := limb.create_tween().set_loops()
			var swing := .32 if j%2==0 else -.32
			step.tween_property(limb,"rotation:x",swing,.42+i*.035)
			step.tween_property(limb,"rotation:x",-swing,.42+i*.035)

func build_river_block(block: StaticBody3D,art: RefCounted,id: Vector2i) -> void:
	var river := Batch.new()
	river.box(Vector3(36,-.65,36),Vector3(58,.06,72),Color.WHITE)
	river.install(block,water)
	for z in [0.0,72.0]:
		art.box(Vector3(36,.16,z),Vector3(72,.30,13),Color("51595e"))
		box_shape(block,Vector3(36,.16,z),Vector3(72,.30,13))
		for side in [-1.0,1.0]:
			art.box(Vector3(36,.8,z+side*6.4),Vector3(72,.75,.28),Color("a8b2b5"))
			box_shape(block,Vector3(36,.8,z+side*6.4),Vector3(72,.75,.28))
	art.install(block,surfaces)

func build_railway() -> void:
	var points := [Vector3(-510,7,-510),Vector3(510,7,-510),Vector3(510,7,510),Vector3(18,7,510),Vector3(18,7,-18),Vector3(-18,7,-18),Vector3(-18,7,510),Vector3(-510,7,510),Vector3(-510,7,-510)]
	var track := Batch.new()
	for i in range(points.size()-1):
		var p: Vector3=points[i]
		var prev: Vector3=points[posmod(i-1,points.size()-1)]
		var following: Vector3=points[i+1]
		var radius := minf(12.0,minf(p.distance_to(prev),p.distance_to(following))*.25)
		var entry := p+(prev-p).normalized()*radius
		var exit := p+(following-p).normalized()*radius
		rail_path.add_point(entry,Vector3.ZERO,(p-entry)*.55)
		rail_path.add_point(exit,(p-exit)*.55,Vector3.ZERO)
	rail_path.add_point(rail_path.get_point_position(0))
	rail_path.bake_interval=3.0
	points.assign(rail_path.get_baked_points())
	for i in range(points.size()-1):
		var a: Vector3=points[i]
		var b: Vector3=points[i+1]
		var direction := (b-a).normalized()
		var side := direction.cross(Vector3.UP)
		var deck_a := a-Vector3.UP*.24
		var deck_b := b-Vector3.UP*.24
		track.quad(deck_a+side*1.5,deck_b+side*1.5,deck_b-side*1.5,deck_a-side*1.5,Color("777675"))
		for edge in [-1,1]:
			var lip: Vector3 = side*1.5*edge
			track.quad(deck_a+lip,deck_b+lip,deck_b+lip-Vector3.UP*.34,deck_a+lip-Vector3.UP*.34,Color("777675"))
		for offset in [-.72,.72]:
			track.beam(a+side*offset,b+side*offset,.11,Color("b4bdc2"))
		for j in range(1,int(a.distance_to(b)/24.0)):
			var p := a+direction*j*24.0
			track.box(p-Vector3.UP*3.6,Vector3(.8,6.8,.8),Color("8a8b86"))
	for distance in range(0,int(rail_path.get_baked_length()),2):
		var p := rail_path.sample_baked(float(distance))
		var tangent := (rail_path.sample_baked(float(distance)+1.0)-p).normalized()
		var side := tangent.cross(Vector3.UP)
		track.beam(p-side*1.1-Vector3.UP*.12,p+side*1.1-Vector3.UP*.12,.17,Color("514a43"))
	for distance in range(0,int(rail_path.get_baked_length()),24):
		var p := rail_path.sample_baked(float(distance))
		track.box(p-Vector3.UP*3.6,Vector3(.8,6.8,.8),Color("8a8b86"))
	for fraction in [.12,.38,.61,.85]:
		var central: bool = rail_stations.size()==2
		var distance := rail_path.get_closest_offset(Vector3(0,7,-18)) if central else rail_path.get_baked_length()*float(fraction)
		rail_stations.append(distance)
		var p := rail_path.sample_baked(distance)
		var tangent := (rail_path.sample_baked(distance+2.0)-p).normalized()
		var station := StaticBody3D.new()
		add_child(station)
		station.position=p
		station.look_at(p+tangent,Vector3.UP)
		var platform := Batch.new()
		platform.box(Vector3(3,-.25,0),Vector3(3.2,.45,32),Color("b6b8b2"))
		box_shape(station,Vector3(3,-.25,0),Vector3(3.2,.45,32))
		platform.box(Vector3(1.55,.01,0),Vector3(.16,.04,32),Color("e6bd4c"))
		platform.box(Vector3(3,3,0),Vector3(3.6,.22,24),Color("397786"))
		for z in [-10,0,10]:
			platform.box(Vector3(4.3,1.5,z),Vector3(.22,3,.22),Color("63747a"))
			platform.box(Vector3(3.7,.45,z),Vector3(.8,.16,2),Color("9d7654"))
		# A continuous ramp under the stair treads works for both capsule sizes.
		for step in 40:
			var height := 7.0-(step+.5)*.175
			platform.box(Vector3(4.85+step*.32,-7+height*.5,-6),Vector3(.32,height,2.3),Color("b4aaa1"))
		var ramp := CollisionShape3D.new()
		var slope := BoxShape3D.new()
		slope.size=Vector3(Vector2(12.8,7.0).length(),.20,2.3)
		ramp.shape=slope
		ramp.position=Vector3(11.1,-3.62,-6)
		ramp.rotation.z=-atan2(7.0,12.8)
		station.add_child(ramp)
		for side in [-1,1]:
			platform.beam(Vector3(4.7,1,-6+side*1.13),Vector3(17.4,-6,-6+side*1.13),.1,Color("4b706e"))
		platform.install(station,surfaces)
		sign_text(station,["СЕВЕРНАЯ","ВОСТОЧНАЯ","СОБОРНАЯ","ПОРТОВАЯ"][rail_stations.size()-1],Vector3(3,2.5,0),.025)
	track.install(self,surfaces)
	rail_train=Node3D.new()
	add_child(rail_train)
	for i in 3:
		var coach := Node3D.new()
		rail_train.add_child(coach)
		var art := Batch.new()
		# Leave a genuine gap behind each sliding doorway.
		var enamel := Color("c9dedd")
		var stripe := Color("287678")
		var glass := Color("294853")
		art.box(Vector3(0,.16,0),Vector3(2.55,.32,8),stripe)
		art.box(Vector3(0,2.18,0),Vector3(2.56,.22,8),enamel)
		art.box(Vector3(0,2.38,.2),Vector3(1.55,.22,3.7),Color("677675"))
		for side in [-1.0,1.0]:
			for z in [-2.5,2.5]:
				art.box(Vector3(side*1.22,1.12,z),Vector3(.12,1.90,3),enamel)
				art.box(Vector3(side*1.29,.64,z),Vector3(.04,.28,3),stripe)
				for w in [-.67,.67]:
					art.box(Vector3(side*1.30,1.51,z+w),Vector3(.05,.79,1.12),glass)
				art.box(Vector3(side*.8,.48,z),Vector3(.42,.26,2),Color("a4785e"))
			for direction in [-1,1]:
				var door := Node3D.new()
				coach.add_child(door)
				door.set_meta("slide",direction)
				door.set_meta("platform_side",side>0)
				door.position=Vector3(side*1.31,0,direction*.5)
				var leaf := Batch.new()
				leaf.box(Vector3(0,1.16,0),Vector3(.08,1.90,.99),stripe)
				leaf.box(Vector3(side*.05,1.50,0),Vector3(.035,.7,.71),glass)
				leaf.install(door,surfaces)
		for z in [-3.96,3.96]:
			art.box(Vector3(0,1.1,z),Vector3(2.49,2.0,.12),enamel)
			art.box(Vector3(0,1.52,z*1.023),Vector3(2.13,.72,.11),glass)
		for z in [-2.6,2.6]: art.box(Vector3(0,-.08,z),Vector3(1.7,.32,1.3),Color("353d43"))
		if i==0:
			var lower := Vector3(1.12,.34,-4.55)
			var sill := Vector3(1.24,1.08,-4.40)
			var upper := Vector3(1.19,1.95,-4.03)
			var mirror := Vector3(-1,1,1)
			art.quad(lower*mirror,lower,sill,sill*mirror,stripe)
			art.quad(sill*mirror,sill,upper,upper*mirror,glass)
			for hand in [1,-1]:
				var flip := Vector3(hand,1,1)
				art.quad(lower*flip,sill*flip,upper*flip,Vector3(hand*1.23,.34,-3.93),enamel)
			art.box(Vector3(0,.58,-4.57),Vector3(1.16,.11,.07),Color("b2cdbe"))
			for x in [-.85,.85]: art.ellipsoid(Vector3(x,.70,-4.54),Vector3(.20,.15,.10),Color("fff1bf"))
			sign_text(coach,"К1  КОЛЬЦЕВАЯ",Vector3(0,2.0,-4.10),.006)
		if i==1:
			for x in [-.36,.36]:
				art.beam(Vector3(x,2.51,-.9),Vector3(x,3.15,.20),.09,glass)
				art.beam(Vector3(x,3.15,.20),Vector3(x,3.58,-.5),.08,glass)
			art.box(Vector3(0,3.6,-.5),Vector3(1.52,.07,.12),glass)
		art.install(coach,surfaces)
		for z in [-2.6,2.6]:
			for side in [-1,1]:
				var wheel := MeshInstance3D.new()
				var tire := CylinderMesh.new()
				tire.top_radius=.36
				tire.bottom_radius=.36
				tire.height=.18
				tire.radial_segments=16
				var steel := StandardMaterial3D.new()
				steel.albedo_color=Color("343c43")
				tire.material=steel
				wheel.mesh=tire
				wheel.position=Vector3(side*.72,-.15,z)
				var axle := Node3D.new()
				axle.position=wheel.position
				wheel.position=Vector3.ZERO
				wheel.rotation.z=PI*.5
				axle.add_to_group("rail_wheel")
				coach.add_child(axle)
				axle.add_child(wheel)
				for spoke in 5:
					var mark := MeshInstance3D.new()
					var bar := BoxMesh.new()
					bar.size=Vector3(.025,.035,.28)
					var rim := StandardMaterial3D.new()
					rim.albedo_color=Color("aab0b5")
					bar.material=rim
					mark.mesh=bar
					var angle := TAU*spoke/5.0
					mark.position=Vector3(side*.10,cos(angle)*.16,sin(angle)*.16)
					mark.rotation.x=-angle
					axle.add_child(mark)
	rail_distance=rail_stations[2]
	rail_station_index=3
	rail_speed=0.0
	rail_stop=12.0
	update_train(0.0)

func update_train(dt: float) -> void:
	if not is_instance_valid(rail_train): return
	var length := rail_path.get_baked_length()
	if length<=0: return
	var target := 16.0 if not rail_manual else rail_power*24.0*(-1.0 if rail_reverse else 1.0)
	if not rail_manual and not rail_stations.is_empty():
		if rail_stop>0.0:
			rail_stop=maxf(0.0,rail_stop-dt)
			target=0.0
		else:
			var remaining := fposmod(rail_stations[rail_station_index]-rail_distance,length)
			target=minf(16.0,sqrt(2.0*4.0*remaining))
			if remaining<1.5 and absf(rail_speed)<4.0:
				rail_distance=rail_stations[rail_station_index]
				rail_speed=0.0
				rail_stop=10.0
				rail_station_index=(rail_station_index+1)%rail_stations.size()
				target=0.0
	rail_speed=move_toward(rail_speed,target,dt*(5.0 if rail_power==0.0 else 2.0))
	rail_distance=fposmod(rail_distance+dt*rail_speed,length)
	var at_platform := rail_stop>0.8 and not rail_manual
	if rail_manual and absf(rail_speed)<.1:
		for station_distance in rail_stations:
			if absf(wrapf(rail_distance-station_distance,-length*.5,length*.5))<1.6: at_platform=true
	rail_door_open=move_toward(rail_door_open,1.0 if at_platform else 0.0,dt*1.35)
	for i in rail_train.get_child_count():
		var coach := rail_train.get_child(i) as Node3D
		var offset := fposmod(rail_distance-i*8.6,length)
		var p := rail_path.sample_baked(offset)
		var ahead := rail_path.sample_baked(fposmod(offset+1.0,length))
		coach.position=p+Vector3.UP*.50
		for child in coach.get_children():
			if child.has_meta("slide") and child.get_meta("platform_side"):
				child.position.z=float(child.get_meta("slide"))*(.5+rail_door_open*.91)
			if child.is_in_group("rail_wheel"): (child as Node3D).rotate_object_local(Vector3.RIGHT,rail_speed*dt/.36)
		if p.distance_squared_to(ahead)>.01: coach.look_at(ahead+Vector3.UP*.50,Vector3.UP)

func build_coast() -> void:
	var sand := Batch.new()
	sand.box(Vector3(468,.08,324),Vector3(216,.16,504),Color("e3ca98"))
	sand.box(Vector3(370,.18,324),Vector3(6,.2,504),Color("c6b69a"))
	for i in 20:
		var p := Vector3(405+float(i%3)*22,.18,90+i*23)
		sand.box(p,Vector3(2.4,.08,1.3),Color(["d67858","589db2","e9e2c7"][i%3]))
		sand.beam(p+Vector3(3,0,0),p+Vector3(3,2.5,0),.10,Color("e5ddd0"))
		sand.ellipsoid(p+Vector3(3,2.5,0),Vector3(2.5,.45,2.5),Color("d89b55"))
	sand.install(self,surfaces)
	var sea := Batch.new()
	sea.box(Vector3(630,.10,324),Vector3(108,.08,504),Color.WHITE)
	sea.install(self,water)

func build_green_space(block: StaticBody3D,art: RefCounted,id: Vector2i) -> void:
	var cemetery := id==Vector2i(-2,3)
	art.box(Vector3(36,.08,36),Vector3(68,.16,68),Color("6d9059"))
	art.box(Vector3(36,.18,36),Vector3(5,.08,64),Color("c3b9a4"))
	art.box(Vector3(36,.18,36),Vector3(64,.08,5),Color("c3b9a4"))
	for i in 12:
		var p := Vector3(10+float(i%6)*10,0,12+float(i/6)*42)
		art.box(p+Vector3.UP*1.6,Vector3(.45,3.2,.45),Color("79624d"))
		box_shape(block,p+Vector3.UP*1.6,Vector3(.45,3.2,.45))
		art.ellipsoid(p+Vector3.UP*4,Vector3(2.4,2.8,2.4),Color("54804e"))
	if cemetery:
		for i in 24:
			var p := Vector3(12+float(i%6)*8,.45,18+floori(i/6.0)*10)
			art.box(p,Vector3(1.2,.9,.35),Color("a2a5a2"))
			box_shape(block,p,Vector3(1.2,.9,.35))
	else:
		art.ellipsoid(Vector3(48,.3,48),Vector3(5,.4,5),Color("80b5c7"))
	art.install(block,surfaces)

func add_school_audio() -> void:
	var bell := AudioStreamPlayer3D.new()
	var wav := AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=22050
	var samples := PackedByteArray()
	samples.resize(22050*2*2)
	for i in 44100:
		var t := float(i)/22050.0
		var phase := fmod(t,.5)
		var envelope := exp(-phase*9.0)
		var signal_value := (sin(TAU*880.0*t)+.35*sin(TAU*1320.0*t))*.35*envelope
		samples.encode_s16(i*2,int(signal_value*32767.0))
	wav.data=samples
	bell.stream=wav
	bell.volume_db=-16
	bell.position=Vector3(0,2.8,-6)
	room.add_child(bell)
	bell.play()
	var timer := Timer.new()
	timer.wait_time=45.0
	room.add_child(timer)
	timer.timeout.connect(func(): bell.play())
	timer.start()
