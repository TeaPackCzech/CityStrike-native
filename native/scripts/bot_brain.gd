extends RefCounted

# Decisions use simulation time. A bot remembers observations, never a live
# transform: an opponent moving out of sight cannot steer its aim.
const REACTION := [0.58, 0.34, 0.21]
const TURN_RATE := [2.5, 3.8, 5.2]
const AIM_ERROR := [0.047, 0.025, 0.014]
const HALF_FOV_COS := 0.342  # 140 degrees across
const MEMORY := 1.65
const SCAN_PERIOD := 0.16
var target_id := 0
var last_seen := Vector3.ZERO
var seen_at := -INF
var ready_at := INF
var heard_point := Vector3.ZERO
var heard_until := -INF
var next_scan:float
var phase:float
var engaged_at := -INF
var cover_point := Vector3.ZERO
var cover_until := -INF
var cover_found := false
var shared_at := -INF
var shared_point := Vector3.ZERO
var next_team_scan := -INF

func _init(id:int, now:float) -> void:
    phase = fposmod(absi(id) * 2.39996, TAU)
    next_scan = now + SCAN_PERIOD * phase / TAU

func hear(point:Vector3, now:float) -> void:
    # A sound conveys an approximate location, without revealing a target ID.
    heard_point = point.snapped(Vector3(4,2,4))
    heard_until = now + 1.15

func obscured(game:CityGame, eye:Vector3, point:Vector3) -> bool:
    for cloud in game.clouds:
        if game.now >= float(cloud.until): continue
        var center:Vector3 = cloud.point + Vector3.UP * 1.2
        if Geometry3D.get_closest_point_to_segment(center,eye,point).distance_squared_to(center) < 2.7 * 2.7:
            return true
    return false

func scan(game:CityGame, actor:CityActor, skill:int) -> void:
    var eye := actor.eye_position()
    var forward := -actor.head.global_basis.z
    var best := INF
    var selected := 0
    var point := Vector3.ZERO
    var radius:float = game.BotTactics.profile(game.arena.map_id).vision
    for other:CityActor in game.players.values():
        if not other.alive or other.team == actor.team: continue
        var center := other.global_position.lerp(other.eye_position(),0.76)
        var offset := center-eye
        var d := offset.length_squared()
        if d > radius * radius or forward.dot(offset.normalized()) < HALF_FOV_COS: continue
        # A small preference avoids switching between two crossing characters.
        var score := d * (0.72 if other.actor_id == target_id else 1.0)
        if score >= best or obscured(game,eye,center) or not game.clear_reach(eye,center): continue
        best = score
        selected = other.actor_id
        point = center
    if selected != 0:
        if target_id != selected:
            ready_at = game.now + REACTION[skill] + 0.055 * phase / TAU
            if game.now-seen_at>MEMORY: engaged_at = game.now
        last_seen = point
        seen_at = game.now
    target_id = selected

func weapon_slot(actor:CityActor, contact:bool) -> String:
    # Under pressure prefer ammunition already loaded; in a quiet moment
    # return to the primary even if it needs a fresh magazine.
    var reloadable := ""
    for slot in ["primary","secondary"]:
        var id:String = actor.inventory.get(slot,"")
        if id.is_empty(): continue
        var ammo:Dictionary = actor.ammunition[id]
        if ammo.mag > 0: return slot
        if ammo.reserve > 0:
            if not contact: return slot
            if reloadable.is_empty(): reloadable = slot
    return "melee" if reloadable.is_empty() else reloadable

func trigger_clear(game:CityGame, actor:CityActor, yaw:float, pitch:float) -> bool:
    var eye := actor.eye_position()
    if obscured(game,eye,last_seen): return false
    var state := actor.get_world_3d().direct_space_state
    var ray := PhysicsRayQueryParameters3D.create(eye,last_seen,7,[actor.get_rid()])
    var hit := state.intersect_ray(ray)
    if hit.is_empty() or not hit.collider is CityActor or hit.collider.actor_id != target_id: return false
    # Also check the actual heading while the bot's look catches up.
    var heading := -actor.fire_control.basis(yaw,pitch).z
    ray.to = eye + heading * (eye.distance_to(last_seen) + 0.4)
    hit = state.intersect_ray(ray)
    return hit.is_empty() or (hit.collider is CityActor and hit.collider.team != actor.team)

