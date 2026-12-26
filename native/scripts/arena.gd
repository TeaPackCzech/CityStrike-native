class_name CityArena
extends Node3D

var map_id := "policka"
var map_title := "Polička · Palackého náměstí"
var navigation := AStar3D.new()
var navigation_cells:Dictionary={}
var route_ids:Dictionary[Vector3,int]={}
# The parked arena retains immutable static geometry and its AStar graph.
# Limit the route cache so repeated matches do not grow it indefinitely.
const NAVIGATION_CACHE_LIMIT:=256
var site_connectors:Dictionary[Vector3,int]={}
var navigation_paths:Dictionary[Vector2i,PackedVector3Array]={}
const RADAR_TILE:=16.0
var radar_segments:Dictionary[Vector2i,PackedVector2Array]={}
var navigation_capsule:=CapsuleShape3D.new()
const NAV_CELL_SIZE:=5.0
const PLAYER_COLLISION_MASK:=1|8
var spawns: Dictionary = {CityRules.DEFENDERS: [], CityRules.ATTACKERS: []}
var round_slots:Dictionary = {}
var sites: Array[Vector3] = []
var site_radius := 4.2
const SITE_COLORS := [Color("ffb050"), Color("64dbf6")]
const ARMED := Color("ff5348")
var site_models: Array[Node3D] = []
var lane_data: Dictionary = {}
var light: DirectionalLight3D
var environment: Environment
var pond_reflection: Node
var preview_point := Vector3(148.2, 9.55, -92.4)
var preview_target := Vector3(124, 21, -121)

func build(which: String) -> void:
    map_id = which
    setup_light()
    if map_id == "policka":
        var packed=load("res://maps/policka_collision.glb") as PackedScene
        if packed==null:
            push_error("Polička collision map is required")
            return
        var city=packed.instantiate()
        city.name="Policka"
        add_child(city)
        for child in city.get_children():
            if child is MeshInstance3D:
                var layer:=1
                if child.name=="COLLISION_GROUND":layer=4
                elif child.name=="COLLISION_PLAYER_WATER":layer=8
                mesh_collider(child,layer)
                child.hide()
        preload("res://maps/policka_visual.gd").configure(self,city)
        lane_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/policka_lanes.json"))
    elif map_id == "litomysl":
        map_title = "Litomyšl · Smetanovo náměstí"
        preview_point = Vector3(9,8,33)
        preview_target = Vector3(-19,15,2)
        lane_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/litomysl_lanes.json"))
        preload("res://maps/litomysl/city.gd").configure(self)
    elif map_id == "kvetnice":
        map_title = "Květnice · Park Proutnice"
        preview_point = Vector3(9,8.2,-65)
        preview_target = Vector3(-21,5.1,-45)
        lane_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/kvetnice_lanes.json"))
        preload("res://maps/kvetnice/city.gd").configure(self)
    elif map_id == "training":
        build_training()
    else:
        push_error("Unknown map " + which)

func setup_light() -> void:
    var env := WorldEnvironment.new()
    var settings := Environment.new()
    var sky := Sky.new()
    var mat := ProceduralSkyMaterial.new()
    mat.sky_top_color = Color("4b7093")
    mat.sky_horizon_color = Color("c4d2d7")
    mat.ground_bottom_color = Color("525c58")
    mat.ground_horizon_color = Color("b9c9c7")
    sky.sky_material = mat
    settings.background_mode = Environment.BG_SKY
    settings.sky = sky
    settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    settings.ambient_light_color = Color("bcd6e9")
    settings.ambient_light_energy = 0.75
    settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    settings.fog_enabled = true
    settings.fog_light_color = Color("a0b7bc")
    settings.fog_density = 0.0007
    environment = settings
    env.environment = settings
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-46, -34, 0)
    sun.light_color = Color("fff0d6")
    sun.light_energy = 1.3
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 100.0
    light = sun
    add_child(sun)

func apply_video(preferences:Dictionary) -> void:
    if is_instance_valid(light): light.shadow_enabled = preferences.shadows
    if is_instance_valid(environment):
        environment.adjustment_enabled = true
        environment.adjustment_brightness = preferences.brightness
        if map_id!="training":
            environment.ssao_enabled=preferences.get("ssao",true)
            environment.glow_enabled=preferences.get("glow",true)
    if is_instance_valid(pond_reflection):
        pond_reflection.set_reflections(preferences.get("reflections",true))

func mesh_collider(mesh_node: MeshInstance3D, layer: int, prepared: ConcavePolygonShape3D = null) -> void:
    if mesh_node.mesh == null:
        return
    var mesh_shape := prepared if prepared else mesh_node.mesh.create_trimesh_shape()
    if mesh_shape == null:
        return
    mesh_shape.backface_collision = true
    var solid := StaticBody3D.new()
    solid.collision_layer = layer
    solid.collision_mask = 0
    mesh_node.add_child(solid)
    var collider := CollisionShape3D.new()
    collider.shape = mesh_shape
    solid.add_child(collider)

