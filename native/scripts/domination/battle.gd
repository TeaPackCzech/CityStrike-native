extends Node3D

const Rules = preload("res://scripts/domination/control.gd")
const Profile = preload("res://scripts/player_profile.gd")
const Flag = preload("res://scripts/domination/flag.gd")

var game
var state := Rules.new()
var centers:Array[Vector3] = []
var locations:Array = Rules.CENTERS
var radii:Array = Rules.RADII
var bases:Dictionary = Rules.BASES
var labels:Array = Rules.LABELS
var flags:Array[Flag] = []
var slots:Dictionary = {}
var contested_slots:Dictionary = {}
var respawn_at:Dictionary = {}
var assignments:Dictionary = {}
var lane_cost:Array = []
var rally := {}
var rally_until := {}
var assigned_slots := {}
var watch_points := {}
var assault_routes := {}

func build(controller) -> bool:
    game = controller
    var arena:CityArena = game.arena
    if arena.lane_data.has("domination"):
        var layout:Dictionary = arena.lane_data.domination
        locations = []
        radii = []
        labels = []
        bases = {}
        for flag in layout.flags:
            locations.append(Vector2(flag.x,flag.z))
            radii.append(float(flag.radius))
            labels.append(flag.label)
        for team in [2,3]:
            var base:Array = layout.bases[str(team)]
            bases[team] = Vector2(base[0],base[1])
    for i in locations.size():
        var p:Vector2 = locations[i]
        var point := arena.ground_at(p.x,p.y)
        centers.append(point)
        var flag := Flag.new()
        add_child(flag)
        flag.build(arena,point,radii[i],i)
        flags.append(flag)
        slots[i] = spawn_slots(arena,point,radii[i])
    for team in bases:
        var p:Vector2 = bases[team]
        slots[-team] = spawn_slots(arena,arena.ground_at(p.x,p.y),8.5)
    for key in slots:
        print("Spawn group ",key," slots ",slots[key].size())
        if slots[key].size() < Rules.MAX_TEAM:
            push_error("Domination spawn group %d has only %d positions" % [key,slots[key].size()])
            return false
    for i in centers.size():
        contested_slots[i] = distant_spawn_slots(arena,i)
        print("Contested spawn group ",i," slots ",contested_slots[i].size())
        if contested_slots[i].size() < Rules.MAX_TEAM:
            push_error("Domination contested spawn group %d has only %d positions" % [i,contested_slots[i].size()])
            return false
    # Walking distance matters here. Some short lines on the map cross a block.
    var nav := arena.navigation
    for i in centers.size():
        var costs := PackedFloat32Array()
        for target in centers:
            var path := nav.get_point_path(nav.get_closest_point(centers[i]),nav.get_closest_point(target))
            if path.is_empty(): return false
            var cost := 0.0
            for j in range(1,path.size()): cost += path[j-1].distance_to(path[j])
            costs.append(cost)
        lane_cost.append(costs)
    return true

func spawn_slots(arena:CityArena, point:Vector3, radius:float) -> Array[Vector3]:
    var candidates:Array[Vector3] = []
    var result:Array[Vector3] = []
    var nav := arena.navigation
    for id in nav.get_point_ids():
        var p := nav.get_point_position(id)
        var d := p.distance_to(point)
        if d >= 1.5 and d <= radius and arena.walk_connector_clear(point,p):
            candidates.append(p)
    candidates.sort_custom(func(a,b):return a.distance_squared_to(point) < b.distance_squared_to(point))
    for p in candidates:
        var clear := true
        for other in result:
            if other.distance_to(p)<1.25: clear = false
        if clear: result.append(p)
    # Preserve the capture radius. If a tight flag lacks room for a full
    # team, extend its deployment group along verified navigation edges.
    if result.size()<Rules.MAX_TEAM:
        var nearby:Array[int]=[]
        var visited := {}
        for p in candidates:
            var id := nav.get_closest_point(p)
            if not visited.has(id):
                nearby.append(id)
                visited[id]=true
        while not nearby.is_empty() and result.size()<Rules.MAX_TEAM:
            var id:int=nearby.pop_front()
            for neighbor in nav.get_point_connections(id):
                if visited.has(neighbor): continue
                visited[neighbor]=true
                var p := nav.get_point_position(neighbor)
                if p.distance_to(point)>18.0: continue
                nearby.append(neighbor)
                if p.distance_to(point)<1.5: continue
                if result.any(func(other:Vector3):return other.distance_squared_to(p)<1.25*1.25):continue
                result.append(p)
                if result.size()>=Rules.MAX_TEAM:break
    return result

