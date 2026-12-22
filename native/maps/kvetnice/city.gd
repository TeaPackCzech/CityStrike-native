extends RefCounted

const Art = preload("res://maps/policka_visual.gd")
const Reflection = preload("res://maps/render/pond_reflection.gd")
const DIR := "res://maps/kvetnice/"
const MATERIALS := {
    "plaster":"ART_001_surface", "stone":"ART_008_surface", "tile":"ART_003_surface",
    "wood":"ART_006_surface", "glass":"ART_021_glass_interior", "deck":"ART_010_surface"
}

static func configure(arena:CityArena) -> void:
    Art.setup_environment(arena)
    var city:Node3D = load("res://maps/prepared/kvetnice_city.scn").instantiate()
    city.name = "Kvetnice"
    # Copy references, never change the shared Polička meshes or their materials.
    var scenery:Resource=load("res://maps/prepared/scenery.res")
    var tiles:Resource=load("res://maps/prepared/kvetnice.res")
    var library:Dictionary=scenery.get_meta("meshes")
    var originals:Dictionary=scenery.get_meta("originals")
    var materials_info:Dictionary=scenery.get_meta("materials")
    var counts:Dictionary=tiles.get_meta("counts")
    var surfaces := {}
    for key in MATERIALS:
        var tag:String = MATERIALS[key]
        var shader:ShaderMaterial = Art.convert_material(originals[tag],materials_info[tag],originals)
        if key!="glass": shader.set_shader_parameter("baked_visibility",load(DIR+"relief.png"))
        surfaces[key] = shader
    for key in ["metal","lamp","sign","flower","canvas"]:
        var mat := StandardMaterial3D.new()
        mat.vertex_color_use_as_albedo = true
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        mat.roughness = .41 if key=="metal" else .85
        if key=="metal": mat.metallic = .46
        if key=="lamp":
            mat.emission_enabled = true
            mat.emission = Color("ffc479")
            mat.emission_energy_multiplier = 1.4
        if key=="sign":
            mat.albedo_texture = load(DIR+"signs.png")
            mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        if key in ["flower","canvas"]:
            mat.backlight_enabled = true
            mat.backlight = Color(.22,.19,.12)
        surfaces[key] = mat
    var ground := Art.ground_material()
    ground.shader = preload("res://maps/kvetnice/ground.gdshader")
    ground.set_shader_parameter("mask_map",load(DIR+"layout.png"))
    ground.set_shader_parameter("ground_ao",load(DIR+"contact.png"))
    ground.set_shader_parameter("markings",load(DIR+"markings.png"))
    surfaces.ground = ground
    surfaces.walk = surfaces.deck
    var water := ShaderMaterial.new()
    water.shader = preload("res://maps/policka_water.gdshader")
    surfaces.lake = water
    var lake:MeshInstance3D
    for part in city.find_children("*","MeshInstance3D",true,false):
        var key := str(part.name).get_slice("_",0)
        if key in ["COLLISION","boundary"]:
            arena.mesh_collider(part,8 if key=="boundary" else 1,part.get_meta("prepared_collision"))
            part.hide()
            continue
        if key in ["ground","walk"]: arena.mesh_collider(part,4,part.get_meta("prepared_collision"))
        part.material_override = surfaces[key]
        part.lod_bias = 2.5
        if key=="lake":
            part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            lake=part
        elif key=="flower":
            part.layers = 1<<17
            part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            part.visibility_range_end = 96
    place_instances(city,tiles.get_meta("groups"),library,materials_info,originals)
    # Attach only after all final materials, masks and visibility ranges are set.
    arena.add_child(city)
    var reflection:=Reflection.new()
    arena.pond_reflection=reflection
    reflection.name="PondReflection"
    city.add_child(reflection)
    reflection.setup(lake,water,arena.environment)
    print("Květnice / trees ",counts.trees," shrubs ",counts.shrubs," herbs ",counts.herbs," cars ",counts.cars)

# Precomputed tiles retain the exact instance order, transforms and culling bounds.
static func place_instances(city:Node3D,batches:Dictionary,library:Dictionary,materials:Dictionary,originals:Dictionary) -> void:
    var converted := {}
    for tile in batches:
        var entry:Array = batches[tile]
        var mesh:Mesh = library[entry[1]]
        var source:Material = mesh.surface_get_material(0)
        var tag := source.resource_name
        if entry[0]=="stones":
            tag="kvetnice_granite"
        if tag=="kvetnice_granite" and not converted.has(tag):
            var rock := ShaderMaterial.new()
            rock.shader = preload("res://maps/kvetnice/granite.gdshader")
            converted[tag] = rock
        elif not converted.has(tag):
            converted[tag] = Art.convert_material(source,materials[tag],originals)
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
        if entry[0] in ["herbs","shrubs","stones"]:
            item.layers = 1<<17
            item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            item.visibility_range_end = 66 if tile.x==130 else (90 if entry[0]=="herbs" else 156)
        city.add_child(item)
