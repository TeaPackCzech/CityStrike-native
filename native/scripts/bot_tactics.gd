extends RefCounted

# All positions come from the collision-checked navigation graph. Profiles
# describe the scale of the actual maps and how much room a squad can use.
const PROFILES := {
    "training": {"vision":42.0,"range":14.0,"ring":4.5,"flank":11.0,"cover":5.0},
    "policka": {"vision":56.0,"range":21.0,"ring":7.0,"flank":16.0,"cover":7.0},
    "litomysl": {"vision":48.0,"range":16.0,"ring":5.5,"flank":14.0,"cover":6.0},
    "kvetnice": {"vision":72.0,"range":27.0,"ring":9.0,"flank":24.0,"cover":9.0},
}
var hazards:Array[Dictionary]=[]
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
    hazards.clear()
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
    var angle := (float(number)*2.39996) + 0.48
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

# Each life moves one place through the team's legal arsenal. Spread
# scoped rifles out so the opening group still has close-range support.
func loadout(game:CityGame, actor:CityActor) -> Dictionary:
    var attack := actor.team==CityRules.ATTACKERS
    var primary := ["assault" if attack else "carbine","marksman","compact",
        "optical" if attack else "scoped","scatter","galil" if attack else "economy_rifle",
        "p_dw","light_sniper","ump45","machinegun","micro" if attack else "silent_smg",
        "g3sg1" if attack else "semi_sniper","auto_scatter"]
    var pistol := ["burst","heavy","service","dual" if attack else "precision_pistol","quiet"]
    var life := actor.deaths if game.domination else maxi(0,game.rules.round_number-1)
    var index := rank(game,actor)+life
    var utilities := [["frag","smoke"],["smoke","flash"],["flash","frag"]]
    return {"primary":primary[index%primary.size()],"secondary":pistol[index%pistol.size()],
        "grenades":utilities[index%3],"armor":true}

func purchase(game:CityGame, actor:CityActor) -> void:
    var kit := loadout(game,actor)
    var available:Array[String]=[]
    for id:String in game.equipment:
        var spec:Dictionary=game.equipment[id]
        if spec.slot!="primary" or int(spec.price)>actor.credits: continue
        if spec.team!="both" and (spec.team=="defenders")!=(actor.team==CityRules.DEFENDERS): continue
        available.append(id)
    var number:=rank(game,actor)
    # Some players bank credits across losses for expensive rifles.
    var saving:=number%5==1 and not actor.inventory.has("primary") and actor.credits<4750
    if not saving:
        if number%5==1 and actor.credits>=4750 and not actor.inventory.has("primary"):
            actor.buy("marksman")
        elif kit.primary in available and (not actor.inventory.has("primary") or actor.credits>=int(game.equipment[kit.primary].price)+1200):
            actor.buy(kit.primary)
        elif not actor.inventory.has("primary") and not available.is_empty():
            actor.buy(available[(number+game.rules.round_number)%available.size()])
        if not actor.inventory.has("primary") and number%3!=0: actor.buy(kit.secondary)
        actor.buy("armor")
        if game.game_mode=="bomb" and actor.team==CityRules.DEFENDERS: actor.buy("kit")
        if actor.inventory.has("primary"):
            actor.buy("primary_ammo")
            actor.buy(kit.secondary)
        for id in kit.grenades:
            if not actor.inventory.has(game.equipment[id].slot): actor.buy(id)
        game.fill_ammo(actor,"primary_ammo")
    game.fill_ammo(actor,"secondary_ammo")
    actor.equip(actor.inventory.get("primary",actor.inventory.secondary))

# Record the exposed stretch, not the shooter's position. Routes already
# crossing it are reconsidered on their next staggered progress check.
func danger(game:CityGame,team:int,point:Vector3,lifetime:float) -> void:
    for i in range(hazards.size()-1,-1,-1):
        var old:=hazards[i]
        if old.until<=game.now: hazards.remove_at(i)
        elif old.team==team and point.distance_squared_to(old.point)<16.0:
            old.until=maxf(old.until,game.now+lifetime)
            return
    if hazards.size()>=24: hazards.pop_front()
    hazards.append({"point":point,"team":team,"until":game.now+lifetime})
    for id in game.bot_routes:
        var mate:CityActor=game.players.get(id)
        if not mate or mate.team!=team: continue
        var route:Dictionary=game.bot_routes[id]
        for j in range(route.index,mini(route.index+12,route.path.size())):
            if point.distance_squared_to(route.path[j])<49.0:
                route.unsafe=true
                break

