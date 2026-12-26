extends Node3D
## Presentation only. Gameplay, weapon timing, damage, movement and cameras stay on CityActor.
const Motion := preload("res://operators/motion.gd")
const ROSTER := ["policie_stit","policie_filtr","terorista_zmije","terorista_mraz"]
# Hold the imported assets across respawns. Only instances own a live skeleton.
static var scenes:Dictionary[String,PackedScene]={}

static func scene_for(key:String) -> PackedScene:
    if not scenes.has(key):
        scenes[key]=load("res://operators/"+key+".glb") as PackedScene
    return scenes[key]

const VIEW_DETAIL:=1<<17
var view_fill:OmniLight3D
var lit_weapon:Node3D
var actor
var visual: Node3D
var suit: MeshInstance3D
var arms: MeshInstance3D
var gloves: MeshInstance3D
var sleeves_fp: MeshInstance3D
var detail: MeshInstance3D
var eyelids:=-1
var cases:=-1
var compression_left:int
var compression_right:int

# Only the player camera binds this mesh. The named skin maps to exactly
# the same Operator joints as the world character, with no second solver.
func close_detail(show_detail:bool) -> void:
    if show_detail and not is_instance_valid(detail):
        var source:=scene_for("fp_hands").instantiate()
        detail=source.get_node("Operator/Skeleton3D/Gloves")
        detail.owner=null
        detail.get_parent().remove_child(detail)
        motion.sk.add_child(detail)
        detail.skeleton=NodePath("..")
        detail.name="ViewGloves"
        detail.layers=1|VIEW_DETAIL
        detail.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        compression_left=detail.find_blend_shape_by_name("PressureL")
        compression_right=detail.find_blend_shape_by_name("PressureR")
        assert(compression_left>=0 and compression_right>=0)
        var material:StandardMaterial3D=detail.get_active_material(0).duplicate()
        material.metallic_specular=.265
        material.roughness=1.
        material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        material.albedo_color=[Color.WHITE,Color("d9e3cd"),Color("f1c697"),Color("eae4cf")][(0 if actor.team==2 else 2)+variant]
        detail.set_surface_override_material(0,material)
        source.free()
    if is_instance_valid(detail):detail.visible=show_detail
    sleeves_fp.visible=show_detail
    gloves.visible=not show_detail
    arms.visible=not show_detail

var motion := Motion.new()
var aiming := false
var grounded := true
var using_item := false
var variant := -1
var shot_serial := 0
var shot_model := ""
var last_yaw := 0.0
var last_pitch := 0.0
var foot_yaw := 0.0
var last_kind := ""
var hit_serial := 0
var replica := false
var first_sync := true
var touchdown := 1.0
var fallen_from := 0.0
var was_alive := true
var pose_pending := 0.0
var pose_previous_first := false

func setup(owner_actor, selection: int) -> void:
    actor=owner_actor
    select(selection)

func select(index:int) -> void:
    index=clampi(index,0,1)
    if variant==index: return
    variant=index
    if is_instance_valid(visual):
        remove_child(visual)
        visual.queue_free()
    var path: String = ROSTER[(0 if actor.team==2 else 2)+index]
    var scene := scene_for(path)
    visual=scene.instantiate()
    add_child(visual)
    var sk=visual.get_node("Operator/Skeleton3D")
    suit=sk.get_node("Body")
    arms=sk.get_node("Arms")
    cases=suit.find_blend_shape_by_name("BeltLag")
    eyelids=suit.find_blend_shape_by_name("Blink") if actor.team!=2 else -1
    gloves=sk.get_node("Gloves")
    # Keep stitched fingertip geometry in the 2 m third-person inspection view.
    gloves.lod_bias=2.6
    sleeves_fp=sk.get_node("SleevesFP")
    # All instances of the same PackedScene use the same material defaults.
    # Preserve the goggle highlights and the roughness map on technical fabrics.
    for piece in [suit,arms,sleeves_fp,gloves]:
        for slot in piece.mesh.get_surface_count():
            var surface:=piece.get_active_material(slot) as StandardMaterial3D
            if surface!=null and surface.resource_name in ["Fabric","Twill","Glove","Rubber","Boot"]:
                surface.metallic_specular=.26 if surface.resource_name!="Boot" else .32
                surface.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    sleeves_fp.visible=false
    sleeves_fp.layers=1|VIEW_DETAIL
    sleeves_fp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    detail=null
    visual.get_node("AnimationPlayer").active=false
    motion.bind(sk)

