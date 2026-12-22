extends SceneTree

const DT := 1.0 / 60.0

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var game := CityGame.new()
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    var failures := 0
    for map in ["training","policka"]:
        if not await game.start_local(map,1,CityRules.ATTACKERS,"hostage"):
            quit(1)
            return
        game.set_physics_process(false)
        game.handle_event(game.rules.start_round(game.now))
        game.rules.phase = CityRules.Phase.COMBAT
        game.rules.deadline = game.now + float(game.config.combat)
        var bot:CityActor = game.players[-1]
        # Isolate the rescue objective. The opposing human stands at spawn.
        while game.rules.live() and game.now < game.rules.deadline:
            await physics_frame
            game.now += DT
            var command := game.bot_input(bot,DT)
            bot.step(DT,command,true)
            game.update_hostages(DT,{bot.actor_id:command})
        var count := game.rescued_count()
        print("RESCUE ",map," evacuated=",count," time=",snappedf(game.now,.01)," bot=",bot.position)
        for h in game.hostages: print("  follower=",h.node.position," escort=",h.escort)
        if count != 2 or game.rules.winner != CityRules.DEFENDERS: failures += 1
        game.leave_session()
        await process_frame
    game.hud.quitting = true
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("BOT RESCUE failures=",failures)
    quit(1 if failures else 0)
