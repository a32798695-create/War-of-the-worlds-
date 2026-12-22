extends Node3D
## Renders the machine without background, for the app icon.
## Use through tools/common/make_icon.sh.

func _ready() -> void:
	get_viewport().transparent_bg = true
	var out: String = OS.get_cmdline_user_args()[0]
	var director := (load("res://scenes/tripod/machine_director.tscn") as PackedScene).instantiate() as Node3D
	add_child(director)
	await get_tree().process_frame
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.42, 0.47, 0.56)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	for lamp: Array in [[Vector3(-28, 150, 0), Color(1.0, 0.80, 0.42), 2.6], [Vector3(-20, -140, 0), Color(1.0, 0.72, 0.34), 1.6], [Vector3(-50, 20, 0), Color(0.55, 0.68, 0.9), 0.5]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = lamp[0]
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		add_child(light)
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	camera.far = 600.0
	(director.call(&"spawn_machine", Vector3.ZERO, 0.1) as Node3D).show()
	# Let it stand on its feet first.
	for i in 20:
		await get_tree().physics_frame
	camera.position = Vector3(0, 2, 46)
	camera.fov = 60.0
	camera.look_at(Vector3(0, 21, 0))
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
