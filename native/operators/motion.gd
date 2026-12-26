extends RefCounted
## Analytic pose shared by the live player and the GLB exporter.
## All points use Skeleton3D space in metres. Only CityActor moves in the level.

const UP := Vector3.UP
const RT := Vector3.RIGHT
const BK := Vector3.BACK
const SIDE := [-1, 1]
const STRAIGHT := Vector3.DOWN
const R_GRIP := Vector3(-0.036, 0, -0.090)
const L_GRIP := Vector3(0.036, 0, -0.090)
const LEG_REACH := .858
const KNEE_MARGIN := .019

var gait:=preload("res://operators/locomotion/gait.gd").new()
var sk: Skeleton3D
var bones := {}
var pose := {}
var bone_rests:Array[Transform3D]=[]
var bone_parents:Array[StringName]=[]
var pose_keys:Array=[]
var pose_ids:=PackedInt32Array()
var pose_local_parents:Array[StringName]=[]
const FINGER_NAMES := [
    [["Digit0L","Tip0L","End0L"],["Digit1L","Tip1L","End1L"],["Digit2L","Tip2L","End2L"],["Digit3L","Tip3L","End3L"]],
    [["Digit0R","Tip0R","End0R"],["Digit1R","Tip1R","End1R"],["Digit2R","Tip2R","End2R"],["Digit3R","Tip3R","End3R"]]
]
var time := 0.0
var cycle := 0.0
var motion := 0.0
var run := 0.0
var heading := Vector3.FORWARD
var leg_angle := NAN
var carry := 0.0
var inertia := Vector2.ZERO
var crouch := 0.0
var air := 0.0
var ascend := 0.0
var land := 0.0
var turn := 0.0
var turn_phase := 0.0
var yaw_offset := 0.0
var ads := 0.0
var sight_height := 0.094
var pitch := 0.0
var equip := 0.0
var shot_age := 10.0
var stab := false
var hit_age := 10.0
var reload_t := 0.0
var action := 0.0
var fallen := 0.0
var fall_angle := 0.0
var fps := false
var kind := "rifle"
var kick := 0.0
var gun := Transform3D.IDENTITY
var mag := Transform3D.IDENTITY
var slide := 0.0
var pump := 0.0
var shell := false
var release := false
var grip_r := Transform3D.IDENTITY
var grip_l := Transform3D.IDENTITY
var bolt_hand:=0.0
var mag_hand:=0.0
var rack_hand:=0.0
var shoulder_shift := 0.0
var reach_error := 0.0
var foot_error := 0.0
var ground := [false, false]
var pressure := [0.0,0.0]
var tools := {} # animated Grip and Support sockets provided by the weapon, if present

func bind(skeleton: Skeleton3D) -> void:
    sk = skeleton
    bones.clear()
    pose_keys.clear()
    pose_ids.clear()
    pose_local_parents.clear()
    bone_rests.resize(sk.get_bone_count())
    bone_parents.resize(sk.get_bone_count())
    for i in sk.get_bone_count():
        bones[sk.get_bone_name(i)] = i
        bone_rests[i] = sk.get_bone_rest(i)
        var parent := sk.get_bone_parent(i)
        bone_parents[i] = sk.get_bone_name(parent) if parent >= 0 else &""
    for label in ["Pelvis", "Chest", "Neck", "Head", "ArmL", "ArmR", "HandL", "HandR", "BootL", "BootR", "Weapon", "Magazine"]:
        assert(bones.has(label), label)

func step_length() -> float:
    return lerpf(lerpf(1.48, 2.64, run), 1.14, crouch)

func stance() -> float:
    return lerpf(lerpf(0.513, 0.292, run), 0.49, crouch)

static func rx(a: float) -> Basis: return Basis(RT, a)
static func ry(a: float) -> Basis: return Basis(UP, a)
static func rz(a: float) -> Basis: return Basis(BK, a)
func fall_direction() -> Vector3:
    return Vector3(sin(fall_angle),0.0,cos(fall_angle))

func fall_basis(angle:float) -> Basis:
    return Basis(Vector3(cos(fall_angle),0.0,-sin(fall_angle)),angle)

static func gate(t: float, a: float, b: float, c: float, d: float) -> float:
    return smoothstep(a,b,t) * (1.0 - smoothstep(c,d,t))

func commit() -> void:
    if pose_keys.size()!=pose.size():
        pose_keys=pose.keys()
        pose_ids.resize(pose_keys.size())
        pose_local_parents.resize(pose_keys.size())
        for slot in pose_keys.size():
            var i: int=bones[pose_keys[slot]]
            pose_ids[slot]=i
            pose_local_parents[slot]=bone_parents[i]
    for slot in pose_keys.size():
        var i:int=pose_ids[slot]
        var label=pose_keys[slot]
        var parent_label:=pose_local_parents[slot]
        var tr:Transform3D=pose[label]
        if not parent_label.is_empty():
            var owner_frame:Transform3D=pose[parent_label]
            tr = owner_frame.inverse() * tr
        sk.set_bone_pose_position(i, tr.origin)
        sk.set_bone_pose_rotation(i, tr.basis.get_rotation_quaternion().normalized())

# Project the fixed grasp back through a 72 mm metacarpal link. The
# elbow determines how the heel of the hand settles into the wrist.
func wrist_frame(s:int,shoulder:Vector3,grip:Transform3D,pole:Vector3) -> Transform3D:
    var bind:=grip.translated_local(-R_GRIP if s>0 else -L_GRIP)
    var palm:=bind.translated_local(Vector3(0,0,-.072))
    var toward:=bind.origin-shoulder
    var axis:=toward.normalized()
    var plane:=pole.slide(axis).normalized()
    var d:=clampf(toward.length(),.052,.610)
    var u:=(.325*.325-.290*.290+d*d)/(2.*d)
    var elbow:=shoulder+axis*u+plane*sqrt(maxf(.0,.325*.325-u*u))
    var direction:=(elbow-palm.origin).normalized()
    var back:=bind.basis.z
    var cross:=back.cross(direction)
    var amplitude:=cross.length()
    var rotate:=bind.basis
    if amplitude>.00001:
        var angle:=atan2(amplitude,back.dot(direction))
        var weight:=smoothstep(.0,.38,amplitude)
        var bend:=minf(.686,maxf(.0,angle-.21)*.72)*weight
        rotate=Basis(cross/amplitude,bend)*bind.basis
    return Transform3D(rotate,palm.origin+rotate.z*.072)


func limb(s: int, shoulder: Vector3, end: Transform3D, pole: Vector3, leg: bool) -> void:
    var key := "R" if s > 0 else "L"
    var proximal := ("Thigh" if leg else "Arm") + key
    var distal := ("Shin" if leg else "Forearm") + key
    var tip := ("Boot" if leg else "Hand") + key
    var v1:Vector3=bone_rests[bones[distal]].origin
    var v2:Vector3=bone_rests[bones[tip]].origin
    var a := v1.length()
    var b := v2.length()
    var path := end.origin - shoulder
    var axis := path.normalized() if path.length_squared() > 0.000001 else Vector3.FORWARD
    if not leg:
        var shift := clampf(path.length() - a - b + 0.009, 0.0, 0.42 if fps else 0.092)
        shoulder += shift * axis
        shoulder_shift = maxf(shoulder_shift, shift)
    var dist := clampf(shoulder.distance_to(end.origin), absf(a-b)+0.001, a+b-0.0001)
    var projected := (a*a - b*b + dist*dist) / (2.0 * dist)
    var normal := pole.slide(axis)
    if normal.length_squared() < 0.00001:
        normal = RT.slide(axis) if absf(axis.x) < 0.95 else UP.slide(axis)
    var hinge := shoulder + axis * projected + normal.normalized() * sqrt(maxf(0.0, a*a-projected*projected))
    var target := shoulder + axis * dist
    if leg: foot_error = maxf(foot_error, target.distance_to(end.origin))
    else: reach_error = maxf(reach_error, target.distance_to(end.origin))
    var inner := Basis(Quaternion(v1.normalized(), (hinge-shoulder).normalized()))
    var outer := Basis(Quaternion(v2.normalized(), (target-hinge).normalized()))
    if leg:
        # Keep the seam facing the toe through a strafe and a planted turn.
        var yaw := atan2(-end.basis.x.z, end.basis.x.x)
        inner = inner * ry(yaw)
        outer = outer * ry(yaw)
    else:
        # Parallel transport over the elbow, so approaching vertical never flips
        # the sleeve through a half-turn. The wrist contributes limited pronation.
        var fore_dir:=(target-hinge).normalized()
        var bend:=Quaternion((inner*v2).normalized(),fore_dir)
        outer=Basis(bend)*inner
        var twist:=fore_dir.dot(outer.x.cross(end.basis.x))
        outer=Basis(fore_dir,.82*twist)*outer
    pose[proximal] = Transform3D(inner, shoulder)
    pose[distal] = Transform3D(outer, hinge)
    pose[tip] = Transform3D(end.basis, target)

