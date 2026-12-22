extends Node3D

func _ready() -> void:
    var packed := load("res://maps/policka.glb") as PackedScene
    if packed == null:
        push_error("Polička GLB import missing")
        return
    add_child(packed.instantiate())
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("9eb5c2")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("c4d6de")
    env.ambient_light_energy = 0.8
    world.environment = env
    add_child(world)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-48,-35,0)
    light.light_energy = 1.2
    light.shadow_enabled = true
    add_child(light)
    var cam := Camera3D.new()
    add_child(cam)
    cam.position = Vector3(172, 65, -66)
    cam.look_at(Vector3(113, 9, -126))
    cam.far = 900
    cam.current = true
