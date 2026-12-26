extends RefCounted
# Simulation runs on the authoritative actor. The same timeline poses clients,
# first-person hands, world models and both audio and visual cues.
const MODELS := ["glock", "usp", "deagle", "ak47", "m4a1", "awp"]
const LOCK := ["Attach", "Detach", "BurstOn", "BurstOff", "Draw", "Holster"]
const SHOTS := ["Fire", "FireLast", "FireSuppressed", "Burst"]
const SOUNDS := {
    "Draw": [[0.10,"draw"],[0.42,"rack"]],
    "Holster": [[0.16,"holster"]],
    "Reload": [[0.16,"release"],[0.26,"out"],[0.44,"inspect"],[0.65,"in"],[0.92,"aim"]],
    "ReloadEmpty": [[0.16,"release"],[0.26,"out"],[0.44,"inspect"],[0.65,"in"],[0.92,"aim"]],
    "Attach": [[0.34,"in"],[0.42,"thread"],[0.59,"thread"],[0.74,"thread"]],
    "Detach": [[0.20,"thread"],[0.36,"thread"],[0.51,"thread"],[0.68,"out"]],
    "BurstOn": [[0.48,"switch"]], "BurstOff": [[0.48,"switch"]],
    "Inspect": [[0.18,"inspect"],[0.62,"inspect"],[0.91,"draw"]],
    "Dry": [[0.05,"dry"]]
}
var actor
var kind := ""
var action := ""
var elapsed := 0.0
var duration := 0.0
var aim := 0.0
var aim_held := false
var previous_right := false
var previous_suppressor := false
var previous_fire_mode := false
var zoom := 0
var resume_zoom := 0
var burst_remaining := 0
var serial := 0
var shot_zoom := false
var remote_cone := 0.0
var prior_zoom := 0
var view: Node3D
var world: Node3D
var view_player: AnimationPlayer
var world_player: AnimationPlayer
var world_pose: Node3D
var view_pose: Node3D
var index_finger: Marker3D
var right_grip: Marker3D
var left_grip: Marker3D
var support_home:=Transform3D.IDENTITY
var standby := 0.0
var queued_slot := ""
var replica := false
const Audio = preload("res://weapons/tactical_audio.gd")

# Immutable geometry shared by all shots. Only transform, light and lifetime
# belong to an individual effect, including overlapping network events.
static var flash_mesh:CylinderMesh
static var casings:Array[CylinderMesh]=[]
static var trace_mesh:ImmediateMesh

static func prepare_effects() -> void:
    if flash_mesh:return
    var glow:=StandardMaterial3D.new()
    glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    glow.albedo_color=Color(1.0,0.84,0.46)
    flash_mesh=CylinderMesh.new()
    flash_mesh.top_radius=0.0
    flash_mesh.bottom_radius=.016
    flash_mesh.height=.07
    flash_mesh.radial_segments=7
    flash_mesh.material=glow
    var brass:=StandardMaterial3D.new()
    brass.albedo_color=Color("c39b54")
    brass.metallic=.6
    for length in [.043,.021]:
        var shell:=CylinderMesh.new()
        shell.top_radius=.005
        shell.bottom_radius=.0055
        shell.height=length
        shell.radial_segments=10
        shell.material=brass
        casings.append(shell)
    var trail:=StandardMaterial3D.new()
    trail.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    trail.albedo_color=Color("ffd89d")
    trace_mesh=ImmediateMesh.new()
    trace_mesh.surface_begin(Mesh.PRIMITIVE_LINES,trail)
    trace_mesh.surface_add_vertex(Vector3.ZERO)
    trace_mesh.surface_add_vertex(Vector3.FORWARD)
    trace_mesh.surface_end()

static func prepare_sounds() -> void:
    prepare_effects()
    Audio.prepare()

func _init(owner_actor) -> void:
    actor = owner_actor

func active() -> bool:
    return kind in MODELS

func firearm() -> bool:
    return actor.equipment[actor.equipped].slot in ["primary","secondary"]

func short_gun() -> bool:
    return kind in ["glock","usp","deagle"]

func state() -> Dictionary:
    return actor.ammunition.get(actor.equipped,{})

func silenced() -> bool:
    return bool(state().get("suppressor",false))

func bursting() -> bool:
    return actor.equipped in ["burst","economy_rifle"] and bool(state().get("burst",false))

func busy() -> bool:
    return (active() and action in LOCK) or burst_remaining>0 or (kind=="awp" and action in SHOTS)

func reset() -> void:
    zoom=0
    resume_zoom=0
    previous_right=false
    previous_suppressor=false
    previous_fire_mode=false
    aim=0.0
    aim_held=false
    burst_remaining=0
    action=""
    elapsed=0.0
    queued_slot=""
    standby=0.0
    shot_zoom=false
    prior_zoom=0
    if is_instance_valid(actor.camera): actor.camera.fov=actor.base_fov

