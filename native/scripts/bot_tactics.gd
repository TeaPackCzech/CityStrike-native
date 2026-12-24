extends RefCounted

# All positions come from the collision-checked navigation graph. Profiles
# describe the scale of the actual maps and how much room a squad can use.
const PROFILES := {
    "training": {"vision":42.0,"range":14.0,"ring":4.5,"flank":11.0,"cover":5.0},
    "policka": {"vision":56.0,"range":21.0,"ring":7.0,"flank":16.0,"cover":7.0},
    "litomysl": {"vision":48.0,"range":16.0,"ring":5.5,"flank":14.0,"cover":6.0},
    "kvetnice": {"vision":72.0,"range":27.0,"ring":9.0,"flank":24.0,"cover":9.0},
}
var positions:Dictionary = {}
var approaches:Dictionary = {}
var flanks:Dictionary = {}
var helpers:Dictionary = {}
var hostage_assignments:Dictionary = {}
var rotations:Dictionary = {}
var plant_wait:Dictionary = {}
var escape_points:Dictionary = {}
var escort_support:Dictionary = {}
var next_hostage_plan := -INF

static func profile(map_id:String) -> Dictionary:
    return PROFILES[map_id]

func reset() -> void:
    positions.clear()
    approaches.clear()
    flanks.clear()
    helpers.clear()
    hostage_assignments.clear()
    rotations.clear()
    plant_wait.clear()
    escape_points.clear()
    escort_support.clear()
    next_hostage_plan = -INF

func rank(game:CityGame, actor:CityActor, excluded:int = 0) -> int:
    var ids:Array[int] = []
    for mate:CityActor in game.players.values():
        if mate.team == actor.team and mate.actor_id != excluded and (mate.bot or mate == actor):
            ids.append(mate.actor_id)
    ids.sort()
    return maxi(0,ids.find(actor.actor_id))

# Use the last street of a real route as the anticipated approach rather
# than pointing through buildings at a spawn on the other side of a city.
func approach(game:CityGame, center:Vector3, incoming_team:int) -> Vector3:
    var key := [center,incoming_team]
    if approaches.has(key): return approaches[key]
    var nav := game.arena.navigation
    var origin:Vector3 = game.arena.spawns[incoming_team][0]
    var path := nav.get_point_path(nav.get_closest_point(origin),nav.get_closest_point(center))
    var point := origin
    var distance:float = profile(game.arena.map_id).flank
    for i in range(path.size()-1,-1,-1):
        if path[i].distance_to(center) >= distance:
            point = path[i]
            break
    if approaches.size()>=192: approaches.clear()
    approaches[key] = point
    return point

# Spread positions around the objective using the graph, favoring a clear
# angle toward the expected approach with solid geometry near the sides.
func position_near(game:CityGame, center:Vector3, offset:Vector3, max_radius:float, watch:Vector3) -> Vector3:
    var key := [center,offset,max_radius,watch]
    if positions.has(key): return positions[key]
    var arena := game.arena
    var ideal := center + offset
    var cell := arena.navigation_cell(ideal)
    var reach := ceili((max_radius+offset.length())/arena.NAV_CELL_SIZE)+1
    var candidates:Array[Vector3] = []
    for x in range(-reach,reach+1):
        for z in range(-reach,reach+1):
            for id in arena.navigation_cells.get(cell+Vector2i(x,z),[]):
                var p := arena.navigation.get_point_position(id)
                if p.distance_to(center) > max_radius or p.distance_to(center)<maxf(0.65,offset.length()*0.43): continue
                if not arena.navigation.get_point_connections(id).is_empty(): candidates.append(p)
    candidates.sort_custom(func(a:Vector3,b:Vector3):return a.distance_squared_to(ideal)<b.distance_squared_to(ideal))
    var best := INF
    var selected := center
    var state := arena.get_world_3d().direct_space_state
    for i in mini(candidates.size(),18):
        var p := candidates[i]
        var eye := p+Vector3.UP*1.35
        var direction := watch-p
        direction.y = 0.0
        var side := direction.normalized().cross(Vector3.UP)
        var score := p.distance_to(ideal)
        if not game.clear_reach(eye,watch+Vector3.UP*1.35): score += 1.8
        for sign_value in [-1.0,1.0]:
            var ray := PhysicsRayQueryParameters3D.create(eye,eye+side*sign_value*2.7,1)
            if not state.intersect_ray(ray).is_empty(): score -= 1.4
        if score < best:
            selected = p
            best = score
    if positions.size() >= 192: positions.clear()
    positions[key] = selected
    return selected