# World-space flat-sole contacts belong to a live actor. Exported in-place
# cycles retain the analytic trajectory until the caller supplies a root frame.
var floor_dt:=-1.
var floor_space:=Transform3D.IDENTITY
var floor_last:=Transform3D.IDENTITY
var floor_held:=[false,false]
var floor_anchor:=[Vector3.ZERO,Vector3.ZERO]
var floor_offset:=[Vector3.ZERO,Vector3.ZERO]
var floor_yaw:=[0.,0.]
var floor_marker:=[Vector3.ZERO,Vector3.ZERO]
var floor_twist:=[0.,0.]

func plant_feet(feet:Array,pelvis:Transform3D)->void:
    if floor_dt<0.:return
    var reset:=floor_dt>.1 or floor_space.origin.distance_squared_to(floor_last.origin)>.16
    var inverse:=floor_space.affine_inverse()
    var decay:=exp(-13.*floor_dt)
    for i in 2:
        if reset or fps or air>.001 or fallen>.0:
            floor_held[i]=false
            floor_offset[i]=Vector3.ZERO
            floor_twist[i]=0.
            continue
        var f:Transform3D=feet[i]
        var shoe_right:=floor_space.basis*f.basis.x
        var yaw:=atan2(-shoe_right.z,shoe_right.x)
        var prior:Vector3=floor_offset[i]
        var translate:=prior.move_toward(prior*decay,1.8*floor_dt)
        var rotate:float=move_toward(floor_twist[i],floor_twist[i]*decay,3.8*floor_dt)
        if ground[i]:
            if not floor_held[i]:
                # Choose a point once per stance. Changing the point as a clip
                # fades would drag the shoe even if the world anchor stayed fixed.
                floor_marker[i]=Vector3(0,-.085,-.168) if gait.weight>0. or motion<.02 else Vector3.ZERO
                floor_anchor[i]=floor_space*(f.origin+translate+ry(rotate)*f.basis*floor_marker[i])
                floor_yaw[i]=yaw+rotate
            rotate=clampf(angle_difference(yaw,floor_yaw[i]),-.68,.68)
            translate=(inverse*floor_anchor[i])-f.origin-ry(rotate)*f.basis*floor_marker[i]
            translate.y=0.
        # Keep the knee bent when braking or reversing, releasing the anchor
        # only if staying on it would pull the body outside functional reach.
        var hip:=pelvis*Vector3(-.103 if i==0 else .103,0,0)
        var path:=f.origin-hip+translate
        var natural:=(f.origin-hip).length_squared()
        # Fade out the world anchor before it can pull the pelvis down at toe-off.
        var running := run * gait.weight * (1.0 - gait.action_share)
        var reach := lerpf(.874, LEG_REACH - KNEE_MARGIN, running)
        var limit:=sqrt(maxf(.0,maxf(natural,reach*reach)-path.y*path.y))
        path.y=0.
        if translate.length_squared()>1e-12:translate+=path.limit_length(limit)-path
        translate=translate.limit_length(.465)
        floor_offset[i]=translate
        floor_twist[i]=rotate
        floor_held[i]=ground[i]
        f.origin+=translate
        f.basis=ry(rotate)*f.basis
        feet[i]=f
    floor_last=floor_space


func foot(s: int, angle: float, step: float) -> Transform3D:
    var phase := fposmod(cycle + (0.0 if s < 0 else .5), 1.0)
    var support := stance()
    var swing := clampf((phase-support)/(1.0-support), 0.0, 1.0)
    var planted := minf(1.0,phase/support)
    var local_frame:=ry(angle)
    var forward:=clampf(heading.dot(-local_frame.z),-1.,1.)
    var speed:=run*(1.-crouch)
    # Centre of the shoe travels exactly opposite to actor displacement during stance.
    # The swing starts with heel lift and delays extension until the passing pose.
    var pass_time := swing-.012*speed*forward*pow(sin(PI*swing),2.)
    var arc:=smoothstep(.0,1.,pass_time)+.88*speed*pass_time*pass_time*(1.-pass_time)*(1.-pass_time)*(.5-pass_time)
    var distance := step_length()*(.5*support-phase+arc)
    var strike:=lerpf(-.078,.112,.5+.5*forward)*(1.-.52*speed)*(1.-.65*crouch)
    var push:=lerpf(.142,-.315-.115*speed,.5+.5*forward)*(1.-.47*crouch)
    var bank:=strike*(1.-smoothstep(0.,.165,planted))+push*smoothstep(.72,1.,planted)
    var clearance:=sin(PI*swing)
    var lift:=clearance*clearance
    if swing>0.:
        bank=lerpf(push,strike,smoothstep(.19,.835,swing))
        bank-=(.122+.305*speed)*forward*gate(swing,.0,.27,.33,.79)*(1.-.68*crouch)
    var toe_yaw := -s*(.124-.064*step)+angle*step
    var track:=local_frame*Vector3(s*(.116-.036*speed+.021*crouch+.02*lift),.085,0)
    track+=heading*distance
    # Roll about the supporting edge while keeping that contact at its world point.
    var edge:=.079 if bank>=0. else (-.207 if bank<-.236 else -.168)
    var sole:=.07564 if bank<-.236 else .085
    track+=ry(toe_yaw)*Vector3(0,0,edge*(1.-cos(bank))+sole*sin(bank))
    track.y+=lift*(.073+.111*speed-.022*crouch)*(1.+(.225+.246*speed)*sin(swing*TAU)*forward)
    track.y+=maxf(0.,sole*cos(bank)+edge*sin(bank)-.085)
    var rest:=Vector3(.139*s,.085,.109*s)
    var placement:=smoothstep(.0,.68,crouch) if s<0 else smoothstep(.16,.97,crouch)
    var anchor:=Vector3(-.198,.085,-.338) if s<0 else Vector3(.135,.224,.431)
    rest=rest.lerp(anchor,placement)
    rest.y+=.045*sin(PI*placement)
    var ankle:=rest.lerp(track,step)
    var boot_pitch:=bank*step
    if s>0:boot_pitch-=1.32*placement*(1.-step)
    if absf(turn)>.001 and step<.98:
        var early:=(turn>0.)==(s<0)
        var start:=.04 if early else .46
        var f:=clampf((turn_phase-start)/.48,0,1)
        var lead:=smoothstep(0.,1.,f)
        var pivot_angle:=(yaw_offset+turn*lead)*(1.-step)
        ankle=ry(pivot_angle)*ankle
        toe_yaw+=pivot_angle
        ankle.y+=pow(sin(PI*f),2.)*.068*(1.-step)
    # Stagger the legs in the air. Let the leading foot search down before impact.
    var reach:=smoothstep(.12,1.,-ascend)
    var aerial:=Vector3(.135*s,.262+s*.068*ascend,s*(.184+.027*ascend))
    aerial.y-=reach*(.187 if s<0 else .037)
    ankle=ankle.lerp(aerial,air)
    boot_pitch=lerpf(boot_pitch,lerpf(-.48-.285*s,.064 if s<0 else -.42,reach),air)
    var drop:=smoothstep(.18,.95,fallen)
    ankle=ankle.lerp(Vector3(.21*s,.105,0)-fall_direction()*(.762-.058*s),drop)
    boot_pitch=lerpf(boot_pitch,1.28*cos(fall_angle),drop)
    toe_yaw=lerpf(toe_yaw,-.4*s,drop)
    var ct:=cos(boot_pitch)
    var st:=sin(boot_pitch)
    var contact:=maxf(.085*ct+maxf(.079*st,-.168*st),maxf(.07564*ct-.207*st,.05972*ct-.215*st))
    # Local joint interpolation bows the leg between keys. Allow for the measured
    # 60 Hz arc at take-up, proportional to squared speed while the sole is down.
    var pad:=.00048+.00204*speed*speed*step
    pad+=.00062*smoothstep(.0,.065,absf(boot_pitch))
    pad+=.00045*sin(PI*placement)*(1.-step)
    ankle.y=maxf(ankle.y,contact+pad)
    # ground reports full sole contact only. During rollover the planted point migrates.
    ground[0 if s<0 else 1]=planted>=.165 and planted<=.72 and step>.999 and air<.001 and fallen==0.
    return Transform3D(ry(toe_yaw)*rx(boot_pitch),ankle)

