extends RefCounted

# Decisions use simulation time. A bot remembers observations, never a live
# transform: an opponent moving out of sight cannot steer its aim.
const REACTION := [0.58, 0.34, 0.21]
const TURN_RATE := [2.5, 3.8, 5.2]
const AIM_ERROR := [0.047, 0.025, 0.014]
const HALF_FOV_COS := 0.342  # 140 degrees across
const MEMORY := 1.65
const SCAN_PERIOD := 0.16
var utility:=preload("res://scripts/bot_utility.gd").new()
var pressure_until:=-INF
var bearing:=Vector3.ZERO
var hide_until:=-INF
var peek_until:=-INF
var peek_point:=Vector3.ZERO
var next_cover:=-INF
var next_glance:=-INF
var glance:=0.0
var left_first:=false
var target_id := 0
var last_seen := Vector3.ZERO
var seen_at := -INF
var ready_at := INF
var heard_point := Vector3.ZERO
var heard_until := -INF
var next_scan:float
var phase:float
var blocked_until:=-INF
var engaged_at := -INF
var cover_point := Vector3.ZERO
var shared_at := -INF
var shared_point := Vector3.ZERO
var next_team_scan := -INF

func _init(id:int, now:float) -> void:
    phase = fposmod(absi(id) * 2.39996, TAU)
    left_first=absi(id)%2==0
    next_glance=now+phase*.11
    next_scan = now + SCAN_PERIOD * phase / TAU

func suppress(actor:CityActor,direction:Vector3,now:float) -> void:
    if now>=pressure_until:
        bearing=actor.eye_position()+direction.normalized().rotated(Vector3.UP,sin(phase+now)*.19)*22.0
    pressure_until=now+1.1

# Look into open side streets and past corners. Movement stays in world
# space while the head and weapon turn independently of the route.
func sweep(game:CityGame,actor:CityActor,forward:Vector3) -> float:
    if game.now>=next_glance:
        next_glance=game.now+.68+.18*absf(sin(phase+game.now))
        var side:=1.0 if left_first else -1.0
        left_first=not left_first
        var eye:=actor.eye_position()
        var probe:=forward.normalized().rotated(Vector3.UP,side*1.28)
        var open:=game.clear_reach(eye,eye+probe*5.5)
        glance=side*(1.16 if open else .45)
        if not game.clear_reach(eye,eye+forward.normalized()*3.5) and open: glance=side*1.47
    return glance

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
    var primary:String=actor.inventory.get("primary","")
    var spec:Dictionary=game.equipment.get(primary,{})
    if spec.has("unscoped") and int(actor.ammunition[primary].mag)>0: radius=float(spec.range)
    elif spec.has("zoom_spread"): radius=minf(float(spec.range),radius*1.65)
    for other:CityActor in game.players.values():
        if not other.alive or other.team == actor.team: continue
        var center := other.global_position.lerp(other.eye_position(),0.76)
        var offset := center-eye
        var d := offset.length_squared()
        if d > radius * radius or forward.dot(offset.normalized()) < HALF_FOV_COS: continue
        # A small preference avoids switching between two crossing characters.
        var score := d * (0.72 if other.actor_id == target_id else 1.0)
        if score>=best: continue
        if not game.clear_reach(eye,center):
            center=other.eye_position()
            if not game.clear_reach(eye,center):continue
        if obscured(game,eye,center): continue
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
    if contact:
        var distance:=actor.eye_position().distance_to(last_seen)
        var main:String=actor.inventory.get("primary","")
        var backup:String=actor.inventory.get("secondary","")
        var spec:Dictionary=actor.equipment.get(main,{})
        var loaded:=not backup.is_empty() and int(actor.ammunition[backup].mag)>0
        if distance<1.12 and (actor.reload_left>0 or not loaded): return "melee"
        if loaded and main!="":
            var pistol:=actor.equipped==backup
            if spec.has("unscoped") and distance<(11.0 if pistol else 8.0):return "secondary"
            if int(spec.pellets)>1 and distance>(16.0 if pistol else 21.0):return "secondary"
            if actor.reload_left>.4 and distance<13.0 and actor.equipped==main:return "secondary"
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
    if not hit.is_empty() and hit.collider is CityActor and hit.collider.team==actor.team:
        blocked_until=game.now+.38
        return false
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

