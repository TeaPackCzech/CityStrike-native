extends Node3D

const ControlPoint = preload("res://scripts/domination/control.gd")
var fabric:MeshInstance3D
var paint:StandardMaterial3D
var current := -1
var compact := false

func build(arena:CityArena, point:Vector3, radius:float, index:int) -> void:
    name = "Flag"+"ABCDE"[index]
    position = point
    # The gazebo in Květnice has a pendant at 2.82 m above the floor.
    if arena.lane_data.has("domination"):
        compact = arena.lane_data.domination.flags[index].get("compact",false)
    var height := 2.58 if compact else 5.8
    var metal := CityModels.material(Color("89989b"),.65,.32)
    var base := CityModels.material(Color("243139"),.45)
    CityModels.cylinder(self,.34,.26,Vector3(0,.11,0),base,Vector3.ZERO)
    CityModels.cylinder(self,.17,.46,Vector3(0,.34,0),metal,Vector3.ZERO)
    CityModels.cylinder(self,.052,height,Vector3(0,height*.5,0),metal,Vector3.ZERO)
    CityModels.ball(self,.096,Vector3(0,height+.02,0),metal)
    fabric = MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.orientation = PlaneMesh.FACE_Z
    plane.size = Vector2(1.485,.90) if compact else Vector2(2.31,1.4)
    plane.center_offset = Vector3(plane.size.x*.5+.045,0,0)
    plane.subdivide_width = 28
    plane.subdivide_depth = 10
    fabric.mesh = plane
    fabric.rotation.y = -.48
    fabric.extra_cull_margin = .5
    var shader := ShaderMaterial.new()
    shader.shader = preload("res://scripts/domination/flag.gdshader")
    shader.set_shader_parameter("phase",float(index)*1.48)
    fabric.material_override = shader
    add_child(fabric)
    paint = CityModels.material(Color.WHITE)
    paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    paint.cull_mode = BaseMaterial3D.CULL_DISABLED
    var ring := MeshInstance3D.new()
    var strip := ImmediateMesh.new()
    strip.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in 144:
        if i%6 == 5: continue
        var a := TAU*i/144.0
        var b := TAU*(i+1)/144.0
        var inner := radius - (.42 if i%36 < 5 else .115)
        var v := arena.site_mark(point,a,radius)
        var w := arena.site_mark(point,b,radius)
        var u := arena.site_mark(point,b,inner)
        var s := arena.site_mark(point,a,inner)
        for corner in [v,w,u,v,u,s]: strip.surface_add_vertex(corner)
    strip.surface_end()
    ring.mesh = strip
    ring.material_override = paint
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(ring)
    update_flag(0,0)

func update_flag(team:int, progress:float) -> void:
    fabric.position.y = lerpf(1.36,2.05,absf(progress)) if compact else 2.42+2.52*absf(progress)
    if team == current: return
    current = team
    paint.albedo_color = ControlPoint.COLORS[team]
    fabric.material_override.set_shader_parameter("team",float(team))
    var color:Color = [Color("dfded4"),Color.WHITE,Color("0077cf"),Color("e93817")][team]
    fabric.material_override.set_shader_parameter("cloth",color)
