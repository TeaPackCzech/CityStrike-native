extends RefCounted

const ART="res://maps/art/"
const RENDER="res://maps/render/"
const SURFACES={"generic":0,"plaster":1,"wall":2,"tile":3,"paving":4,"deck":5}

static func configure(arena, city:Node3D) -> void:
    setup_environment(arena)
    var packed=load("res://maps/prepared/policka_city.scn") as PackedScene
    var scene=packed.instantiate() as Node3D
    scene.name="RenderedCity"
    var report:Dictionary=load("res://maps/prepared/policka.res").get_meta("render")
    var nodes:Dictionary={}
    for part in scene.find_children("*","MeshInstance3D",true,false):nodes[str(part.name)]=part
    var bases:Dictionary={}
    var pond:MeshInstance3D
    var terrain:MeshInstance3D
    for record in report.records:
        var node=nodes[record.name] as MeshInstance3D
        if record.base:bases[record.name]=node
        if record.source=="Water_pond": pond=node
        if record.source=="Terrain": terrain=node
    var count:=0
    var total_instances:=0
    var instances:=Node3D.new()
    instances.name="CityInstances"
    var asset_records:Dictionary={}
    for record in report.records:asset_records[record.name]=record
    for batch in report.instances:
        var base=bases[batch.base] as MeshInstance3D
        var info:Dictionary=asset_records[batch.base]
        var multi:=MultiMesh.new()
        multi.transform_format=MultiMesh.TRANSFORM_3D
        multi.use_colors=true
        multi.mesh=base.mesh
        multi.instance_count=int(batch.count)
        multi.buffer=batch.buffer
        var item:=MultiMeshInstance3D.new()
        item.name="CityAsset_%d"%count
        item.multimesh=multi
        var origin:Array=batch.origin
        item.position=Vector3(origin[0],origin[1],origin[2])
        item.cast_shadow=base.cast_shadow
        if info.parent=="Trees_Policka" or str(info.parent).begins_with("Grass") or info.parent=="Shrubs_Park":
            item.extra_cull_margin=.32
        instances.add_child(item)
        if str(info.parent).begins_with("Grass") or str(info.parent)=="Shrubs_Park":
            item.layers=1<<17
            item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if str(info.source).contains("jemná stébla"):
            item.visibility_range_end=55.0
            item.visibility_range_end_margin=16.0
            item.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
        count+=1
        total_instances+=multi.instance_count
    for base in bases.values():base.free()
    assert(is_instance_valid(terrain),"Missing original terrain mesh")
    arena.mesh_collider(terrain,4,terrain.get_meta("prepared_collision"))
    assert(is_instance_valid(pond),"Missing original pond mesh")
    var water=pond.get_active_material(0) as ShaderMaterial
    var reflection=preload("res://maps/render/pond_reflection.gd").new()
    arena.pond_reflection=reflection
    reflection.name="PondReflection"
    var surroundings=load("res://maps/architecture/district.glb").instantiate()
    scene.add_child(surroundings)
    var outer:MeshInstance3D=surroundings.find_children("*","MeshInstance3D",true,false)[0]
    var perimeter:MeshInstance3D=scene.find_child("ART_mesh_147",true,false)
    var exterior=ShaderMaterial.new()
    exterior.shader=preload("res://maps/architecture/district.gdshader")
    outer.material_override=exterior
    outer.cast_shadow=perimeter.cast_shadow
    outer.lod_bias=perimeter.lod_bias
    perimeter.hide()
    var atelier:Node3D=load("res://maps/architecture/architecture.glb").instantiate()
    atelier.name="AtelierPolicka"
    var storefronts:Node3D=load("res://maps/architecture/shopfront.glb").instantiate()
    atelier.add_child(storefronts)
    for part in atelier.find_children("*","MeshInstance3D",true,false):
        part.lod_bias=2.0
        for face in part.mesh.get_surface_count():
            var finish=part.mesh.surface_get_material(face)
            if finish is StandardMaterial3D:
                finish.vertex_color_use_as_albedo=true
    preload("res://maps/visibility/chunks.gd").install(scene)
    city.add_child(scene)
    city.add_child(instances)
    city.add_child(reflection)
    reflection.setup(pond,water,arena.environment)
    city.add_child(atelier)
    preload("res://maps/visibility/visibility.gd").install(city)
    print("Atelier Policka ",atelier.find_children("*","MeshInstance3D",true,false).size()," architectural meshes")
    print("Polička rendered scene: ",report.records.size()," exact source meshes; ",total_instances," instances; ",int(report.renderedTriangles)," triangles; ",count," cull groups")

