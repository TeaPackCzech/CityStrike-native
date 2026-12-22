extends SceneTree

# The same harness runs against the project's main scene and the exported pack.
const DT := 1.0/60
const HERE := Vector3(0,.01,0)
var game
var a
var b
var failures := 0
var checks := 0
var visual := false

func _initialize() -> void: run.call_deferred()

func check(ok:bool,what:String) -> void:
    checks+=1
    print("PASS " if ok else "FAIL ",what)
    if not ok: failures+=1

func event(code:int,pressed:bool,mouse:bool=false) -> void:
    var e
    if mouse:
        e=InputEventMouseButton.new()
        e.button_index=code
    else:
        e=InputEventKey.new()
        e.physical_keycode=code
        e.keycode=code
    e.pressed=pressed
    Input.parse_input_event(e)
    Input.flush_buffered_events()

func frame(label:String,age:float=5.0) -> void:
    if not visual:return
    a.body.motion.shot_age=age
    a.body.advance(0.0)
    game.hud.update_game(DT)
    await RenderingServer.frame_post_draw
    var folder:String = OS.get_environment("CITYSTRIKE_SETTINGS_DIR").path_join("../../../qa/knife-029").simplify_path()
    check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,"Metal capture "+label)

func slot(key:String) -> void:
    a.step(DT,{"slot":key},true)
    a.step(1.0,{},false)
    a.body.advance(.5)

func strike(stab:bool) -> bool:
    if not a.try_fire(not stab,stab): return false
    game.fire_weapon(a)
    print("contact ",a.eye_position()," direction ",a.aim_direction(0,true)," target ",b.eye_position()," hp ",b.health)
    return true

func target(distance:float, angle:float=PI) -> void:
    a.position=HERE
    a.velocity=Vector3.ZERO
    b.spawn_at(HERE+Vector3.FORWARD*distance,false,angle)
    a.step(1.2,{},false)
    a.set_look(0,0)
    await physics_frame
    await physics_frame

func check_remote(mode:String) -> void:
    var remote = load("res://scripts/actor.gd").new()
    remote.config=game.config
    remote.equipment=game.equipment
    game.add_child(remote)
    var state:Dictionary=a.snapshot()
    state.erase("inventory")
    state.erase("ammo")
    var packet := var_to_bytes(state)
    var received:Dictionary=bytes_to_var(packet)
    received.inventory=remote.inventory
    received.ammo=remote.ammunition
    remote.apply_snapshot(received)
    remote.body.advance(0.0)
    check(remote.equipped=="utility" and remote.body.shot_model==mode and remote.body.motion.stab==(mode=="stab") and remote.third_mount.visible and packet.size()<1300,"remote "+mode+" pose and world model, packet bytes="+str(packet.size()))
    remote.free()

