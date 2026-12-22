extends RefCounted

# ART_016 and ART_017 are the world-space coordinates of each attached shoot
# and its wooden axis. Crown meshes and shrubs have per-instance root origins.
static func convert(original:StandardMaterial3D,info:Dictionary,originals:Dictionary) -> ShaderMaterial:
    var result := ShaderMaterial.new()
    var tag := original.resource_name
    result.resource_name=tag
    match str(info.kind):
        "foliage":
            result.shader=preload("res://maps/flora/canopy.gdshader")
            result.set_shader_parameter("leaf_map",original.albedo_texture)
            result.set_shader_parameter("twig_map",originals["ART_015_foliage"].albedo_texture)
            result.set_shader_parameter("cutoff",float(info.params.cutoff))
            result.set_shader_parameter("branch",bool(info.params.branch))
            result.set_shader_parameter("shrub",tag in ["ART_041_foliage","ART_042_foliage"])
            result.set_shader_parameter("world_space_shoot",tag=="ART_016_foliage")
        "bark":
            result.shader=preload("res://maps/flora/wood.gdshader")
            result.set_shader_parameter("bark_map",original.albedo_texture)
            result.set_shader_parameter("tint",original.albedo_color)
            result.set_shader_parameter("shrub",tag=="ART_040_bark")
        "grass":
            result.shader=preload("res://maps/flora/meadow.gdshader")
            result.set_shader_parameter("fine",tag=="ART_039_grass")
            result.set_shader_parameter("edging",tag in ["ART_031_grass","ART_050_grass"])
        _:
            assert(tag=="ART_017_standard","Unrecognized plant material")
            result.shader=preload("res://maps/flora/shoot.gdshader")
            result.set_shader_parameter("tint",original.albedo_color)
    return result
