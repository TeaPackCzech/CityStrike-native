extends SceneTree

# Two independent Godot processes. Only movement to the site and player input
# are scripted. The real server ticks, use duration, RPCs and HUD must agree.
class TestSession extends CityGame:
    func read_input() -> Dictionary:
        var actor:=local_actor()
        if not actor: return {}
        return {"yaw":actor.yaw,"pitch":actor.pitch,"move":Vector2.ZERO,"aim":false,"use":true}

func _initialize() -> void: run.call_deferred()

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    var host := "--host" in OS.get_cmdline_user_args()
    var game:=TestSession.new()
    game.name="BombNetwork"
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.load_arena(map_id):
        quit(1)
        return
    if host:
        game.bind_ip="127.0.0.1"
        game.config.bomb_time=25.0
        game.config.briefing=3.0
        await game.host_session(map_id,1,CityRules.DEFENDERS)
        if not game.active:
            quit(1)
            return
        print("BOMB LAN READY")
    else:
        game.join_session("127.0.0.1")
    var end:=Time.get_ticks_msec()+180000
    var started := false
    var saw_plant := false
    var saw_defuse := false
    var armed := false
    var passed := false
    while Time.get_ticks_msec()<end:
        await process_frame
        var state:=game.state_for_hud()
        # A peer can leave just after receiving the result, before this
        # process samples its HUD. Still verify the final score in that case.
        if not game.active or (game.players.size()<2 and not saw_plant): continue
        if host and state.phase==CityRules.Phase.BRIEFING and not started:
            var site:Vector3 = game.arena.sites[1]
            for p in game.players.values():
                if p.team==CityRules.ATTACKERS:
                    p.global_position=site
                else:
                    p.has_kit=true
                    p.global_position=game.arena.ground_at(site.x-1.13,site.z)
            started=true
        if not saw_plant and state.phase==CityRules.Phase.COMBAT and state.get("progress",0)>.15 and int(state.operator)>1:
            saw_plant = true
            print("PASS remote attacker planting, actor ",state.operator)
        if not armed and state.phase==CityRules.Phase.PLANTED and state.bomb_site==1 and state.bomb_time==25 and is_instance_valid(game.bomb_node):
            armed=true
            print("PASS site B armed with host timer ",state.remaining)
        if not saw_defuse and state.phase==CityRules.Phase.PLANTED and state.get("progress",0)>.20 and state.operator==1:
            saw_defuse = true
            print("PASS defender progress ",state.progress)
        if state.phase==CityRules.Phase.ROUND_RESULT:
            passed = saw_plant and armed and saw_defuse and state.winner==CityRules.DEFENDERS and state.defenders==1 and not is_instance_valid(game.bomb_node)
            print("BOMB LAN ",("HOST" if host else "CLIENT")," ",("PASS" if passed else "FAIL")," ",state.reason)
            # Keep both peers alive while the other one observes the result.
            await create_timer(1.0 if host else 0.6).timeout
            break
    if not passed:
        push_error("LAN check incomplete: host=%s players=%s phase=%s plant=%s armed=%s defuse=%s" % [host,game.players.size(),game.state_for_hud().phase,saw_plant,armed,saw_defuse])
    game.leave_session()
    game.hud.menu_music.stop()
    game.queue_free()
    await process_frame
    # In fixed-fps tests the audio driver still drains in wall time.
    var drain := Time.get_ticks_msec()+150
    while Time.get_ticks_msec()<drain:
        await process_frame
        OS.delay_msec(4)
    quit(0 if passed else 1)