func guard(game:CityGame, actor:CityActor, center:Vector3, number:int, radius:float, incoming:int, role:String = "guard") -> Dictionary:
    var watch := approach(game,center,incoming)
    var forward := watch-center
    forward.y = 0.0
    var angle := (float(number % 10)*2.39996) + 0.48
    var offset := forward.normalized().rotated(Vector3.UP,angle) * radius
    var target := position_near(game,center,offset,radius+2.2,watch)
    return {"target":target,"stop":0.9,"watch":watch-actor.position,"role":role,"anchor":center,"leash":radius+5.0}

# Wide approach waypoints are fixed until reached. The final destination
# remains the objective, so a flank never becomes a permanent patrol.
func flank(game:CityGame, actor:CityActor, order:Dictionary, center:Vector3, number:int) -> Dictionary:
    var plan:Dictionary = flanks.get(actor.actor_id,{})
    if plan.is_empty() or plan.center != center:
        var approach_point := approach(game,center,actor.team)
        var incoming := approach_point-center
        incoming.y = 0.0
        var radius:float = profile(game.arena.map_id).flank
        var offset := incoming.normalized().rotated(Vector3.UP,1.1 if number%2==0 else -1.1)*radius
        var waypoint := position_near(game,center,offset,radius+4.0,center)
        plan = {"center":center,"waypoint":waypoint,"done":false,"until":game.now+radius/3.0+20.0}
        flanks[actor.actor_id] = plan
    if actor.position.distance_to(plan.waypoint)<2.0 or actor.position.distance_to(center)<4.0 or game.now>=float(plan.until):
        plan.done = true
    if not plan.done:
        order.target = plan.waypoint
        order.stop = 1.2
        order.role = "flank"
    return order

# Keep a single interaction owner until it dies or the objective changes.
# Estimates use the actual route length for selecting an available helper.
func helper(game:CityGame, actor:CityActor, point:Vector3, defuse:bool) -> bool:
    if game.objective_operator != 0: return game.objective_operator == actor.actor_id
    var key := [actor.team,point,defuse]
    var previous:CityActor = game.players.get(helpers.get(key,0))
    if previous and previous.alive and (previous.bot or previous == actor): return previous == actor
    var best := INF
    var chosen := 0
    var nav := game.arena.navigation
    var end := nav.get_closest_point(point)
    for mate:CityActor in game.players.values():
        if not mate.alive or mate.team != actor.team or (not mate.bot and mate != actor): continue
        var route := nav.get_point_path(nav.get_closest_point(mate.position),end)
        if route.is_empty(): continue
        var cost := mate.position.distance_to(route[0])+point.distance_to(route[-1])
        for i in range(1,route.size()): cost += route[i-1].distance_to(route[i])
        if defuse and mate.has_kit: cost -= float(game.config.normal_speed)*(float(game.config.defuse_time)-float(game.config.kit_defuse_time))
        if cost < best:
            best = cost
            chosen = mate.actor_id
    helpers[key] = chosen
    return chosen == actor.actor_id

# Each waiting hostage is assigned a different rescuer when possible.
# A dead rescuer or newly freed hostage triggers a fresh assignment.
func plan_hostages(game:CityGame, actor:CityActor) -> void:
    if game.now < next_hostage_plan: return
    next_hostage_plan = game.now + 1.0
    var available:Array[CityActor] = []
    for mate:CityActor in game.players.values():
        if not mate.alive or mate.team != CityRules.DEFENDERS or (not mate.bot and mate != actor): continue
        if game.hostages.any(func(h:Dictionary):return not h.rescued and h.escort==mate.actor_id): continue
        available.append(mate)
    var old := hostage_assignments.duplicate()
    hostage_assignments.clear()
    for i in game.hostages.size():
        var h:Dictionary = game.hostages[i]
        if h.rescued or h.escort != 0: continue
        var selected:CityActor
        var best := INF
        for mate in available:
            var cost := mate.position.distance_to(h.node.global_position)
            if old.get(mate.actor_id,-1)==i: cost -= 16.0
            if cost < best: best=cost;selected=mate
        if selected:
            hostage_assignments[selected.actor_id] = i
            available.erase(selected)