func clip_phase() -> float:
    # Loop at a loaded, flat-footed contact, away from the strike and swing boundaries.
    return (2./16.) if run>.5 else (4./19.)

func evaluate() -> void:
    shoulder_shift=0.
    reach_error=0.
    foot_error=0.
    var step:=motion*(1.-air)*(1.-smoothstep(0.,.35,fallen))
    var phase:=cycle*TAU
    var speed:=run*(1.-crouch)
    var weight:=sin(phase+.12+.46*speed)
    # Use a stride-synchronous breath on a full loop, preserve time-driven idle breathing.
    var breath:=lerpf(sin(time*2.35),.42*sin(phase-.39),step)
    var impact:=gate(hit_age,0,.052,.09,.34)
    var fall:=smoothstep(.13,.84,fallen)
    var lean:=.135+.246*crouch+.126*step*speed+.19*land+.24*action
    var angle:=atan2(-heading.x,-heading.z)
    if angle>PI*.5:angle-=PI
    if angle< -PI*.5:angle+=PI
    angle=clampf(angle,-1.23,1.23) if is_nan(leg_angle) else leg_angle
    var axis:=ry(angle)
    var fore:=heading.dot(-axis.z)
    var drive:=fore*step*cos(phase-.16+.41*speed)
    var hip_yaw:=.15*(1.-step)+angle*step-(.101+.035*speed)*drive+yaw_offset*(1.-smoothstep(.15,.83,turn_phase))
    # Compression follows touchdown, with a higher passing pose before the next contact.
    var rebound:=.5-.5*cos(phase*2.-.72-1.08*speed)
    var y:=lerpf(.922,.492,smoothstep(.015,.955,crouch))
    var gait_height:=lerpf(.833-.052*speed+(.048+.025*speed)*rebound,.568+.026*rebound,crouch)
    y=lerpf(y,gait_height,step)
    y+=air*(.012-.024*ascend)-land*.104-.095*gate(fallen,0,.17,.22,.46)
    var lateral:=.041-.017*speed+.012*crouch
    var pelvis_pos:=Vector3(-.032*crouch+.036*sin(turn_phase*TAU)*signf(turn),y,.115*crouch*(1.-.68*step))
    pelvis_pos+=axis*Vector3(-weight*step*lateral,0.,.012*step*sin(phase*2.-.31))
    pelvis_pos=pelvis_pos.lerp(Vector3(.032,.167,0)+fall_direction()*.025,fall)
    var pelvis:=Transform3D(ry(hip_yaw*(1.-fall))*fall_basis(fall*1.463)*rz(-step*.04*weight),pelvis_pos)
    var feet:=[foot(-1,angle,step),foot(1,angle,step)]
    if gait.weight>0.:
        var loaded:=gait.pelvis()
        loaded.origin.y-=land*.104*(1.-gait.action_share)
        if gait.action==gait.kneel and gait.action_share>0.:
            # Allow for the thickness of the knee pad on the target suit.
            loaded.origin.y=maxf(loaded.origin.y,.508)
        pelvis=pelvis.interpolate_with(loaded,gait.weight)
        for i in 2:
            var ankle:=gait.ankle(i)
            feet[i]=feet[i].interpolate_with(ankle,gait.weight)
            if gait.action_share>.5:
                ground[i]=i==0 and gait.action==gait.kneel and motion<.02 and gait.kneel_depth>.04
            elif gait.weight>.5:
                var ball:=ankle*Vector3(0,-.085,-.168)
                var heel:=ankle*Vector3(0,-.085,.079)
                var phase_side:=fposmod(cycle+.5*i,1.)
                ground[i]=minf(ball.y,heel.y)<.021 and phase_side<lerpf(.52,.33,run)
    # Carry the front support through idle, descent and recovery. Let it go as
    # soon as the actor pivots, leaves the floor or begins travelling.
    if floor_dt>=0. and not fps and motion<.02 and air<.001 and fallen==0. and absf(turn)<.001 and land<.001:
        if gait.action_share==0. or gait.action==gait.kneel:ground[0]=true
    plant_feet(feet,pelvis)
    for s in SIDE:
        # Yield at the pelvis before a knee locks straight, never move the planted foot.
        var foot_frame:Transform3D=feet[0 if s<0 else 1]
        var hip:=pelvis*Vector3(.103*s,0,0)
        var diff:=hip-foot_frame.origin
        var high:=sqrt(maxf(.0,LEG_REACH*LEG_REACH-diff.x*diff.x-diff.z*diff.z))
        if diff.y>high-KNEE_MARGIN and fall<.001:
            var compression:=maxf(.0,diff.y-high+KNEE_MARGIN)
            pelvis.origin.y-=compression*compression/(compression+KNEE_MARGIN)
    pose["Pelvis"]=pelvis
    for s in SIDE:
        var end:Transform3D=feet[0 if s<0 else 1]
        var pole:=ry(angle*step)*Vector3((.24+crouch*.37)*s,.015,-1.)
        if s>0:pole=pole.lerp(Vector3(-.055,0,-1),crouch*(1.-step))
        pole=pole.lerp(Vector3(.35*s,1,0),smoothstep(.18,.95,fallen))
        if gait.weight>0.:
            pole=pole.lerp(gait.knee_pole(0 if s<0 else 1),gait.weight)
        limb(s,pelvis*Vector3(.103*s,0,0),end,pole,true)
    var lag:=phase-.38
    var spine_angle:=-lean+.011*breath+pitch*.29+impact*.11
    spine_angle-=step*(.011+.023*speed)*sin(2.*lag+.14)
    var twist:=-.14+(.082+.026*speed)*fore*cos(lag)*step+angle*.17*step+.14*impact
    var torso:=ry(twist*(1.-fall))*rx(spine_angle*(1.0-fall))*fall_basis(1.625*fall)*rz(.041*sin(lag+.36*speed)*step+.033*impact+.082*fall)
    if gait.weight>0.:
        var loaded_torso:=gait.torso()*ry(-.14)*rx(pitch*.29+impact*.11)
        # The source kneels to repair something on the ground. Keep the equipped
        # operator's rib cage balanced over the front foot and the gaze forward.
        var chest_blend:=.7-.41*run*(1.-crouch)*(1.-gait.action_share)
        if gait.action==gait.kneel:
            chest_blend=lerpf(chest_blend,.16,gait.action_share*gait.kneel_depth)
        torso=torso.slerp(loaded_torso,gait.weight*chest_blend)
        torso*=ry(.065*sin(phase-.48)*carry*(1.-ads)*(1.-air))
    var chest:=Transform3D(torso,pelvis*Vector3(0,.125,0))
    var flinch:=gate(shot_age,.009,.057,.061,.215)*clampf(kick*1.8,.0,.13)*(1.0-fall)
    chest.origin+=Vector3(.033,-.047,.18)*flinch
    chest.basis*=ry(-.22*flinch)*rx(.31*flinch)
    if fps:chest=Transform3D(Basis.IDENTITY,Vector3(0,1.064,.068))
    pose["Chest"]=chest
    var neck:=Transform3D(ry(twist*.32*(1.-fall))*rx(lerpf(spine_angle,pitch,.40)*(1.-fall))*fall_basis(1.625*fall),chest*Vector3(0,.405,0))
    var cheek:=ads*(1.0-fall)*(1.0-gate(reload_t,.0,.18,.79,1.)) if kind in ["rifle","shotgun","marksman","smg"] else .0
    neck.origin+=Vector3(.013,-.012,-.018)*cheek
    neck.origin.y-=.019*fall
    var quiet:=step*(1.-.78*cheek)
    neck.origin.y+=quiet*(.010+.008*speed)*cos(phase*2.-.43-.92*speed)
    pose["Neck"]=neck
    var nod:=(.012+.012*speed)*quiet*sin(2.*lag-.3)
    var settle:=.019*quiet*sin(lag-.22)
    pose["Head"]=Transform3D(ry(.45*settle)*rx((clampf(.76*pitch-.245*gate(reload_t,.0,.24,.71,1)-.51*action,-1,1)+.12*impact+nod)*(1.0-fall))*fall_basis(1.53*fall)*rz(-.095*cheek+settle),neck*Vector3(0,.065,-.014))
    upper(chest,step,breath,impact,fall)
    commit()


