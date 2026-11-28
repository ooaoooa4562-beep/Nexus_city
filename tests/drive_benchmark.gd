extends SceneTree
# Run on a graphical display with a fresh XDG_DATA_HOME; samples render intervals
# including streaming and traffic. Cap the run by elapsed time, not frame count.
func _initialize() -> void: call_deferred("run")

func run() -> void:
	if OS.get_environment("NEXUS_TEST_SLOT")!="1":
		printerr("An isolated test profile is required.")
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var game=load("res://city.tscn").instantiate()
	root.add_child(game)
	game.start_game(false)
	game.options.quality=0
	game.options.resolution=0
	game.options.shadows=0
	game.apply_options()
	game.board(game.last_car,false)
	game.hud.stick=Vector2.UP
	var samples:=PackedFloat64Array()
	var peak_blocks:=0
	var start:=Time.get_ticks_usec()
	var previous:=start
	var origin: Vector3=game.vehicle.position
	while Time.get_ticks_usec()-start<12000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		if now-start>=2000000:
			samples.append(float(now-previous)/1000)
		previous=now
		peak_blocks=maxi(peak_blocks,game.world.blocks.size())
	samples.sort()
	var total:=0.0
	for dt in samples: total+=dt
	var fps:=samples.size()*1000.0/total
	var stat: Dictionary={"renderer":RenderingServer.get_video_adapter_name(),"viewport":str(root.size),"resolution_scale":.65,
		"samples":samples.size(),"mean_fps":snappedf(fps,.01),"p95_frame_ms":snappedf(samples[floori(.95*(samples.size()-1))],.1),
		"max_blocks":peak_blocks,"distance_m":snappedf(game.vehicle.position.distance_to(origin),.1)}
	print("DRIVE_BENCHMARK ",JSON.stringify(stat))
	game.sounds.loops(false,0,false)
	game.queue_free()
	await create_timer(.5).timeout
	quit()
