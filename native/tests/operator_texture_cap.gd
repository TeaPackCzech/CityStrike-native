extends SceneTree

var issues:=0
var mesh_count:=0
var bone_count:=0
var track_count:=0
var textures:Dictionary={}

func _initialize()->void:
    run.call_deferred()

func check(ok:bool,label:String)->void:
    if not ok:
        issues+=1
        push_error(label)

func compare_mesh(a:Mesh,b:Mesh,label:String)->void:
    check(a!=null and b!=null,label+" mesh")
    if not a or not b:return
    var x:Array=a.get("_surfaces")
    var y:Array=b.get("_surfaces")
    check(x.size()==y.size(),label+" surface count")
    for s in mini(x.size(),y.size()):
        var lhs:Dictionary=x[s]
        var rhs:Dictionary=y[s]
        lhs.erase("material")
        rhs.erase("material")
        check(lhs==rhs,label+" vertices/indices/LOD "+str(s))
        var mat:Material=b.surface_get_material(s)
        if mat:
            for property in mat.get_property_list():
                if not str(property.name).ends_with("_texture"):continue
                var tex=mat.get(property.name)
                if tex is Texture2D:
                    check(tex.get_width()<=1920 and tex.get_height()<=1080,label+" FHD "+str(property.name))
                    textures[tex.resource_path]=Vector2i(tex.get_width(),tex.get_height())
    check((a.shadow_mesh==null)==(b.shadow_mesh==null),label+" shadow")
    if a.shadow_mesh and b.shadow_mesh:
        compare_mesh(a.shadow_mesh,b.shadow_mesh,label+" shadow")

func run()->void:
    var old_dir:=OS.get_cmdline_user_args()[0]
    for id in ["policie_stit","policie_filtr","terorista_zmije","terorista_mraz"]:
        var previous:PackedScene
        for file in DirAccess.get_files_at(old_dir):
            if file.begins_with(id+".glb-") and file.ends_with(".scn"):
                previous=load(old_dir.path_join(file))
        check(previous!=null,id+" baseline")
        if not previous:continue
        var a:=previous.instantiate()
        var b:Node=load("res://operators/"+id+".glb").instantiate()
        for mesh in a.find_children("*","MeshInstance3D",true,false):
            var other:=b.get_node_or_null(a.get_path_to(mesh)) as MeshInstance3D
            check(other!=null,id+" mesh node "+str(mesh.name))
            if other:
                compare_mesh(mesh.mesh,other.mesh,id+"/"+str(mesh.name))
                check(mesh.transform==other.transform,id+" mesh transform")
                mesh_count+=1
        for skel in a.find_children("*","Skeleton3D",true,false):
            var other:=b.get_node_or_null(a.get_path_to(skel)) as Skeleton3D
            check(other!=null and skel.get_bone_count()==other.get_bone_count(),id+" skeleton")
            if other:
                for i in mini(skel.get_bone_count(),other.get_bone_count()):
                    check(skel.get_bone_name(i)==other.get_bone_name(i) and skel.get_bone_parent(i)==other.get_bone_parent(i) and skel.get_bone_rest(i)==other.get_bone_rest(i),id+" bone "+str(i))
                    bone_count+=1
        for ap in a.find_children("*","AnimationPlayer",true,false):
            var other:=b.get_node_or_null(a.get_path_to(ap)) as AnimationPlayer
            check(other!=null and ap.get_animation_list()==other.get_animation_list(),id+" animation list")
            if not other:continue
            for key in ap.get_animation_list():
                var x:Animation=ap.get_animation(key)
                var y:Animation=other.get_animation(key)
                check(x.length==y.length and x.get_track_count()==y.get_track_count(),id+" animation "+str(key))
                for i in mini(x.get_track_count(),y.get_track_count()):
                    check(x.track_get_type(i)==y.track_get_type(i) and x.track_get_path(i)==y.track_get_path(i) and x.track_get_key_count(i)==y.track_get_key_count(i),id+" track "+str(i))
                    for j in mini(x.track_get_key_count(i),y.track_get_key_count(i)):
                        check(x.track_get_key_time(i,j)==y.track_get_key_time(i,j) and x.track_get_key_value(i,j)==y.track_get_key_value(i,j),id+" key "+str(i)+"/"+str(j))
                    track_count+=1
        a.free()
        b.free()
    check(mesh_count>0 and bone_count>0 and track_count>0 and textures.size()>0,"nonempty audit")
    print("OPERATOR_CAP meshes=",mesh_count," bones=",bone_count," tracks=",track_count," textures=",textures.size()," failures=",issues)
    quit(1 if issues else 0)