func distant_spawn_slots(arena:CityArena, index:int) -> Array[Vector3]:
    var result:Array[Vector3] = []
    var nav := arena.navigation
    var point := centers[index]
    # Walk the baked graph from a verified regular spawn. This keeps the
    # outer positions connected to the flag even when a building blocks it.
    var start := nav.get_closest_point(slots[index][0])
    var queue:Array[int] = [start]
    var visited := {start:true}
    var cursor := 0
    var capsule := CapsuleShape3D.new()
    capsule.radius = .34
    capsule.height = 1.82
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = capsule
    query.collision_mask = CityArena.PLAYER_COLLISION_MASK
    var space := arena.get_world_3d().direct_space_state
    while cursor < queue.size():
        var id := queue[cursor]
        cursor += 1
        for neighbor in nav.get_point_connections(id):
            if not visited.has(neighbor):
                visited[neighbor] = true
                queue.append(neighbor)
        var p := nav.get_point_position(id)
        var distance := Vector2(p.x-point.x,p.z-point.z).length()
        if distance < Rules.DISTANT_SPAWN_MIN or distance > Rules.DISTANT_SPAWN_MAX or site_at(p)>=0: continue
        if result.any(func(other:Vector3):return other.distance_squared_to(p)<1.25*1.25): continue
        query.transform = Transform3D(Basis.IDENTITY,p+Vector3.UP*.91)
        if space.intersect_shape(query,1).is_empty(): result.append(p)
    return result

func site_at(p:Vector3) -> int:
    for i in centers.size():
        var diff := p-centers[i]
        if absf(diff.y)<2.4 and diff.x*diff.x+diff.z*diff.z <= radii[i]*radii[i]:
            return i
    return -1

func paint() -> void:
    for i in flags.size():
        flags[i].update_flag(state.owners[i],state.meters[i])

func bench(actor:CityActor, delay:float = 0.0) -> void:
    actor.alive = false
    actor.collision_layer = 0
    actor.domination_buy_until = 0.0
    actor.refresh_visibility()
    actor.mount.hide()
    actor.health = 0
    actor.flash_left = 0
    respawn_at[actor.actor_id] = game.now + delay
    forget_orders(actor.actor_id)

func forget_orders(id:int) -> void:
    assignments.erase(id)
    assigned_slots.erase(id)
    assault_routes.erase(id)
    game.bot_brains.erase(id)
    game.bot_routes.erase(id)
    game.remote_commands.erase(id)
    game.blocked_triggers.erase(id)
    game.step_distance.erase(id)

func wait_left(id:int) -> float:
    return maxf(0.0,float(respawn_at.get(id,0.0))-game.now)