func run() -> void:
    visual=DisplayServer.get_name()!="headless"
    game=load("res://scenes/main.tscn").instantiate()
    game.skip_preview=true
    root.add_child(game)
    current_scene=game
    game.set_physics_process(false)
    await process_frame
    print("CityStrike ",ProjectSettings.get_setting("application/config/version")," ",DisplayServer.get_name())
    if not await game.start_local("training",1,2):
        quit(1)
        return
    game.handle_event(game.rules.start_round(game.now))
    a=game.local_actor()
    b=game.players[-1]
    b.bot=false
    a.set_process(false)
    a.spawn_at(HERE,false)
    game.look_yaw=0.0
    game.look_pitch=0.0
    await physics_frame
    await physics_frame
    a.step(1.0,{},false)
    game.hud.notice_label.get_parent().hide()
    game.hud.notice_left=0
    check(a.inventory.melee=="utility" and b.inventory.melee=="utility","both teams spawn with a knife")
    check(InputMap.action_get_events("melee")[0].physical_keycode==KEY_3 and InputMap.action_get_events("last_weapon")[0].physical_keycode==KEY_Q,"3 and Q physical bindings")
    check(InputMap.action_get_events("fire")[0].button_index==1 and InputMap.action_get_events("aim")[0].button_index==2,"mouse buttons")
    var old:Dictionary=game.settings.defaults()
    old.bindings.erase("last_weapon")
    old.bindings.inspect.code=KEY_Q
    var migrated:Dictionary=game.settings.validated(old).bindings
    check(migrated.inspect.code==KEY_Q and migrated.last_weapon.code!=KEY_Q,"old custom Q preserved without duplicate bindings")
    slot("last_weapon")
    check(a.equipped=="quiet","no history leaves spawn pistol equipped")
    if visual:
        print("Input capture ",Input.mouse_mode)
        await process_frame
        event(KEY_3,true)
        await physics_frame
        game._physics_process(DT)
        event(KEY_3,false)
        check(a.equipped=="utility","physical 3 during briefing, non-carrier")
        await process_frame
        event(KEY_Q,true)
        await physics_frame
        game._physics_process(DT)
        check(a.equipped=="quiet","physical Q returns to pistol")
        await physics_frame
        game._physics_process(DT)
        event(KEY_Q,false)
        check(a.equipped=="quiet","held Q does not oscillate")
        await process_frame
        event(KEY_Q,true)
        await physics_frame
        game._physics_process(DT)
        event(KEY_Q,false)
        check(a.equipped=="utility","second Q returns to knife")
        await physics_frame
    game.rules.phase=game.rules.Phase.COMBAT
    game.rules.deadline=game.now+120
    if visual:
        await target(6)
        game.look_yaw=0.0
        game.look_pitch=0.0
        for transition in [[KEY_Q,"quiet"],[KEY_3,"utility"],[KEY_Q,"quiet"],[KEY_Q,"utility"]]:
            var key:int=transition[0]
            await process_frame
            event(key,true)
            await physics_frame
            game._physics_process(DT)
            event(key,false)
            if key==KEY_3:
                check(a.handling.action=="Holster","3 holsters active firearm during combat")
                for i in 12:
                    await physics_frame
                    game._physics_process(DT)
            check(a.equipped==transition[1],"combat key %s -> %s" % [OS.get_keycode_string(key),a.equipped])
    slot("melee")
    check(a.equipped=="utility" and a.model_kind=="blade","slot 3 draws blade")
    game.drop_equipped(a)
    a.start_reload()
    check(a.equipped=="utility" and a.reload_left==0 and game.pickup_nodes.is_empty(),"no drop or reload")
    await target(6)
    game.hud.update_game(DT)
    check(game.hud.knife_controls.visible and not game.hud.ammo_text.is_visible_in_tree(),"knife HUD replaces ammo")
    await frame("knife")
    if visual:
        for mouse in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
            await target(1.0)
            await process_frame
            event(mouse,true,true)
            await physics_frame
            print("Mouse ",mouse," at ",a.position," target ",b.position)
            game._physics_process(DT)
            event(mouse,false,true)
            check(b.health==(80 if mouse==1 else 35) and a.handling.aim==0,"mouse button %d through live input and physics, HP %s" % [mouse,b.health])
            await physics_frame
            game._physics_process(DT)
    await target(1.0)
    check(strike(false) and b.health==80 and a.body.shot_model=="slash","first slash 20")
    check_remote("slash")
    await frame("slash",.157)
    check(not strike(true),"no double attack on alternate click")
    a.step(.499,{},false)
    check(not strike(false),"slash cooldown")
    a.step(.001,{},false)
    check(strike(false) and b.health==65,"held slash repeats after 0.5 s for 15")
    await target(1.0)
    check(strike(true) and b.health==35 and a.body.shot_model=="stab","stab 65")
    check_remote("stab")
    await frame("stab",.21)
    a.step(.99,{},false)
    check(not strike(true),"stab cooldown")
    a.step(.01,{},false)
    check(strike(true) and not b.alive,"second held stab after 1 s")
    check(a.ammunition.utility.mag==-1 and a.fire_control.kick==Vector2.ZERO and a.camera.fov==a.base_fov,"no ammo, recoil or ADS")
    await target(1.0)
    b.armor=100
    check(strike(true) and b.health==45,"armored stab 55")
    await target(1.0,0)
    b.armor=100
    var kills:int=a.kills
    check(strike(true) and not b.alive and a.kills==kills+1 and "Nůž" in game.hud.feed.text,"backstab, score and feed")
    await target(1.43)
    check(strike(true) and b.health==100,"stab out of reach")
    a.step(1.0,{},false)
    check(strike(false) and b.health==80,"slash reaches further")
    await target(2)
    check(strike(false) and b.health==100,"distant slash misses")
    await target(1)
    var wall:=StaticBody3D.new()
    var shape:=CollisionShape3D.new()
    shape.shape=BoxShape3D.new()
    shape.shape.size=Vector3(2,3,.04)
    wall.add_child(shape)
    wall.position=Vector3(0,1.5,-.5)
    game.add_child(wall)
    await physics_frame
    check(strike(true) and b.health==100,"wall blocks attack")
    wall.queue_free()
    await target(1)
    b.team=a.team
    check(strike(false) and b.health==100,"teammate protected")
    b.team=3
    await target(6)
    a.credits=12000
    a.buy("carbine")
    slot("secondary")
    slot("melee")
    slot("melee")
    slot("smoke")
    slot("last_weapon")
    check(a.equipped=="quiet","last weapon skips same and missing slots")
    game.hud.update_game(DT)
    check(not game.hud.knife_controls.visible and game.hud.ammo_text.is_visible_in_tree(),"ammo HUD restored")
    a.ammunition.quiet.mag-=1
    a.start_reload()
    check(a.reload_left>0,"reload started")
    slot("last_weapon")
    check(a.equipped=="utility" and a.reload_left==0 and a.ammunition.quiet.mag==11,"Q interrupts reload and returns to knife")
    slot("primary")
    slot("last_weapon")
    check(a.equipped=="utility","Q rifle to knife")
    slot("last_weapon")
    check(a.equipped=="carbine","Q knife to rifle")
    game.drop_equipped(a)
    slot("last_weapon")
    check(a.equipped=="utility" and not a.inventory.has("primary"),"Q skips dropped rifle")
    a.spawn_at(HERE,false)
    slot("last_weapon")
    check(a.equipped=="quiet","fresh life clears weapon history")
    a.step(.3,{"aim":true},true)
    check(a.handling.aim_held and a.handling.aim>0.9 and not a.try_fire(false,true),"right mouse still aims firearm")
    await create_timer(.5).timeout
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(300)
    await process_frame
    print("KNIFE ",checks-failures,"/",checks," failures=",failures)
    quit(1 if failures else 0)
