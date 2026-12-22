class_name CityModels
extends RefCounted

static func material(color: Color, metal: float = 0.0, rough: float = 0.75) -> StandardMaterial3D:
    var result := StandardMaterial3D.new()
    result.albedo_color = color
    result.metallic = metal
    result.roughness = rough
    return result

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, tilt: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    node.mesh = mesh
    node.material_override = mat
    node.position = pos
    node.rotation = tilt
    parent.add_child(node)
    return node

static func cylinder(parent: Node3D, radius: float, length: float, pos: Vector3, mat: Material, tilt: Vector3 = Vector3(PI / 2.0, 0, 0)) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = length
    mesh.radial_segments = 12
    node.mesh = mesh
    node.material_override = mat
    node.position = pos
    node.rotation = tilt
    parent.add_child(node)
    return node

static func ball(parent: Node3D, radius: float, pos: Vector3, mat: Material, height: float = -1.0) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0 if height < 0 else height
    mesh.radial_segments = 16
    mesh.rings = 8
    node.mesh = mesh
    node.material_override = mat
    node.position = pos
    parent.add_child(node)
    return node

const ANIMATED = preload("res://weapons/handling.gd").MODELS
static var animated_scenes:Dictionary={}

static func prepare_arsenal() -> void:
    for kind in ANIMATED:weapon_scene(kind)

static func weapon_scene(kind:String) -> PackedScene:
    if not animated_scenes.has(kind):
        animated_scenes[kind]=load("res://weapons/"+kind+".glb") as PackedScene
    return animated_scenes[kind]

# Hold the immutable meshes through the match. Destroying the last live
# transparent material after each explosion used to stall the render thread.
static var grenade_parts:Array[Mesh]=[]
static var grenade_clouds:Array[SphereMesh]=[]

static func prepare_grenades()->void:
    if not grenade_clouds.is_empty():return
    var shell:=SphereMesh.new()
    shell.radius=.07
    shell.height=.16
    shell.radial_segments=16
    shell.rings=8
    shell.material=material(Color("4c5951"),.35)
    var steel:=material(Color("303941"),.68,.40)
    var cap:=CylinderMesh.new()
    cap.top_radius=.03
    cap.bottom_radius=.03
    cap.height=.045
    cap.radial_segments=12
    cap.material=steel
    var lever:=BoxMesh.new()
    lever.size=Vector3(.016,.11,.028)
    lever.material=steel
    grenade_parts.assign([shell,cap,lever])
    for smoke in [false,true]:
        var mat:=StandardMaterial3D.new()
        mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.albedo_color=Color(.68,.71,.72,.47) if smoke else Color(1.0,.72,.38,.7)
        var mesh:=SphereMesh.new()
        mesh.radius=2.4 if smoke else .7
        mesh.height=mesh.radius*2.0
        mesh.radial_segments=16
        mesh.rings=8
        mesh.material=mat
        grenade_clouds.append(mesh)

static func grenade()->Node3D:
    prepare_grenades()
    var root:=Node3D.new()
    for i in grenade_parts.size():
        var node:=MeshInstance3D.new()
        node.mesh=grenade_parts[i]
        node.position=[Vector3(0,-.02,-.12),Vector3(0,.075,-.12),Vector3(.055,.015,-.12)][i]
        if i==2:node.rotation.x=.14
        root.add_child(node)
    return root