func deploy(actor:CityActor, index:int) -> bool:
    if not game.is_host or not game.active or actor == null or actor.alive or wait_left(actor.actor_id)>0.00001: return false
    if game.rules.phase not in [CityRules.Phase.WAITING,CityRules.Phase.COMBAT] or not state.can_spawn(actor.team,index): return false
    var distant := state.uses_distant_spawn(actor.team,index)
    # Occupancy can change between the previous tick and a deployment RPC.
    if index != Rules.BASE and not distant:
        for other:CityActor in game.players.values():
            if other.alive and other.team!=actor.team and site_at(other.global_position)==index:
                distant = true
                break
    var group:Array = contested_slots[index] if distant else slots[-actor.team if index==Rules.BASE else index]
    var best := -INF
    var spawn := Vector3.ZERO
    for p:Vector3 in group:
        var rank := 0.0
        for other:CityActor in game.players.values():
            if not other.alive: continue
            var d := other.global_position.distance_squared_to(p)
            if d < 1.1:
                rank = -INF
                break
            if other.team != actor.team: rank -= 300.0/(d+1.0)
            else: rank -= 1.0/(d+1.0)
        if rank > best:
            best = rank
            spawn = p
    if best == -INF: return false
    forget_orders(actor.actor_id)
    respawn_at.erase(actor.actor_id)
    var target := centers[0 if actor.team==2 else 4] if index==Rules.BASE else centers[index]
    var dir := target-spawn
    actor.visible = true
    actor.spawn_at(spawn,false,atan2(-dir.x,-dir.z))
    actor.played_round = 1
    actor.last_purchases.clear()
    actor.domination_buy_until = game.now + 12.0
    if actor.bot:
        actor.domination_loadout = game.bot_tactics.loadout(game,actor)
    var kit := Profile.normalize(actor.domination_loadout,0,game.equipment)
    actor.inventory = {"primary":kit.primary,"secondary":kit.secondary,"melee":"utility"}
    actor.ammunition.clear()
    for id in actor.inventory.values():
        var item:Dictionary = game.equipment[id]
        actor.ammunition[id] = {"mag":int(item.magazine),"reserve":int(item.reserve)}
    actor.equipped = kit.primary
    if kit.armor: actor.buy("armor")
    for id in kit.grenades: buy_gear(actor,id)
    actor.equip(kit.primary)
    actor.update_model()
    actor.handling.reset()
    if actor.handling.active():actor.handling.play("Draw")
    else: actor.handling.play("Draw",0.30)
    if actor.actor_id == game.local_id:
        game.look_yaw = actor.yaw
        game.look_pitch = 0
        game.pending_slot = ""
    return true

func prepare() -> void:
    var rules:CityRules = game.rules
    if rules.phase == CityRules.Phase.MATCH_RESULT:
        if game.now < rules.deadline: return
        rules.reset()
        game.death_replay.reset(game)
        game.clear_round_objects()
        state = Rules.new()
        rally.clear()
        rally_until.clear()
        for a:CityActor in game.players.values():
            a.kills = 0
            a.deaths = 0
            a.death_age = -1.0
            a.credits = 5000
            bench(a)
        paint()
    var ready := {2:false,3:false}
    var human_ready := false
    for actor:CityActor in game.players.values():
        if rules.live() or actor.bot or actor.alive: ready[actor.team] = true
        if not actor.bot and actor.alive: human_ready = true
    if not ready[2] or not ready[3]:
        rules.phase = CityRules.Phase.WAITING
        return
    if rules.phase == CityRules.Phase.WAITING:
        if not human_ready and not game.observing: return
        rules.round_number = 1
        rules.phase = CityRules.Phase.COMBAT
    for actor:CityActor in game.players.values():
        if actor.bot and not actor.alive and wait_left(actor.actor_id)<=.00001:
            var goal := choose_goal(actor)
            var origin := Rules.BASE
            var distance := INF
            for i in centers.size():
                if not state.can_spawn(actor.team,i): continue
                var risk := state.count(5-actor.team,i)*25.0
                var cost:float = lane_cost[i][goal]+risk
                if state.uses_distant_spawn(actor.team,i): cost += Rules.DISTANT_SPAWN_MIN
                if cost < distance:
                    origin = i
                    distance = cost
            if deploy(actor,origin) or (origin!=Rules.BASE and deploy(actor,Rules.BASE)):
                assignments[actor.actor_id] = goal

func grenade_count(actor:CityActor) -> int:
    var count := 0
    for id in Profile.GRENADES:
        count += int(actor.ammunition.get(id,{}).get("mag",0))
    return count

func buy_gear(actor:CityActor,id:String) -> String:
    if id == "armor": return actor.buy(id)
    if id not in Profile.GRENADES: return "Vyber kevlar nebo granát"
    if grenade_count(actor)>=2: return "Můžeš nést nejvýše dva granáty"
    var item:Dictionary = game.equipment[id]
    if actor.credits<int(item.price): return "Nedostatek kreditů"
    actor.credits -= int(item.price)
    actor.inventory[item.slot] = id
    if not actor.ammunition.has(id): actor.ammunition[id] = {"mag":0,"reserve":0}
    actor.ammunition[id].mag += 1
    return "Zakoupeno"

func buy_remaining(actor:CityActor = null) -> float:
    if game.rules.phase not in [CityRules.Phase.WAITING,CityRules.Phase.COMBAT]: return 0.0
    return maxf(0.0,actor.domination_buy_until-game.now) if actor and actor.alive else 0.0

