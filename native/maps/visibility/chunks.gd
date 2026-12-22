extends RefCounted

# Must be called after the original materials and render flags are bound.
# The static source is untouched, so disabling the hook is enough for an A/B test.
static func install(scene: Node3D) -> void:
    var packed := load("res://maps/prepared/policka_canopy.scn") as PackedScene
    var cells := packed.instantiate() as Node3D
    var originals: Dictionary = {}
    var count := 0
    for each in cells.find_children("Cell_*", "MeshInstance3D", true, false):
        var chunk := each as MeshInstance3D
        var token := String(chunk.name).get_slice("_", 1)
        var source_name := "ART_mesh_" + token
        if not originals.has(source_name):
            originals[source_name] = scene.find_child(source_name, true, false)
        var source := originals[source_name] as MeshInstance3D
        assert(source != null and source.material_override != null and not source.visible)
        assert(chunk.mesh.get_surface_count() == 1)
        chunk.material_override = source.material_override
        chunk.layers = source.layers
        chunk.cast_shadow = source.cast_shadow
        chunk.lod_bias = source.lod_bias
        chunk.extra_cull_margin = maxf(.4,source.extra_cull_margin)
        chunk.gi_mode = source.gi_mode
        chunk.visibility_range_end = source.visibility_range_end
        chunk.visibility_range_end_margin = source.visibility_range_end_margin
        chunk.visibility_range_fade_mode = source.visibility_range_fade_mode
        count += 1
    if count != 96 or originals.size() != 11:
        push_error("Polička canopy import failed. Expected 96 cells from 11 source meshes.")
        cells.free()
        return
    cells.name = "CanopyCells"
    scene.add_child(cells)
    for source in originals.values():
        source.hide()
    print("Polička canopy spatial split. ", count, " cells from ", originals.size(), " sources.")
