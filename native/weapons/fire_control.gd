extends RefCounted

# Host-side motion of the sight axis, in radians. A shot saves this axis and
# the tangent of its spread cone *before* adding an impulse for the next shot.
var kick := Vector2.ZERO
var shot_basis := Basis.IDENTITY
var shot_cone := 0.0
var bloom := 0.0
var landing := 0.0
var airborne := false
var idle := 1.0
var sequence := 0
var side := 1.0
var rng := RandomNumberGenerator.new()

func reset() -> void:
    kick = Vector2.ZERO
    bloom = 0.0
    idle = 1.0
    sequence = 0
    shot_cone = 0.0

func advance(dt:float, spec:Dictionary, crouched:bool) -> void:
    # Continue recovering on release, reload and between automatic rounds.
    var previous := idle
    idle += dt
    landing = move_toward(landing,0.0,dt*4.6)
    if not spec.has("accuracy"): return
    var recovery := float(spec.accuracy.recovery) * (0.715 if crouched else 1.0)
    bloom *= pow(0.1,dt/recovery)
    # A short hold keeps the first rounds of a sustained burst climbing.
    var hold := 0.068
    var decay := maxf(0.0,idle-hold) - maxf(0.0,previous-hold)
    kick *= pow(0.05,decay/recovery)
    if idle >= recovery:
        sequence = 0
        kick = Vector2.ZERO
        bloom = 0.0

func contact(grounded:bool, impact_speed:float) -> void:
    if grounded and airborne:
        landing = clampf(impact_speed/4.1,0.0,1.35)
    airborne = not grounded

func cone(actor, spec:Dictionary) -> float:
    if not spec.has("accuracy") or spec.spread <= 0.0: return 0.0
    var profile:Dictionary = spec.accuracy
    var h = actor.handling
    var base := float(spec.spread)
    var speed := Vector2(actor.velocity.x,actor.velocity.z).length() / float(spec.move_scale)
    var running := clampf(inverse_lerp(actor.config.crouch_speed,actor.config.normal_speed,speed),0.0,1.0)
    var duck := clampf((1.82-actor.capsule.height)/0.57,0.0,1.0) if not airborne else 0.0
    if spec.has("unscoped"):
        # The AWP starts cycling immediately after the shot. Use the actual
        # zoom transition on this tick, before handling.fired releases it.
        var settled:float = h.aim
        if h.kind=="awp": settled = h.aim if h.zoom>0 else 0.0
        base = lerpf(spec.unscoped,base,smoothstep(0.0,1.0,settled))
    elif spec.has("zoom_spread"):
        base *= lerpf(1.0,spec.zoom_spread,h.aim)
    elif h.firearm():
        base *= lerpf(1.0,0.89,h.aim)
    if h.silenced(): base *= 0.83 if h.kind=="usp" else 0.97
    if h.bursting(): base *= 1.18 if h.kind=="glock" else 0.75
    var movement := float(profile.move)*running
    var jump := float(profile.jump) if airborne else float(profile.land)*landing
    return base * (1.0-0.25*duck) + movement + jump + bloom

func fire(actor, spec:Dictionary) -> void:
    shot_basis = basis(actor.yaw,actor.pitch)
    shot_cone = cone(actor,spec)
    if not spec.has("accuracy"): return
    var h = actor.handling
    var profile:Dictionary = spec.accuracy
    var control := 0.80 if actor.crouched and not airborne else 1.0
    if h.silenced(): control *= 0.90
    if h.bursting() and h.kind!="glock": control *= 0.76
    bloom = minf(bloom + float(profile.fire)*control,0.095)
    if sequence==0:
        side = -1.0 if rng.randf()<0.5 else 1.0
    elif sequence>=3 and rng.randf()<0.32:
        side = -side
    var intensity := minf(sequence/6.0,1.0)
    var impulse := float(spec.recoil)*control*(1.15 if airborne else 1.0)
    kick.y = minf(kick.y + impulse*lerpf(0.51,0.79,intensity),0.15)
    kick.x = clampf(kick.x + side*impulse*float(profile.side)*lerpf(0.12,1.0,intensity),-0.072,0.072)
    sequence += 1
    idle = 0.0

func elevation(pitch:float) -> float:
    return clampf(pitch+kick.y,-1.55,1.55)

func basis(yaw:float, pitch:float) -> Basis:
    return Basis(Vector3.UP,yaw+kick.x) * Basis(Vector3.RIGHT,elevation(pitch))

func direction(frame:Basis, spread:float) -> Vector3:
    if spread<=0.0: return -frame.z
    # Two independent disks concentrate shots near the axis without square
    # corners. Each pellet gets its own pair and shares only the original axis.
    var offset := Vector2.from_angle(rng.randf()*TAU)*rng.randf()
    offset += Vector2.from_angle(rng.randf()*TAU)*rng.randf()
    offset *= spread*0.5
    return (frame*Vector3(offset.x,offset.y,-1.0)).normalized()
