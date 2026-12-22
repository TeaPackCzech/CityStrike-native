extends SceneTree

var game:CityGame
var failed := false
const DT := 1.0/60

func _initialize() -> void: run.call_deferred()

func result(ok:bool,what:String,actor:CityActor) -> void:
    if not ok: failed=true
    print("PASS " if ok else "FAIL ",what," at ",actor.global_position," time ",snappedf(game.now,.01))

func step_bot(bot:CityActor) -> void:
    game.now+=DT
    var c := game.bot_input(bot,DT)
    bot.step(DT,c,true)
    game.update_objective(DT,{bot.actor_id:c})
    game.handle_event(game.rules.advance(game.now,{2:1,3:1},{2:1,3:1}))

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    game = CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.start_local(map_id,1,CityRules.DEFENDERS):quit(1);return
    game.set_physics_process(false)
    var d := game.local_actor()
    var t:CityActor=game.players[-1]
    var r := game.rules
    for i in 2:
        game.handle_event(r.start_round(game.now))
        game.now = r.deadline
        game.handle_event(r.advance(game.now,{2:1,3:1},{2:1,3:1}))
        # Isolate navigation and interactions from the chance of a lethal hit.
        # Both endpoints are reached by CharacterBody motion from real spawns.
        var start := t.global_position
        for frame in 2200:
            await physics_frame
            step_bot(t)
            if frame==180:
                game.drop_bomb(t)
                t.global_position=start
            if frame==420: result(game.bomb_carrier==t.actor_id,"bot retrieves dropped bomb",t)
            if r.phase!=CityRules.Phase.COMBAT:break
        result(r.phase==CityRules.Phase.PLANTED and game.bomb_site==i,"bot reaches and plants "+"AB"[i],t)
        if r.phase!=CityRules.Phase.PLANTED: continue
        if t.take_hit(2000,false):game.on_death(t,null,"test")
        d.has_kit=i==1
        for frame in 2520:
            await physics_frame
            step_bot(d)
            if r.phase!=CityRules.Phase.PLANTED:break
        result(r.winner==CityRules.DEFENDERS,"bot retake "+"AB"[i],d)
    game.leave_session()
    game.hud.menu_music.stop()
    game.queue_free()
    await process_frame
    # In fixed-fps tests the audio driver still drains in wall time.
    var drain := Time.get_ticks_msec()+150
    while Time.get_ticks_msec()<drain:
        await process_frame
        OS.delay_msec(4)
    print("BOMB_BOTS ","FAIL" if failed else "PASS")
    quit(1 if failed else 0)