# Choose a solid occluder with a clear capsule path. Reserve the spot,
# stay hidden through the reload and then peek toward the last sighting.
func take_cover(game:CityGame,actor:CityActor,threat:Vector3,order:Dictionary) -> bool:
    if game.now<next_cover:return false
    next_cover=game.now+.65
    var away:=actor.position-threat
    away.y=0.0
    if away.length_squared()<.01:return false
    var best:=INF
    var radius:float=game.BotTactics.profile(game.arena.map_id).cover
    for scale:float in [.36,.68,1.0]:
        for angle:float in [1.5,-1.5,.75,-.75,2.2,-2.2,0.0,2.75,-2.75]:
            var desired:=actor.position+away.normalized().rotated(Vector3.UP,angle)*radius*scale
            var point:=game.arena.ground_at(desired.x,desired.z)
            if point.y< -90.0:continue
            if not within_assignment(point,order) and within_assignment(actor.position,order):continue
            var eye:=point+Vector3.UP*1.65
            if game.clear_reach(eye,threat) or game.clear_reach(point+Vector3.UP*.85,threat):continue
            # Leave room for both shoulders and braking distance. The
            # centre ray can be hidden while the body is still exposed.
            var edge:=(threat-eye).cross(Vector3.UP).normalized()*.46
            if game.clear_reach(eye+edge,threat) or game.clear_reach(eye-edge,threat):continue
            var cost:=actor.position.distance_to(point)+.5*absf(absf(angle)-1.5)
            if cost>=best or not game.arena.walk_connector_clear(actor.position,point):continue
            for id in game.bot_brains:
                var other=game.bot_brains[id]
                if other!=self and game.players[id].team==actor.team and other.hide_until>game.now and point.distance_squared_to(other.cover_point)<4:cost+=8
            if cost<best:
                best=cost
                cover_point=point
    if best==INF:return false
    peek_point=actor.position
    hide_until=game.now+actor.position.distance_to(cover_point)/3.7+.65+phase*.08
    next_cover=hide_until+1.6
    return true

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
        var tracking_scope:bool=target_id!=0 and game.equipment[actor.equipped].has("unscoped")
        next_scan=game.now+(delta if tracking_scope else (.075 if target_id!=0 else SCAN_PERIOD))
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
    var sniper:=item.has("unscoped")
    if sniper:preferred=float(item.range)*.85
    elif int(item.pellets)>1:preferred=minf(preferred,9.0)
    var committed := role in ["plant","defuse","rescue","recover","escort"]
    var can_pursue := role in ["entry","flank","reserve","support","retake","intercept"]
    var moving_to_goal := actor.position.distance_to(destination)>stop
    var capturing := role in ["capture","capture_flank"]
    var capture_needed := capturing and moving_to_goal and game.now-engaged_at>1.55
    var retreating := false
    var operate:bool = order.get("operate",false)
    var clear_threat := operate and visible and not urgent and game.objective_operator!=actor.actor_id and game.now-engaged_at<1.6 and slot!="melee"
    var pinned:=game.now<pressure_until
    var dodge:=utility.dodge(game,actor) if not urgent and not operate else Vector3.ZERO
    var free:=not urgent and not operate and actor.flash_left<=0.0
    var threat:=last_seen if has_memory else bearing
    var under_fire:bool=pinned or (has_memory and (actor.health<45.0 or actor.reload_left>0.0 or ammo.mag==0 or (sniper and actor.fire_cooldown>.7)))
    if free and not committed and under_fire and game.now>=hide_until:
        take_cover(game,actor,threat,order)
    if free and not committed and game.now<hide_until:
        destination=cover_point
        stop=.19
        retreating=true
        if actor.reload_left>0.0: hide_until=maxf(hide_until,game.now+actor.reload_left+.1)
        peek_until=hide_until+.85
    elif free and not committed and game.now<peek_until and not visible:
        destination=peek_point
        stop=.5
        retreating=true
    if free and not committed and not retreating and dodge.is_zero_approx() and not sniper and actor.reload_left<=0:
        if has_memory and (not visible or (pinned and actor.health<60) or game.now-engaged_at>2.3):
            utility.plan(game,actor,last_seen,pinned or actor.health<45)
        if visible and actor.position.distance_squared_to(last_seen)<81: utility.slot=""
        var throw_cmd:=utility.throwing(game,actor,delta,TURN_RATE[skill])
        if not throw_cmd.is_empty(): return throw_cmd
    else:utility.slot=""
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
        # A scoped shooter gets a firing window on each contact even
        # while working towards a capture, then resumes the advance.
        if sniper and fposmod(game.now-engaged_at,3.8)<1.55:capture_needed=false
        var objective_priority := committed and (game.now-engaged_at>2.2 or not moving_to_goal)
        if not need_to_advance and not objective_priority and not capture_needed:
            traveling = false
            holding_fire_position = true
            # Brief lateral movement at close range. At medium range plant
            # the feet to let the real weapon accuracy settle.
            if not sniper and distance<preferred*0.55 and fposmod(game.now+phase,1.25)>0.77:
                direction = side_step(game,actor,last_seen-actor.position,signf(sin(game.now*2.7+phase)))
        elif need_to_advance and can_pursue and not committed and within_assignment(last_seen,order):
            destination = ground_contact(game,last_seen)
            stop = maxf(0.65,preferred*0.7)
            traveling = actor.position.distance_to(destination)>stop
    if visible and game.now<blocked_until and not urgent and not retreating and not operate:
        traveling=false
        holding_fire_position=false
        direction=side_step(game,actor,last_seen-actor.position,1.0 if phase>PI else -1.0)
    if clear_threat:
        traveling=false
        direction=Vector3.ZERO
        holding_fire_position=true
    if not dodge.is_zero_approx():
        traveling=true
        direction=dodge
        holding_fire_position=false
    elif retreating:
        if traveling: direction=(destination-actor.position).slide(Vector3.UP).normalized()
    elif traveling: direction=game.route_direction(actor,destination,urgent or committed)
    if pinned and not operate and not retreating and not committed and not urgent and dodge.is_zero_approx() and not sniper:
        var evasive:=side_step(game,actor,threat-actor.position,1.0 if phase>PI else -1.0)
        direction=(direction.normalized()*.45+evasive).normalized()
        holding_fire_position=false
    var look:Vector3 = direction if traveling else order.get("watch",destination-actor.position)
    if has_memory:
        look = last_seen - actor.eye_position()
    elif pinned:
        look=bearing-actor.eye_position()
    elif heard:
        look = heard_point - actor.eye_position()
    elif team_contact and not urgent:
        look = shared_point-actor.eye_position()
    var desired_yaw := actor.yaw if traveling else phase
    if Vector2(look.x,look.z).length_squared()>0.001: desired_yaw = atan2(-look.x,-look.z)
    if not has_memory and not heard and not pinned and not team_contact:
        if traveling and not look.is_zero_approx(): desired_yaw+=sweep(game,actor,look)
        else: desired_yaw+=sin(game.now*1.1+phase)*.91
    var desired_pitch := 0.0
    if has_memory:
        desired_pitch = atan2(look.y,Vector2(look.x,look.z).length())
        var error:float=AIM_ERROR[skill]
        if sniper: error=minf(error,[.35,.17,.085][skill]/maxf(1.0,look.length()))
        elif item.has("zoom_spread"):error*=.55
        desired_yaw+=sin(game.now*2.9+phase)*error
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
    if retreating or pinned or not dodge.is_zero_approx():cmd.walk=false
    if retreating and not traveling:cmd.crouch=true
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
    if not visible or cmd.reload or actor.reload_left>0 or role=="escape":
        if actor.handling.kind=="awp" and actor.handling.zoom>0 and not has_memory:
            cmd.aim=not actor.handling.previous_right and not actor.handling.busy() and actor.fire_cooldown<=0
        return cmd
    if look.length_squared()>float(item.range)*float(item.range): return cmd
    cmd.sight = slot!="melee"
    if item.has("unscoped") or item.has("zoom_spread"):
        if actor.handling.kind=="awp":
            var desired_zoom:=2 if look.length()>65.0 else 1
            cmd.aim=actor.handling.zoom<desired_zoom and not actor.handling.previous_right and not actor.handling.busy() and actor.fire_cooldown<=0
        else:cmd.aim=true
    if game.now<ready_at:return cmd
    if sniper:
        if actor.handling.kind=="awp" and not actor.handling.scoped():return cmd
        if actor.handling.aim<.96 or actor.velocity.length_squared()>.35 or actor.current_cone()>float(item.spread)*2.1:return cmd
    if traveling and not retreating and not pinned and dodge.is_zero_approx() and slot!="melee" and not urgent and not capturing and look.length_squared()>100.0: cmd.walk = true
    var lined_up := absf(angle_difference(yaw,desired_yaw))<0.065 and absf(pitch-desired_pitch)<0.065
    if sniper: lined_up=lined_up and absf(angle_difference(yaw,desired_yaw))*look.length()<.10 and absf(pitch-desired_pitch)*look.length()<.10
    var window := sniper or fposmod(game.now-ready_at,0.65+phase*0.015)<0.27+skill*0.065
    if lined_up and window and not actor.handling.busy() and actor.fire_cooldown<=delta and (bool(item.automatic) or not actor.fire_was_down):
        cmd.fire = trigger_clear(game,actor,yaw,pitch)
    return cmd
