extends SceneTree
# Exercise the shipped AnimationPlayer tracks and authoritative handling together.
var checks := 0
var failed := 0
var owner_actor: CityActor
var remote: CityActor
var total := 0
const CATALOG = {
    "burst":["glock",20,120,400], "quiet":["usp",12,100,500],
    "heavy":["deagle",7,35,650], "assault":["ak47",30,90,2500],
    "carbine":["m4a1",30,90,3100], "marksman":["awp",10,30,4750]
}

func _initialize():
    run.call_deferred()

func check(ok:bool,what:String):
    checks+=1
    if ok:print("PASS ",what)
    else:
        failed+=1
        push_error("FAIL "+what)

func make_actor(local:bool,team:int) -> CityActor:
    var a:=CityActor.new()
    a.config=JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    a.equipment=JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    a.team=team
    a.local_view=local
    root.add_child(a)
    return a

func run():
    owner_actor=make_actor(true,CityRules.DEFENDERS)
    remote=make_actor(false,CityRules.ATTACKERS)
    check(owner_actor.equipped=="quiet" and remote.equipped=="burst","team defaults")
    check(owner_actor.buy("assault").contains("druhý tým") and remote.buy("carbine").contains("druhý tým"),"faction lock")
    var count:=0
    for s in owner_actor.equipment.values():
        if s.slot in ["primary","secondary"]: count+=1
    check(count==24,"24 purchasable firearms")
    for id in CATALOG:
        test_model(id,CATALOG[id])
        await process_frame
    check(total==99,"99 animation clips")
    test_iron_sights()
    await create_timer(1.25).timeout
    owner_actor.queue_free()
    remote.queue_free()
    # Let the dummy mixer drain queued playback references after the actors exit.
    await create_timer(.12).timeout
    await process_frame
    await process_frame
    print("CITYSTRIKE_ARSENAL ",checks-failed,"/",checks," passed")
    quit(1 if failed>0 else 0)

