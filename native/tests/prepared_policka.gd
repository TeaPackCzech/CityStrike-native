extends SceneTree
# Compare the compiled city with the imported source, including LOD buffers,
# shadow meshes, shader inputs, the terrain collider and all canopy bindings.
const Art = preload("res://maps/policka_visual.gd")
var failures:=0
var surfaces:=0
var uniforms:=0
var copies:=0
var shadows:=0

func _initialize()->void:
    run.call_deferred()

func check(ok:bool, detail:String)->void:
    if not ok:
        push_error(detail)
        failures+=1

func geometry(a:ArrayMesh,b:ArrayMesh,label:String)->void:
    if not a or not b:
        check(false,label+" missing geometry")
        return
    var raw_a:Array=a.get("_surfaces")
    var raw_b:Array=b.get("_surfaces")
    check(raw_a.size()==raw_b.size() and raw_a.size()==a.get_surface_count(),label+" surface count")
    for i in mini(raw_a.size(),raw_b.size()):
        var lhs:Dictionary=raw_a[i]
        var rhs:Dictionary=raw_b[i]
        lhs.erase("material")
        rhs.erase("material")
        check(lhs.has("vertex_data") and lhs==rhs,label+" vertex, index, LOD, attribute buffers "+str(i))
        surfaces+=1
    check((a.shadow_mesh==null)==(b.shadow_mesh==null),label+" shadow")
    if a.shadow_mesh and b.shadow_mesh:
        shadows+=1
        geometry(a.shadow_mesh,b.shadow_mesh,label+" shadow")

func material(a:Material,b:Material,label:String)->void:
    check(a!=null and b!=null and a.get_class()==b.get_class(),label+" material")
    if a is ShaderMaterial and b is ShaderMaterial:
        check(a.shader.code==b.shader.code,label+" shader")
        var re:=RegEx.new()
        re.compile("\\buniform\\s+\\w+\\s+(\\w+)")
        for found in re.search_all(a.shader.code):
            var key:String=found.get_string(1)
            var left=a.get_shader_parameter(key)
            var right=b.get_shader_parameter(key)
            if left is Resource and right is Resource:
                check(left.resource_path==right.resource_path,label+" texture "+key)
            elif left is float and right is float:
                check(is_equal_approx(left,right),label+" scalar "+key)
            else:
                check(left==right,label+" parameter "+key)
            uniforms+=1
    elif a is StandardMaterial3D and b is StandardMaterial3D:
        for key in ["albedo_color","albedo_texture","normal_texture","texture_filter","vertex_color_use_as_albedo","roughness","metallic","transparency","cull_mode"]:
            check(a.get(key)==b.get(key),label+" standard material "+key)

func run()->void:
    var source:Node=load("res://maps/render/policka_render.glb").instantiate()
    var prepared:Node=load("res://maps/prepared/policka_city.scn").instantiate()
    var report:Dictionary=load("res://maps/prepared/policka.res").get_meta("render")
    var originals:Dictionary={}
    var converted:Dictionary={}
    for part in source.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            var mat:Material=part.mesh.surface_get_material(i)
            if mat and not originals.has(mat.resource_name):originals[mat.resource_name]=mat
    for id in originals:converted[id]=Art.convert_material(originals[id],report.materials[id],originals)
    var names:Dictionary={}
    var canopy:Node=load("res://maps/visibility/canopy.glb").instantiate()
    var cells:=canopy.find_children("Cell_*","MeshInstance3D",true,false)
    for cell in cells:names["ART_mesh_"+String(cell.name).get_slice("_",1)]=true
    check(cells.size()==96 and names.size()==11,"canopy split")
    var fast_canopy:Node=load("res://maps/prepared/policka_canopy.scn").instantiate()
    var fast_cells:=fast_canopy.find_children("Cell_*","MeshInstance3D",true,false)
    check(fast_cells.size()==cells.size(),"fast canopy count")
    for original in cells:
        var fast:=fast_canopy.find_child(str(original.name),true,false) as MeshInstance3D
        check(fast!=null,"missing canopy cell "+str(original.name))
        if fast:
            check(original.transform==fast.transform,str(original.name)+" transform")
            geometry(original.mesh,fast.mesh,str(original.name))
    fast_canopy.free()
    var all:=0
    var terrain:=false
    for record in report.records:
        var key:String=record.name
        var before:=source.find_child(key,true,false) as MeshInstance3D
        var after:=prepared.find_child(key,true,false) as MeshInstance3D
        if not before or not after:
            check(false,"Missing node "+key)
            continue
        check(before.transform==after.transform,key+" transform")
        if names.has(key):
            check(not after.visible and after.mesh==null,key+" redundant canopy data")
            material(converted[before.mesh.surface_get_material(0).resource_name],after.material_override,key)
            copies+=1
        else:
            geometry(before.mesh,after.mesh,key)
            for i in before.mesh.get_surface_count():
                var mat:=before.mesh.surface_get_material(i)
                if mat:material(converted[mat.resource_name],after.mesh.surface_get_material(i),key)
        if record.source=="Terrain":
            var shape:ConcavePolygonShape3D=after.get_meta("prepared_collision")
            terrain=shape and shape.backface_collision and shape.get_faces()==before.mesh.create_trimesh_shape().get_faces()
        all+=1
    check(terrain and copies==11 and all==163 and surfaces>0 and uniforms>0,"complete city")
    print("POLICKA_PREPARED nodes=",all," geometry surfaces=",surfaces," shadows=",shadows," uniforms=",uniforms," terrain=",terrain," split=",copies," cells=",cells.size()," failures=",failures)
    source.free()
    prepared.free()
    canopy.free()
    quit(1 if failures>0 else 0)