func upper(chest: Transform3D, step: float, breath: float, impact: float, fall: float) -> void:
    bolt_hand=0.0
    rack_hand=0.0
    mag_hand=0.0
    var pistol := kind == "pistol"
    var blade := kind == "blade"
    var grenade := kind == "grenade"
    var device := kind == "bomb"
    var long_arm := kind in ["rifle", "smg", "marksman", "shotgun"]
    var reload_amt := gate(reload_t,.01,.17,.81,1)
    var aim := ads*(1.0-reload_amt)*(1.0-equip)*(1.0-action)
    var phase := cycle*TAU
    var burst := gate(shot_age,0,.026,.031,.192)
    var slash := gate(shot_age,.045,.176,.213,.48) if blade and not stab else 0.0
    var thrust := gate(shot_age,.065,.185,.26,.68) if blade and stab else 0.0
    var windup := gate(shot_age,0,.054,.072,.15) if blade else 0.0
    var throw_amt := gate(shot_age,0,.14,.19,.53) if grenade else 0.0
    var swing := gate(shot_age,.12,.27,.31,.52) if grenade else 0.0
    var rest := step*(.058+run*.12)*(1.0-aim)
    var root := chest*Vector3(0,.345,0)
    var bob := Vector3(.012*cos(phase)*step, .006*breath + .009*step*sin(phase*2.0),0)
    var recoil := burst*clampf(kick*2.6,.062,.27) if (pistol or long_arm) else 0.0
    var origin := Vector3(.103,.018,-.302)
    if pistol: origin = Vector3(.06,.018,-.557)
    if blade or grenade: origin = Vector3(.194,-.065,-.425)
    if device: origin = Vector3(.018,-.128,-.405)
    if fps:
        origin.x = .169 if not device else .043
        origin.y = .058 if not device else .028
        origin.z -= .028
        if long_arm: origin.z += .011
    var sight := sight_height
    if pistol or long_arm:
        origin.x = lerpf(origin.x, .0 if fps else .047, aim)
        origin.y = lerpf(origin.y,(1.66-root.y if fps else .222)-sight,aim)
    origin += bob*(1-aim)*.81
    origin.y -= .35*rest+.092*air+.123*equip+.092*action+.085*land
    origin.z += rest*.31+recoil*.35+.086*equip
    origin.x += .048*equip-.059*reload_amt-.04*action
    origin.y += .045*reload_amt
    origin.z += (.148 if pistol else .051)*reload_amt
    origin += Vector3(.06*throw_amt,.276*throw_amt,.32*throw_amt-.181*swing)
    var look := 0.0 if fps else clampf(pitch,-1.34,1.34)*(1.0-.71*reload_amt)
    var rotation := ry(rest*.76+reload_amt*.39+.20*swing)*rx(-rest-.42*equip+recoil+.24*reload_amt-.51*action+1.12*throw_amt-.6*swing)*rz(.38*reload_amt+.36*equip-.26*rest)
    if blade:
        # Rotate about the palm. A cut travels across the view, a thrust
        # straightens the wrist and drives the tip toward the reticle.
        origin += Vector3(.046,-.032,.128) if fps else Vector3(.02,.005,.064)
        origin += Vector3(.065,.04,.055)*windup
        origin += Vector3(-.327,.049,-.08)*slash + Vector3(0,.039,-.102)*sin(slash*PI)
        origin += Vector3(-.155,.108,-.234)*thrust
        rotation *= ry(.54+.84*slash-.32*thrust-.33*windup)*rx(.34-.39*slash-.22*thrust)*rz(-.28-1.04*slash+.24*thrust)
        origin -= rotation*Vector3(0,-.06,-.071)
    if device:
        # Tilt the display towards the operator. Both wrists follow the terminal.
        rotation = rx(.43+.32*action-.38*equip-rest)*rz(-.06*(1.0-action))
        if fps:
            origin.y += .035+.082*action
            origin.z += .06*action
    if not tools.is_empty():
        # Animated firearms supply the wrist sockets, kick, magazine travel and draw.
        origin = Vector3(.135 if pistol else .148, .106, -.55 if pistol else -.309) if fps else Vector3(.092, .055, -.55 if pistol else -.317)
        origin += bob*(1.0-aim) + Vector3(0,-.055*air-.13*action,-.015)
        if not fps:
            origin.x = lerpf(origin.x,.045,aim)
            origin.y += .093*aim
            origin.z += .054*sqrt(absf(pitch))
        rotation = rx(-.45*action)
        if not fps and tools.get("clip","") in ["Attach","Detach"]:
            var u:float=tools.progress
            if tools.clip=="Detach":u=1-u
            var fold:=gate(u,0,.112,.873,1)
            rotation=ry(.89*fold)*rx(.062*fold)
            origin+=Vector3(.108,.001,.131)*fold
        if not fps and reload_amt>0:
            rotation=ry(.32*reload_amt)*rotation
            origin+=Vector3(.025,-.054,.098 if pistol else .036)*reload_amt
    if not fps and not tools.is_empty():
        # Keep the butt near the pocket of the shoulder as the muzzle pitches.
        var heel:=Vector3(0,-.045,.262 if kind!="marksman" else .287)
        if not pistol:
            var hinge:=Vector3(.123-.042*aim,.025+.075*aim,.009)
            var held:=hinge-rx(look)*heel
            var influence:float=clampf(.42+.35*aim+.24*absf(look),0.,1.)
            influence*=(1-reload_amt)*(1-action)*(1-equip)
            if tools.get("clip","") in ["Attach","Detach","Inspect","Draw","Holster"]:influence=0.
            origin=origin.lerp(rx(-look)*held,influence)
    if not fps and (pistol or long_arm):
        # The hands share a moving grip frame. Carry the weight across the torso
        # while travelling, returning to the presentation pose for a weapon action.
        var loose:=carry*(1.-aim)*(1.-reload_amt)*(1.-equip)*(1.-action)*(1.-fall)
        var airborne_carry:=air*(1.-aim)*(1.-action)*(1.-fall)*(1.-equip)*(1.-reload_amt)
        if not tools.get("clip","") in ["","Walk","Run","Idle"]:
            airborne_carry=0.
        var settle:=maxf(loose,.52*airborne_carry)
        if settle>0.:
            var counter:=sin(phase-.48)*loose*(1.-air)
            var landing_nod:=land*.07*settle
            var cradle:=ry((.39 if long_arm else .21)*settle+.056*counter)
            cradle*=rx((-.44 if long_arm else -.53)*settle+.031*cos(2.*phase-.66)*loose-landing_nod)
            cradle*=rz(-.14*settle-.05*counter)
            var pivot:=Vector3(.09,.02,-.04)
            origin=pivot+cradle*(origin-pivot)
            origin+=Vector3(.014*counter,-.062*settle,.065*settle)
            rotation=cradle*rotation
    var target := root + rx(look)*origin
    gun = Transform3D(rx(look)*rotation, target)
    if fps and tools.is_empty() and (pistol or long_arm):
        var sight_pose := Transform3D(Basis.IDENTITY, Vector3(0, 1.66 - sight_height, gun.origin.z))
        gun = gun.interpolate_with(sight_pose, smoothstep(0.0, 1.0, aim))
    if fall>0:
        var rested := chest.origin+chest.basis.x*.34+fall_direction()*.15
        rested.y = maxf(.14,rested.y)
        gun = gun.interpolate_with(Transform3D(ry(-.4)*rz(-1.43),rested),fall)
    slide = .038*gate(shot_age,0,.021,.036,.087)
    pump = .098*gate(shot_age,.135,.29,.315,.515) if kind=="shotgun" else 0.0
    var mag_pos := Vector3(0,-.163,-.061) if pistol else Vector3(0,-.105,-.225)
    var unload := gate(reload_t,.205,.384,.587,.748)
    var away := gate(reload_t,.324,.468,.535,.675)
    var shell_t := fposmod(maxf(0,reload_t-.13)*4.0,1.0)
    shell = kind=="shotgun" and reload_t>.13 and reload_t<.88
    if shell:
        mag_pos = Vector3(-.017,-.102,-.174).lerp(Vector3(-.216,-.343,.012),1.0-gate(shell_t,0,.356,.66,1))
    else:
        mag_pos += Vector3(-.158*away,-.17*unload-.108*away,.181*away)
    mag = Transform3D(rx((-.2 if pistol else .2)+.32*away)*rz(-.58*away),mag_pos)
    var r := Vector3(0,-.083,-.077)
    var l := Vector3(0,-.030,-.348)
    var right_basis := rx(-.18)*ry(.06)
    var left_basis := ry(-1.54)*rz(1.54)
    if pistol:
        l=Vector3(-.009,-.106,-.103)
        left_basis=rx(-.16)*ry(-.17)
    elif kind == "smg":l.z=-.307
    elif kind in ["shotgun","marksman"]:l.z=-.408+pump
    elif blade:
        r=Vector3(0,-.06,-.071)
        right_basis=ry(.37)*rx(-1.35)*rz(.74)
    elif grenade:
        r=Vector3(.025,-.036,-.106)
    elif device:
        r=Vector3(.10,-.035,-.132)
        l=Vector3(-.105,-.027,-.139).lerp(Vector3(-.085,.054+.012*sin(time*17),-.101+.02*cos(time*9)),action)
        left_basis=rz(-.48)*ry(-.52*action)
    var swap := gate(reload_t,.032,.192,.761,.963)
    if kind=="shotgun":swap=gate(reload_t,.012,.13,.876,.995)
    if swap>0.0:
        l=l.lerp(mag*Vector3(-.012,-.019,.005),swap)
        left_basis=left_basis.slerp(mag.basis*rz(.09),swap)
        mag_hand=swap
        if pistol:
            var rack := gate(reload_t,.763,.853,.887,.977)
            l=l.lerp(Vector3(-.028,.033,-.079+slide),rack)
            left_basis=left_basis.slerp(rz(-1.45),rack)
    grip_r = gun*Transform3D(right_basis,r)
    grip_l = gun*Transform3D(left_basis,l)
    if not tools.is_empty():
        if tools.has("view"):gun=tools.view
        grip_r = gun*tools.right
        grip_l = gun*tools.left
        # Rest sockets are local to the moving receiver. Preserve that frame up to
        # release, rotate out around a knuckle, then pin in magazine space.
        var u:float=clampf(tools.get("progress",.0),0.,1.)
        var clip:String=tools.get("clip","")
        var weapon:String=tools.get("model","")
        var ak:bool=tools.get("ak",false)
        var sniper:=kind=="marksman"
        var large:=weapon=="deagle"
        if not fps and weapon=="m4a1" and clip=="ReloadEmpty":
            # Make room for the returning forearm in front of the vest.
            var clearance:=gate(u,.63,.749,.814,.976)
            gun.origin+=Vector3(-.085,-.055,-.099)*clearance
            grip_r=gun*tools.right
            grip_l=gun*tools.left
        var frame:Transform3D=gun*tools.get("frame",Transform3D.IDENTITY)
        var at_rest:Transform3D=tools.get("home",Transform3D.IDENTITY)
        var service:=clip in ["Reload","ReloadEmpty"]
        var racking:bool=(clip=="ReloadEmpty" or ak) and not sniper
        # On the AWP, Grip moves ahead of the hand. Release only after
        # recoil, then follow the handle through its turn and return.
        var cycling:=sniper and (service or clip in ["Fire","FireLast","AimFire"])
        var bolt_t:=.0
        if cycling:
            bolt_t=gate(u,.57,.65,.939,.999) if service else gate(u,.056,.182,.738,.937)
        bolt_hand=bolt_t
        var right_offset:=Vector3(.002,-.020,.022)
        var back_angle:=-.174
        if ak:
            right_offset=Vector3(.001,-.025,.026)
            back_angle=-.157
        if sniper:
            right_offset=Vector3(.0164,-.025,.025)
            back_angle=-.12
        if pistol:
            right_offset=Vector3(-.002,-.021,.021)
            back_angle=-.1575
            if large:
                right_offset=Vector3(.002,-.028,.007)
                back_angle=-.115
        var grasp_r:=Transform3D(rx(back_angle)*ry(.015),right_offset)
        if cycling:
            var stock:=frame*Transform3D(Basis.IDENTITY,Vector3(0,-.073,0))*grasp_r
            # The authored handle orbits 55 degrees. The socket carries only
            # 43/45 degrees of roll. Restore the balance in the contact frame.
            var socket:=frame.affine_inverse()*grip_r
            var engaged:=gate(u,.647,.654,.938,.943) if service else gate(u,.157,.171,.731,.739)
            var handle:=Vector3(.080,-.019,.085).lerp(socket.origin,engaged)
            var spin:=atan2(socket.basis.x.y,socket.basis.x.x)*55./(45. if service else 43.)
            var knuckles:=rz(-.20944)
            var grasp:=Transform3D(knuckles*ry(.48)*rx(.34)*rz(-.49),knuckles*Vector3(.016,-.016,.005)+Vector3(.002,-.002,.005))
            var latch:=frame*Transform3D(rz(spin),handle)*grasp
            grip_r=stock.interpolate_with(latch,bolt_t)
            var clearance:=Vector3(.055,.007,.012) if u<.56 or (service and u<.65) else Vector3(.048,-.008,.022)
            grip_r.origin+=frame.basis*clearance*sin(PI*bolt_t)
        else:
            grip_r=grip_r*grasp_r
        var side_offset:=Vector3(.034,.029,.0)
        if ak:side_offset=Vector3(.034,.029,-.014)
        if sniper:side_offset=Vector3(.035,.021,.001)
        var grasp_l:=Transform3D(ry(-1.554)*rz(1.55)*rx(.027),side_offset)
        if pistol:grasp_l=Transform3D(rx(-.228)*ry(-.098)*rz(.063),Vector3(.019,-.020,.018))
        if weapon=="glock":grasp_l=Transform3D(rx(-.0578)*ry(-.3578)*rz(.2585),Vector3(.029611,-.027676,.009852))
        if weapon=="usp":grasp_l=Transform3D(rx(-.0237)*ry(-.3832)*rz(.2208),Vector3(.027679,-.02731,.008326))
        if large:grasp_l=Transform3D(rx(-.0908)*ry(-.524)*rz(.2141),Vector3(.024942,-.029103,-.00246))
        # The unloaded hand follows a bowed path between stationary contacts.
        # Keep the glove fixed on the magazine while it is clear of the well.
        var support:=frame*at_rest*grasp_l
        if service:
            var seat:=gate(u,.009,.165,.756 if racking else .684,.811 if racking else .853)
            var clear:=gate(u,.191,.326,.537,.649)
            var height:=lerpf(-.046,.028,clear) if pistol else (lerpf(-.024,.043,clear) if sniper else -.016)
            var q:=Transform3D(ry(-.055)*rx(.037),Vector3(.002,height,-.011))
            if ak:q.origin.z=lerpf(.001,-.018,clear)
            if pistol:q.origin.z=-.001
            if sniper:q.origin.z=-.018
            # Match the column as it clears the well. Blend to a fixed transform
            # in magazine space while it's in the hand, then reverse at insertion.
            var free:=Transform3D(ry(.12)*rz(.043)*rx(.174),Vector3(.0048,-.02712,-.00627))
            if ak:free=Transform3D(ry(.069)*rz(-.132)*rx(.61),Vector3(.00208,-.00864,-.01504))
            if sniper:free=Transform3D(ry(-.055)*rz(.066)*rx(.17),Vector3(-.01328,.04348,-.01898))
            if pistol:free=Transform3D(ry(.083)*rz(.175)*rx(-.062),Vector3(-.00168,.04216,-.01017))
            if large:free=Transform3D(ry(.072)*rz(.002)*rx(-.117),Vector3(.02016,.0484,-.01038))
            q=q.interpolate_with(free,clear)
            if ak:
                q=free
            elif sniper:
                q.basis=free.basis
                q.origin.x=free.origin.x
                q.origin.z+=.011*(1.-clear)
            var attached:Transform3D=gun*tools.mag*q
            grip_l=support.interpolate_with(attached,seat)
            var bow:=Vector3(-.057,-.074,.020)
            if pistol:bow=Vector3(-.078,-.044,-.035)
            if (ak or weapon=="m4a1") and u<.6:
                # Drop clear of the lower rail before pulling the index
                # finger across the fore-end.
                bow.x*=smoothstep(.087,.245,seat)
                bow.y-=.016*(1.-smoothstep(.122,.351,seat))
            if u>.6:bow+=Vector3(-.015,.009,-.016)
            if sniper:bow+=Vector3(-.037,-.052,-.023)
            grip_l.origin+=frame.basis*bow*sin(PI*seat)
            if sniper:
                grip_l.origin+=frame.basis*Vector3(.003,-.063,-.032)*gate(seat,.0,.134,.206,.55)
            # Slide the thumb around the spine before the pads close.
            if ak or weapon=="m4a1":
                var thumb_lead:=gate(u,.090,.120,.129,.163)
                if not racking:thumb_lead+=gate(u,.684,.708,.723,.765)
                grip_l.origin+=frame.basis*(Vector3(-.001,.008,.013) if ak else Vector3(-.002,-.007,.024))*thumb_lead
                if weapon=="m4a1":
                    grip_l.origin+=frame.basis*Vector3(-.0012,-.0002,.0014)*gate(u,.207,.227,.259,.281)
                    var contact_well:=seat*(1.-gate(u,.191,.292,.545,.649))
                    grip_l.origin+=frame.basis*Vector3(-.006,-.003,.004)*contact_well
            swap=seat
            mag_hand=seat
        else:
            grip_l=grip_l*grasp_l
            if clip in ["Attach","Detach"]:
                var phase_can:=u if clip=="Attach" else 1.-u
                swap=gate(phase_can,.006,.178,.821,.992)
                var silencer:Transform3D=gun*tools.left*Transform3D(ry(-1.54)*rz(1.54),Vector3(.031,.025,.0))
                grip_l=support.interpolate_with(silencer,swap)
                grip_l.origin+=frame.basis*Vector3(-.052,-.026,.018)*sin(u*PI)*sin(PI*swap)
            if clip=="Inspect":swap=sin(u*PI)*.071
        var draw:=clip=="Draw" and not sniper
        if draw or (service and racking):
            # Support is itself an animated reach. Reconstruct the end socket
            # during the approach so the two transfer curves do not multiply.
            var lift:=gate(u,.651,.756,.819,.986)
            if draw:
                lift=gate(u,.0,.247,.515,.976)
                grip_l=support
            var hold:=Vector3(-.0082,.025,.0051)
            var grasp:=ry(-1.43)*rz(-1.571)
            if ak:
                hold=Vector3(-.06028,.01912,.00373)
                grasp=ry(-1.373)*rz(-1.34)*rx(-.053)
            if weapon=="glock":
                hold=Vector3(.001,.00716,-.02325)
                grasp=ry(-1.47)*rz(-1.37)*rx(-.117)
            if weapon=="usp":
                hold=Vector3(-.00004,-.00092,-.02829)
                grasp=ry(-1.457)*rz(-1.405)*rx(.005)
            if large:
                hold=Vector3(.00172,-.00028,-.03306)
                grasp=ry(-1.47)*rz(-1.495)*rx(.064)
            var point:=Vector3(-.038,.018,.053)
            if pistol:point=Vector3(-.029,.011,.011)
            if ak:point=Vector3(.046,.011,-.106)
            # Draw has a different Support origin than ReloadEmpty. Subtract
            # its neutral point to retain the synchronized bolt displacement.
            var neutral:=point
            if draw:
                neutral=Vector3(-.034,.019,.048)
                if ak:neutral=Vector3(.038,.010,-.108)
                if pistol:neutral=Vector3(-.025,.014,.022)
            var slide_path:=gate(u,.72,.78,.78,.83) if not pistol else 1.-smoothstep(.78,.83,u)
            if draw:slide_path=gate(u,.25,.42,.42,.56)
            var travel:=.081
            if pistol:travel=.042 if large else .031
            var z:=travel*slide_path
            var sample:=gate(u,.755,.761,.803,.808)
            if draw:sample=gate(u,.212,.231,.46,.48)
            var track:Transform3D=frame.affine_inverse()*gun*tools.left
            point.z+=lerpf(z,track.origin.z-neutral.z,sample)
            # Clear the rear sight before the palm rolls off the handle.
            if weapon=="m4a1":point.y+=(.032-.021*smoothstep(.33,.66,slide_path))*(1.-slide_path)
            if weapon=="m4a1" and draw:
                # The ring and little fingers pass above the rear sight
                # on both arcs. Seat the pads as the handle clears it.
                point.y+=.015*smoothstep(.41,.78,lift)*(1.-smoothstep(.325,.665,slide_path))
            if weapon=="m4a1" and not draw:
                # Approach behind the sight and leave over it, without
                # moving the hand during contact with the handle.
                point.z+=.0023*gate(u,.725,.741,.745,.756)
                point.y+=.013*gate(u,.795,.817,.843,.874)
            if weapon=="glock":point.y+=.0015
            var rack:=frame*Transform3D(grasp,point+hold)
            var returning:bool=u>(.515 if draw else .819)
            var arc:=Vector3(-.094,.019,.022)
            if returning or draw:arc=Vector3(-.134,-.005,.014)
            if pistol:arc=Vector3(-.099,.089,-.010)
            if ak:arc.y+=.068*smoothstep(.35,.68,lift)
            if not pistol:
                # Sweep over the sight and receiver, drop below the fore-end
                # only after the wrist has cleared the raised hardware.
                arc.y+=(.121 if ak else .081)*smoothstep(.616,.897,lift)
                if draw or returning:
                    arc.x*=smoothstep(.067,.27,lift)
                else:
                    grip_l.origin+=frame.basis*Vector3(-.003,-.024,-.009)*gate(u,.65,.667,.683,.708)
            grip_l=grip_l.interpolate_with(rack,lift)
            grip_l.origin+=frame.basis*arc*sin(PI*lift)
            if not pistol and (returning or draw):
                # The support hand approaches from under the barrel. The
                # fingers can close only after passing the lower rail.
                var cradle:=gate(lift,.0,.102,.164,.633)
                grip_l.origin+=frame.basis*Vector3(.002,-.079,-.050)*cradle
            rack_hand=lift
            mag_hand=maxf(mag_hand,lift)
            swap=mag_hand
        mag = tools.mag
    if blade or grenade:
        grip_l = Transform3D(ry(-.43)*rx(-.2)*rz(.44),root+Vector3(-.209,-.104-.079*throw_amt,-.379-.08*throw_amt))
        if blade:
            grip_l.origin += Vector3(-.047,-.098,.088)*slash + Vector3(-.04,-.048,.116)*thrust
    if action > 0.0 and not device:
        grip_l = grip_l.interpolate_with(Transform3D(rx(-.59)*rz(.68),root+Vector3(-.089,-.357,-.34+.039*sin(time*9.0))),action)
    if fall>0:
        var rested := chest.origin-chest.basis.x*.49
        rested.y = maxf(.137,rested.y)
        grip_l = grip_l.interpolate_with(Transform3D(rx(.67)*rz(.89),rested),fall)
    # Move the prop with both hands, never lengthen a forearm or detach a glove.
    # The limit includes the travel of the collarbone in the jacket.
    if not fps and fall==0.0:
        for iteration in 3:
            var delta:=Vector3.ZERO
            for side in SIDE:
                var hand:=grip_l if side<0 else grip_r
                var offset:=L_GRIP if side<0 else R_GRIP
                var reach:Vector3=hand*(-offset)+delta-chest*Vector3(.196*side,.345,0)
                if reach.length()>.666: delta-=reach.normalized()*(reach.length()-.666)
            if delta.length_squared()<1e-10:break
            gun.origin+=delta
            grip_l.origin+=delta
            grip_r.origin+=delta
    release = grenade and shot_age > .12 and shot_age < .53
    pose["Weapon"]=gun
    pose["Magazine"]=gun*mag
    for s in SIDE:
        var shoulder := chest*Vector3(.196*s,.345,0)
        var grip := grip_r if s>0 else grip_l
        var pole := Vector3(s*.54,-1,.27).lerp(Vector3(s,.36,0),fall)
        if grenade and s>0: pole += Vector3(.61,.35,.2)*throw_amt
        if s<0 and not fps and tools.get("model","")=="m4a1":
            pole+=Vector3(-.89,.145,-.154)*rack_hand
        var wrist:=wrist_frame(s,shoulder,grip,pole)
        limb(s,shoulder,wrist,pole,false)
        var key:="R" if s>0 else "L"
        var center:Transform3D=pose["Hand"+key]
        pose["Palm"+key]=Transform3D(grip.basis,center.origin-center.basis.z*.072)
        digits(s, swap, burst, throw_amt)

