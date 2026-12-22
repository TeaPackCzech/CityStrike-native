extends SceneTree

var game := CityGame.new()
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool, label:String) -> void:
    if not ok: failures += 1
    print("PASS " if ok else "FAIL ",label)

func press(button:Button) -> bool:
    if not button or not button.is_visible_in_tree() or button.disabled:
        push_error("Ovládací prvek nabídky není dostupný: " + (button.text if button else "<chybí>"))
        return false
    button.pressed.emit()
    return true

func roster(spectator:bool) -> bool:
    var bots := 0
    for actor:CityActor in game.players.values():
        if actor.bot: bots += 1
    return game.players.size()==20 and game.count_team(2)==10 and game.count_team(3)==10 and bots==(20 if spectator else 19)

func clear_slots() -> bool:
    var used:Array[Vector3] = []
    var sample:CityActor = game.players.values()[0]
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = sample.capsule
    query.collision_mask = 1|8
    for actor:CityActor in game.players.values():
        var p := actor.position
        for other in used:
            if other.distance_to(p)<0.70: return false
        used.append(p)
        query.transform.origin = p + Vector3.UP*0.91
        if not game.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return false
    return true

func run() -> void:
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    game.config.briefing = 0.15
    for map_index in game.hud.MAP_IDS.size():
        var map:String = game.hud.MAP_IDS[map_index]
        for mode in ["bomb","hostage","domination"]:
            if not CityGame.supports_mode(map,mode): continue
            for watch in [false,true]:
                var hud = game.hud
                hud.show_setup(false)
                var mode_index := ["bomb","hostage","domination"].find(mode)
                var team_index := 2 if watch else 0
                var buttons := [hud.choices[hud.mode_select][0],hud.choices[hud.map_select][map_index],hud.choices[hud.mode_select][mode_index],hud.choices[hud.team_select][team_index]]
                for button:Button in buttons:
                    if not press(button):
                        quit(1)
                        return
                var increase := hud.team_count.get_parent().get_child(-1) as Button
                for i in 10:
                    if hud.team_size.value >= 10: break
                    if not press(increase):
                        quit(1)
                        return
                if hud.team_count.text != "10 na 10" or not press(hud.play_button):
                    quit(1)
                    return
                while game.loading: await process_frame
                var tag := "%s %s %s" % [map,mode,"spectator" if watch else "player"]
                check(game.active and game.arena.map_id==map and game.game_mode==mode and roster(watch) and game.observing==watch,tag+" menu roster")
                if not game.active:
                    quit(1)
                    return
                if game.domination and not watch: game.request_deployment(-1)
                for i in 3: await physics_frame
                check(clear_slots(),tag+" 20 separate clear capsules")
                for i in 45: await physics_frame
                check(game.rules.live() and game.bot_brains.size()==(20 if watch else 19),tag+" bots active")
                if watch:
                    var first := game.view_actor()
                    var event := InputEventKey.new()
                    event.pressed = true
                    event.keycode = KEY_LEFT
                    root.push_input(event,true)
                    var release := event.duplicate() as InputEventKey
                    release.pressed = false
                    root.push_input(release,true)
                    await physics_frame
                    var next := game.view_actor()
                    check(game.local_actor()==null and first!=next and next!=null and game.preview_camera.current and not hud.deployment.visible,tag+" camera switch")
                    if next:
                        if next.take_hit(2000,false):game.on_death(next,null,"test")
                        await physics_frame
                        await physics_frame
                        check(game.view_actor()!=next and game.view_actor().alive,tag+" follows a survivor")
                game.leave_session()
                await process_frame
    game.hud.show_setup(true)
    check(game.hud.team_select.is_item_disabled(2) and game.hud.team_select.selected!=2,"LAN setup resets spectator selection")
    game.hud.quitting = true
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("TEN PER TEAM failures=",failures)
    quit(1 if failures else 0)