func tick(delta:float) -> void:
    if not game.rules.live(): return
    state.blue.fill(0)
    state.red.fill(0)
    for actor:CityActor in game.players.values():
        if not actor.alive: continue
        var i := site_at(actor.global_position)
        if i < 0: continue
        if actor.team == 2: state.blue[i] += 1
        else: state.red[i] += 1
    state.advance(delta)
    paint()
    if state.winner:
        game.rules.phase = CityRules.Phase.MATCH_RESULT
        game.rules.winner = state.winner
        game.rules.reason = state.reason
        game.rules.deadline = game.now + float(game.config.match_result)

# Once the opening flags settle, give each team a shared priority. Rotate
# an unfinished assignment after a while so a tied flag cannot absorb
# every respawn for the entire match.
func priority_flag(team:int) -> int:
    if state.elapsed < 32: return -1
    var previous:int = rally.get(team,-1)
    if previous >= 0 and state.owners[previous] != team and state.elapsed < float(rally_until[team]):
        return previous
    var goal := -1
    var best := INF
    for i in centers.size():
        if state.owners[i] == team: continue
        var distance := 180.0
        for home in centers.size():
            if state.owners[home] == team: distance = minf(distance,lane_cost[home][i])
        var cost := distance - 18.0 * mini(3,state.count(team,i)) + 18.0 * state.count(5-team,i)
        if i == previous: cost += 65.0
        if state.owners[i] == 0: cost -= 32.0
        if cost < best:
            goal = i
            best = cost
    rally[team] = goal
    rally_until[team] = state.elapsed + 38.0
    return goal

func choose_goal(actor:CityActor) -> int:
    var priority := priority_flag(actor.team)
    var origin := actor.position
    if not actor.alive:
        var base:Vector2 = bases[actor.team]
        origin = Vector3(base.x,0,base.y)
    var anchor := 0
    for i in centers.size():
        if origin.distance_squared_to(centers[i]) < origin.distance_squared_to(centers[anchor]):
            anchor = i
    var best := INF
    var goal := anchor
    var trailing := state.score[5-actor.team]-state.score[actor.team]>75
    for i in centers.size():
        var assigned := 0
        for id in assignments:
            var other:CityActor = game.players.get(id)
            if id != actor.actor_id and other and other.alive and assignments[id] == i and other.team == actor.team:
                assigned += 1
        var enemies := state.count(5-actor.team,i)
        var allies := state.count(actor.team,i)
        var cost:float = lane_cost[anchor][i] * 0.48 + origin.distance_to(centers[i]) * 0.52
        cost += assigned * 34.0
        if i == priority:
            var group_size := ceili(game.count_team(actor.team)*(0.65 if trailing else 0.45))
            cost -= (132.0 if trailing else 96.0) if assigned<group_size else 10.0
        if state.owners[i] == actor.team:
            if enemies>0 or absf(state.meters[i])<0.99:
                cost -= 72.0 if assigned<=enemies else 18.0
            else:
                # Leave a small screen on forward flags; keep most of the
                # squad moving toward the next capturable position.
                var threat_distance := INF
                for j in centers.size():
                    if state.owners[j]!=actor.team: threat_distance=minf(threat_distance,lane_cost[i][j])
                var frontline := threat_distance<100.0
                cost += 15.0 if frontline and assigned==0 else 158.0
        elif allies>0 and enemies>=allies:
            cost -= 35.0
        elif state.owners[i]==0:
            cost -= 18.0
        if assignments.get(actor.actor_id,-1) == i: cost -= 34.0
        if cost < best:
            best = cost
            goal = i
    return goal

# Face the actual street between a flag and the nearest opposing flag.
func flag_watch(goal:int,team:int) -> Vector3:
    var incoming := -1
    var best := INF
    for i in centers.size():
        if i==goal or state.owners[i]==team: continue
        if lane_cost[goal][i]<best:
            best=lane_cost[goal][i]
            incoming=i
    if incoming<0: return game.bot_tactics.approach(game,centers[goal],5-team)
    var key := Vector2i(goal,incoming)
    if watch_points.has(key): return watch_points[key]
    var nav: AStar3D = game.arena.navigation
    var path := nav.get_point_path(nav.get_closest_point(centers[goal]),nav.get_closest_point(centers[incoming]))
    var point := centers[incoming]
    for p in path:
        if p.distance_to(centers[goal])>float(radii[goal])+7.0:
            point=p
            break
    watch_points[key]=point
    return point