func reset_pose() -> void:
    var rig=motion.sk
    motion=Motion.new()
    motion.bind(rig)
    pose_pending=0.0
    pose_previous_first=false
    motion.time=absf(float(actor.actor_id)*.297)
    motion.cycle=fposmod(float(actor.actor_id)*.618034,1.)
    foot_yaw=actor.yaw
    last_yaw=foot_yaw
    last_pitch=actor.pitch
    aiming=false
    grounded=true
    using_item=false
    was_alive=true
    touchdown=1.0
    last_kind=actor.model_kind
    advance(0.0)

func fire(attack:String="") -> void:
    shot_serial+=1
    shot_model=actor.model_kind if attack.is_empty() else attack
    motion.shot_age=0.0
    motion.kick=float(actor.equipment[actor.equipped].recoil)

func hit() -> void:
    hit_serial+=1
    motion.hit_age=0.0

func snapshot() -> Array:
    return [variant,aiming,grounded,using_item,shot_serial,shot_model,motion.shot_age,motion.kick,hit_serial,motion.hit_age,motion.fallen]

func sync(state:Array) -> void:
    replica=true
    if state.size()!=11:return
    if actor.alive and not was_alive: reset_pose()
    select(int(state[0]))
    aiming=state[1]
    grounded=state[2]
    using_item=state[3]
    if shot_serial!=state[4] or first_sync:
        shot_serial=state[4]
        shot_model=state[5]
        motion.shot_age=state[6]
        motion.kick=state[7]
    if hit_serial!=state[8] or first_sync:
        hit_serial=state[8]
        motion.hit_age=state[9]
    if not actor.alive:motion.fallen=maxf(motion.fallen,state[10])
    first_sync=false

func pivot(dt:float,speed:float) -> void:
    var m=motion
    var delta_yaw:=angle_difference(foot_yaw,actor.yaw)
    if speed>.21 or not grounded or m.crouch>.1 or not actor.alive:
        m.turn=0.0
        m.turn_phase=0.0
        foot_yaw=actor.yaw
        m.yaw_offset=0.0
    else:
        if m.turn==0 and absf(delta_yaw)>.16:
            m.turn=clampf(delta_yaw,-1.47,1.47)
            m.turn_phase=0
        if m.turn!=0.0:
            m.turn_phase+=dt/(.29+.17*absf(m.turn))
            if m.turn_phase>=1:
                foot_yaw=wrapf(foot_yaw+m.turn,-PI,PI)
                m.turn_phase=0
                m.turn=0
        m.yaw_offset=clampf(angle_difference(actor.yaw,foot_yaw),-1.6,1.6)
    if dt>.00001:
        var goal:=Vector2(-angle_difference(last_yaw,actor.yaw),last_pitch-actor.pitch).limit_length(.07)
        m.inertia=(m.inertia+goal*.32).limit_length(.049)*exp(-17.0*dt)
        last_yaw=actor.yaw
        last_pitch=actor.pitch

func light_hands(is_view:bool) -> void:
    # A soft, short-range bounce on the player camera. Only the hands and the local weapon receive it.
    if not is_view:
        if is_instance_valid(view_fill):view_fill.visible=false
        if arms.layers!=1: arms.layers=1
        return
    if not is_instance_valid(view_fill):
        view_fill=OmniLight3D.new()
        view_fill.name="ViewBounce"
        view_fill.light_cull_mask=VIEW_DETAIL
        view_fill.light_color=Color("fff0da")
        view_fill.light_specular=.36
        view_fill.light_energy=.34
        view_fill.omni_range=1.19
        view_fill.omni_attenuation=1.24
        actor.camera.add_child(view_fill)
        view_fill.position=Vector3(-.292,.31,-.34)
    view_fill.visible=true
    if arms.layers!=(1|VIEW_DETAIL): arms.layers=1|VIEW_DETAIL
    var current:Node3D=actor.mount.get_child(0)
    if lit_weapon!=current:
        for m in current.find_children("*","MeshInstance3D",true,false):m.layers|=VIEW_DETAIL
        lit_weapon=current

# Presentation LOD only. Keep the local/camera actor and nearby operators at
# full frequency. Off-camera actors still update movement, action ages and
# weapon state every frame, and discharge explicitly requests a fresh pose.
func solve_rate(camera:Camera3D) -> float:
    if not is_instance_valid(camera):return 0.0
    var center:Vector3=actor.global_position+Vector3.UP*.9
    var distance:=camera.global_position.distance_to(center)
    if distance<18.0:return 0.0
    var in_view:=camera.is_position_in_frustum(center) or camera.is_position_in_frustum(center+Vector3.UP*.85) or camera.is_position_in_frustum(center-Vector3.UP*.85)
    if in_view:return 0.0
    # The main camera can miss a reflected or shadow-casting actor. Keep
    # periodic poses rather than suppressing the operator or its shadows.
    return 20.0 if distance<40.0 else 15.0

