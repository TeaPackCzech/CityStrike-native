extends SceneTree

const Shots := preload("res://weapons/ballistics.gd")
const DT := 1.0/60.0
const START := Vector3(0,0.01,0)
const TARGET := Vector3(0,0.01,-8)
var game := CityGame.new()
var a:CityActor
var b:CityActor
var checks := 0
var failures := 0

func _initialize() -> void:
    run.call_deferred()

func check(ok:bool, title:String) -> void:
    checks += 1
    if not ok: failures += 1
    print("PASS " if ok else "FAIL ",title)

func arm(id:String) -> void:
    var d:Dictionary = game.equipment[id]
    a.team = CityRules.DEFENDERS if d.team=="defenders" else CityRules.ATTACKERS
    b.team = CityRules.ATTACKERS if a.team==CityRules.DEFENDERS else CityRules.DEFENDERS
    a.spawn_at(START,false)
    a.credits = 12000
    a.buy(id)
    a.equip(id)
    a.step(1.0,{},false)
    a.fire_control.rng.seed = 1782
    check(a.equipped==id and not a.handling.busy(),"ready "+d.name)

func run() -> void:
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    if not await game.start_local("training",1,CityRules.ATTACKERS):
        quit(1)
        return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase = CityRules.Phase.COMBAT
    a = game.local_actor()
    b = game.players[-1]
    b.spawn_at(TARGET,false)
    await physics_frame
    await physics_frame
    await motion()
    trigger_modes()
    optics_and_reload()
    await impacts()
    await cover()
    await replication()
    await create_timer(1.5).timeout
    game.hud.quitting = true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(350)
    await process_frame
    print("GUNPLAY ",checks-failures,"/",checks," failures=",failures)
    quit(1 if failures>0 else 0)

func steps(n:int, cmd:Dictionary) -> void:
    for i in n:
        await physics_frame
        a.step(DT,cmd,true)

func motion() -> void:
    arm("assault")
    await steps(30,{})
    var standing := a.current_cone()
    game.hud.update_game(DT)
    var gap:float = game.hud.crosshair.get_child(1).position.x
    await steps(18,{"crouch":true})
    var low := a.current_cone()
    await steps(18,{"move":Vector2.RIGHT,"walk":true})
    var walking := a.current_cone()
    await steps(16,{"move":Vector2.RIGHT})
    var running := a.current_cone()
    game.hud.update_game(DT)
    check(game.hud.crosshair.get_child(1).position.x>gap,"HUD expands from measured spread")
    check(low<standing and standing<walking and walking<running,"actual crouch / stand / walk / run")
    await steps(15,{})
    check(is_equal_approx(standing,a.current_cone()),"stopping restores accuracy")
    await steps(1,{"jump":true})
    var jump := a.current_cone()
    var frames := 0
    while not a.is_on_floor() and frames<80:
        await steps(1,{})
        frames += 1
    var land := a.current_cone()
    print("AK cone tangents crouch/stand/walk/run/jump/land ",[low,standing,walking,running,jump,land])
    check(frames>25 and jump>running and jump>land and land>standing,"air and first landing tick differ")
    await steps(24,{})
    check(is_equal_approx(standing,a.current_cone()),"landing settles")
    var max_offset := 0.0
    for i in 2000:
        var ray := a.aim_direction(standing)
        max_offset = maxf(max_offset,tan(ray.angle_to(Vector3.FORWARD)))
    check(max_offset<=standing+0.00001 and max_offset>standing*0.7,"2000 samples inside circular cone")
    var count := 0
    for tick in 60:
        a.step(DT,{},false)
        if a.try_fire(true):
            if count==0: check(is_equal_approx(a.fire_control.shot_cone,standing),"first round before bloom")
            count += 1
    print("AK rounds / kick radians / next cone ",count," ",a.fire_control.kick," ",a.current_cone())
    check(count==10 and a.current_cone()>standing*1.6,"automatic cadence and accumulated spread")
    check(a.fire_control.kick.y>0.04 and absf(a.fire_control.kick.x)>0.001,"vertical recoil and lateral drift")
    check((-a.camera.global_basis.z).is_equal_approx(a.aim_direction()),"sight and simulated recoil agree")
    a.try_fire(false)
    a.step(0.56,{},false)
    check(a.fire_control.kick==Vector2.ZERO and is_equal_approx(a.current_cone(),standing),"pause resets spray")

