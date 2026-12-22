extends RefCounted

const HitZones := preload("res://weapons/hit_zones.gd")
const MASK := 1 | 4 | HitZones.LAYER
const EPS := 0.002
const RANGE_STEP := 12.7
# Relative resistance in the map's metre units. The city collision meshes
# merge their surfaces, so they use the masonry value throughout.
const RESISTANCE := {"wood":1.0, "glass":0.45, "masonry":2.0, "metal":3.0}

static func damage_at(spec:Dictionary, distance:float, suppressed:bool) -> float:
    var base := float(spec.damage)
    var modifier := float(spec.range_modifier)
    if suppressed:
        if spec.model=="usp": base *= 0.88
        if spec.model=="m4a1": modifier = 0.95
    return base * pow(modifier,distance/RANGE_STEP)

static func box_depth(hit:Dictionary, direction:Vector3, shape:BoxShape3D, xform:Transform3D) -> float:
    # Transform the ray, without renormalizing it, to keep t in world metres.
    var inverse := xform.affine_inverse()
    var start:Vector3 = inverse * hit.position
    var step := inverse.basis * direction
    var depth := INF
    for axis in 3:
        if absf(step[axis])<0.000001: continue
        var far_face := signf(step[axis])*shape.size[axis]*0.5
        depth = minf(depth,(far_face-start[axis])/step[axis])
    return depth

static func cover_depth(space:PhysicsDirectSpaceState3D, hit:Dictionary, direction:Vector3, limit:float) -> float:
    if limit<=EPS or not hit.collider is StaticBody3D: return INF
    var body:StaticBody3D = hit.collider
    if body.collision_layer!=1: return INF
    var owner_id := body.shape_find_owner(hit.shape)
    var node := body.shape_owner_get_owner(owner_id) as CollisionShape3D
    if not node: return INF
    if node.shape is BoxShape3D:
        return box_depth(hit,direction,node.shape,node.global_transform)
    if node.shape is ConcavePolygonShape3D:
        # Only the far face of the same closed collision solid can be an
        # exit. An unrelated wall, terrain, or a target is never an exit.
        var query := PhysicsRayQueryParameters3D.create(hit.position+direction*EPS,hit.position+direction*limit,1|4)
        query.hit_back_faces = true
        var back := space.intersect_ray(query)
        if not back.is_empty() and back.rid==hit.rid and back.shape==hit.shape:
            return direction.dot(back.position-hit.position)
    return INF

# Sweep outwards from the crosshair. Each sample stops at the first contact,
# including a wall or a teammate. Only one target can be struck per attack.
static func knife_trace(space:PhysicsDirectSpaceState3D,actor,reach:float,stab:bool) -> Dictionary:
    var origin:Vector3 = actor.eye_position()
    var frame:Basis = actor.fire_control.shot_basis
    var ray := PhysicsRayQueryParameters3D.create(origin,origin-frame.z*reach,MASK,[actor.hit_zones.get_rid()])
    ray.collide_with_areas = true
    ray.hit_from_inside = true
    for offset:Vector2 in [Vector2.ZERO,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
        var width := 0.075 if stab else 0.22
        var direction := Vector3(offset.x*width,-offset.y*0.14,-1.0).normalized()
        ray.to = origin+frame*direction*reach
        var hit := space.intersect_ray(ray)
        if hit.is_empty(): continue
        if hit.collider is HitZones: return {"victim":hit.collider.get_parent()}
        if offset==Vector2.ZERO: break
    return {}

static func trace(space:PhysicsDirectSpaceState3D, actor, spec:Dictionary, direction:Vector3) -> Dictionary:
    var origin:Vector3 = actor.eye_position()
    var end := origin + direction*float(spec.range)
    var budget := float(spec.get("penetration",0.0))
    var scale := 1.0
    var query := PhysicsRayQueryParameters3D.create(origin,end,MASK,[actor.hit_zones.get_rid()])
    query.collide_with_areas = true
    query.hit_from_inside = true
    var layers := 0
    while true:
        var hit := space.intersect_ray(query)
        if hit.is_empty(): return {"point":end}
        var point:Vector3 = hit.position
        var distance := origin.distance_to(point)
        if hit.collider is HitZones:
            var region:String = hit.collider.region(hit.shape)
            var damage := damage_at(spec,distance,actor.handling.silenced())*scale
            return {"point":point,"victim":hit.collider.get_parent(),"region":region,"damage":damage,"layers":layers}
        if layers>=2 or budget<=0.0 or hit.normal==Vector3.ZERO: return {"point":point}
        var material:String = hit.collider.get_meta("ballistic_material","masonry")
        var resistance:float = RESISTANCE[material]
        var limit := minf(budget/resistance,float(spec.range)-distance)
        var depth := cover_depth(space,hit,direction,limit)
        if depth<=EPS or depth>limit or distance+depth+EPS>=float(spec.range): return {"point":point}
        var cost := depth*resistance
        scale *= 0.77-0.55*(cost/budget)
        budget -= cost
        layers += 1
        query.from = point + direction*(depth+EPS)
    return {}
