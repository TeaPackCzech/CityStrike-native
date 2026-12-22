extends SceneTree

# Two actual ENet peers. Only the server knows the shot seed and computes
# damage. The client sends a single held trigger, no aim offsets or hit data.
func _initialize() -> void: run.call_deferred()

func run() -> void:
    var host := "--host" in OS.get_cmdline_user_args()
    var game := CityGame.new()
    game.name = "GunplayLAN"
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    if not await game.load_arena("training"):
        quit(1)
        return
    var gate := OS.get_environment("CITYSTRIKE_TEST_GATE")
    if host:
        game.bind_ip = "127.0.0.1"
        await game.host_session("training",1,CityRules.DEFENDERS)
        if not game.active:
            quit(1)
            return
        print("GUNPLAY LAN READY")
        if not gate.is_empty():
            var output := FileAccess.open(gate+".listening",FileAccess.WRITE)
            output.store_line("ready")
            output.close()
    else:
        game.set_physics_process(false)
        var wait_until := Time.get_ticks_msec()+300000
        while not gate.is_empty() and not FileAccess.file_exists(gate+".listening"):
            if Time.get_ticks_msec()>wait_until:
                quit(1)
                return
            await create_timer(.25).timeout
        print("Joining loopback host")
        game.join_session("127.0.0.1")
    var ready := false
    var passed := false
    var end := Time.get_ticks_msec()+180000
    var last := ""
    var seen := false
    var transition := ""
    while Time.get_ticks_msec()<end:
        await physics_frame
        var status := str([game.active,game.players.size(),ready])
        if status!=last:
            print("Connection, roster, trigger ready ",status)
            last = status
        if not game.active or game.players.size()!=2: continue
        var target:CityActor = game.players[1]
        var shooter:CityActor
        for id in game.players:
            if id!=1: shooter = game.players[id]
        if host and not ready:
            game.handle_event(game.rules.start_round(game.now))
            game.rules.phase = CityRules.Phase.COMBAT
            game.rules.deadline = game.now+300
            target.spawn_at(Vector3(0,.01,-8),false)
            shooter.spawn_at(Vector3(0,.01,0),false)
            shooter.fire_control.rng.seed = 1234
            ready = true
            end = Time.get_ticks_msec()+30000
        if not seen and shooter.position.distance_to(Vector3.ZERO)<.2:
            print("In position ",shooter.equipped," ",shooter.handling.action," team ",shooter.team)
            seen = true
        if not host:
            if not shooter.ammunition.has("burst") or shooter.position.distance_to(Vector3.ZERO)>.2: continue
            if not ready and shooter.handling.action=="" and shooter.equipped=="burst" and game.remote_round.get("phase")==CityRules.Phase.COMBAT:
                ready = true
                end = Time.get_ticks_msec()+30000
            game.look_yaw = 0.0
            game.look_pitch = -0.045
            game.send_input.rpc_id(1,{"move":Vector2.ZERO,"yaw":0.0,"pitch":-0.045,"fire":ready})
        if not ready or not shooter.ammunition.has("burst"): continue
        var command:Dictionary = game.remote_commands.get(shooter.actor_id,{}).get("command",{})
        var state := str([target.health,shooter.ammunition.burst.mag,shooter.handling.action,command.get("fire"),shooter.fire_was_down])
        if state!=transition:
            print("Health, magazine, action, host input, trigger ",state," aim ",shooter.pitch," kick ",shooter.fire_control.kick," cone ",shooter.current_cone()," pos ",target.position," time ",game.now)
            transition = state
        if shooter.ammunition.burst.mag==19 and target.health<100 and shooter.fire_control.kick.y>0.0 and shooter.current_cone()>.009:
            print("GUNPLAY LAN ", "HOST" if host else "CLIENT", " hp=",target.health," mag=",shooter.ammunition.burst.mag," kick=",shooter.fire_control.kick," cone=",shooter.current_cone())
            passed = not host or is_equal_approx(target.health,80.0)
            break
    if not passed:
        for actor in game.players.values():
            print("End state ",actor.team," ",actor.health," ",actor.position," ",actor.equipped," ",actor.ammunition," ",actor.handling.action," ",actor.fire_control.kick)
    if passed and host: await create_timer(2.0).timeout
    game.hud.quitting = true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(350)
    await process_frame
    print("GUNPLAY NETWORK pass=",passed)
    quit(0 if passed else 1)
