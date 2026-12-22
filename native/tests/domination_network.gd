extends SceneTree

# Use two real ENet processes. Keep the 18 bot slots stationary to isolate
# host authority, human deployment, flag replication and server cooldowns.
class Session extends CityGame:
    func bot_input(actor:CityActor, _delta:float) -> Dictionary:
        return {"yaw":actor.yaw, "pitch":0.0, "move":Vector2.ZERO}

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    var host := "--host" in OS.get_cmdline_user_args()
    var game := Session.new()
    game.name = "DominationLAN"
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    if not await game.load_arena(map_id):
        quit(1)
        return
    if host:
        game.bind_ip = "127.0.0.1"
        await game.host_session(map_id,10,2,"domination")
        if not game.active:
            quit(1)
            return
        game.request_deployment(-1)
        print("DOMINATION LAN READY")
    else:
        game.join_session("127.0.0.1")
    var end := Time.get_ticks_msec()+180000
    var stage := 0
    var ok := false
    var clock := 0.0
    var saw_capture := false
    var saw_delay := false
    while Time.get_ticks_msec()<end:
        await process_frame
        if not game.active or not game.domination: continue
        var battle:=game.domination
        var s = battle.state
        var remote:CityActor
        for actor:CityActor in game.players.values():
            if actor.actor_id>1: remote = actor
        if not remote or game.players.size()!=20 or game.count_team(2)!=10 or game.count_team(3)!=10: continue
        if remote.team!=3: break
        if stage==0:
            print("PASS 10v10, client takes attacker slot")
            stage=1
            if not host:
                game.request_deployment(0)
                clock=game.now+.5
        if not host and stage==1:
            if remote.alive: break
            if game.now<clock: continue
            print("PASS host rejected neutral flag")
            game.request_deployment(-1)
            stage=2
        if host and stage==1 and remote.alive:
            if remote.position.distance_to(battle.slots[-3][0])>18: break
            print("PASS remote deployed at base")
            remote.position=battle.centers[4]+Vector3.UP*.1
            stage=2
        if stage==2 and s.meters[4]<-.1 and s.meters[4]>-.99:
            saw_capture=true
        if stage==2 and s.owners[4]==3 and battle.flags[4].current==3 and s.score[3]>=1:
            print("PASS owner, moving flag and score ",s.score[3])
            stage=3
            if host and remote.take_hit(2000,false):
                game.on_death(remote,null,"test")
        if stage==3 and not remote.alive and battle.wait_left(remote.actor_id)>1.0:
            saw_delay=true
            if not host: game.request_deployment(4)
            stage=4
        if stage==4:
            if remote.alive and battle.wait_left(remote.actor_id)>0: break
            if not host and not remote.alive and battle.wait_left(remote.actor_id)<=.001:
                game.request_deployment(4)
                stage=5
            if host and remote.alive: stage=5
        if stage==5 and remote.alive and battle.site_at(remote.position)==4:
            ok=saw_capture and saw_delay and remote.deaths==1 and s.score[3]>=6
            print("PASS respawn E at ",remote.position," score ",s.score[3])
            await create_timer(1.0 if host else .6).timeout
            break
    print("DOMINATION LAN ", "HOST" if host else "CLIENT"," ", "PASS" if ok else "FAIL"," stage ",stage)
    game.hud.quitting = true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(160)
    quit(0 if ok else 1)