static func setup_environment(arena) -> void:
    var sky_material:=ShaderMaterial.new()
    sky_material.shader=preload("res://maps/policka_sky.gdshader")
    sky_material.set_shader_parameter("horizon",load(ART+"horizon.hdr"))
    sky_material.set_shader_parameter("reflections",load(ART+"reflections.hdr"))
    var sky:=Sky.new()
    sky.sky_material=sky_material
    sky.radiance_size=Sky.RADIANCE_SIZE_256
    var env:Environment=arena.environment
    env.sky=sky
    env.tonemap_mode=Environment.TONE_MAPPER_ACES
    env.tonemap_exposure=1.02
    env.tonemap_white=6.0
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("b1ccf6")
    env.ambient_light_energy=.55
    env.ambient_light_sky_contribution=.50
    env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
    env.fog_light_color=Color("a0afbf")
    env.fog_density=.00057
    env.fog_sky_affect=0.0
    env.ssao_enabled=true
    env.ssao_radius=.61
    env.ssao_intensity=2.1
    env.ssao_power=2.2
    env.ssao_detail=1.0
    env.ssao_sharpness=.9
    env.ssao_light_affect=.68
    env.adjustment_enabled=true
    env.adjustment_saturation=1.055
    env.adjustment_contrast=1.035
    env.glow_enabled=true
    env.glow_intensity=.10
    env.glow_bloom=.08
    env.glow_hdr_threshold=1.2
    var sun:DirectionalLight3D=arena.light
    sun.look_at_from_position(Vector3(-.84,.46,-.64)*545.0,Vector3.ZERO)
    sun.light_energy=2.15
    sun.light_color=Color("ffdfa9")
    sun.directional_shadow_max_distance=115.0
    sun.shadow_bias=.012
    sun.shadow_normal_bias=.24
    sun.directional_shadow_split_1=.09
    sun.directional_shadow_split_2=.26
    sun.directional_shadow_split_3=.58
    sun.directional_shadow_blend_splits=true

static func ground_material() -> ShaderMaterial:
    var material:=ShaderMaterial.new()
    material.shader=preload("res://maps/ground_preview.gdshader")
    material.set_shader_parameter("baked_visibility",load(RENDER+"sky_visibility.png"))
    for pair in [["mask_map","mask.png"],["lawn","leafy_grass.webp"],["macro_lawn","aerial_grass_rock.webp"],["tarmac","asphalt_06.webp"],["pavers","square_concrete_pavers.webp"]]:
        material.set_shader_parameter(pair[0],load(ART+pair[1]))
    for pair in [["ground_ao","groundAO.png"],["lawn_normal","lawnN.png"],["road_normal","roadN.png"],["paving_normal","paversN.png"]]:
        material.set_shader_parameter(pair[0],load(RENDER+pair[1]))
    return material

static func convert_material(source:Material, info:Dictionary, originals:Dictionary) -> Material:
    var original=source as StandardMaterial3D
    assert(original,"Unexpected visual material type")
    if str(info.kind) in ["foliage","bark","grass"] or source.resource_name=="ART_017_standard":
        return preload("res://maps/flora/vegetation.gd").convert(original,info,originals)
    var params:Dictionary=info.params
    var material:=ShaderMaterial.new()
    match str(info.kind):
        "ground":return ground_material()
        "water":material.shader=preload("res://maps/policka_water.gdshader")
        "surface":
            material.shader=preload("res://maps/render/surface.gdshader")
            material.set_shader_parameter("baked_visibility",load(RENDER+"sky_visibility.png"))
            material.set_shader_parameter("surface_map",original.albedo_texture)
            material.set_shader_parameter("normal_map",original.normal_texture)
            material.set_shader_parameter("bump_strength",original.normal_scale)
            material.set_shader_parameter("roughness",original.roughness)
            material.set_shader_parameter("family",SURFACES[str(params.family)])
            material.set_shader_parameter("tint",float(params.get("tint",.012)))
        "glass_interior":
            material.shader=preload("res://maps/render/interior_glass.gdshader")
            material.set_shader_parameter("room_map",original.albedo_texture)
        "car":
            material.shader=preload("res://maps/render/car.gdshader")
            material.set_shader_parameter("plate_map",original.albedo_texture)
        _:
            original.vertex_color_use_as_albedo=true
            original.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
            return original
    material.resource_name=source.resource_name
    return material
