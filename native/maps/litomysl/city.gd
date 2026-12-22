extends RefCounted

const Art = preload("res://maps/policka_visual.gd")
const PATH = "res://maps/litomysl/"

# Only the authored source meshes are shared. Terrain, facades, collisions,
# contact shadows and the instance transforms are specific to this city.
static func configure(arena) -> void:
    Art.setup_environment(arena)
    var city:Node3D = load("res://maps/prepared/litomysl_city.scn").instantiate()
    var scenery:Resource=load("res://maps/prepared/scenery.res")
    var tiles:Resource=load("res://maps/prepared/litomysl.res")
    var library:Dictionary=scenery.get_meta("meshes")
    var originals:Dictionary=scenery.get_meta("originals")
    var materials_info:Dictionary=scenery.get_meta("materials")
    var counts:Dictionary=tiles.get_meta("counts")
    var surfaces:Dictionary = {}
    var materials := {"plaster":"ART_001_surface","stone":"ART_008_surface","tile":"ART_003_surface","wood":"ART_006_surface","glass":"ART_021_glass_interior"}
    for key in materials:
        var tag:String = materials[key]
        var shader:ShaderMaterial = Art.convert_material(originals[tag],materials_info[tag],originals)
        if key!="glass": shader.set_shader_parameter("baked_visibility",load(PATH+"relief.png"))
        surfaces[key] = shader
    for key in ["metal","lamp","sign","hill"]:
        var mat := StandardMaterial3D.new()
        mat.vertex_color_use_as_albedo = true
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        mat.roughness = .42 if key=="metal" else .62
        if key=="metal": mat.metallic = .48
        if key=="lamp":
            mat.emission_enabled = true
            mat.emission = Color("ffce79")
            mat.emission_energy_multiplier = .53
        if key=="sign":
            mat.albedo_texture = load(PATH+"signs.png")
            mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        surfaces[key] = mat
    var ground := Art.ground_material()
    ground.shader = preload("res://maps/litomysl/paving.gdshader")
    ground.set_shader_parameter("mask_map",load(PATH+"layout.png"))
    ground.set_shader_parameter("ground_ao",load(PATH+"contact.png"))
    surfaces.ground = ground
    for part in city.find_children("*","MeshInstance3D",true,false):
        var key := str(part.name).get_slice("_",0)
        if key=="COLLISION":
            arena.mesh_collider(part,1,part.get_meta("prepared_collision"))
            part.hide()
            continue
        if key=="ground": arena.mesh_collider(part,4,part.get_meta("prepared_collision"))
        part.material_override = surfaces[key]
        part.lod_bias = 2.0
    var batches:Dictionary=tiles.get_meta("groups")
    var converted:Dictionary = {}
    for entry in batches.values():
        var mesh:Mesh = library[entry[1]]
        var original:Material = mesh.surface_get_material(0)
        var tag := original.resource_name
        if not converted.has(tag):
            converted[tag] = Art.convert_material(original,materials_info[tag],originals)
        var multi := MultiMesh.new()
        multi.transform_format = MultiMesh.TRANSFORM_3D
        multi.mesh = mesh
        var transforms:PackedFloat32Array=entry[2]
        multi.instance_count = transforms.size() / 12
        multi.buffer = transforms
        var item := MultiMeshInstance3D.new()
        item.multimesh = multi
        item.material_override = converted[tag]
        item.extra_cull_margin = .34
        if materials_info[tag].kind=="grass":
            item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            item.visibility_range_end = 90
        city.add_child(item)
    arena.add_child(city)
    print("Litomyšl / trees ",counts.trees," cars ",counts.cars," grass ",counts.grass," shrubs ",counts.shrubs)
