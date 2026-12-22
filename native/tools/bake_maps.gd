extends SceneTree

# Run after the asset import. Build the tile buffers in original object order.
# Godot MultiMesh stores three rows of a 3x4 transform with the origin last.
const OUT := "res://maps/prepared/"
var needed:Dictionary={}
var failed:=false

func _initialize()->void:
    run.call_deferred()

func save_asset(name:String,data:Dictionary)->void:
    var resource:=Resource.new()
    for key in data:resource.set_meta(key,data[key])
    var dest:=OUT+name+".res"
    if ResourceSaver.save(resource,dest,ResourceSaver.FLAG_COMPRESS)!=OK:
        failed=true
        push_error("Could not save "+dest)
        return
    print("Baked ",dest," ",FileAccess.open(dest,FileAccess.READ).get_length()," B")

func bake_tiles(id:String)->void:
    var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/"+id+"_objects.json"))
    var groups:Dictionary={}
    var counts:Dictionary={}
    for key in data:
        counts[key]=data[key].size()
        var size:=64.0 if id=="litomysl" else (36.0 if key=="herbs" else 72.0)
        for row in data[key]:
            var origin:=Vector3(row[1],row[2],row[3])
            var source:=int(row[0])
            var basis:Basis
            if key=="cars":
                var up:=Vector3(-row[5],1,-row[6]).normalized()
                basis=Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,-row[4])
            else:
                basis=Basis(Vector3.UP,row[6])*Basis.from_scale(Vector3(row[4],row[5],row[4]))
            var count:=1
            if key in ["trees","shrubs"]:
                source=(6 if key=="trees" else 131)+source*3
                count=3
            var matrix:=PackedFloat32Array([basis.x.x,basis.y.x,basis.z.x,origin.x,
                basis.x.y,basis.y.y,basis.z.y,origin.y,basis.x.z,basis.y.z,basis.z.z,origin.z])
            for offset in count:
                var tile:=Vector3i(source+offset,floori(origin.x/size),floori(origin.z/size))
                if not groups.has(tile):
                    var tag:=("ART_car_" if key=="cars" else "ART_base_")+str(tile.x)
                    needed[tag]=true
                    groups[tile]=[key,tag,PackedFloat32Array()]
                groups[tile][2].append_array(matrix)
    save_asset(id,{"groups":groups,"counts":counts})

func run()->void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
    for id in ["litomysl","kvetnice"]:bake_tiles(id)
    var scene:Node=load("res://maps/render/policka_render.glb").instantiate()
    var sources:Dictionary={}
    var meshes:Dictionary={}
    var tags:Dictionary={}
    for part in scene.find_children("*","MeshInstance3D",true,false):
        var mesh:Mesh=part.mesh
        for i in mesh.get_surface_count():
            var mat:=mesh.surface_get_material(i)
            if mat:sources[mat.resource_name]=mat
        if needed.has(str(part.name)):
            # Local subresources keep the shared file independent of the city.
            meshes[str(part.name)]=mesh.duplicate()
            for i in mesh.get_surface_count():
                var mat:=mesh.surface_get_material(i)
                if mat:tags[mat.resource_name]=true
    for name in ["ART_001_surface","ART_008_surface","ART_003_surface","ART_006_surface","ART_021_glass_interior","ART_010_surface","ART_015_foliage"]:
        tags[name]=true
    if meshes.size()!=needed.size():
        push_error("Incomplete scenery library")
        scene.free()
        quit(1)
        return
    var originals:Dictionary={}
    for name in tags:
        originals[name]=sources[name].duplicate()
        originals[name].resource_name=name
    for mesh in meshes.values():
        for i in mesh.get_surface_count():
            var mat:Material=mesh.surface_get_material(i)
            if mat:mesh.surface_set_material(i,originals[mat.resource_name])
    var report:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/policka_render.json"))
    save_asset("scenery",{"meshes":meshes,"originals":originals,"materials":report.materials})
    for batch in report.instances:
        batch.buffer=Marshalls.base64_to_raw(batch.buffer).to_float32_array()
        if batch.buffer.size()!=int(batch.count)*16:
            push_error("Invalid Polička instance data")
            failed=true
    save_asset("policka",{"render":report})
    print("Scenery ",meshes.size()," original meshes, ",originals.size()," original materials")
    scene.free()
    for path in ResourceLoader.get_dependencies(OUT+"scenery.res"):
        if path.contains("policka_render.glb"):
            push_error("Unwanted scene dependency "+path)
            failed=true
    quit(1 if failed else 0)