static func gun(kind: String) -> Node3D:
    if kind=="grenade":return grenade()
    if kind in ANIMATED:
        return weapon_scene(kind).instantiate()
    var root := Node3D.new()
    var steel := material(Color("303941"), 0.68, 0.40)
    var polymer := material(Color("182229"), 0.15, 0.87)
    var edge := material(Color("78858a"), 0.75, 0.48)
    var marker := material(Color("a6c8a9"), 0.2, 0.64)
    if kind == "bomb":
        bomb_device(root)
        return root
    if kind == "blade":
        root.add_child(preload("res://weapons/knife.gd").model())
        return root
    var compact = kind == "pistol"
    var smg = kind == "smg"
    var length = 0.29 if compact else (0.50 if smg else 0.69)
    if kind == "marksman" or kind == "shotgun":
        length = 0.86
    var width = 0.055 if compact else 0.075
    var slide := root
    var pump := root
    if compact:
        slide = Node3D.new()
        slide.name = "Slide"
        root.add_child(slide)
        box(root,Vector3(.044,.094,.058),Vector3(0,-.163,-.061),edge).name="MagBody"
    elif kind == "shotgun":
        pump = Node3D.new()
        pump.name = "Pump"
        root.add_child(pump)
        var shell := cylinder(root,.012,.062,Vector3.ZERO,material(Color("ad4834")))
        shell.name = "MagBody"
        shell.visible = false
    box(slide, Vector3(width, 0.085, length * 0.67), Vector3(0, 0.015, -length * 0.38), steel)
    box(root, Vector3(width * 0.9, 0.055, length * 0.48), Vector3(0, -0.042, -length * 0.28), polymer)
    box(root, Vector3(0.047, 0.15, 0.065), Vector3(0, -0.085, -0.08), polymer, Vector3(-0.2, 0, 0))
    cylinder(root, 0.018 if compact else 0.022, length * 0.40, Vector3(0, 0.035, -length * 0.81), steel)
    cylinder(root, 0.029, 0.045, Vector3(0, 0.035, -length * 1.02), polymer)
    if not compact:
        box(root, Vector3(0.08, 0.084, 0.20), Vector3(0, -0.01, 0.105), polymer)
        box(root, Vector3(0.082, 0.118, 0.035), Vector3(0, -0.025, 0.196), polymer)
        if kind != "shotgun":
            box(root, Vector3(0.045, 0.14, 0.075), Vector3(0, -0.105, -0.225), edge, Vector3(0.20, 0, 0)).name="MagBody"
        box(pump, Vector3(0.085, 0.067, length * 0.33), Vector3(0, -0.025, -length * 0.61), polymer)
        for i in range(6):
            box(pump, Vector3(0.088, 0.014, 0.015), Vector3(0, -0.035, -length * 0.47 - i * 0.025), steel)
    var sight_height := 0.094
    if kind == "marksman":
        cylinder(root, 0.036, 0.18, Vector3(0, 0.102, -0.26), polymer)
        cylinder(root, 0.047, 0.035, Vector3(0, 0.102, -0.36), steel)
        # A raised mechanical sight clears the fixed optic geometry.
        sight_height = 0.175
        box(root, Vector3(0.026, 0.09, 0.035), Vector3(0, 0.111, -length * 0.70), steel)
        box(root, Vector3(0.05, 0.084, 0.04), Vector3(0, 0.113, -0.05), steel)
    box(slide, Vector3(0.012, 0.032, 0.016), Vector3(0, sight_height - 0.016, -length * 0.70), marker)
    box(slide, Vector3(0.05, 0.012, 0.04), Vector3(0, sight_height - 0.028, -0.05), steel)
    for side in [-1, 1]:
        box(slide, Vector3(0.017, 0.022, 0.04), Vector3(side * 0.0165, sight_height - 0.011, -0.05), steel)
    var sight := Marker3D.new()
    sight.name = "Sight"
    sight.position = Vector3(0, sight_height, -length * 0.70)
    root.add_child(sight)
    return root