func flag_slot(actor:CityActor,goal:int) -> Vector3:
    var prior:Dictionary = assigned_slots.get(actor.actor_id,{})
    if not prior.is_empty() and prior.goal==goal: return prior.point
    var places:Array = slots[goal]
    var offset := Vector3.RIGHT.rotated(Vector3.UP,absi(actor.actor_id)*2.39996)*float(radii[goal])*0.67
    var ideal := centers[goal]+offset
    var best := INF
    var target:Vector3 = places[0]
    for p:Vector3 in places:
        var score := p.distance_to(ideal)
        for id in assigned_slots:
            var mate:CityActor = game.players.get(id)
            if id==actor.actor_id or not mate or not mate.alive or mate.team!=actor.team: continue
            var other:Dictionary = assigned_slots[id]
            if other.goal==goal and p.distance_squared_to(other.point)<2.4*2.4: score+=12.0
        if score<best:
            best=score
            target=p
    assigned_slots[actor.actor_id]={"goal":goal,"point":target}
    return target

# Flank an occupied flag from the street opposite the main assault. The
# origin is the team's current front line, including captured respawn points.
func assault_waypoint(actor:CityActor,goal:int) -> Dictionary:
    var plan:Dictionary=assault_routes.get(actor.actor_id,{})
    if plan.is_empty() or plan.goal!=goal:
        var source:Vector2=bases[actor.team]
        var nearest:=INF
        for i in centers.size():
            if state.owners[i]==actor.team and lane_cost[i][goal]<nearest:
                nearest=lane_cost[i][goal]
                source=Vector2(centers[i].x,centers[i].z)
        var nav:AStar3D=game.arena.navigation
        var center:=centers[goal]
        var path:=nav.get_point_path(nav.get_closest_point(center),nav.get_closest_point(Vector3(source.x,0,source.y)))
        var radius:float=game.BotTactics.profile(game.arena.map_id).flank
        var incoming:=Vector3(source.x,center.y,source.y)-center
        for point in path:
            if point.distance_to(center)>=radius:
                incoming=point-center
                break
        incoming.y=0.0
        var side:=1.0 if absi(actor.actor_id)%2==0 else -1.0
        var offset:=incoming.normalized().rotated(Vector3.UP,side*1.35)*radius
        var target:Vector3=game.bot_tactics.position_near(game,center,offset,radius+4.0,center)
        plan={"goal":goal,"target":target,"until":game.now+radius/3.0+25.0,"done":false,"leash":radius+6.0}
        assault_routes[actor.actor_id]=plan
    if actor.position.distance_to(plan.target)<2.0 or actor.position.distance_to(centers[goal])<float(radii[goal])+1.0 or game.now>=float(plan.until):
        plan.done=true
    return plan

func bot_order(actor:CityActor) -> Dictionary:
    var goal:int = assignments.get(actor.actor_id,-1)
    if goal<0 or (Engine.get_physics_frames()+absi(actor.actor_id)*11)%180==0:
        # Commit until the flag is gained, then reassess the front. A guard
        # does not abandon an active neutralization by the opposing team.
        if goal<0 or site_at(actor.position)!=goal or (state.owners[goal]==actor.team and state.count(5-actor.team,goal)==0):
            goal=choose_goal(actor)
            assignments[actor.actor_id]=goal
    var target := flag_slot(actor,goal)
    var role := "capture" if state.owners[goal]!=actor.team else "guard"
    var leash := float(radii[goal])-0.5
    if state.owners[goal]==5-actor.team and state.elapsed>32.0 and absi(actor.actor_id)%3==1:
        var plan:=assault_waypoint(actor,goal)
        if not plan.done:
            target=plan.target
            role="capture_flank"
            leash=plan.leash
    else: assault_routes.erase(actor.actor_id)
    return {"target":target,"stop":0.9,"watch":flag_watch(goal,actor.team)-actor.position,"role":role,"anchor":centers[goal],"leash":leash}
