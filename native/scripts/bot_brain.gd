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
    var radius := 34.0 if game.domination else 55.0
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
        if target_id != selected: ready_at = game.now + REACTION[skill] + 0.055 * phase / TAU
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

func command(game:CityGame, actor:CityActor, delta:float, order:Dictionary) -> Dictionary:
    var skill := game.bot_difficulty
    if actor.flash_left > 0.0:
        target_id = 0
        seen_at = -INF
    elif game.now >= next_scan:
        next_scan = game.now + SCAN_PERIOD
        scan(game,actor,skill)
    var target:CityActor = game.players.get(target_id)
    var visible := target != null and target.alive and target.team != actor.team
    if not visible: target_id = 0

    var destination:Vector3 = order.target
    var traveling := actor.global_position.distance_to(destination) > float(order.stop)
    var direction := Vector3.ZERO
    if traveling: direction = game.route_direction(actor,destination)
    var look:Vector3 = direction if traveling else order.get("watch",destination-actor.global_position)
    var has_memory := game.now - seen_at < MEMORY
    if has_memory:
        look = last_seen - actor.eye_position()
    elif game.now < heard_until:
        look = heard_point - actor.eye_position()
    var desired_yaw := actor.yaw if traveling else phase
    if Vector2(look.x,look.z).length_squared() > 0.001:
        desired_yaw = atan2(-look.x,-look.z)
    if not traveling and not has_memory and game.now >= heard_until:
        desired_yaw += sin(game.now * 0.73 + phase) * 0.90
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
        "use":order.get("use",false),"fire":false,"sight":false,"reload":false,"slot":""}
    if order.get("operate",false):
        cmd.move = Vector2.ZERO
        cmd.use = true
        return cmd
    var slot := weapon_slot(actor,has_memory)
    if actor.equipped != actor.inventory[slot]:
        cmd.slot = slot
        return cmd
    var item:Dictionary = game.equipment[actor.equipped]
    var ammo:Dictionary = actor.ammunition[actor.equipped]
    if int(item.magazine) > 0 and int(ammo.reserve) > 0:
        cmd.reload = ammo.mag == 0 or (not has_memory and int(ammo.mag) <= int(item.magazine) * 0.45)
    if not visible or cmd.reload or actor.reload_left > 0 or game.now < ready_at: return cmd
    if look.length_squared() > float(item.range) * float(item.range): return cmd
    cmd.sight = slot != "melee"
    if item.has("unscoped") or item.has("zoom_spread"):
        cmd.aim = actor.handling.kind!="awp" or (actor.handling.zoom==0 and not actor.handling.busy())
    if slot=="primary" and look.length_squared()>100.0:
        cmd.walk = true
    var lined_up := absf(angle_difference(yaw,desired_yaw)) < 0.065 and absf(pitch-desired_pitch) < 0.065
    var window := fposmod(game.now-ready_at,0.65 + phase*0.015) < 0.27 + skill*0.065
    if lined_up and window and actor.fire_cooldown <= delta and (bool(item.automatic) or not actor.fire_was_down):
        cmd.fire = trigger_clear(game,actor,yaw,pitch)
    return cmd