func ground_at(x: float, z: float) -> Vector3:
    var query := PhysicsRayQueryParameters3D.create(Vector3(x, 100, z), Vector3(x, -25, z), 4)
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return Vector3(x, -100, z)
    return Vector3(x, float(hit.position.y), z)

func finalize() -> bool:
    var raw_points: Array = lane_data.get("points", [])
    navigation_capsule.radius=.33
    navigation_capsule.height=1.80
    navigation.reserve_space(raw_points.size())
    navigation_cells.clear()
    route_ids.clear()
    site_connectors.clear()
    navigation_paths.clear()
    radar_segments.clear()
    for i in range(raw_points.size()):
        var p = raw_points[i]
        var v = ground_at(float(p[0]), float(p[1]))
        if v.y > -90.0:
            navigation.add_point(i, v + Vector3.UP * 0.07)
            route_ids[navigation.get_point_position(i)]=i
            var cell=navigation_cell(v)
            if not navigation_cells.has(cell): navigation_cells[cell]=[]
            navigation_cells[cell].append(i)
    for pair in lane_data.get("edges", []):
        var a = int(pair[0])
        var b = int(pair[1])
        if navigation.has_point(a) and navigation.has_point(b) and not navigation.are_points_connected(a,b):
            # The city graph is already baked against its colliders. The
            # training grid is procedural, so reject links inside props here.
            if map_id == "training" and not walk_connector_clear(navigation.get_point_position(a),navigation.get_point_position(b)):
                continue
            navigation.connect_points(a,b)
            var first:=navigation.get_point_position(mini(a,b))
            var last:=navigation.get_point_position(maxi(a,b))
            var key:=Vector2i(floori(first.x/RADAR_TILE),floori(first.z/RADAR_TILE))
            if not radar_segments.has(key):radar_segments[key]=PackedVector2Array()
            radar_segments[key].append(Vector2(first.x,first.z))
            radar_segments[key].append(Vector2(last.x,last.z))
    for team in [CityRules.DEFENDERS,CityRules.ATTACKERS]:
        var key = "defenders" if team == CityRules.DEFENDERS else "attackers"
        for p in lane_data.get(key, []):
            var v = ground_at(float(p[0]),float(p[1]))
            if v.y > -90.0:
                spawns[team].append(v + Vector3.UP * 0.08)
    for p in lane_data.get("sites", []):
        var v = ground_at(float(p[0]),float(p[1]))
        if v.y > -90.0:
            sites.append(v)
            make_site(v, sites.size())
    if spawns[CityRules.DEFENDERS].is_empty() or spawns[CityRules.ATTACKERS].is_empty() or sites.size() != 2 or sites[0].distance_to(sites[1]) <= 2 * site_radius:
        push_error("Map missing walkable spawn or site positions: " + map_id)
        return false
    print("CityStrike map ready: ", map_title, " | routes ", navigation.get_point_count(), " | spawns ", spawns[2].size(), "/",spawns[3].size()," | sites ", sites.size())
    return true

# Original spawn anchors also mark the buy zones. Expand only the round
# roster positions, leaving those gameplay anchors intact.
func prepare_round_slots(required:int) -> bool:
    if round_slots.size() == 2 and round_slots[2].size() >= required and round_slots[3].size() >= required: return true
    var prepared := {}
    for team in [CityRules.DEFENDERS,CityRules.ATTACKERS]:
        var slots:Array = spawns[team].duplicate()
        for anchor:Vector3 in spawns[team]:
            if slots.size() >= required: break
            var candidates:Array[Vector3] = []
            var cell := navigation_cell(anchor)
            for x in range(-1,2):
                for z in range(-1,2):
                    for id in navigation_cells.get(cell+Vector2i(x,z),[]):
                        if navigation.get_point_connections(id).is_empty(): continue
                        var point := navigation.get_point_position(id)
                        if point.distance_squared_to(anchor) <= 64.0: candidates.append(point)
            candidates.sort_custom(func(a:Vector3,b:Vector3):return a.distance_squared_to(anchor)<b.distance_squared_to(anchor))
            for point in candidates:
                if slots.any(func(other:Vector3):return point.distance_squared_to(other)<1.6*1.6): continue
                if walk_connector_clear(anchor,point): slots.append(point)
                if slots.size() >= required: break
        # Coarse navigation grids can have fewer nearby nodes than there
        # are physically clear spawn positions. Fill the remaining roster
        # close to the same buy-zone anchors using capsule-tested offsets.
        if slots.size() < required:
            for anchor:Vector3 in spawns[team]:
                for x in [-1,0,1,-2,2]:
                    for z in [-1,0,1,-2,2]:
                        var point:=ground_at(anchor.x+x*2.0,anchor.z+z*2.0)+Vector3.UP*.08
                        if point.y < -90.0: continue
                        if slots.any(func(other:Vector3):return point.distance_squared_to(other)<1.6*1.6):continue
                        if walk_connector_clear(anchor,point):slots.append(point)
                        if slots.size()>=required:break
                    if slots.size()>=required:break
                if slots.size()>=required:break
        if slots.size() < required: return false
        prepared[team] = slots
    round_slots = prepared
    return true