# Hostages are independent of the playable teams.
static func character(team: int) -> Node3D:
    var root := Node3D.new()
    var uniform := material(Color("7d8285") if team == 0 else (Color("354549") if team == 2 else Color("554836")))
    var vest := material(Color("305c61") if team == 2 else Color("986334"), 0.12)
    var helmet := material(Color("233239") if team == 2 else Color("493522"), 0.32)
    var visor := material(Color("101b22"), 0.58, 0.2)
    var boot := material(Color("22282a"))
    box(root, Vector3(0.48, 0.54, 0.30), Vector3(0, 1.22, 0), uniform)
    box(root, Vector3(0.52, 0.39, 0.34), Vector3(0, 1.24, -0.035), vest)
    for i in range(3):
        box(root, Vector3(0.11, 0.17, 0.06), Vector3(-0.13 + i * 0.13, 1.20, -0.24), helmet)
    box(root, Vector3(0.43, 0.18, 0.30), Vector3(0, 0.90, 0), uniform)
    ball(root, 0.18, Vector3(0, 1.68, 0), helmet, 0.37)
    box(root, Vector3(0.30, 0.11, 0.12), Vector3(0, 1.66, -0.145), visor)
    box(root, Vector3(0.34, 0.06, 0.08), Vector3(0, 1.77, -0.155), helmet)
    for side in [-1, 1]:
        var shoulder := ball(root, 0.14, Vector3(side * 0.32, 1.43, 0), vest)
        shoulder.scale = Vector3(0.88, 1.2, 0.95)
        box(root, Vector3(0.16, 0.31, 0.17), Vector3(side * 0.32, 1.25, -0.10), uniform, Vector3(0.5, 0, 0))
        box(root, Vector3(0.15, 0.15, 0.22), Vector3(side * 0.24, 1.19, -0.29), boot)
        var leg := Node3D.new()
        leg.name = "LegL" if side < 0 else "LegR"
        leg.position = Vector3(side * 0.13, 0.80, 0)
        root.add_child(leg)
        box(leg, Vector3(0.21, 0.37, 0.22), Vector3(0, -0.17, 0), uniform)
        box(leg, Vector3(0.18, 0.33, 0.20), Vector3(0, -0.49, 0), uniform)
        box(leg, Vector3(0.20, 0.15, 0.30), Vector3(0, -0.72, -0.04), boot)
    return root

# Keep the hand sockets at the same origin as the other first-person props.
static func bomb_device(root: Node3D) -> void:
    var case_mat := material(Color("243139"),.45,.52)
    var bumper := material(Color("10191d"))
    var metal := material(Color("718086"),.65,.42)
    var orange := material(Color("ee8f32"),.2)
    var led := material(Color("ffb849"))
    led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var unit := Node3D.new()
    unit.name = "Terminal"
    unit.position = Vector3(0,-.015,-.16)
    root.add_child(unit)
    box(unit,Vector3(.191,.075,.237),Vector3.ZERO,case_mat)
    for side in [-1,1]:
        box(unit,Vector3(.023,.079,.247),Vector3(.09*side,0,0),bumper)
        box(unit,Vector3(.17,.08,.016),Vector3(0,0,.104*side),orange)
        for end in [-1,1]:
            cylinder(unit,.005,.004,Vector3(.09*side,.041,.09*end),metal,Vector3.ZERO)
    box(unit,Vector3(.149,.014,.063),Vector3(0,.039,-.055),bumper)
    var screen := Label3D.new()
    screen.name = "Display"
    screen.rotation.x = -PI/2
    screen.position = Vector3(0,.047,-.055)
    screen.text = "STBY"
    screen.font_size = 60
    screen.pixel_size = .00071
    screen.modulate = led.albedo_color
    screen.outline_size = 0
    unit.add_child(screen)
    for i in 12:
        var key := box(unit,Vector3(.023,.01,.021),Vector3((i%4-1.5)*.032,.04,.004+(i/4)*.03),orange if i==11 else metal)
        key.name = "Pad%d" % i
        var symbol := Label3D.new()
        symbol.text = "123+456-7890"[i]
        symbol.font_size = 32
        symbol.pixel_size = .00049
        symbol.outline_size = 0
        symbol.rotation.x = -PI/2
        symbol.position.y = .0054
        symbol.modulate = Color("10181c")
        symbol.visibility_range_end = 3.0
        key.add_child(symbol)
    var strip := box(unit,Vector3(.127,.008,.006),Vector3(0,.041,-.015),led)
    strip.name = "Light"

static func device_display(device:Node3D, message:String, tint:Color) -> void:
    var screen:Label3D = device.get_node("Terminal/Display")
    if screen.text == message and screen.modulate == tint: return
    screen.text = message
    screen.modulate = tint
    device.get_node("Terminal/Light").material_override.albedo_color = tint

static func kit_pack() -> Node3D:
    var root := Node3D.new()
    var cloth := material(Color("296175"))
    var stripe := material(Color("b7e5e9"))
    box(root,Vector3(.29,.095,.18),Vector3(0,.05,0),cloth)
    for x in [-.09,.09]:
        box(root,Vector3(.026,.10,.19),Vector3(x,.052,0),stripe)
    return root