func trigger_modes() -> void:
    for id in ["burst","economy_rifle"]:
        arm(id)
        a.handling.tick(DT,{"fire_mode":true},true)
        a.step(.6,{},false)
        check(a.handling.bursting(),id+" dedicated fire mode enables burst")
        var frames := []
        for tick in 48:
            a.step(DT,{},false)
            if a.try_fire(tick==0): frames.append(tick)
        print(id," burst ticks ",frames)
        var expected := [0,3,6] if id=="burst" else [0,5,9]
        check(frames==expected,id+" three rounds on release with sub-tick carry")
        var shots := 0
        for tick in 42:
            a.step(DT,{},false)
            if a.try_fire(true): shots+=1
        check(shots==3,id+" held trigger does not repeat bursts")
        a.try_fire(false)
        a.ammunition[id].mag = 2
        a.try_fire(true)
        for i in 20:
            a.step(DT,{},false)
            a.try_fire(false)
        check(a.ammunition[id].mag==0 and a.handling.burst_remaining==0,id+" partial burst consumes last two")
    arm("economy_rifle")
    a.handling.press_alt()
    a.step(.25,{},false)
    a.try_fire(true)
    a.select_slot("secondary")
    a.step(.8,{},false)
    check(not a.try_fire(false) and a.handling.burst_remaining==0,"switch cancels unfinished burst")
    arm("p_dw")
    var count := 0
    for i in 120:
        a.step(DT,{},false)
        if a.try_fire(true): count+=1
    check(count==1+floori(119.0*game.equipment.p_dw.rpm/3600.0),"P90 cadence independent of viewmodel")
    arm("heavy")
    a.try_fire(true)
    a.step(.26,{},false)
    check(not a.try_fire(true) and a.current_cone()>game.equipment.heavy.spread,"semi-auto needs release and rapid taps spread")

func optics_and_reload() -> void:
    arm("marksman")
    var hip := a.current_cone()
    a.handling.tick(.04,{"aim":true},true)
    var partial := a.current_cone()
    a.handling.tick(.25,{},true)
    var scope := a.current_cone()
    check(hip>partial and partial>scope and scope<.001,"AWP accuracy follows scope transition")
    check(a.try_fire(true) and is_equal_approx(a.fire_control.shot_cone,scope) and a.handling.zoom==0,"AWP uses settled scope before bolt cycle")
    arm("quiet")
    var loud := a.current_cone()
    a.handling.press_alt()
    a.step(2.2,{},false)
    check(a.handling.silenced() and a.current_cone()<loud and Shots.damage_at(game.equipment.quiet,8,true)<Shots.damage_at(game.equipment.quiet,8,false),"USP suppressor changes accuracy and damage")
    for id in ["scatter","auto_scatter"]:
        arm(id)
        var data:Dictionary = a.ammunition[id]
        data.mag = 0
        data.reserve = 4
        a.start_reload()
        a.step(.19,{},false)
        check(not a.try_fire(true),id+" cannot shoot with empty tube")
        a.try_fire(false)
        a.step(.30+game.equipment[id].shell_time-.19+.001,{},false)
        check(data.mag==1 and data.reserve==3 and a.reload_left>0,id+" loads a single shell")
        check(a.try_fire(true) and a.reload_left==0 and data.mag==0 and data.reserve==3,id+" shot interrupts reload")
        var v := a.aim_direction(a.fire_control.shot_cone,true)
        check(not v.is_equal_approx(a.aim_direction(a.fire_control.shot_cone,true)),id+" independent pellet paths")

func ray(y:float, x:float=0.0) -> Dictionary:
    var target := b.global_position+Vector3(x,y,0)
    return Shots.trace(game.get_world_3d().direct_space_state,a,game.equipment[a.equipped],(target-a.eye_position()).normalized())