# Team reports convey an approximate observed position only. Each recipient
# must still turn, see and acquire the enemy before firing.
func share_contact(game:CityGame, actor:CityActor) -> void:
    if game.now < next_team_scan: return
    next_team_scan = game.now + 0.55
    for id in game.bot_brains:
        if id==actor.actor_id: continue
        var mate:CityActor = game.players.get(id)
        if not mate or not mate.alive or mate.team!=actor.team or actor.position.distance_squared_to(mate.position)>32.0*32.0: continue
        var brain = game.bot_brains[id]
        if brain.seen_at>shared_at and game.now-brain.seen_at<2.1:
            shared_at = brain.seen_at
            shared_point = brain.last_seen.snapped(Vector3(2,2,2))

func ground_contact(game:CityGame, point:Vector3) -> Vector3:
    var ground := game.arena.ground_at(point.x,point.z)
    return ground if ground.y>-90.0 else point

func within_assignment(point:Vector3, order:Dictionary) -> bool:
    if not order.has("anchor"): return true
    return point.distance_to(order.anchor)<=float(order.leash)

func nearby_cover(game:CityGame, actor:CityActor) -> bool:
    if game.now<cover_until: return cover_found
    cover_until = game.now + 1.4
    cover_found = false
    var away := actor.position-last_seen
    away.y = 0.0
    if away.length_squared()<0.01: return false
    var radius:float = game.BotTactics.profile(game.arena.map_id).cover
    var best := INF
    for angle in [0.0,-0.75,0.75,-1.45,1.45,-2.15,2.15]:
        var desired := actor.position + away.normalized().rotated(Vector3.UP,angle)*radius*0.68
        var p := game.arena.ground_at(desired.x,desired.z)
        if p.y<-90.0 or not game.arena.walk_connector_clear(actor.position,p): continue
        if game.clear_reach(p+Vector3.UP*1.4,last_seen): continue
        var cost := p.distance_to(actor.position)+absf(angle)*0.7
        if cost<best:
            best=cost
            cover_point=p
            cover_found=true
    return cover_found

func side_step(game:CityGame, actor:CityActor, look:Vector3, sign_value:float) -> Vector3:
    var side := Vector3(look.z,0,-look.x).normalized()*sign_value
    var eye := actor.position+Vector3.UP*0.8
    for direction in [side,-side]:
        var ray := PhysicsRayQueryParameters3D.create(eye,eye+direction*1.8,1|2|8,[actor.get_rid()])
        if actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return direction
    return Vector3.ZERO

