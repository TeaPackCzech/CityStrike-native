extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func disconnect_test(game) -> void:
    # Leaving the match starts a new loop of menu_music.wav. Stop it and
    # give the audio thread time to release the stream before the test exits.
    game.leave_session()
    game.hud.menu_music.stop()
    await create_timer(.48).timeout

func run() -> void:
    var host = "--host" in OS.get_cmdline_user_args()
    var game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    var expected = int(game.config.start_credits) - int(game.equipment.heavy.price)
    if host:
        game.bind_ip="127.0.0.1"
        await game.host_session("training",1,CityRules.DEFENDERS)
        print("CITYSTRIKE LAN HOST READY")
        var end=Time.get_ticks_msec()+150000
        while Time.get_ticks_msec()<end:
            await process_frame
            for actor in game.players.values():
                if actor.actor_id>1 and actor.inventory.get("secondary","")=="heavy" and actor.credits==expected:
                    print("PASS authoritative remote purchase, peer=",actor.actor_id," credits=",actor.credits)
                    await create_timer(10.0).timeout
                    await disconnect_test(game)
                    quit(0)
                    return
        push_error("Network host timed out")
        await disconnect_test(game)
        quit(1)
    else:
        game.join_session("127.0.0.1")
        var end=Time.get_ticks_msec()+30000
        var purchased=false
        while Time.get_ticks_msec()<end:
            await process_frame
            var actor=game.local_actor()
            if actor and bool(game.state_for_hud().get("can_buy_local",false)) and not purchased:
                print("PASS client connected and loaded replicated map/round")
                game.purchase("heavy")
                purchased=true
            if actor and purchased and actor.inventory.get("secondary","")=="heavy" and actor.credits==expected:
                print("PASS client sees server-confirmed equipment and balance")
                # Let the replicated draw sound finish before tearing down the audio driver.
                await create_timer(0.85).timeout
                await disconnect_test(game)
                await process_frame
                await process_frame
                quit(0)
                return
        push_error("Network client timed out")
        await disconnect_test(game)
        quit(1)
