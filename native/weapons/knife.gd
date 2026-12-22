extends RefCounted

# One shared mesh for the view and world models. Sections run from pommel
# to point along -Z. Origin and palm centre match the operator's blade grip.
static var mesh:ArrayMesh
const GRIP := Color("242e31")
const RIDGE := Color("394548")
const GUARD := Color("475157")
const BRASS := Color("d49340")
const SPINE := Color("c9d6d9")
const FLAT := Color("586670")
const GRIND := Color("899da8")
const EDGE := Color("ebf6f7")

static func model() -> MeshInstance3D:
    if not mesh: mesh = build()
    var instance := MeshInstance3D.new()
    instance.name = "Knife"
    instance.mesh = mesh
    return instance

static func triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color) -> void:
    var normal := (b-a).cross(c-a)
    if normal.length_squared()<1e-18: return
    st.set_normal(normal.normalized())
    st.set_color(color.srgb_to_linear())
    st.add_vertex(a)
    st.add_vertex(c)
    st.add_vertex(b)

static func connect_rings(st:SurfaceTool,near:PackedVector3Array,far:PackedVector3Array,colors:Array) -> void:
    for i in near.size():
        var j := (i+1)%near.size()
        var tint:Color = colors[i%colors.size()]
        triangle(st,near[i],near[j],far[j],tint)
        triangle(st,near[i],far[j],far[i],tint)

static func build() -> ArrayMesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var sections := [
        [0,0,0,GUARD],[0,16,19,GUARD],[4,19,22,RIDGE],[9,19,22,GUARD],
        [10,17,20,BRASS],[13,17,20,BRASS],[15,16,19,GRIP]]
    for i in 10:
        var z := 17+i*10
        var bulge := 1.6*sin(i*PI/9.0)
        sections.append_array([[z,15+bulge,18+bulge,GRIP],[z+2,16+bulge,19+bulge,RIDGE],
            [z+7,16+bulge,19+bulge,GRIP],[z+9,15+bulge,18+bulge,GRIP]])
    sections.append_array([[121,16,18,GRIP],[124,17,19,GUARD],[127,17,19,BRASS],
        [129,17,19,GRIP],[132,19,36,GUARD],[136,19,36,RIDGE],[139,16,33,GUARD],[139,0,0,GUARD]])
    var previous := PackedVector3Array()
    for section in sections:
        var ring := PackedVector3Array()
        for i in 16:
            var a := TAU*i/16.0
            ring.append(Vector3(sin(a)*section[1],cos(a)*section[2]-60,-section[0])*.001)
        if not previous.is_empty(): connect_rings(st,previous,ring,[section[3]])
        previous = ring
    # Spine, flat, primary bevel and bright secondary edge on both sides.
    previous.clear()
    var facets := [SPINE,FLAT,GRIND,EDGE,EDGE,GRIND,FLAT,SPINE]
    for cut in [[138,18,-16,3.8],[154,18,-16,3.8],[161,19,-21,3.8],
        [243,19,-21,3.7],[270,18,-20,3.6],[296,14,-16,3.1],
        [317,10,-10,2.4],[336,6,-3,1.3],[353,4,4,0]]:
        var top:float = cut[1]
        var height:float = top-cut[2]
        var w:float = cut[3]
        var ring := PackedVector3Array()
        for p:Vector2 in [Vector2.ZERO,Vector2(1,.09),Vector2(1,.48),Vector2(.23,.91),
                Vector2(0,1),Vector2(-.23,.91),Vector2(-1,.48),Vector2(-1,.09)]:
            ring.append(Vector3(p.x*w,top-p.y*height-60,-cut[0])*.001)
        if not previous.is_empty(): connect_rings(st,previous,ring,facets)
        previous = ring
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.metallic = .48
    material.roughness = .36
    st.set_material(material)
    st.index()
    return st.commit()