func bind(id:String) -> void:
    reset()
    kind=id
    view=actor.mount.get_child(0)
    world=actor.third_mount.get_child(0)
    actor.mount.position=Vector3(0.29,-0.245,-0.55)
    actor.mount.rotation=Vector3(0.02,-0.02,-0.035)
    actor.third_mount.position=Vector3(0.22,1.22,-0.33)
    actor.third_mount.rotation=Vector3.ZERO
    if not active():
        play("Draw",0.30)
        return
    world.scale=Vector3.ONE
    view_player=view.get_node("AnimationPlayer")
    world_player=world.get_node("AnimationPlayer")
    view_pose=view.get_node("Weapon/Pose")
    world_pose=world.get_node("Weapon/Pose")
    for player in [view_player,world_player]:
        player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    for m in view.find_children("*","MeshInstance3D",true,false):
        m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    support_home=world_pose.get_node("Support").transform
    make_hand_targets()
    play("Draw")
    present()

func make_hand_targets() -> void:
    # Each weapon owns animated grip points. The operator owns the only visible pair of hands.
    right_grip=Marker3D.new()
    right_grip.name="Right"
    left_grip=Marker3D.new()
    left_grip.name="Left"
    index_finger=Marker3D.new()
    index_finger.name="Index"
    var pose:=view_pose if actor.local_view else world_pose
    pose.get_node("Grip").add_child(right_grip)
    pose.get_node("Support").add_child(left_grip)
    right_grip.add_child(index_finger)

func play(clip:String,seconds:float=0.0) -> void:
    if not active() and seconds<=0.0: return
    serial+=1
    elapsed=0.0
    action=clip
    duration=seconds if seconds>0 else view_player.get_animation(clip).length
    present()

func slot_request(slot:String) -> bool:
    if not active() or not actor.inventory.has(slot) or actor.inventory[slot]==actor.equipped:
        return false
    if action!="Holster":
        actor.reload_left=0.0
        actor.fire_cooldown=0.0
        burst_remaining=0
        zoom=0
        resume_zoom=0
        play("Holster",0.17)
    queued_slot=slot
    return true

func press_alt() -> void:
    if busy() or actor.reload_left>0 or actor.fire_cooldown>0: return
    if actor.equipped=="economy_rifle":
        state()["burst"] = not bursting()
        sound("switch")
        actor.fire_cooldown = 0.20
        return
    match kind:
        "usp","m4a1":
            play("Detach" if silenced() else "Attach")
        "glock":
            play("BurstOff" if bursting() else "BurstOn")
        "awp":
            zoom=(zoom+1)%3
            if zoom>0: prior_zoom=zoom
            sound("zoom")
            standby=0.0

func tick(delta:float,command:Dictionary,enabled:bool) -> void:
    if not action.is_empty(): advance(delta)
    var right:=enabled and bool(command.get("aim",false))
    var suppressor:=enabled and bool(command.get("suppressor",false))
    var fire_mode:=enabled and bool(command.get("fire_mode",false))
    if kind=="awp" and right and not previous_right: press_alt()
    if kind in ["usp","m4a1"] and suppressor and not previous_suppressor: press_alt()
    if actor.equipped in ["burst","economy_rifle"] and fire_mode and not previous_fire_mode: press_alt()
    previous_right=right
    previous_suppressor=suppressor
    previous_fire_mode=fire_mode
    if active() and enabled and command.get("inspect",false) and not busy() and actor.reload_left<=0.0 and action!="Inspect":
        zoom=0
        play("Inspect")
    var was_aiming := aim_held
    aim_held=enabled and firearm() and kind!="awp" and (right or bool(command.get("sight",false)))
    if aim_held != was_aiming and kind!="awp":
        sound("aim")
    if aim_held and action=="Inspect":action=""
    blend(delta)
    present()

func blend(delta:float) -> void:
    var target:=1.0 if (aim_held or zoom>0) and actor.reload_left<=0.0 and (action=="" or action in SHOTS) else 0.0
    aim=move_toward(aim,target,delta*(7.5 if kind=="awp" else 5.3))