func incoming(game:CityGame,shooter:CityActor,origin:Vector3,end:Vector3) -> void:
    if origin.distance_squared_to(end)<0.01: return
    for id in game.bot_brains:
        var a:CityActor=game.players.get(id)
        if not a or not a.alive or a.team==shooter.team: continue
        var chest:=a.position+Vector3.UP*1.22
        var near:=Geometry3D.get_closest_point_to_segment(chest,origin,end)
        if near.distance_squared_to(chest)>2.6*2.6 or not game.clear_reach(chest,near): continue
        var brain=game.bot_brains[id]
        if game.now>=brain.pressure_until: danger(game,a.team,a.position,3.8)
        # A near miss supplies a rough bearing, never a target or range.
        brain.suppress(a,origin-end,game.now)

func route_costs(game:CityGame,actor:CityActor,previous:Dictionary,blocked:bool) -> Dictionary:
    var costs:Dictionary={}
    var arena:=game.arena
    var phase:=actor.actor_id*2.4+game.now*.41+actor.deaths*1.7+game.rules.round_number
    var strength:=.22+.09*sin(phase)
    # Vary local edge costs across rounds and respawns, even for the first
    # bot out of spawn. Never penalize a route just because it is long.
    var origin:=arena.navigation_cell(actor.position)
    for x in range(-2,3):
        for z in range(-2,3):
            for node in arena.navigation_cells.get(origin+Vector2i(x,z),[]):
                costs[node]=.055*(1.0+sin(node*1.37+phase))
    for id in game.bot_routes:
        var mate:CityActor=game.players.get(id)
        if not mate or mate.team!=actor.team or not mate.alive or mate==actor: continue
        var route:Dictionary=game.bot_routes[id]
        # Reserve only the upcoming part, never the entire street forever.
        for j in range(route.index,mini(route.path.size(),route.index+16)):
            var node:int=arena.route_ids.get(route.path[j],-1)
            if node>=0: costs[node]=minf(.55,costs.get(node,0.0)+strength)
    for area in hazards:
        if area.team!=actor.team or game.now>=area.until: continue
        var cell:=arena.navigation_cell(area.point)
        for x in range(-2,3):
            for z in range(-2,3):
                for id in arena.navigation_cells.get(cell+Vector2i(x,z),[]):
                    var distance:=arena.navigation.get_point_position(id).distance_to(area.point)
                    if distance<8.0: costs[id]=costs.get(id,0.0)+(8.0-distance)*minf(1.0,area.until-game.now)
    if blocked and previous.index<previous.path.size():
        var blocked_node:int=arena.route_ids.get(previous.path[previous.index],-1)
        if blocked_node>=0: costs[blocked_node]=9.0
    return costs

# Short-range separation is independent of head rotation and path planning.
# Split before reaching the back of a teammate, then rejoin the path.
func spacing(game:CityGame,actor:CityActor,ahead:Vector3,state:Dictionary) -> Vector3:
    if game.now>=float(state.get("steer_at",-INF)):
        state.steer_at=game.now+0.12
        var side:=ahead.cross(Vector3.UP)
        var push:=0.0
        for mate:CityActor in game.players.values():
            if not mate.alive or mate==actor or mate.team!=actor.team: continue
            var offset:=mate.position-actor.position
            if offset.length_squared()>16.0: continue
            var forward:=ahead.dot(offset)
            var across:=side.dot(offset)
            if forward<-.35 or absf(across)>1.9: continue
            var sign_side:=signf(across) if absf(across)>.18 else (1.0 if absi(actor.actor_id)%2 else -1.0)
            push-=sign_side*(1.9-absf(across))*(1.0-maxf(0,forward)*.25)
        state.push=side*clampf(push,-1.15,1.15)
    return (ahead+Vector3(state.push)).normalized()
