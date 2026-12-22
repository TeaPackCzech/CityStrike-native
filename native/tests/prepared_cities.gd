extends SceneTree

var failures:=0
var meshes:=0
var surfaces:=0
var colliders:=0

func _initialize()->void:
    run.call_deferred()

func check(ok:bool, label:String)->void:
    if not ok:
        failures+=1
        push_error(label)

func geometry(before:ArrayMesh,after:ArrayMesh,label:String)->void:
    if not before or not after:
        check(false,label+" missing geometry")
        return
    var a:Array=before.get("_surfaces")
    var b:Array=after.get("_surfaces")
    check(a.size()==b.size() and a.size()==before.get_surface_count(),label+" surface count")
    for i in mini(a.size(),b.size()):
        var lhs:Dictionary=a[i]
        var rhs:Dictionary=b[i]
        lhs.erase("material")
        rhs.erase("material")
        check(lhs==rhs,label+" exact mesh buffers "+str(i))
        surfaces+=1
    check((before.shadow_mesh==null)==(after.shadow_mesh==null),label+" shadow")
    if before.shadow_mesh and after.shadow_mesh:
        geometry(before.shadow_mesh,after.shadow_mesh,label+" shadow")

func run()->void:
    for id in ["litomysl","kvetnice"]:
        var before:Node3D=load("res://maps/"+id+"/"+id+".glb").instantiate()
        var after:Node3D=load("res://maps/prepared/"+id+"_city.scn").instantiate()
        var a:=before.find_children("*","MeshInstance3D",true,false)
        var b:=after.find_children("*","MeshInstance3D",true,false)
        check(a.size()==b.size() and a.size()>0,id+" mesh count")
        for part in a:
            var other:=after.find_child(str(part.name),true,false) as MeshInstance3D
            var label:String=str(id)+"/"+str(part.name)
            check(other!=null,label)
            if not other:continue
            check(part.transform==other.transform,label+" transform")
            check(part.layers==other.layers and part.cast_shadow==other.cast_shadow and part.lod_bias==other.lod_bias,label+" render settings")
            geometry(part.mesh,other.mesh,label)
            var key:=str(part.name).get_slice("_",0)
            if key in ["COLLISION","boundary","ground","walk"]:
                var prepared:ConcavePolygonShape3D=other.get_meta("prepared_collision")
                check(prepared and prepared.backface_collision and prepared.get_faces()==part.mesh.create_trimesh_shape().get_faces(),label+" triangle collider")
                colliders+=1
            meshes+=1
        before.free()
        after.free()
    print("CITIES_PREPARED meshes=",meshes," surfaces=",surfaces," colliders=",colliders," failures=",failures)
    quit(1 if failures>0 else 0)
