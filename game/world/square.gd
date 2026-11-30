extends RefCounted
const Batch = preload("res://world/batch.gd")
const BRICK := Color("aa5645")
const STONE := Color("f0d8b2")
const COPPER := Color("427d71")
const DARK := Color("364951")

static func solid(world, block: StaticBody3D, art: Batch, center: Vector3, size: Vector3, color: Color) -> void:
	art.box(center,size,color)
	world.box_shape(block,center,size)

static func build(world, block: StaticBody3D, art: Batch) -> void:
	# Paved compass rose, framed by a two-tone border. All paths are walkable.
	art.box(Vector3(36,.14,37),Vector3(55,.08,53),Color("bba59b"))
	for i in 14:
		art.box(Vector3(10+i*4,.186,37),Vector3(.09,.01,52),Color("9e8f88"))
	for i in 13:
		art.box(Vector3(36,.186,13+i*4),Vector3(54,.01,.09),Color("9e8f88"))
	var hub := Vector3(36,.20,39)
	for i in 32:
		var a := Vector3(cos(i*TAU/32),0,sin(i*TAU/32))
		var b := a.rotated(Vector3.UP,-TAU/32)
		art.quad(hub+a*9,hub+a*10,hub+b*10,hub+b*9,STONE)
	for i in 8:
		var tip := Vector3(cos(i*TAU/8),0,sin(i*TAU/8))
		var side := tip.cross(Vector3.UP)
		art.quad(hub,hub+tip*(8 if i%2==0 else 5),hub+side,hub,BRICK)
		art.quad(hub,hub-side,hub+tip*(8 if i%2==0 else 5),hub,COPPER)
	# Clock hall and its flanking market galleries.
	for x in [19.0,53.0]:
		solid(world,block,art,Vector3(x,3.4,17),Vector3(16,6.8,9),Color("cd9477"))
		art.box(Vector3(x,6.9,17),Vector3(16.8,.45,10),STONE)
		art.box(Vector3(x,7.6,17),Vector3(15.4,1.0,8.6),COPPER)
		for bay in 4:
			var wx: float = x-5.7+bay*3.8
			art.box(Vector3(wx,2.7,21.53),Vector3(2.45,3.0,.12),DARK)
			art.ellipsoid(Vector3(wx,4.16,21.53),Vector3(1.23,1.12,.11),DARK)
			art.box(Vector3(wx,3,21.65),Vector3(.11,4.1,.09),STONE)
			art.box(Vector3(wx,3.7,21.65),Vector3(2.4,.12,.09),STONE)
			art.box(Vector3(wx-1.68,3.3,21.65),Vector3(.35,6.6,.43),STONE)
	solid(world,block,art,Vector3(36,5.8,17),Vector3(12,11.6,10),BRICK)
	solid(world,block,art,Vector3(36,16.2,17),Vector3(7.5,9.2,7.5),BRICK)
	for y in [6.2,11.6,15.4,20.8]:
		var width := 12.5 if y<=11.6 else 8.2
		art.box(Vector3(36,y,17),Vector3(width,.4,width if y>11.6 else 10.6),STONE)
	art.crown(Vector3(36,20.9,17),5.5,8.5,COPPER)
	art.beam(Vector3(36,29,17),Vector3(36,31,17),.14,STONE)
	art.ellipsoid(Vector3(36,29.8,17),Vector3(.48,.48,.48),Color("dbac56"))
	for x in [31.2,40.8]:
		art.box(Vector3(x,5.6,22.18),Vector3(.76,11.2,.58),STONE)
		for y in [1,3,5,7,9,11]:
			art.box(Vector3(x,y,22.28),Vector3(.91,.18,.62),Color("d3b79a"))
	for x in [32.8,36.0,39.2]:
		art.box(Vector3(x,3.0,22.13),Vector3(2.25,4.4,.18),DARK)
		art.ellipsoid(Vector3(x,5.1,22.13),Vector3(1.14,1.25,.16),DARK)
		art.box(Vector3(x,2.15,22.28),Vector3(1.9,3.4,.10),Color("775844"))
		art.box(Vector3(x,2.15,22.36),Vector3(.09,3.4,.08),STONE)
	for i in 3:
		art.box(Vector3(36,.10+i*.12,24.5-i*.55),Vector3(11.3-i*.3,.2+i*.24,1.4),Color("cbbba3"))
	for x in [34.5,36,37.5]:
		art.ellipsoid(Vector3(x,13.6,20.83),Vector3(.49,1.03,.10),DARK)
	var clock := Vector3(36,18,20.84)
	art.ellipsoid(clock,Vector3(1.92,1.92,.18),STONE,24)
	for i in 12:
		var radius := Vector3(sin(i*TAU/12),cos(i*TAU/12),0)
		art.beam(clock+radius*1.45+Vector3.BACK*.19,clock+radius*1.68+Vector3.BACK*.19,.12,DARK)
	art.beam(clock+Vector3.BACK*.21,clock+Vector3(-.73,.63,.21),.15,DARK)
	art.beam(clock+Vector3.BACK*.22,clock+Vector3(.92,.89,.22),.10,DARK)
	for x in [14.0,58.0]:
		for z in [31.0,45.0,58.0]:
			solid(world,block,art,Vector3(x,.43,z),Vector3(3,.86,.78),Color("9d7960"))
			art.box(Vector3(x,.96,z-.30),Vector3(3,.4,.12),Color("ad8866"))
			solid(world,block,art,Vector3(x-3,1.85,z),Vector3(.19,3.7,.19),DARK)
			art.ellipsoid(Vector3(x-3,3.92,z),Vector3(.32,.46,.32),Color("ffe2a7"))
			art.crown(Vector3(x-3,4.25,z),.45,.29,DARK)
	world.sign_text(block,"СОБОРНАЯ ПЛОЩАДЬ",Vector3(36,8.6,22.2),.027)
	(block.get_child(-1) as Label3D).rotation.y=0
	art.install(block,world.surfaces)