func site_at(point: Vector3) -> int:
    for i in sites.size():
        var d := point - sites[i]
        if absf(d.y) < 1.0 and Vector2(d.x,d.z).length() <= site_radius:
            return i
    return -1

func site_mark(point: Vector3, angle: float, radius: float) -> Vector3:
    var offset := Vector2.from_angle(angle) * radius
    return ground_at(point.x+offset.x, point.z+offset.y) - point + Vector3.UP * 0.036

func make_site(point: Vector3, number: int) -> void:
    var site := Node3D.new()
    var id := number - 1
    site.name = "Plant" + "AB"[id]
    site.position = point
    add_child(site)
    # Follow the slope of the square. A flat torus disappears under the paving.
    var color := CityModels.material(SITE_COLORS[id])
    color.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    color.cull_mode = BaseMaterial3D.CULL_DISABLED
    var ring := MeshInstance3D.new()
    var paint := ImmediateMesh.new()
    paint.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in 144:
        if i % 6 == 5: continue
        var a := TAU*i/144.0
        var b := TAU*(i+1)/144.0
        var inner := site_radius - (0.44 if i % 36 < 5 else 0.16)
        var p := site_mark(point,a,site_radius)
        var q := site_mark(point,b,site_radius)
        var r := site_mark(point,b,inner)
        var s := site_mark(point,a,inner)
        for v in [p,q,r,p,r,s]: paint.surface_add_vertex(v)
    paint.surface_end()
    ring.mesh = paint
    ring.material_override = color
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    site.add_child(ring)
    var label := Label3D.new()
    label.text = "AB"[id]
    label.position = Vector3(0,3.0,0)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 90
    label.pixel_size = 0.012
    label.visibility_range_begin = 5.0
    label.visibility_range_end = 12.0
    label.modulate = SITE_COLORS[id]
    label.outline_size = 14
    label.outline_modulate = Color("152631")
    site.add_child(label)
    site_models.append(site)

func site_visual(active_index: int) -> void:
    for i in range(site_models.size()):
        var node = site_models[i]
        var label = node.get_child(node.get_child_count()-1) as Label3D
        label.modulate = ARMED if i == active_index else SITE_COLORS[i]
        node.get_child(0).material_override.albedo_color = label.modulate

func navigation_cell(point:Vector3) -> Vector2i:
    return Vector2i(floori(point.x/NAV_CELL_SIZE),floori(point.z/NAV_CELL_SIZE))

func walk_connector_clear(from:Vector3, to:Vector3) -> bool:
    # The baked graph already verifies every city edge. An actor outside the
    # graph (e.g. retrieving a dropped bomb) needs a physically clear connector.
    var horizontal=Vector2(to.x-from.x,to.z-from.z).length()
    if horizontal>9.0:return false
    var previous=ground_at(from.x,from.z)
    if previous.y < -90.0:return false
    var steps=maxi(1,ceili(horizontal/.75))
    var query:=PhysicsShapeQueryParameters3D.new()
    query.shape=navigation_capsule
    query.collision_mask=PLAYER_COLLISION_MASK
    query.margin=.008
    var state=get_world_3d().direct_space_state
    for i in range(1,steps+1):
        var point=from.lerp(to,float(i)/steps)
        var ground=ground_at(point.x,point.z)
        if ground.y < -90.0 or absf(ground.y-previous.y)>maxf(.26,horizontal/steps*1.12):return false
        query.transform=Transform3D(Basis.IDENTITY,previous+Vector3.UP*.98)
        query.motion=ground-previous
        var fraction=state.cast_motion(query)
        if fraction.size()!=2 or fraction[0]<.985:return false
        query.transform.origin=ground+Vector3.UP*.98
        query.motion=Vector3.ZERO
        if not state.intersect_shape(query,1).is_empty():return false
        previous=ground
    return true