func test_model(id:String,spec:Array):
    var a:=owner_actor
    var k:String=spec[0]
    var h=a.handling
    var limit:int=spec[1]
    var display:=k+" "
    a.team=CityRules.ATTACKERS if k=="ak47" else CityRules.DEFENDERS
    a.credits=13000
    a.fire_was_down=false
    var reply=a.buy(id)
    check(reply=="Zakoupeno" and a.credits==13000-spec[3] and h.kind==k,display+"purchase")
    var inv:Dictionary=h.state()
    check(int(inv.mag)==limit and int(a.equipment[id].reserve)==spec[2],display+"ammo")
    check(h.action=="Draw" and not a.try_fire(true),display+"draw lock")
    a.try_fire(false)
    a.step(1,{},false)
    var expected=["Idle","Walk","Run","Draw","Holster","Fire","FireLast","Dry","AimIn","AimOut","Aim","AimFire","Reload","ReloadEmpty","Inspect"]
    if k in ["usp","m4a1"]:expected.append_array(["Attach","Detach","FireSuppressed"])
    if k=="glock":expected.append_array(["BurstOn","BurstOff","Burst"])
    var ok=true
    for clip in expected:
        if not h.view_player.has_animation(clip) or not h.world_player.has_animation(clip):
            ok=false
            continue
        total+=1
        var anim:Animation=h.view_player.get_animation(clip)
        if anim.get_track_count()<6 or anim.length<0.10:ok=false
    check(ok,display+"all clips loaded in first and third person")
    check(h.view_pose.has_node("Grip/Right") and h.view_pose.has_node("Support/Left") and h.muzzle().is_finite(),display+"hands and muzzle")
    var textured:=false
    var receiver:MeshInstance3D=h.view_pose.get_node("Receiver")
    for n in receiver.mesh.get_surface_count():
        var mat=receiver.mesh.surface_get_material(n)
        if mat!=null and mat.albedo_texture and mat.normal_enabled and mat.normal_texture and mat.roughness_texture and mat.metallic_texture:
            textured=true
    check(textured,display+"PBR maps available after import")
    h.tick(.01,{"inspect":true},true)
    check(h.action=="Inspect",display+"inspect")
    a.step(2.5,{},false)
    var bolt=h.view_pose.get_node("Bolt")
    var rest:Vector3=bolt.position
    var mag=h.view_pose.get_node("Magazine")
    var start:Vector3=mag.position
    if k=="awp":
        h.tick(.25,{"aim":true},true)
        check(h.scoped() and is_equal_approx(a.camera.fov,36),display+"scope 1")
        h.tick(.3,{},true)
        h.tick(.25,{"aim":true},true)
        check(h.scoped() and not h.view.visible and is_equal_approx(a.camera.fov,14),display+"scope 2")
    else:
        h.tick(.3,{"aim":true},true)
        var sights:Vector3=a.camera.to_local(h.view_pose.get_node("Sight").global_position)
        check(is_equal_approx(a.camera.fov,61) and Vector2(sights.x,sights.y).length()<.0001,display+"sights align with camera")
    check(a.try_fire(true) and h.action=="Fire" and inv.mag==limit-1,display+"shot")
    check(not a.try_fire(true),display+"cooldown")
    a.step(.033,{},false)
    check(h.view_pose.get_node("Trigger").rotation.x<-.12 and h.index_finger.rotation.y>.06,display+"index finger follows trigger")
    if k=="awp":a.step(.633,{},false)
    check(bolt.position.distance_to(rest)>.012,display+"mechanism moves")
    if k=="awp":
        check(h.zoom==0 and h.shot_zoom and h.busy(),display+"scope released during cycle")
    a.step(1.7,{},false)
    if k=="awp":
        check(h.zoom==2 and h.scoped(),display+"scope restored")
        h.tick(.3,{"aim":true},true)
        a.step(.3,{},false)
        check(h.zoom==0 and not h.scoped() and is_equal_approx(a.camera.fov,78),display+"scope exit")
    check(a.try_fire(true)==bool(a.equipment[id].automatic),display+"trigger mode")
    a.try_fire(false)
    a.step(1.7,{},false)
    var before:int=int(inv.mag)+int(inv.reserve)
    a.start_reload()
    check(h.action=="Reload" and a.reload_left>0,display+"reload")
    a.step(.46*h.duration,{},false)
    check(mag.position.distance_to(start)>.23 and not a.try_fire(true),display+"magazine leaves and firing blocked")
    a.try_fire(false)
    remote.apply_snapshot(a.snapshot())
    var remote_mag=remote.handling.world_pose.get_node("Magazine")
    check(remote.handling.action=="Reload" and mag.position.distance_to(remote_mag.position)<.001,display+"network pose")
    a.step(.60*h.duration,{},false)
    check(inv.mag==limit and int(inv.mag)+int(inv.reserve)==before and mag.position.distance_to(start)<.001,display+"ammo conserved")
    inv.mag=1
    inv.reserve=limit+3
    check(a.try_fire(true) and h.action=="FireLast",display+"last round")
    a.try_fire(false)
    a.step(2.0,{},false)
    if h.short_gun():check(bolt.position.distance_to(rest)>.025,display+"open slide")
    a.start_reload()
    check(h.action=="ReloadEmpty",display+"empty reload")
    a.step(h.duration+.1,{},false)
    check(inv.mag==limit and inv.reserve==3 and bolt.position.distance_to(rest)<.001,display+"empty reload complete")
    if k in ["usp","m4a1"]:
        h.tick(.01,{"suppressor":true},true)
        check(h.action=="Attach" and not a.try_fire(true),display+"lock while fitting")
        a.try_fire(false)
        h.tick(2.1,{"suppressor":true},true)
        var can=h.view_pose.get_node("Suppressor")
        check(h.action!="Detach" and h.silenced() and can.scale.x>.98 and can.global_position.distance_to(h.muzzle())>.14,display+"suppressor seated, held key does not toggle again")
        check(a.try_fire(true) and h.action=="FireSuppressed",display+"suppressed shot")
        a.try_fire(false)
        a.step(.6,{},false)
        remote.apply_snapshot(a.snapshot())
        check(remote.handling.silenced() and remote.handling.world_pose.get_node("Suppressor").scale.x>.98,display+"remote suppressor")
        h.tick(.01,{"suppressor":true},true)
        check(h.action=="Detach",display+"removal begins")
        a.step(2.2,{},false)
        check(not h.silenced() and can.scale.x<.01,display+"removal complete")
    if k=="glock":
        h.tick(.01,{"fire_mode":true},true)
        a.step(.5,{},false)
        check(h.bursting(),display+"burst selected")
        var fired=0
        for i in 30:
            a.step(1.0/60,{},false)
            if a.try_fire(i==0):fired+=1
        check(fired==3 and inv.mag==limit-3 and h.burst_remaining==0,display+"burst continues after release")
        inv.mag=2
        for i in 30:
            a.step(1.0/60,{},false)
            a.try_fire(i==0)
        check(inv.mag==0 and h.burst_remaining==0,display+"short burst at end of magazine")
        h.press_alt()
        a.step(.5,{},false)
        check(not h.bursting(),display+"single selected")
    if k in ["ak47","m4a1"]:
        inv.mag=limit
        for i in 120:
            a.step(1.0/60,{},false)
            a.try_fire(true)
        check(limit-int(inv.mag)==1+floori(119.0*float(a.equipment[id].rpm)/3600.0),display+"automatic fire cadence at 60 Hz")
        a.try_fire(false)
        a.step(.5,{},false)
    inv.mag=0
    inv.reserve=0
    check(not a.try_fire(true) and h.action=="Dry",display+"dry trigger")
    a.try_fire(false)
    inv.reserve=limit
    a.step(.5,{},false)
    a.start_reload()
    a.step(.23,{},false)
    check(h.slot_request("melee") and h.action=="Holster",display+"cancel reload")
    a.step(.21,{},false)
    check(a.equipped=="utility" and inv.mag==0 and inv.reserve==limit,display+"holster conserves ammo")
    a.equip(id)
    a.step(1,{},false)