# A reserve can rotate to a different site after a recent visual report.
# Holding the assignment for several seconds prevents oscillation at mid-map.
func reserve_site(game:CityGame, actor:CityActor, opening:int) -> int:
    var plan:Dictionary = rotations.get(actor.actor_id,{})
    if not plan.is_empty() and game.now<float(plan.until): return plan.site
    var site := opening
    var evidence := game.now-5.0
    for id in game.bot_brains:
        var mate:CityActor = game.players.get(id)
        if not mate or not mate.alive or mate.team!=actor.team: continue
        var brain = game.bot_brains[id]
        if brain.seen_at<=evidence: continue
        for i in game.arena.sites.size():
            if brain.last_seen.distance_to(game.arena.sites[i])<24.0:
                site=i
                evidence=brain.seen_at
    rotations[actor.actor_id]={"site":site,"until":game.now+8.0}
    return site

func wait_for_entry(game:CityGame, carrier:CityActor, center:Vector3) -> bool:
    if carrier.position.distance_to(center)>19.0: return false
    if not plant_wait.has(carrier.actor_id): plant_wait[carrier.actor_id]=game.now+3.2
    if game.now>=float(plant_wait[carrier.actor_id]): return false
    for mate:CityActor in game.players.values():
        if mate==carrier or not mate.alive or mate.team!=carrier.team or not mate.bot: continue
        if rank(game,mate,carrier.actor_id)%3==0:
            return mate.position.distance_to(center)>carrier.position.distance_to(center)+2.5
    return false

# Leave the blast radius along a reachable direction away from the bomb.
func escape(game:CityGame, actor:CityActor) -> Vector3:
    if escape_points.has(actor.actor_id): return escape_points[actor.actor_id]
    var away := actor.position-game.bomb_pos
    away.y=0.0
    if away.length_squared()<1.0:
        away=game.arena.spawns[actor.team][0]-game.bomb_pos
        away.y=0.0
    var radius:float = float(game.config.blast_radius)+7.0
    var target := position_near(game,game.bomb_pos,away.normalized()*radius,radius+4.0,game.bomb_pos)
    if target.distance_to(game.bomb_pos)<float(game.config.blast_radius)+2.0:
        target=game.arena.spawns[actor.team][rank(game,actor)%game.arena.spawns[actor.team].size()]
    escape_points[actor.actor_id]=target
    return target

# Support operators clear the next stretch of the actual evacuation route.
# While a hostage is waiting, screen the approach to its pickup location.
func hostage_cover(game:CityGame, actor:CityActor, number:int, radius:float) -> Dictionary:
    var active:Array[int] = []
    for i in game.hostages.size():
        if not game.hostages[i].rescued: active.append(i)
    if active.is_empty() or number%3==0:
        return guard(game,actor,game.rescue_point,number,radius,CityRules.ATTACKERS,"support")
    var index := active[number%active.size()]
    var hostage:Dictionary = game.hostages[index]
    var plan:Dictionary = escort_support.get(actor.actor_id,{})
    if plan.is_empty() or plan.index!=index or plan.escort!=hostage.escort or game.now>=float(plan.until):
        var center:Vector3 = hostage.node.global_position
        if hostage.escort!=0:
            var nav := game.arena.navigation
            var path := nav.get_point_path(nav.get_closest_point(center),nav.get_closest_point(game.rescue_point))
            for point in path:
                if point.distance_to(center)>=radius+4.0:
                    center=point
                    break
        plan={"index":index,"escort":hostage.escort,"center":center,"until":game.now+2.5}
        escort_support[actor.actor_id]=plan
    return guard(game,actor,plan.center,number,radius*0.65,CityRules.ATTACKERS,"support")
