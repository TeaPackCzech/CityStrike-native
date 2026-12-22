extends SceneTree

# The visible city, using the same imported meshes, material converter and
# settings as the live map. Keep the 96 original canopy cells in their own file.
# The hidden, unsplit canopy needs only its draw settings, not a second upload.
const Art = preload("res://maps/policka_visual.gd")
const OUTPUT := "res://maps/prepared/policka_city.scn"

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene:Node3D=load("res://maps/render/policka_render.glb").instantiate()
    var canopy:PackedScene=load("res://maps/visibility/canopy.glb")
    var chunks:Node3D=canopy.instantiate()
    if ResourceSaver.save(canopy,"res://maps/prepared/policka_canopy.scn")!=OK:
        push_error("Could not save uncompressed canopy")
        scene.free()
        chunks.free()
        quit(1)
        return
    var result:=prepare(scene,chunks)
    scene.free()
    chunks.free()
    quit(0 if result else 1)

func prepare(scene:Node3D, chunks:Node3D) -> bool:
    var report:Dictionary=load("res://maps/prepared/policka.res").get_meta("render")
    var split:Dictionary={}
    var cells:=chunks.find_children("Cell_*","MeshInstance3D",true,false)
    for cell in cells:
        split["ART_mesh_"+String(cell.name).get_slice("_",1)]=true
    if cells.size()!=96 or split.size()!=11:
        push_error("Unexpected canopy layout. Check the visibility export.")
        return false
    var nodes:Dictionary={}
    var originals:Dictionary={}
    for part in scene.find_children("*","MeshInstance3D",true,false):
        nodes[str(part.name)]=part
        for face in part.mesh.get_surface_count():
            var mat:Material=part.mesh.surface_get_material(face)
            if mat and not originals.has(mat.resource_name):
                var local:Material=mat.duplicate()
                local.resource_name=mat.resource_name
                originals[mat.resource_name]=local
    var converted:Dictionary={}
    for id in originals:
        if not report.materials.has(id):
            push_error("Unknown material "+str(id))
            return false
        converted[id]=Art.convert_material(originals[id],report.materials[id],originals)
    var saved:=0
    var terrain:MeshInstance3D
    for record in report.records:
        var node:=nodes.get(record.name) as MeshInstance3D
        if not node or not node.mesh:
            push_error("Missing mesh "+str(record.name))
            return false
        var source:=node.mesh
        if split.has(record.name):
            if record.base or source.get_surface_count()!=1:
                push_error("Unexpected source for canopy cell "+str(record.name))
                return false
            node.material_override=converted[source.surface_get_material(0).resource_name]
            node.mesh=null
            node.hide()
            saved+=int(record.triangles)
            split.erase(record.name)
        else:
            # Copy the imported ArrayMesh, preserving LOD, tangents and shadow data.
            var mesh:Mesh=source.duplicate()
            for face in source.get_surface_count():
                var mat:=source.surface_get_material(face)
                if mat:mesh.surface_set_material(face,converted[mat.resource_name])
            node.mesh=mesh
        node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if record.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if str(record.parent) in ["Walls_Masonry","Walls_Sculptures","Walls_Arches"]:node.lod_bias=8.0
        elif not record.base:node.lod_bias=2.0
        if str(record.parent).begins_with("Grass") or str(record.source).contains("Koncové výhonky"):
            node.layers=1<<17
            node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if record.base:node.hide()
        if record.source=="Terrain":terrain=node
    if not split.is_empty() or not terrain or nodes.size()!=report.records.size():
        push_error("Incomplete prepared scene")
        return false
    # Avoid a GPU readback of the whole terrain when the first match starts.
    var collider:=terrain.mesh.create_trimesh_shape()
    if not collider:
        push_error("Could not build terrain collision")
        return false
    collider.backface_collision=true
    terrain.set_meta("prepared_collision",collider)
    scene.scene_file_path=""
    var packed:=PackedScene.new()
    if packed.pack(scene)!=OK or ResourceSaver.save(packed,OUTPUT)!=OK:
        push_error("Could not save "+OUTPUT)
        return false
    for dependency in ResourceLoader.get_dependencies(OUTPUT):
        if dependency.contains("policka_render.glb"):
            push_error("Prepared city still loads its source scene")
            return false
    print("Baked Polička ",nodes.size()," nodes, ",cells.size()," canopy cells, ",saved," duplicate triangles omitted, ",FileAccess.open(OUTPUT,FileAccess.READ).get_length()," bytes")
    return true
