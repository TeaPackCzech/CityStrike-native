extends RefCounted
## Quaternius locomotion sampled in the shared contact phase of the operator rig.
const LIBRARY:AnimationLibrary = preload("res://operators/locomotion/universal.res")
static var walk:=LIBRARY.get_animation("Walk_Loop")
static var jog:=LIBRARY.get_animation("Jog_Fwd_Loop")
static var sprint:=LIBRARY.get_animation("Sprint_Loop")

static var kneel:=LIBRARY.get_animation("Fixing_Kneeling")
static var rise:=LIBRARY.get_animation("Kneel_Rise")
static var takeoff:=LIBRARY.get_animation("Jump_Start")
static var falling:=LIBRARY.get_animation("Jump_Loop")
static var landing:=LIBRARY.get_animation("Jump_Land")
var action:Animation
var action_phase:=0.
var action_share:=0.
var kneel_depth:=0.
var airborne_time:=0.
var landing_time:=1.
var impact_strength:=0.
var landing_approach:=0.
var rise_mix:=0.
var launched:=false
var was_grounded:=true
var low:Animation
var high:Animation
var weight:=0.
var blend:=0.
var stride:=1.
var heading:=Basis.IDENTITY
var phase:=0.
var pace := 0.0

func configure(speed:float, travel:Vector3, step:float, dt:float) -> void:
    # The free takes face forward. Warp diagonals and crossfade into the existing
    # strafing/backpedal poses as the operator turns independently of travel.
    weight=step*smoothstep(.15,.64,-travel.z)
    var target := smoothstep(1.7, 3.25, speed) + smoothstep(3.25, 4.85, speed)
    # A full change of gait over several poses keeps a start or stop from
    # switching the height and stride of the torso in two physics frames.
    pace = move_toward(pace, target, 7.5 * dt) if weight > 0.0 else target
    if weight<=0.:return
    heading=Basis(Vector3.UP,atan2(-travel.x,-travel.z))
    if pace < 1.0:
        low=walk
        high=jog
        blend=pace
    else:
        low=jog
        high=sprint
        blend=pace - 1.0
    stride=lerpf(low.get_meta("stride_m"),high.get_meta("stride_m"),blend)

func configure_action(dt:float, grounded:bool, vertical:float, crouched:bool, movement:float, active:bool) -> void:
    var strength:=0.
    if kneel_depth<=0.:rise_mix=0.
    rise_mix=move_toward(rise_mix,float(not crouched and kneel_depth>0.),dt*7.)
    kneel_depth=move_toward(kneel_depth,float(crouched),dt/(.52 if crouched else .69))
    landing_approach=0.
    if not grounded:
        if was_grounded:
            launched=vertical>1.
            airborne_time=0.
            impact_strength=0.
        airborne_time+=dt
        impact_strength=maxf(impact_strength,smoothstep(1.3,3.8,-vertical))
        var takeoff_length:=.64
        if launched and airborne_time<takeoff_length:
            action=takeoff
            action_phase=lerpf(.065,1.,airborne_time/takeoff_length)
        else:
            action=falling
            action_phase=fposmod(maxf(0.,airborne_time-takeoff_length)/2.5,1.)
        strength=smoothstep(0.,.10,airborne_time) if launched else smoothstep(.10,.24,airborne_time)
        if launched:
            # Keep sampling the flight pose while the legs extend for impact.
            landing_approach=smoothstep(.35,3.9,-vertical)
    else:
        if not was_grounded:landing_time=0. if airborne_time>.09 and impact_strength>0. else 1.
        landing_time+=dt
        if landing_time<.56:
            action=landing
            var t:=clampf(landing_time/.56,0.,1.)
            action_phase=lerpf(t*t,t,.28)
            strength=impact_strength*(1.-.43*smoothstep(0.,.16,action_phase))*(1.-smoothstep(.59,1.,action_phase))
        elif kneel_depth>0.:
            action=kneel
            # Blend onto the hand-authored recovery, even when the input reverses mid-kneel.
            action_phase=kneel_depth
            strength=smoothstep(0.,.24,kneel_depth)*(1.-movement)
    was_grounded=grounded
    if not active:strength=0.
    weight=strength+(1.-strength)*weight
    action_share=clampf(strength/weight,0.,1.) if weight>0. else 0.

func point(track:int) -> Vector3:
    var out:=Vector3.ZERO
    if action_share<1.:
        var a:=low.position_track_interpolate(track,phase)
        if blend>0.:a=a.lerp(high.position_track_interpolate(track,phase),blend)
        out=heading*a
    if action_share>0.:
        var target:=action.position_track_interpolate(track,action_phase)
        if landing_approach>0.:target=target.lerp(landing.position_track_interpolate(track,0.),landing_approach)
        if action==kneel and rise_mix>0.:target=target.lerp(rise.position_track_interpolate(track,1.-action_phase),rise_mix)
        out=out.lerp(target,action_share)
    return out

func rotation(track:int) -> Basis:
    var out:=Basis.IDENTITY
    if action_share<1.:
        var a:=low.rotation_track_interpolate(track,phase)
        if blend>0.:a=a.slerp(high.rotation_track_interpolate(track,phase),blend)
        out=heading*Basis(a)
        if track==2:out*=heading.inverse()
    if action_share>0.:
        var target:=action.rotation_track_interpolate(track,action_phase)
        if landing_approach>0.:target=target.slerp(landing.rotation_track_interpolate(track,0.),landing_approach)
        if action==kneel and rise_mix>0.:target=target.slerp(rise.rotation_track_interpolate(track,1.-action_phase),rise_mix)
        out=out.slerp(Basis(target),action_share)
    return out

func pelvis() -> Transform3D:
    return Transform3D(rotation(1),point(0))

func torso() -> Basis:
    return rotation(2)

func ankle(side:int) -> Transform3D:
    var track:=3+3*side
    return Transform3D(rotation(track+1),point(track))

func knee_pole(side:int) -> Vector3:
    return point(5+3*side)
