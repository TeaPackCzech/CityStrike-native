extends RefCounted

# One static resource for the world. The viewport flag is local, so a
# separate map preview or reflection camera can be profiled independently.
static func install(city: Node3D) -> void:
    var walls := OccluderInstance3D.new()
    walls.name = "OpaqueWalls"
    walls.occluder = load("res://maps/visibility/opaque_walls.tres")
    city.add_child(walls)
    if city.is_inside_tree():
        city.get_viewport().use_occlusion_culling = true
    else:
        city.tree_entered.connect(func(): city.get_viewport().use_occlusion_culling = true, CONNECT_ONE_SHOT)
