extends SceneTree

# Twenty actors driven by the normal server, movement, gunplay and bot AI.
class AutoGame extends CityGame:
    func read_input() -> Dictionary:
        var actor := local_actor()
        if actor and actor.alive and rules.live():
            var input := bot_input(actor,1.0/60)
            input.aim = false
            return input
        return super.read_input()

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    var game := AutoGame.new()
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    Engine.max_fps = 0
    if not await game.start_local(map_id,10,2,"domination"):
        quit(1)
        return
    var battle := game.domination
    var actor := game.local_actor()
    game.request_deployment(-1)
    await physics_frame
    await physics_frame
    actor.bot = true
    var args := Array(OS.get_cmdline_user_args())
    args.erase("--litomysl")
    args.erase("--kvetnice")
    var opening_only := args.has("--opening")
    args.erase("--opening")
    seed(int(args[0]) if not args.is_empty() else 912)
    var s = battle.state
    var changes := [0,0,0,0,0]
    var last = s.owners.duplicate()
    var checkpoint := 0
    var limit := 180.0 if opening_only else 1050.0
    while s.elapsed < limit and game.now < limit+5.0 and not s.winner:
        await physics_frame
        for i in 5:
            if last[i]!=s.owners[i]:
                last[i]=s.owners[i]
                changes[i]+=1
        if s.elapsed>=checkpoint:
            var deaths := 0
            for a:CityActor in game.players.values(): deaths+=a.deaths
            print("time ",checkpoint," score ",s.score.slice(2)," owners ",s.owners," changes ",changes," deaths ",deaths)
            if checkpoint==60 or checkpoint==180:
                for a:CityActor in game.players.values():
                    print(a.actor_id," team ",a.team," ",a.position," goal ",battle.assignments.get(a.actor_id,-1)," alive ",a.alive)
            checkpoint+=30
    print("MATCH 10v10 sec=",snappedf(s.elapsed,.01)," winner=",s.winner," score=",s.score.slice(2)," reason=",s.reason," changes=",changes)
    var ok:bool = game.players.size()==20 and (opening_only or s.winner!=0) and changes.min()>0
    if opening_only: print("OPENING 10v10 ",map_id," flags=",changes," failures=",0 if ok else 1)
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(160)
    quit(0 if ok else 1)