func impacts() -> void:
    arm("assault")
    b.spawn_at(TARGET,false)
    await physics_frame
    for row in [[1.66,"head"],[1.32,"chest"],[.93,"stomach"],[.46,"legs"]]:
        check(ray(row[0]).get("region","")==row[1],"physical zone "+row[1])
    check(not ray(1.66,.25).has("victim"),"near miss beside head clears movement capsule")
    for i in 15:
        await physics_frame
        b.step(DT,{"crouch":true},true)
    await physics_frame
    check(ray(1.08).get("region","")=="head" and not ray(1.66).has("victim"),"zones follow crouching height")
    b.spawn_at(TARGET,false)
    var ak:Dictionary = game.equipment.assault
    var m4:Dictionary = game.equipment.carbine
    var awp:Dictionary = game.equipment.marksman
    check(Shots.damage_at(ak,50,false)<Shots.damage_at(ak,5,false),"distance attenuation")
    b.armor=100.0
    b.has_helmet=true
    check(not b.take_bullet(Shots.damage_at(m4,8,false),"head",m4.armor_fraction) and b.armor<100,"helmet survives short M4 headshot")
    b.health=100.0
    check(b.take_bullet(Shots.damage_at(ak,8,false),"head",ak.armor_fraction),"AK headshot through helmet")
    b.spawn_at(TARGET,false)
    b.armor=100
    check(b.take_bullet(Shots.damage_at(awp,20,false),"chest",awp.armor_fraction),"AWP armored chest")
    b.spawn_at(TARGET,false)
    b.armor=100
    b.take_bullet(40.0,"legs",.50)
    check(b.health==70 and b.armor==100,"legs bypass armor")
    b.armor=2
    b.take_bullet(40.0,"stomach",.50)
    check(b.health==24 and b.armor==0,"limited armor, stomach multiplier")
    b.spawn_at(TARGET,false)
    b.team=a.team
    await physics_frame
    a.set_look(0,atan2(1.3+TARGET.y-a.eye_position().y,8.0))
    check(a.try_fire(true),"trigger accepted for world shot")
    game.fire_weapon(a)
    check(b.health==100,"friendly fire disabled")
    b.team=CityRules.DEFENDERS
    a.step(.6,{},false)
    a.try_fire(true)
    game.fire_weapon(a)
    check(b.health==65 and b.tag_time>0,"server resolves range, damage and impact slowdown")
    a.spawn_at(START,true)
    check(a.fire_control.kick==Vector2.ZERO and a.fire_control.bloom==0,"respawn clears recoil")

func cover() -> void:
    arm("assault")
    b.spawn_at(TARGET,false)
    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(2.0,3.0,.12)
    shape.shape = box
    wall.add_child(shape)
    wall.position = Vector3(0,1.5,-4)
    wall.set_meta("ballistic_material","wood")
    game.add_child(wall)
    await physics_frame
    var light := ray(1.3)
    wall.set_meta("ballistic_material","metal")
    var hard := ray(1.3)
    check(light.get("layers",0)==1 and hard.get("layers",0)==1 and light.damage>hard.damage and light.damage<36,"cover absorption by thickness and material")
    check(ray(1.66).get("region","")=="head","zone retained after wall")
    wall.rotation.y = 1.08
    await physics_frame
    check(not ray(1.3).has("victim"),"oblique path too long to penetrate")
    wall.rotation.y = 0
    box.size = Vector3(2,3,1)
    await physics_frame
    check(not ray(1.3).has("victim"),"thick wall stops round")
    var mesh := BoxMesh.new()
    mesh.size = Vector3(2,3,.08)
    var hull := mesh.create_trimesh_shape()
    hull.backface_collision = true
    shape.shape = hull
    wall.set_meta("ballistic_material","masonry")
    await physics_frame
    check(ray(1.3).get("layers",0)==1,"double-sided city-style triangle mesh")
    wall.collision_layer = 4
    await physics_frame
    check(not ray(1.3).has("victim"),"terrain blocks penetration")
    wall.queue_free()
    await physics_frame

func replication() -> void:
    for id in ["assault","p_dw"]:
        arm(id)
        a.try_fire(true)
        b.apply_snapshot(a.snapshot())
        check(a.fire_control.kick.is_equal_approx(b.fire_control.kick) and is_equal_approx(a.current_cone(),b.current_cone()),id+" remote recoil and HUD cone")
        var snapshot := a.snapshot()
        snapshot.erase("ammo")
        snapshot.erase("inventory")
        check(var_to_bytes(snapshot).size()<1300,id+" actor packet stays below 1300 B")