func closest_reachable_point(point:Vector3) -> int:
    var cell=navigation_cell(point)
    var candidates:Array=[]
    for dx in range(-2,3):
        for dz in range(-2,3):
            for id in navigation_cells.get(cell+Vector2i(dx,dz),[]):
                var position=navigation.get_point_position(id)
                var distance=point.distance_squared_to(position)
                if distance<=81.0:candidates.append([distance,id])
    candidates.sort_custom(func(a,b):return a[0]<b[0])
    for entry in candidates:
        var id:int=entry[1]
        if walk_connector_clear(point,navigation.get_point_position(id)):return id
    return -1

func path_between(origin: Vector3, target: Vector3, costs:Dictionary={}) -> PackedVector3Array:
    if navigation.get_point_count() < 2:
        return PackedVector3Array([target])
    if origin.distance_to(target)<5.0 and walk_connector_clear(origin,target):return PackedVector3Array([target])
    var a=closest_reachable_point(origin)
    var b:int
    # Site goals use the same static collision layers for every operator.
    if site_connectors.has(target):
        b=site_connectors[target]
    else:
        b=closest_reachable_point(target)
        if b>=0 and sites.has(target): site_connectors[target]=b
    if a<0 or b<0:return PackedVector3Array()
    var key:=Vector2i(a,b)
    var path:PackedVector3Array
    if not costs.is_empty():
        # A synchronous query. Never put individual decisions in the shared
        # shortest-path cache or leave the next query with modified costs.
        for id in costs: navigation.set_point_weight_scale(id,1.0+costs[id])
        path=navigation.get_point_path(a,b)
        for id in costs: navigation.set_point_weight_scale(id,1.0)
        if path.is_empty(): return path
    elif navigation_paths.has(key):
        path=navigation_paths[key].duplicate()
    else:
        path=navigation.get_point_path(a,b)
        if path.is_empty():return path
        if navigation_paths.size()>=NAVIGATION_CACHE_LIMIT: navigation_paths.clear()
        navigation_paths[key]=path.duplicate()
    # Remove the first node only if the real player's capsule can go directly
    # to the next one. This avoids walking backwards or cutting a wall corner.
    if path.size()>1 and walk_connector_clear(origin,path[1]):path.remove_at(0)
    if path[path.size()-1].distance_to(target)>.15:path.append(target)
    return path

func advance_route(path:PackedVector3Array,index:int,point:Vector3) -> int:
    var tolerance:=.85 if map_id!="training" else 1.6
    while index<path.size() and point.distance_to(path[index])<tolerance:index+=1
    if index+1<path.size() and point.distance_to(path[index])<1.6:
        if point.distance_to(path[index+1])<4.2 and walk_connector_clear(point,path[index+1]):index+=1
    return index

func build_training() -> void:
    map_title = "District Lab · výcvik"
    preview_point = Vector3(28,38,28)
    preview_target = Vector3.ZERO
    var concrete = CityModels.material(Color("75837e"), 0.02, 0.88)
    var cover = CityModels.material(Color("4c6467"), 0.15, 0.82)
    var road = CityModels.material(Color("353f43"),0,1)
    solid_box(Vector3(0,-0.5,0),Vector3(86,1,65),road,4)
    for x in [-42.0,42.0]:
        solid_box(Vector3(x,1.7,0),Vector3(1,3.4,65),concrete,1)
    for z in [-32.0,32.0]:
        solid_box(Vector3(0,1.7,z),Vector3(86,3.4,1),concrete,1)
    for x in [-22.0,22.0]:
        for z in [-16.0,16.0]:
            solid_box(Vector3(x,3.0,z),Vector3(11,6,9),concrete,1)
    for p in [Vector3(-10,1.1,-3),Vector3(10,1.1,3),Vector3(-4,1.1,22),Vector3(4,1.1,-22)]:
        solid_box(p,Vector3(2.5,2.2,4),cover,1,"metal")
    var pts:Array=[]
    var edges:Array=[]
    for x in range(-35,36,5):
        for z in range(-25,26,5):
            pts.append([x,z])
    for i in range(pts.size()):
        for j in range(i):
            if Vector2(pts[i][0]-pts[j][0], pts[i][1]-pts[j][1]).length() <= 5.01:
                edges.append([i,j])
    lane_data={"points":pts,"edges":edges,"defenders":[[-35,-6],[-35,0],[-35,6],[-35,12],[-35,-12]],"attackers":[[35,6],[35,0],[35,-6],[35,12],[35,-12]],"sites":[[0,-15],[0,15]]}

func solid_box(position_value: Vector3, size: Vector3, mat: Material, layer: int, surface:String="masonry") -> void:
    var mesh = CityModels.box(self,size,position_value,mat)
    var solid := StaticBody3D.new()
    solid.collision_layer = layer
    solid.collision_mask = 0
    solid.set_meta("ballistic_material",surface)
    mesh.add_child(solid)
    var collider := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collider.shape = shape
    solid.add_child(collider)