func command(game:CityGame, actor:CityActor, delta:float, order:Dictionary) -> Dictionary:
    var skill := game.bot_difficulty
    var role:String = order.get("role","guard")
    var urgent:bool = order.get("urgent",false) or role=="escape"
    if actor.flash_left > 0.0:
        target_id = 0
        seen_at = -INF
    elif game.now >= next_scan:
        next_scan = game.now + SCAN_PERIOD
        scan(game,actor,skill)
    var target:CityActor = game.players.get(target_id)
    var visible := target != null and target.alive and target.team != actor.team
    if not visible: target_id = 0
    var has_memory := game.now - seen_at < MEMORY
    if actor.flash_left<=0.0: share_contact(game,actor)
    var team_contact := game.now-shared_at<2.1 and actor.flash_left<=0.0
    var heard := game.now<heard_until and actor.flash_left<=0.0
    var destination:Vector3 = order.target
    var stop:float = order.stop
    var slot := weapon_slot(actor,has_memory)
    var chosen_id:String = actor.inventory[slot]
    var item:Dictionary = game.equipment[chosen_id]
    var ammo:Dictionary = actor.ammunition[chosen_id]
    var preferred:float = game.BotTactics.profile(game.arena.map_id).range
    if slot=="secondary": preferred *= 0.65
    if item.has("unscoped") or item.has("zoom_spread"): preferred *= 1.5
    preferred = minf(preferred,float(item.range)*0.85)
    var committed := role in ["plant","defuse","rescue","recover","escort"]
    var can_pursue := role in ["entry","flank","reserve","support","retake","intercept"]
    var moving_to_goal := actor.position.distance_to(destination)>stop
    var capturing := role in ["capture","capture_flank"]
    var capture_needed := capturing and moving_to_goal and game.now-engaged_at>1.55
    var retreating := false
    var operate:bool = order.get("operate",false)
    var clear_threat := operate and visible and not urgent and game.objective_operator!=actor.actor_id and game.now-engaged_at<1.6 and slot!="melee"
    if not urgent and not committed and has_memory and (actor.health<45.0 or actor.reload_left>0.0 or ammo.mag==0):
        if nearby_cover(game,actor) and within_assignment(cover_point,order):
            destination = cover_point
            stop = 0.7
            retreating = true
    if not urgent and not retreating and not committed and not capture_needed and not visible and can_pursue:
        var investigation := last_seen if has_memory else (heard_point if heard else shared_point)
        if (has_memory or heard or team_contact) and within_assignment(investigation,order):
            destination = ground_contact(game,investigation)
            stop = 2.0
    var direction := Vector3.ZERO
    var traveling := actor.position.distance_to(destination)>stop
    var holding_fire_position := false
    if visible and not retreating and not urgent:
        var distance := actor.eye_position().distance_to(last_seen)
        var need_to_advance := slot=="melee" or distance>preferred*1.25
        var objective_priority := committed and (game.now-engaged_at>2.2 or not moving_to_goal)
        if not need_to_advance and not objective_priority and not capture_needed:
            traveling = false
            holding_fire_position = true
            # Brief lateral movement at close range. At medium range plant
            # the feet to let the real weapon accuracy settle.
            if distance<preferred*0.55 and fposmod(game.now+phase,1.25)>0.77:
                direction = side_step(game,actor,last_seen-actor.position,signf(sin(game.now*2.7+phase)))
        elif need_to_advance and can_pursue and not committed and within_assignment(last_seen,order):
            destination = ground_contact(game,last_seen)
            stop = maxf(0.65,preferred*0.7)
            traveling = actor.position.distance_to(destination)>stop
    if clear_threat:
        traveling=false
        direction=Vector3.ZERO
        holding_fire_position=true
    if traveling: direction = game.route_direction(actor,destination)
    var look:Vector3 = direction if traveling else order.get("watch",destination-actor.position)
    if has_memory:
        look = last_seen - actor.eye_position()
    elif heard:
        look = heard_point - actor.eye_position()
    elif team_contact and not urgent and not traveling:
        look = shared_point-actor.eye_position()
    var desired_yaw := actor.yaw if traveling else phase
    if Vector2(look.x,look.z).length_squared()>0.001: desired_yaw = atan2(-look.x,-look.z)
    if not traveling and not has_memory and not heard and not team_contact:
        desired_yaw += sin(game.now * 0.73 + phase) * 0.68
    var desired_pitch := 0.0
    if has_memory:
        desired_pitch = atan2(look.y,Vector2(look.x,look.z).length())
        desired_yaw += sin(game.now * 2.9 + phase) * AIM_ERROR[skill]
        var compensation := 0.30 + skill*0.23
        desired_yaw -= actor.fire_control.kick.x * compensation
        desired_pitch -= actor.fire_control.kick.y * compensation
    var yaw := rotate_toward(actor.yaw,desired_yaw,TURN_RATE[skill]*delta)
    var pitch := move_toward(actor.pitch,desired_pitch,TURN_RATE[skill]*delta)
    var relative := Basis(Vector3.UP,-yaw) * direction
    var cmd := {"move":Vector2(relative.x,relative.z).normalized(),"yaw":yaw,"pitch":pitch,
        "use":order.get("use",false),"fire":false,"sight":false,"reload":false,"slot":"",
        "walk":order.get("walk",false) or (not urgent and not committed and not capturing and traveling and (has_memory or heard)),
        "crouch":holding_fire_position and direction.is_zero_approx() and slot!="melee" and look.length()>8.0 and actor.is_on_floor()}
    if operate and not clear_threat:
        cmd.move = Vector2.ZERO
        cmd.use = true
        cmd.walk = false
        cmd.crouch = false
        return cmd
    if actor.equipped != chosen_id:
        cmd.slot = slot
        return cmd
    if int(item.magazine)>0 and int(ammo.reserve)>0:
        cmd.reload = ammo.mag==0 or (not has_memory and int(ammo.mag)<=int(item.magazine)*0.45) or (retreating and not visible and int(ammo.mag)<int(item.magazine)*0.8)
    if not visible or cmd.reload or actor.reload_left>0 or game.now<ready_at or role=="escape": return cmd
    if look.length_squared()>float(item.range)*float(item.range): return cmd
    cmd.sight = slot!="melee"
    if item.has("unscoped") or item.has("zoom_spread"):
        cmd.aim = actor.handling.kind!="awp" or (actor.handling.zoom==0 and not actor.handling.busy())
    if traveling and slot!="melee" and not urgent and not capturing and look.length_squared()>100.0: cmd.walk = true
    var lined_up := absf(angle_difference(yaw,desired_yaw))<0.065 and absf(pitch-desired_pitch)<0.065
    var window := fposmod(game.now-ready_at,0.65+phase*0.015)<0.27+skill*0.065
    if lined_up and window and actor.fire_cooldown<=delta and (bool(item.automatic) or not actor.fire_was_down):
        cmd.fire = trigger_clear(game,actor,yaw,pitch)
    return cmd