func advance(delta:float) -> void:
    standby+=delta
    if action.is_empty(): return
    var start:=elapsed/duration
    elapsed+=delta
    var t:=elapsed/duration
    if not replica:
        for cue in SOUNDS.get(action,[]):
            if start<cue[0] and t>=cue[0]:
                if cue[1]=="rack" and (kind=="awp" or not firearm()): continue
                sound(cue[1])
        if actor.equipped in ["marksman","light_sniper","scatter"] and action in SHOTS:
            if start<0.30 and t>=0.30: sound("bolt_open")
            if start<0.60 and t>=0.60: sound("bolt_close")
        if action in ["Reload","ReloadEmpty"]:
            if kind=="awp":
                if start<0.72 and t>=0.72: sound("bolt_open")
                if start<0.87 and t>=0.87: sound("bolt_close")
            elif action=="ReloadEmpty" or kind=="ak47" or not active():
                if start<0.78 and t>=0.78: sound("rack")
    if kind=="awp" and action in SHOTS and start<0.33 and t>=0.33:
        eject()
    if t<1.0: return
    var finished:=action
    action=""
    if replica:return
    var data=state()
    if finished in ["Attach","Detach"]: data["suppressor"]=finished=="Attach"
    if finished in ["BurstOn","BurstOff"]: data["burst"]=finished=="BurstOn"
    if finished in SHOTS and resume_zoom>0:
        zoom=resume_zoom
        resume_zoom=0
    if finished=="Holster":
        var slot:=queued_slot
        queued_slot=""
        actor.select_slot(slot)

func reload_begin(empty:bool,seconds:float) -> void:
    zoom=0
    resume_zoom=0
    play("ReloadEmpty" if empty else "Reload",seconds)

func trigger(down:bool,fresh:bool,automatic:bool) -> bool:
    if busy() and burst_remaining==0: return false
    return burst_remaining>0 or (down and (fresh or (automatic and not bursting())))

func fired(last:bool) -> void:
    var next_round:=burst_remaining>0
    shot_zoom=zoom>0
    if kind=="awp":
        resume_zoom=zoom
        zoom=0
    if bursting():
        if not next_round: burst_remaining=mini(2,int(state().mag))
        else: burst_remaining-=1
        var interval:float = actor.equipment[actor.equipped].burst_interval if burst_remaining>0 else 0.32
        actor.fire_cooldown = interval - (actor.cadence_overrun if next_round else 0.0)
    if not active():
        if firearm():
            sound("shot")
            if actor.equipped in ["light_sniper","scatter"]:
                play("Fire",60.0/float(actor.equipment[actor.equipped].rpm))
        return
    if not next_round or last:
        play("FireLast" if last else ("Burst" if bursting() else ("FireSuppressed" if silenced() else "Fire")))
    discharge()

func seek(player:AnimationPlayer,clip:String,t:float) -> void:
    if player.current_animation!=clip: player.play(clip)
    player.seek(player.get_animation(clip).length*clampf(t,0.0,1.0),true)

func present() -> void:
    if not actor.alive: return
    var a:=smoothstep(0,1,aim)
    if actor.local_view:
        actor.camera.fov=lerpf(actor.base_fov,((14.0 if (zoom==2 or zoom==0 and prior_zoom==2) else 36.0) if kind=="awp" else 61.0),a)
    if not active(): return
    var clip:=action
    var t:=0.0
    if clip=="":
        var speed:float=Vector2(actor.velocity.x,actor.velocity.z).length()
        clip="Idle" if speed<0.2 else ("Run" if speed>4.5 else "Walk")
        t=fmod(standby,view_player.get_animation(clip).length)/view_player.get_animation(clip).length
    else: t=clampf(elapsed/duration,0,1)
    if actor.local_view:
        seek(view_player,clip,t)
        # Keep the aiming transform independent of slide, recoil and magazine tracks.
        var base:=Vector3(0.132,-0.109,-0.256) if short_gun() else Vector3(0.156,-0.145,-0.304)
        if kind=="awp": base=Vector3(0.174,-0.169,-0.362)
        var height:float=view_pose.get_node("Sight").position.y
        var sight:=Vector3(0,-height,-0.34 if short_gun() else -0.37)
        actor.mount.position=base.lerp(sight,a)
        actor.mount.rotation=Vector3(0.069,0.129,-0.032)*(1-a)
        if action=="" or action in SHOTS:
            # At the sights the idle drift disappears, but the mechanism and
            # part of the recoil continue moving when a round is fired.
            var damping:float=a*(1.0 if action=="" else 0.45)
            view_pose.position*=1.0-damping
            view_pose.quaternion=view_pose.quaternion.slerp(Quaternion.IDENTITY,damping)
        view.visible=not scoped()
    else:
        seek(world_player,clip,t)
    var pose:=view_pose if actor.local_view else world_pose
    if right_grip.get_parent()!=pose.get_node("Grip"):
        right_grip.reparent(pose.get_node("Grip"),false)
        left_grip.reparent(pose.get_node("Support"),false)
    actor.body.motion.carriage(pose,clip,t,aim)
    # Once free of the receiver the wrist rolls the magazine into the palm.
    # Rotate round the point of contact. The pose track owns extraction/insertion.
    if clip in ["Reload","ReloadEmpty"]:
        var free:=smoothstep(.277,.408,t)*(1.-smoothstep(.501,.622,t))
        if free>.0:
            var mag:Node3D=pose.get_node("Magazine")
            var arc:=(-.975 if kind=="ak47" else -.414)*free
            var pivot:=Vector3(.0,-.015,-.004) if kind in ["ak47","m4a1"] else Vector3(.0,.038,-.012)
            var twist:=Basis(Vector3.RIGHT,arc)
            mag.transform=mag.transform*Transform3D(twist,pivot-twist*pivot)
    var pull:float=-pose.get_node("Trigger").rotation.x
    var away:=sin(t*PI) if clip in ["Inspect","Reload","ReloadEmpty","Attach","Detach"] else 0.0
    index_finger.rotation=Vector3(away*.24,pull*.54-away*.36,0)
    index_finger.position.z=.013+pull*.009
    if kind in ["usp","m4a1"] and action not in ["Attach","Detach"]:
        var can:Node3D=pose.get_node("Suppressor")
        can.position=pose.get_node("Muzzle").position
        can.rotation=Vector3.ZERO
        can.scale=Vector3.ONE*(1.0 if silenced() else 0.001)
    if kind=="glock" and action not in ["BurstOn","BurstOff"]:
        pose.get_node("Selector").rotation.x=deg_to_rad(42.0) if bursting() else 0.0
    if short_gun() and int(state().get("mag",1))==0 and action not in ["Reload","ReloadEmpty","FireLast"]:
        pose.get_node("Bolt").position.z=0.012 if kind=="deagle" else 0.001