func digits(s:int,swap:float,burst:float,toss:float) -> void:
    var key:="R" if s>0 else "L"
    var loose:=smoothstep(.15,.83,fallen)
    var opening:=loose
    var pistol:=kind=="pistol"
    var detailed:=not tools.is_empty()
    var weapon:String=tools.get("model","")
    var ready:=smoothstep(.05,.71,ads)
    var guard:=1.0-maxf(ready,1.-smoothstep(.19,.44,shot_age))
    if kind=="blade" or kind=="grenade":guard=.0
    if s<0:
        opening=maxf(opening,sin(PI*swap)*.435)
        if kind in ["grenade","blade","bomb"]:opening=maxf(opening,.71)
        opening=maxf(opening,action*.84)
        # Leave space for the handle between fingertips and thumb.
        if rack_hand>0.:opening=maxf(opening,.262*rack_hand)
        # Allow the pads to unwrap as the magazine reaches its stop.
        if weapon in ["m4a1","ak47"] and tools.get("clip","") in ["Reload","ReloadEmpty"]:
            opening=maxf(opening,.32*gate(reload_t,.635,.657,.674,.722))
            opening=maxf(opening,(.55 if weapon=="ak47" else .426)*gate(reload_t,.086,.117,.138,.165))
            if weapon=="m4a1" and tools.clip=="Reload":
                opening=maxf(opening,.426*gate(reload_t,.685,.705,.731,.768))
    elif kind=="grenade":opening=maxf(opening,toss)
    else:opening=maxf(opening,.65*sin(PI*bolt_hand))
    var wrist:Transform3D=pose["Palm"+key]
    # The radial side stabilises the index. The little-finger side rotates
    # underneath it while the palm cups, releasing before the wrist departs.
    var radial:="Radial"+key
    var ulnar:="Ulnar"+key
    var opposition:="Oppose"+key
    var contact:=clampf(1.0-opening*1.98,0.,1.)
    var compress:=contact*(.76+.18*ready+.06*burst)
    if s<0:compress=contact*(.84+.16*mag_hand)
    pressure[1 if s>0 else 0]=compress
    pose[radial]=wrist*bone_rests[bones[radial]]*Transform3D(ry(-s*.041*opening)*rx(.013*opening),Vector3.ZERO)
    pose[ulnar]=wrist*bone_rests[bones[ulnar]]*Transform3D(rz(s*(.012*compress-.092*opening))*ry(-s*.087*opening),Vector3.ZERO)
    var names:Array=FINGER_NAMES[1 if s>0 else 0]
    for j in 4:
        var digit:String=names[j][0]
        var mid:String=names[j][1]
        var end:String=names[j][2]
        var f:=opening*(1.-.122*j)
        # The ulnar fingers peel off first and close last. Stagger the
        # distal joint only during transfer, never during a held contact.
        var wave:=.0
        if detailed and tools.get("clip","") in ["Draw","Reload","ReloadEmpty","Attach","Detach","Fire","FireLast","AimFire"]:
            var transfer:=swap if s<0 else bolt_hand
            var phase_hand:=float(tools.get("progress",.0))
            var outbound:=phase_hand<(.7 if s>0 else .5)
            if s<0 and rack_hand>.0:
                transfer=rack_hand
                outbound=phase_hand<(.515 if tools.clip=="Draw" else .819)
            wave=sin(TAU*transfer)*sin(PI*transfer)*(1. if outbound else -1.)
            f=clampf(f+(.039*j-.057)*wave,.0,1.)
        var a:=.0
        var b:=.0
        var c:=.0
        var tilt:=.0
        if s==1:
            if j==0:
                # The index rides outside the guard until sighting or firing.
                # Three joints fold in sequence. The last link follows the trigger.
                var pull:float=clampf(tools.get("pull",burst*.15)/.151,0.,1.)
                var out:=maxf(guard,gate(reload_t,.0,.08,.91,1.))*(1.-bolt_hand)
                a=lerpf(.022+.044*pull,.071,out)
                b=lerpf(.045+.135*pull,-.47,out)
                c=lerpf(.086+.188*pull,-.735,out)
                tilt=lerpf(.114 if not pistol else .166,.356,out)
                if weapon=="m4a1":
                    # Lead the pad through the guard with the middle joint.
                    # Drive the fingertip from the animated trigger socket.
                    a=lerpf(.0618-.006*pull,.029,out)
                    b=lerpf(.1959+.0517*pull,-.47,out)
                    c=lerpf(.1616+.1747*pull,-.738,out)
                    tilt=lerpf(.1053,.356,out)
                if pistol:
                    var press:=1.-out
                    a+=press*(.283 if weapon=="deagle" else .141)
                    b+=press*(.23 if weapon=="deagle" else .056)
                    tilt-=press*(.148 if weapon=="deagle" else .10)
                if weapon=="awp":
                    tilt-=.089
                    a+=.106*(1.-out)
                if kind in ["blade","grenade","bomb"]:a=.25;b=.62;c=.47;tilt=-.22
                a+=.26*bolt_hand
                b+=.42*bolt_hand
                c+=.38*bolt_hand
                tilt-=.134*bolt_hand
            else:
                tilt=.015-.021*j
                a=.014*j
                b=-.033*j
                c=.017*j
                if weapon=="ak47":a+=.053;b+=.11
                if weapon=="deagle" or weapon=="awp":a-=.124;b-=.108;c-=.09
                if weapon=="awp":a-=.091;b-=.048
                if j==3:a-=.062;c-=.084
                if pistol and j==3:a-=.047
                if not pistol:
                    c+=(.152 if j!=2 else .207) if weapon!="ak47" else -.014
                    if weapon=="awp":c+=.07
                    # Offsets follow the taper and rake of each grip. The finger
                    # pads wrap the side wall without forcing the knuckles flat.
                    var curl_adjust:=Vector3.ZERO
                    if weapon=="m4a1":
                        curl_adjust=[Vector3(.2285,-.3558,.0583),Vector3(.3413,-.2468,-.119),Vector3(.4196,-.2617,-.1487)][j-1]
                    if weapon=="ak47":
                        curl_adjust=[Vector3(.3129,-.2813,.1053),Vector3(.3448,-.2026,-.0395),Vector3(.3334,-.1378,-.2919)][j-1]
                    if weapon=="awp":
                        var cradle:=1.-bolt_hand
                        curl_adjust=cradle*[Vector3(.3182,-.1831,-.2031),Vector3(.3649,-.1925,-.2908),Vector3(.4189,.0453,-.079)][j-1]
                        tilt+=cradle*[.254,.312,.384][j-1]
                    a+=curl_adjust.x
                    b+=curl_adjust.y
                    c+=curl_adjust.z
        else:
            f=clampf(f+sin(PI*swap)*cos(PI*swap)*(.032*j-.044),0.,1.)
            var pinch:=.0
            if weapon=="ak47":pinch=.047
            if weapon=="awp":pinch=.04
            if pistol:pinch=.026 if weapon=="deagle" else .074
            if not detailed:pinch=.06
            pinch=lerpf(pinch,.02 if not pistol else .225,mag_hand)
            pinch=lerpf(pinch,-.031,rack_hand)
            a=pinch*.42+.013*(j-1)
            b=pinch+.022*(j-1)
            c=pinch*1.1+.018*(j-1)
            if weapon=="deagle" and j==3:
                a-=.048*(1.-mag_hand)
                b-=.12*(1.-mag_hand)
            if weapon=="deagle" and j==2:a-=.043*(1.-mag_hand)
            var curl:=1.-maxf(rack_hand,mag_hand)
            if not pistol:
                # The leading finger reaches, while the little finger closes sooner.
                a+=(-.02+.012*j)*curl
                b+=(.079-.035*j)*curl
                c+=(.16-.081*j)*curl
            if weapon=="awp":
                a-=(.014+.014*j)*curl
                b-=(.081-.007*j)*curl
                c-=(.035-.009*j)*curl
            var free:=gate(reload_t,.191,.326,.537,.649)*mag_hand
            b+=(.014 if weapon in ["ak47","m4a1"] else -.004)*free
            c+=((.128-.05*j) if weapon in ["ak47","m4a1"] else -.03)*free
            c-=.107*rack_hand
            a-=rack_hand*(.022+.012*j)
            if j==3 and pistol:a-=.112*rack_hand
            if weapon=="ak47":
                c-=.02*free
                if j==0:a-=.027*free
            if weapon=="m4a1" and j==2 and tools.get("clip","") in ["Reload","ReloadEmpty"]:
                a-=.024*(mag_hand-free)*(1.-rack_hand)
            if weapon=="m4a1":
                a+=free*[.008,.009,-.032,-.006][j]
                b+=free*[.014,.011,-.023,.022][j]
            tilt=(.033-.022*j)*(1.-mag_hand)+free*(.04-.029*j)
            if pistol and detailed:
                var wrap:=Vector4(.0,.0219,.0465,.0601)
                if weapon=="usp":wrap=Vector4(.0,.0129,.048,.097)
                if weapon=="deagle":wrap=Vector4(.0,-.0858,-.0614,-.015)
                a+=wrap[j]*curl
                if j==3:tilt+=(.0258 if weapon=="deagle" else (.0485 if weapon=="usp" else .0678))*curl
        if s<0 or j!=0:
            b-=.037*wave
            c-=.094*wave
        # Flex around the proximal, middle and terminal knuckle independently.
        var q:Transform3D=pose[radial if j<2 else ulnar]*bone_rests[bones[digit]]
        pose[digit]=q*Transform3D(ry(s*(a-.43*f))*rx(tilt+.062*(1.5-j)*f),Vector3.ZERO)
        pose[mid]=pose[digit]*bone_rests[bones[mid]]*Transform3D(ry(s*(b-.82*f)),Vector3.ZERO)
        pose[end]=pose[mid]*bone_rests[bones[end]]*Transform3D(ry(s*(c-.57*f)),Vector3.ZERO)
    var thumb:="Thumb"+key
    var pad:="ThumbTip"+key
    var oppose:=.0
    var spread:=.0
    var distal:=.0
    if s<0:
        oppose=lerpf(1.37 if pistol else .01,.15 if pistol else -.10,mag_hand)
        spread=lerpf(-.21 if pistol else .01,-.09,mag_hand)
        if weapon=="glock" or weapon=="usp":
            oppose=lerpf(1.2904 if weapon=="glock" else 1.2944,.15,mag_hand)
            spread=lerpf(-.2152 if weapon=="glock" else -.2191,-.09,mag_hand)
        if weapon=="deagle":
            oppose=lerpf(1.491,.15,mag_hand)
            spread=lerpf(-.258,-.09,mag_hand)
        distal=lerpf(.19 if pistol else .04,-.095,mag_hand)
        if detailed and mag_hand>0.:
            var release:=mag_hand*(gate(reload_t,.191,.326,.537,.649) if pistol else 1.)
            var thumb_angles:=Vector2(-.121,-.127)
            if weapon=="ak47":thumb_angles=Vector2(-.098,-.138)
            if weapon=="awp":thumb_angles=Vector2(-.673,-.154)
            if pistol:thumb_angles=Vector2(.598,-.477)
            if weapon=="deagle":thumb_angles=Vector2(.848,-.596)
            oppose=lerpf(oppose,thumb_angles.x,release)
            spread=lerpf(spread,thumb_angles.y,release)
        oppose=lerpf(oppose,-.031,rack_hand)
    else:
        spread=.116 if not pistol else -.01
        if weapon=="awp":spread=.11;oppose=.414
        if weapon=="ak47":spread=.39;oppose=.114
        if weapon=="deagle":oppose=.136;spread=-.0711
        if weapon=="glock":oppose=-.0169;spread=-.224
        if weapon=="usp":oppose=-.0934;spread=-.2097
        distal=-.1
    var carrying:=.0
    if s<0 and weapon=="m4a1":
        carrying=mag_hand*gate(reload_t,.186,.292,.545,.642)
        distal+=1.02*carrying
        oppose+=.046*carrying
        spread+=.035*carrying
    var bend:=Vector2(oppose+s*.27*opening,spread-s*.27*opening)
    if s<0 and rack_hand>.0:
        var final:=Vector2(-.031,-.08)
        if weapon=="ak47":final=Vector2(.031,-.477)
        if weapon=="glock":final=Vector2(.860,-.666)
        if weapon=="usp":final=Vector2(.826,-.574)
        if weapon=="deagle":final=Vector2(.659,-.631)
        bend=bend.lerp(final,rack_hand)
    # Lead the thumb with its carpometacarpal joint. Keep the two distal
    # segments aligned with the authored pad normal when fully loaded.
    var cmc:=ry(.048*bend.x+.072*s*opening)*rz(.095*bend.y-.046*s*opening)
    pose[opposition]=wrist*bone_rests[bones[opposition]]*Transform3D(cmc,Vector3.ZERO)
    pose[thumb]=pose[opposition]*bone_rests[bones[thumb]]*Transform3D(cmc.inverse()*ry(bend.x)*rz(bend.y),Vector3.ZERO)
    # Bring the base over the magazine, without hinging the entire wrist.
    if carrying>0.:
        pose[thumb].origin+=wrist.basis*Vector3(-.0091,-.002,.0005)*carrying
    if s<0 and weapon=="m4a1" and tools.get("clip","") in ["Reload","ReloadEmpty"]:
        var lift_out:=gate(reload_t,.545,.626,.652,.669) if tools.clip=="ReloadEmpty" else gate(reload_t,.545,.626,.682,.728)
        var seat_pad:=gate(reload_t,.111,.144,.189,.29)+lift_out
        pose[thumb].origin+=wrist.basis*Vector3(-.008,.0,.007)*seat_pad
    if s<0 and weapon=="deagle":
        pose[thumb].origin+=wrist.basis*Vector3(-.005,.002,-.002)*(1.-maxf(rack_hand,mag_hand))
    if s>0 and weapon=="deagle":pose[thumb].origin+=wrist.basis*Vector3(0,-.002,.005)
    if s>0 and weapon in ["ak47","awp"]:
        pose[thumb].origin+=wrist.basis*Vector3(.0,-.018 if weapon=="ak47" else -.012,.001)*(1.-bolt_hand)
    pose[pad]=pose[thumb]*bone_rests[bones[pad]]*Transform3D(ry(distal-s*.36*opening),Vector3.ZERO)

