extends TextureRect

const ROSTER := [["policie_stit","policie_filtr"],["terorista_zmije","terorista_mraz"]]
var viewport: SubViewport
var stage: Node3D
var current: Node3D
var selected_id := ""

func _ready() -> void:
    expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    viewport=SubViewport.new()
    viewport.size=Vector2i(440,560)
    viewport.own_world_3d=true
    viewport.transparent_bg=true
    viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
    add_child(viewport)
    stage=Node3D.new()
    viewport.add_child(stage)
    var camera:=Camera3D.new()
    stage.add_child(camera)
    camera.position=Vector3(2.55,1.24,-3.8)
    camera.look_at(Vector3(0,.98,0))
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=2.15
    camera.current=true
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color("cfdae8")
    env.environment.ambient_light_energy=.75
    stage.add_child(env)
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-36,-35,0)
    key.light_energy=2.2
    stage.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-20,110,0)
    fill.light_color=Color("a9cbea")
    fill.light_energy=1.1
    stage.add_child(fill)
    texture=viewport.get_texture()

func select(team_index:int,variant:int) -> void:
    if not is_instance_valid(stage):return
    var id:String=ROSTER[clampi(team_index,0,1)][clampi(variant,0,1)]
    if selected_id==id:
        viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
        return
    selected_id=id
    if is_instance_valid(current):stage.remove_child(current);current.queue_free()
    var actor:=CityActor.new()
    actor.actor_id=1
    actor.team=CityRules.DEFENDERS if team_index==0 else CityRules.ATTACKERS
    actor.character_variant=variant
    actor.config=JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    actor.equipment=JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    actor.credits=12000
    actor.local_view=false
    stage.add_child(actor)
    current=actor
    actor.buy("carbine" if team_index==0 else "assault")
    actor.handling.reset()
    actor.handling.present()
    actor.body.advance(0.0)
    actor.set_process(false)
    actor.set_physics_process(false)
    viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