func test_iron_sights() -> void:
    var a:=owner_actor
    var h=a.handling
    for id in a.equipment:
        var item:Dictionary=a.equipment[id]
        if item.slot not in ["primary","secondary"] or item.model=="awp": continue
        a.team=CityRules.DEFENDERS if item.team=="defenders" else CityRules.ATTACKERS
        a.spawn_at(Vector3.ZERO,false)
        a.credits=13000
        if a.equipped!=id: a.buy(id)
        a.step(1,{},false)
        h.tick(.35,{"aim":true},true)
        a.body.advance(.5)
        var marker:Node3D=h.view_pose.get_node("Sight") if h.active() else h.view.get_node("Sight")
        var position:=a.camera.to_local(marker.global_position)
        check(a.equipped==id and h.aim_held and not h.scoped() and is_equal_approx(a.camera.fov,61.0) and Vector2(position.x,position.y).length()<.0001,item.name+" right button aligns iron sights")
        check(not h.silenced() and not h.bursting(),item.name+" aiming does not change mode or suppressor")
        check(a.try_fire(true),item.name+" fires while aiming")
        a.try_fire(false)
        a.step(1,{},false)
        check(is_equal_approx(a.camera.fov,a.base_fov) and not h.aim_held,item.name+" release exits ADS")
    var settings=preload("res://scripts/settings.gd").new()
    var bindings:Dictionary=settings.defaults().bindings
    check(bindings.aim.code==MOUSE_BUTTON_RIGHT and bindings.suppressor.code==KEY_T and bindings.fire_mode.code==KEY_X,"default input bindings for ADS and separate weapon functions")
    bindings.erase("suppressor")
    bindings.erase("fire_mode")
    var previous:Dictionary=settings.defaults()
    previous.bindings=bindings
    var migrated:Dictionary=settings.validated(previous).bindings
    check(migrated.suppressor.code==KEY_T and migrated.fire_mode.code==KEY_X,"existing profiles receive new key bindings")
    previous.bindings.forward={"type":"key","code":KEY_T}
    previous.bindings.reload={"type":"key","code":KEY_X}
    migrated=settings.validated(previous).bindings
    check(migrated.forward.code==KEY_T and migrated.reload.code==KEY_X and migrated.suppressor!=migrated.forward and migrated.fire_mode!=migrated.reload and migrated.suppressor!=migrated.fire_mode,"existing custom bindings retain independent new controls")
