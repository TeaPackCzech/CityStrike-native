extends RefCounted

var slot:=""
var pending_until:=-INF
var next_try:=-INF
var heading:=0.0
var elevation:=0.0
var landing:=Vector3.ZERO
var next_warning:=-INF
var escape:=Vector3.ZERO

# Use the game's launch speed, fuse, gravity and bounce. Coarse prediction
# is for placement only. The server still simulates the real projectile.
func predict(game:CityGame,eye:Vector3,forward:Vector3,pitch:float) -> Vector3:
    var velocity:=forward*14.0*cos(pitch)+Vector3.UP*(3.4+14.0*sin(pitch))
    var point:=eye
    var ray:=PhysicsRayQueryParameters3D.create(eye,eye,1|4)
    var space:=game.get_world_3d().direct_space_state
    for i in 33:
        velocity.y-=9.8*.05
        ray.from=point
        ray.to=point+velocity*.05
        var hit:=space.intersect_ray(ray)
        if hit.is_empty(): point=ray.to
        else:
            point=hit.position+hit.normal*.08
            velocity=velocity.bounce(hit.normal)*.46
    return point

func safe(game:CityGame,actor:CityActor,point:Vector3,kind:String) -> bool:
    if kind=="smoke": return true
    var radius:=21.0 if kind=="flash" else 9.0
    for mate:CityActor in game.players.values():
        if not mate.alive or mate.team!=actor.team: continue
        var predicted:=mate.position+mate.velocity.limit_length(5.0)*1.5
        var closest:=Geometry3D.get_closest_point_to_segment(point,mate.position,predicted)
        if point.distance_squared_to(closest)<radius*radius: return false
    return true

func plan(game:CityGame,actor:CityActor,point:Vector3,smoke:bool) -> void:
    if game.now<next_try or slot!="": return
    next_try=game.now+1.25
    var offset:=point-actor.eye_position()
    offset.y=0
    var distance:=offset.length()
    if distance<10.0 or distance>26.0: return
    var choice:=""
    if smoke and actor.inventory.has("smoke"): choice="smoke"
    elif distance>20.5 and actor.inventory.has("flash"): choice="flash"
    elif actor.inventory.has("grenade"): choice="grenade"
    if choice=="":return
    var aim:=point-Vector3.UP*1.1
    if choice=="smoke": aim-=offset.normalized()*minf(distance*.4,7.0)
    var best:=4.0
    for angle:float in [-.54,-.31,-.13,.02,.20,.37,.52]:
        var p:=predict(game,actor.eye_position(),offset.normalized(),angle)
        var error:=p.distance_to(aim)
        if error>=best or not safe(game,actor,p,choice): continue
        if choice!="smoke" and not game.clear_reach(p+Vector3.UP*.25,point):continue
        best=error
        landing=p
        elevation=angle
        heading=atan2(-offset.x,-offset.z)
        slot=choice
    if slot!="":pending_until=game.now+1.35

func throwing(game:CityGame,actor:CityActor,delta:float,rate:float) -> Dictionary:
    if slot=="" or game.now>=pending_until or not actor.inventory.has(slot):
        slot=""
        return {}
    var yaw:=rotate_toward(actor.yaw,heading,rate*delta)
    var pitch:=move_toward(actor.pitch,elevation,rate*delta)
    var cmd:={"yaw":yaw,"pitch":pitch,"move":Vector2.ZERO,"slot":"","fire":false,"use":false,"crouch":false,"walk":false,"sight":false,"reload":false}
    if actor.equipped!=actor.inventory[slot]: cmd.slot=slot
    elif actor.handling.action=="" and absf(angle_difference(yaw,heading))<.015 and absf(pitch-elevation)<.015 and actor.fire_cooldown<=0:
        var p:=predict(game,actor.eye_position(),Vector3.FORWARD.rotated(Vector3.UP,yaw),pitch)
        cmd.fire=p.distance_to(landing)<1.8 and safe(game,actor,p,slot)
        slot=""
        next_try=game.now+6.0
    return cmd

func dodge(game:CityGame,actor:CityActor) -> Vector3:
    if game.grenades.is_empty(): return Vector3.ZERO
    if game.now<next_warning:return escape
    next_warning=game.now+.14
    escape=Vector3.ZERO
    for g in game.grenades:
        if g.id!="frag":continue
        var p:Vector3=g.node.position
        if actor.position.distance_squared_to(p)>121 or not game.clear_reach(actor.eye_position(),p):continue
        var away:Vector3=actor.position-(p+g.vel*minf(.35,g.due-game.now))
        away.y=0
        if away.length()>8.3: continue
        if away.length()<.1:away=Vector3.RIGHT
        for angle in [0.0,1.0,-1.0,1.6,-1.6]:
            var dir:=away.normalized().rotated(Vector3.UP,angle)
            if game.arena.walk_connector_clear(actor.position,actor.position+dir*1.65):
                escape=dir
                return escape
    return escape