func advance(dt:float, use_lod:bool=false) -> void:
    if not is_instance_valid(actor.mount) or actor.mount.get_child_count()==0:return
    var m=motion
    var first:bool=actor.alive and (actor.local_view or actor.camera.current)
    var is_view:bool=first and actor.local_view
    var layer=actor.handling
    var socketed:bool=layer.active()
    var kind:String=actor.model_kind
    if was_alive and not actor.alive:fallen_from=m.crouch
    if actor.alive and not was_alive:
        was_alive=true
        reset_pose()
    was_alive=actor.alive
    m.time+=dt
    m.hit_age+=dt
    m.shot_age+=dt
    m.fps=first
    m.fallen=0.0 if actor.alive else minf(1.0,m.fallen+dt/.93)
    if use_lod and dt>0.0 and not actor.alive and not actor.visible:
        pose_pending=0.0
        return
    var scope:bool=is_view and socketed and layer.scoped()
    visual.visible=not scope
    light_hands(is_view and not scope)
    suit.visible=not first
    close_detail(first)
    # These setters enqueue renderer and transform work even when their value is unchanged.
    var shadow:=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if first else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    if arms.cast_shadow!=shadow: arms.cast_shadow=shadow
    var frame:Transform3D=(actor.head.transform*actor.camera.transform).translated_local(Vector3(0,-1.66,0)) if first else Transform3D.IDENTITY
    m.fall_angle = actor.death_turn if not actor.alive else 0.0
    if visual.transform!=frame: visual.transform=frame
    var local:Vector3=actor.basis.inverse()*actor.velocity
    var speed:=Vector2(local.x,local.z).length() if actor.alive else 0.0
    if not replica:grounded=actor.is_on_floor() or is_zero_approx(local.y)
    if not grounded:touchdown=0.0
    elif touchdown<1.0:touchdown+=dt/.24
    m.land=Motion.gate(touchdown,0,.24,.31,1)
    var airborne_pose:bool=not grounded and actor.alive and (local.y>.2 or local.y< -1.15 or m.air>.001)
    m.air=move_toward(m.air,float(airborne_pose),dt*7.0)
    m.ascend=clampf(local.y/4.1,-1.0,1.0)
    if actor.alive:m.crouch=move_toward(m.crouch,1.0 if actor.crouched else .0,dt*4.6)
    else:m.crouch=fallen_from*(1-smoothstep(.15,.83,m.fallen))
    m.motion=move_toward(m.motion,clampf(speed/.83,0,1),dt*lerpf(8.9,5.65,m.crouch))
    m.run=move_toward(m.run,smoothstep(2.4,4.4,speed),dt*7.5)
    if speed>.12:
        var requested:=Vector3(local.x,0,local.z).normalized()
        var desired:=atan2(-requested.x,-requested.z)
        if desired>PI*.5:desired-=PI
        if desired< -PI*.5:desired+=PI
        desired=clampf(desired,-1.23,1.23)
        if is_nan(m.leg_angle) or m.motion<.09:
            m.leg_angle=desired
            m.heading=requested
        elif dt>0:
            if absf(requested.z)<.105 and absf(m.leg_angle)>.8:desired=signf(m.leg_angle)*1.23
            m.leg_angle=move_toward(m.leg_angle,desired,dt*9.15)
            # Shorten the stride through a reversal. The leg keeps its facing
            # while the foot passes beneath the hip and sets out the other way.
            m.heading=m.heading.move_toward(requested,dt*12.5)
    var level:bool=m.shot_age<.39 or (socketed and layer.action!="") or actor.reload_left>0.0
    m.carry=move_toward(m.carry,0.0 if level else m.motion*m.run*(1-m.crouch),dt*(11.2 if level else 6.5))
    var gait_weight:float=m.motion*(1.-m.crouch)*(1.-m.air)*(1.-smoothstep(0.,.35,m.fallen))
    m.gait.configure(speed,m.heading,0. if first else gait_weight,dt)
    var stride:=lerpf(m.step_length(),m.gait.stride,m.gait.weight)
    m.cycle=fposmod(m.cycle+dt*speed*(1.0-m.air)/stride,1.0)
    m.gait.phase=m.cycle
    m.gait.configure_action(dt,grounded,local.y,actor.crouched,m.motion,actor.alive and not first)
    pivot(dt,speed)
    m.ads=layer.aim if actor.alive else 0.0
    m.action=move_toward(m.action,1.0 if using_item and actor.alive else .0,dt*5.7)
    m.pitch=0.0 if first else actor.pitch
    var duration:float=actor.equipment[actor.equipped].get("reload",0.0)
    m.reload_t=1-actor.reload_left/duration if duration>0.0 and actor.reload_left>0.0 and actor.alive else 0.0
    if kind!=last_kind:
        if kind=="blade" and shot_model not in ["slash","stab"]:
            m.shot_age=10.0
        m.equip=1.0
        last_kind=kind
    m.stab=shot_model=="stab"
    m.equip=move_toward(m.equip,.0,dt*4.9)
    var throwing:bool=shot_model=="grenade" and m.shot_age<.49
    m.kind=kind
    m.tools.clear()
    if not socketed and layer.firearm():
        var sight:Node3D=actor.mount.get_child(0).get_node("Sight")
        m.sight_height=sight.position.y
    if throwing:m.kind="grenade"
    elif socketed:
        m.kind="pistol" if layer.short_gun() else ("marksman" if kind=="awp" else "rifle")
        var sockets:Node3D=layer.view_pose if is_view else layer.world_pose
        var root_pose:=sockets.transform
        var grip:Transform3D=root_pose*sockets.get_node("Grip").transform*layer.right_grip.transform
        var support:Transform3D=root_pose*sockets.get_node("Support").transform*layer.left_grip.transform
        var mag:Transform3D=root_pose*sockets.get_node("Magazine").transform
        m.tools={"frame":root_pose,"model":kind,"home":layer.support_home,"right":grip,"left":support,"mag":mag,"ak":kind=="ak47","pull":layer.index_finger.rotation.y,"clip":layer.action,"progress":layer.elapsed/maxf(.001,layer.duration)}
        if is_view:m.tools.view=Transform3D(Basis.IDENTITY,Vector3(0,1.66,0))*actor.mount.transform
    pose_pending+=dt
    var rate:=0.0
    if use_lod and dt>0.0 and actor.alive and not first and not pose_previous_first and m.shot_age>.15 and m.hit_age>.15 and m.equip<.01 and not using_item and layer.action.is_empty():
        rate=solve_rate(actor.get_viewport().get_camera_3d())
    pose_previous_first=first
    # Each operator starts with its own time offset. Their distant solves
    # therefore spread across frames instead of all firing on the same tick.
    if rate>0.0 and floor(m.time*rate)==floor((m.time-dt)*rate) and pose_pending<1.0/rate+dt:
        return
    m.floor_space=actor.global_transform
    m.floor_dt=pose_pending
    pose_pending=0.0
    m.evaluate()
    if not first:
        if cases>=0:
            var lag:float=(.5-.5*cos(2.*TAU*m.cycle-.72))*m.motion
            suit.set_blend_shape_value(cases,minf(1.,lag*(.32+.52*m.run)+m.land*.6))
        if eyelids>=0:
            var phase:=fposmod(m.time+.731*actor.actor_id,4.76+.174*variant)
            var shut:=Motion.gate(phase,.003,.054,.072,.169)
            suit.set_blend_shape_value(eyelids,maxf(shut,smoothstep(.03,.15,m.fallen)))
    if first:
        detail.set_blend_shape_value(compression_left,m.pressure[0])
        detail.set_blend_shape_value(compression_right,m.pressure[1])
    actor.third_mount.visible=not is_view and not throwing
    actor.mount.visible=is_view and not throwing and not scope
    var mount:Node3D=actor.mount if is_view else actor.third_mount
    if not (socketed and is_view):
        mount.transform=visual.transform*m.gun
        if is_view:mount.transform=Transform3D(Basis.IDENTITY,Vector3(0,-1.66,0))*m.gun
    if not socketed:
        var weapon:Node3D=mount.get_child(0)
        weapon.scale=Vector3.ONE
        var magazine=weapon.get_node_or_null("MagBody")
        if magazine:
            magazine.transform=m.mag
            magazine.visible=m.kind!="shotgun" or m.shell
        var slide=weapon.get_node_or_null("Slide")
        if slide:slide.position.z=m.slide
        var pump=weapon.get_node_or_null("Pump")
        if pump:pump.position.z=m.pump