# Apply the gait once per weapon update. All sockets inherit the same weighted motion.
func carriage(node:Node3D,clip:String,t:float,aim:float) -> void:
    var gait:=clip in ["Idle","Walk","Run"]
    var shooting:=clip in ["Fire","FireSuppressed","FireLast","Burst","Dry","AimFire"]
    var influence:=1.0 if gait or shooting else 1.0-gate(t,.0,.13,.86,1)
    if influence<.001:return
    var stride:=TAU*cycle
    var move:=motion*(1.0-air)*(1.0-.54*crouch)
    var pace:=move*(.54+.46*run)
    # A heel strike first compresses the shoulder. The muzzle follows
    # a fraction later, then recovers as pressure leaves the shoe.
    var phase:=stride-.23-.18*run
    var v:=cos(phase*2.)
    var compression:=.53*v+.47*pow(.5+.5*v,3.)-.15
    var recovery:=sin(phase*2.-.72)
    var wave:=time*2.35
    var breath:=sin(wave)-.13*sin(wave*2.-.24)
    var exhale:=cos(wave-.32)
    if gait:node.transform=Transform3D.IDENTITY
    var amount:float=influence*(1.-smoothstep(.0,1.,aim))
    var drift:=Vector3(.00116*sin(.5*wave),.00182*breath,.00184*exhale)*(1.-.52*move)
    var swing:=Vector3(.0112*sin(phase+.58),-.0084*compression+.0017*recovery,.0057*recovery)*pace
    var offset:=drift+swing+Vector3(.015*carry,-.018*carry-.023*land-.017*air,.032*carry+.012*land)
    var turn_in:=inertia.x-.0076*pace*sin(phase+.15)
    var nod:=inertia.y+.0065*pace*recovery-.021*land+.0042*breath
    var roll:=.014*pace*cos(phase-.11)-turn_in*.23+.00085*exhale
    var b:=ry((turn_in+.158*carry)*amount)*rx((nod-.19*carry)*amount)*rz((roll-.167*carry)*amount)
    node.transform=Transform3D(b,offset*amount)*node.transform

