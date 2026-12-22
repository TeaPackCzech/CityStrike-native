extends SceneTree

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var host := "--host" in OS.get_cmdline_user_args()
    var large := "--ten" in OS.get_cmdline_user_args()
    var size := 10 if large else 2
    var needed := 2*size-2
    var game := CityGame.new()
    game.name = "BotLAN"
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    if not await game.load_arena("policka"):
        quit(1)
        return
    if host:
        game.bind_ip = "127.0.0.1"
        game.hud.show_setup(true)
        if large: game.config.briefing = 300.0
        game.hud.mode_select.select(0 if large else 2)
        game.hud.mode_select.item_selected.emit(game.hud.mode_select.selected)
        game.hud.team_size.value = size
        game.hud.difficulty.select(0)
        game.hud.host_button.pressed.emit()
        if not game.active or game.bot_difficulty != 0:
            quit(1)
            return
        if game.domination: game.request_deployment(-1)
        print("BOT LAN READY")
    else:
        game.join_session("127.0.0.1")
    var start := {}
    var passed := false
    var released := false
    var deadline := Time.get_ticks_msec()+360000
    while Time.get_ticks_msec() < deadline:
        await physics_frame
        if not game.active or game.players.size() != 2*size or game.count_team(2)!=size or game.count_team(3)!=size: continue
        var bots:Array[CityActor] = []
        for actor:CityActor in game.players.values():
            if actor.bot: bots.append(actor)
        if bots.size() != needed: continue
        if large and host and not released and game.rules.phase==CityRules.Phase.BRIEFING:
            game.rules.deadline = game.now + .3
            released = true
        var moving := 0
        for actor in bots:
            if not actor.alive: continue
            if not start.has(actor.actor_id): start[actor.actor_id] = actor.position
            if actor.position.distance_to(start[actor.actor_id]) > 2.0: moving += 1
        if moving >= 2:
            passed = game.bot_brains.size() == (needed if host else 0)
            if not passed: continue
            break
    print("BOT LAN ","HOST" if host else "CLIENT"," team_size=",size," bots=",needed," tracked=",start.size()," controllers=",game.bot_brains.size()," pass=",passed)
    if host and passed: await create_timer(2.5).timeout
    game.hud.quitting = true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    quit(0 if passed else 1)