func scoped() -> bool:
    return kind=="awp" and zoom>0 and aim>0.85 and actor.alive

func muzzle() -> Vector3:
    var pose:=view_pose if actor.local_view else world_pose
    var tip:Node3D=pose.get_node("Muzzle")
    return tip.to_global(Vector3.FORWARD*((0.154 if short_gun() else 0.181) if silenced() else 0.0))

func sound(id:String) -> void:
    if not replica: actor.emit_audio(id)

func discharge(play_sound:bool=true) -> void:
    actor.body.advance(0.0)
    if play_sound: sound("suppressed" if silenced() else "shot")
    if kind!="awp": eject()
    if silenced():return
    var pose:=view_pose if actor.local_view else world_pose
    var origin:Node3D=pose.get_node("Muzzle")
    var flash:=OmniLight3D.new()
    flash.light_color=Color("ffb365")
    flash.light_energy=2.2
    flash.omni_range=1.6
    origin.add_child(flash)
    prepare_effects()
    for i in 4:
        var plume:=MeshInstance3D.new()
        var width:=1.0 if i==0 else .5
        var length:=randf_range(.07,.105) if i==0 else randf_range(.036,.073)
        plume.mesh=flash_mesh
        plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        flash.add_child(plume)
        plume.rotation=Vector3(-PI/2+(0.0 if i==0 else .68),0,i*TAU/3)
        plume.position=plume.basis.y*length*.5
        plume.scale=Vector3(width,length/.07,width)
    actor.get_tree().create_timer(.035).timeout.connect(flash.queue_free)

func eject() -> void:
    if not actor.is_inside_tree():return
    var pose:=view_pose if actor.local_view else world_pose
    var port:Node3D=pose.get_node("Eject")
    var shell:=MeshInstance3D.new()
    prepare_effects()
    shell.mesh=casings[1 if short_gun() else 0]
    actor.get_parent().add_child(shell)
    var start:=port.global_position
    var velocity:=port.global_basis*Vector3(randf_range(1.2,2.1),randf_range(1.0,1.7),.42)
    shell.global_position=start
    var tween:=shell.create_tween()
    tween.tween_method(func(t:float):
        shell.global_position=start+velocity*t+Vector3.DOWN*4.9*t*t
        shell.rotation=Vector3(19*t,3*t,33*t)
    ,0.0,.62,.62)
    tween.tween_callback(shell.queue_free)

func snapshot() -> Array:
    return [serial,action,elapsed,duration,zoom,aim,actor.fire_control.kick,aim_held,actor.current_cone()]

func apply(data:Array) -> void:
    if data.size()!=9:return
    replica=true
    serial=int(data[0])
    action=str(data[1])
    elapsed=float(data[2])
    duration=float(data[3])
    zoom=int(data[4])
    if zoom>0: prior_zoom=zoom
    aim=float(data[5])
    actor.fire_control.kick=data[6]
    remote_cone=float(data[8])
    aim_held=bool(data[7])
    present()

func replica_step(delta:float) -> void:
    if not replica or not actor.alive:return
    if active(): advance(delta)
    blend(delta)
    present()

