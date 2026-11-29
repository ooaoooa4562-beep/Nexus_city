extends RefCounted
var speed := 0.0
var vertical := 0.0
var throttle := 0.0
var grounded := true

func step(craft: Node3D, helicopter: bool, movement: Vector2, climb: bool, descend: bool, dt: float) -> void:
	var lift_input := float(climb)-float(descend)
	if helicopter:
		speed=move_toward(speed,-movement.y*35.0,dt*12.0)
		vertical=move_toward(vertical,lift_input*12.0,dt*8.0)
		craft.rotation.y-=movement.x*dt*1.4
		craft.rotation.x=lerpf(craft.rotation.x,movement.y*.15,minf(dt*3.0,1.0))
	else:
		throttle=clampf(throttle-movement.y*dt*.35,0.0,1.0)
		speed=move_toward(speed,throttle*65.0,dt*9.0)
		craft.rotation.y-=movement.x*dt*(.35 if grounded else .65)
		var lift := clampf((speed-23.0)/20.0,0.0,1.0)
		vertical=move_toward(vertical,lift_input*lift*13.0-(1.0-lift)*7.0,dt*7.0)
		craft.rotation.z=lerpf(craft.rotation.z,-movement.x*.38 if not grounded else 0.0,minf(dt*3.0,1.0))
		craft.rotation.x=lerpf(craft.rotation.x,vertical*.025,minf(dt*3.0,1.0))
	var forward := Vector3(-sin(craft.rotation.y),0,-cos(craft.rotation.y))
	craft.position+= (forward*speed+Vector3.UP*vertical)*dt
	craft.position.x=clampf(craft.position.x,-565.0,565.0)
	craft.position.z=clampf(craft.position.z,-565.0,565.0)
	craft.position.y=clampf(craft.position.y,1.1,220.0)
	grounded=craft.position.y<=1.12
	if grounded: vertical=maxf(vertical,0.0)
