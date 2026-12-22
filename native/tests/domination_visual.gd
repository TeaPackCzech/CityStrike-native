extends SceneTree

var game:CityGame
var output := "/Volumes/CityStrikeBuild/domination/visual/"
var problems := []

func _initialize() -> void: run.call_deferred()

func check(ok:bool, what:String) -> void:
    if not ok: problems.append(what)
    print("PASS " if ok else "FAIL ",what)

func capture(label:String) -> void:
    if DisplayServer.get_name()=="headless": return
    for i in 12: await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    check(image.save_png(output+label+".png")==OK,label+" "+str(image.get_size()))

func click(p:Vector2) -> void:
    # Keep a synthetic click together, even when the OS moves the pointer
    # between frames after the game releases mouse capture.
    var motion := InputEventMouseMotion.new()
    motion.position=p
    motion.global_position=p
    root.push_input(motion,true)
    for down in [true,false]:
        var event := InputEventMouseButton.new()
        event.position=p
        event.global_position=p
        event.button_index=MOUSE_BUTTON_LEFT
        event.pressed=down
        root.push_input(event,true)
    await process_frame

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    if not OS.get_cmdline_user_args().is_empty(): output = OS.get_cmdline_user_args()[0].trim_suffix("/")+"/"
    DirAccess.make_dir_recursive_absolute(output)
    game=CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.load_arena(map_id):
        quit(1)
        return
    game.show_preview()
    var ui=game.hud
    ui.show_setup(false)
    if map_id=="litomysl":
        ui.map_select.select(2)
        ui.map_select.item_selected.emit(2)
    ui.mode_select.select(2)
    ui.mode_select.item_selected.emit(2)
    ui.notice(game.arena.map_title)
    check(ui.selected_mode()=="domination" and ui.team_size.value==10 and not ui.fuse_time.visible and ui.map_select.is_item_disabled(1),"menu setup")
    await capture("setup")
    ui.play_button.pressed.emit()
    await physics_frame
    await physics_frame
    if not game.domination:
        quit(1)
        return
    var battle := game.domination
    var actor := game.local_actor()
    var panel=ui.deployment
    check(game.players.size()==20 and game.count_team(2)==10 and game.count_team(3)==10,"20 players")
    check(not actor.alive and panel.visible and actor.deaths==0 and game.rules.phase==CityRules.Phase.WAITING,"first deployment")
    await capture("deployment")
    await click(panel.deploy.get_global_rect().get_center())
    for i in 4: await physics_frame
    check(actor.alive and game.rules.live() and not panel.visible and actor.equipped=="carbine","deploy by button")
    game.set_physics_process(false)
    for team in [2,3]:
        var deployed := 0
        for a:CityActor in game.players.values():
            if a.team!=team or not a.alive: continue
            var base:Vector2 = battle.bases[team]
            if Vector2(a.position.x,a.position.z).distance_to(base)<10: deployed+=1
        check(deployed==10,"base deployed %d" % team)
    var s=battle.state
    for i in 5:
        s.owners[i]=[2,2,0,3,3][i]
        s.meters[i]=[1,1,.51,-1,-1][i]
    s.score[2]=507
    s.score[3]=482
    s.elapsed=223
    if actor.take_hit(2000,false): game.on_death(actor,null,"test")
    ui.update_game(.02)
    check(panel.visible and panel.deploy.disabled and not battle.deploy(actor,0),"respawn delay")
    await click(panel.origin+panel.slot_pos(4))
    check(panel.selected==-1,"cannot select enemy")
    await click(panel.origin+panel.slot_pos(0))
    check(panel.selected==0,"select friendly on map")
    game.now+=6.1
    ui.update_game(.02)
    await capture("respawn")
    s.owners[0]=0
    ui.update_game(.02)
    check(panel.deploy.disabled and not battle.deploy(actor,0),"reject lost flag before confirmation")
    s.owners[0]=2
    ui.update_game(.02)
    await click(panel.deploy.get_global_rect().get_center())
    ui.update_game(.02)
    check(actor.alive and battle.site_at(actor.position)==0 and actor.deaths==1 and not panel.visible,"respawn on A")
    for a:CityActor in game.players.values():
        if a!=actor: battle.bench(a)
    for frame in 64:
        await physics_frame
        actor.step(1.0/60,{},true)
    check(actor.mount.is_visible_in_tree() and actor.handling.action=="","weapon ready after respawn")
    ui.feed.get_parent().hide()
    for i in range(5):
        var center := battle.centers[i]
        var offset:Vector3 = [Vector3(-4,0,4.7),Vector3(-2,0,6.6),Vector3(1.9,0,4.6),Vector3(-5,0,3.8),Vector3(-5,0,5.7)][i]
        if map_id=="kvetnice": offset = [Vector3(-4,0,4.7),Vector3(-2,0,6.6),Vector3(0,0,4.2),Vector3(-4,0,3.8),Vector3(-2,0,3.3)][i]
        actor.position=game.arena.ground_at(center.x+offset.x,center.z+offset.z)
        var dir := center+Vector3.UP*2.7-actor.eye_position()
        actor.set_look(atan2(-dir.x,-dir.z)-.11,atan2(dir.y,Vector2(dir.x,dir.z).length()))
        actor.camera.current=true
        actor.velocity=Vector3.ZERO
        battle.tick(.01)
        ui.update_game(.02)
        check(battle.flags[i].current==s.owners[i] and battle.site_at(actor.position)==i,"flag and HUD "+"ABCDE"[i])
        await capture("flag-"+"ABCDE"[i])
        if map_id=="kvetnice" and i==2:
            var flag = battle.flags[i]
            flag.update_flag(2,1.0)
            check(flag.fabric.position.y+flag.fabric.mesh.size.y*.5<2.82,"raised flag clears pavilion lamp")
            flag.update_flag(s.owners[i],s.meters[i])
        if i==0: await capture("wave")
    s.owners.fill(2)
    s.meters.fill(1)
    s.sweep=7.1
    battle.tick(.01)
    ui.update_game(.02)
    await capture("sweep")
    for i in 180: battle.tick(1.0/60)
    ui.update_game(.02)
    check(game.rules.phase==CityRules.Phase.MATCH_RESULT and game.rules.winner==2,"sweep result")
    await capture("result")
    game.now = game.rules.deadline+.1
    battle.prepare()
    ui.update_game(.02)
    check(panel.visible and not actor.alive and battle.state.score[2]==0 and battle.state.owners.count(0)==5,"new match reset")
    var balanced := true
    for id in range(2,21):
        var team := game.make_room()
        if team==0:
            balanced=false
            break
        game.add_actor(id,team,"Player %d" % id,false,false)
        balanced = balanced and game.count_team(2)==10 and game.count_team(3)==10
        await process_frame
    check(balanced and game.players.size()==20 and game.make_room()==0,"19 human slots replace bots, extra player refused")
    game.on_peer_disconnected(20)
    check(game.count_team(2)==10 and game.count_team(3)==10 and game.players[-20].bot,"disconnected player replaced")
    game.leave_session()
    await process_frame
    check(game.domination==null and game.arena.site_models[0].visible,"clean exit")
    check(await game.start_local(map_id,3,2,"bomb") and game.players.size()==6 and not ui.domination_overlay.visible,"back to Bomb")
    ui.quitting=true
    game.leave_session()
    ui.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("DOMINATION VISUAL ",RenderingServer.get_current_rendering_driver_name()," issues=",problems)
    quit(0 if problems.is_empty() else 1)
