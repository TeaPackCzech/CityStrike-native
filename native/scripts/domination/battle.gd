extends Node3D

const Rules = preload("res://scripts/domination/control.gd")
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
var respawn_at:Dictionary = {}
var assignments:Dictionary = {}
var lane_cost:Array = []
var rally := {}
var rally_until := {}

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
    actor.visible = false
    actor.mount.hide()
    actor.health = 0
    actor.flash_left = 0
    respawn_at[actor.actor_id] = game.now + delay
    forget_orders(actor.actor_id)

func forget_orders(id:int) -> void:
    assignments.erase(id)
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
    var group:Array = slots[-actor.team if index==Rules.BASE else index]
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
    actor.credits = 6000
    actor.last_purchases.clear()
    actor.buy("carbine" if actor.team==2 else "assault")
    actor.buy("armor")
    actor.credits = 0
    actor.ammunition[actor.equipped].reserve = int(game.equipment[actor.equipped].reserve)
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
        game.clear_round_objects()
        state = Rules.new()
        rally.clear()
        rally_until.clear()
        for a:CityActor in game.players.values():
            a.kills = 0
            a.deaths = 0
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
                if state.owners[i] != actor.team: continue
                var risk := state.count(5-actor.team,i)*25.0
                var cost:float = lane_cost[i][goal]+risk
                if cost < distance:
                    origin = i
                    distance = cost
            if deploy(actor,origin):
                assignments[actor.actor_id] = goal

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
        var cost := distance - 12.0 * mini(3,state.count(team,i))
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
    for i in centers.size():
        var assigned := 0
        for id in assignments:
            if id != actor.actor_id and assignments[id] == i and game.players[id].team == actor.team:
                assigned += 1
        var enemies := state.count(5-actor.team,i)
        var allies := state.count(actor.team,i)
        var cost:float = lane_cost[anchor][i] * 0.48 + origin.distance_to(centers[i]) * 0.52
        cost += assigned * 34.0
        if i == priority:
            var group_size := ceili(game.count_team(actor.team)*0.45)
            cost -= 96.0 if assigned < group_size else 16.0
        if state.owners[i] == actor.team:
            cost += 145.0 if enemies == 0 and absf(state.meters[i]) > 0.99 else -38.0
        elif allies > 0 and enemies >= allies:
            cost -= 24.0
        if assignments.get(actor.actor_id,-1) == i: cost -= 22.0
        if cost < best:
            best = cost
            goal = i
    return goal

func bot_order(actor:CityActor) -> Dictionary:
    var goal:int = assignments.get(actor.actor_id,-1)
    if goal < 0 or (Engine.get_physics_frames()+absi(actor.actor_id)*11)%120 == 0:
        # Stay inside until a capture finishes, even if a nearby flag changes.
        if goal < 0 or site_at(actor.position) != goal or state.owners[goal] == actor.team:
            goal = choose_goal(actor)
            assignments[actor.actor_id] = goal
    var places:Array = slots[goal]
    var target:Vector3 = places[absi(actor.actor_id)%places.size()]
    return {"target":target,"stop":1.1,"watch":target-centers[goal]}
