extends SceneTree

var game: CityGame
var failures: Array[String] = []
var checks := 0
const ATK := CityRules.ATTACKERS
const DEF := CityRules.DEFENDERS
const BOTH := {DEF:2,ATK:2}
const PHASE := CityRules.Phase

func _initialize() -> void:
    run.call_deferred()

func check(ok:bool, description:String) -> void:
    checks+=1
    if ok: print("PASS ",description)
    else:
        failures.append(description)
        push_error(description)

func combat() -> void:
    game.handle_event(game.rules.start_round(game.now))
    game.now = game.rules.deadline
    game.handle_event(game.rules.advance(game.now,BOTH,BOTH))

func hold(p:CityActor,seconds:float,action:Dictionary={"use":true}) -> void:
    game.now += seconds
    game.update_objective(seconds,{p.actor_id:action})

func run() -> void:
    var map_id := "kvetnice" if "--kvetnice" in OS.get_cmdline_user_args() else ("litomysl" if "--litomysl" in OS.get_cmdline_user_args() else "policka")
    game = CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    var hud=game.hud
    hud.show_setup(false)
    if map_id=="litomysl":
        hud.map_select.select(2)
        hud.map_select.item_selected.emit(2)
    hud.team_select.select(1)
    hud.team_size.value=2
    hud.fuse_time.value=35
    hud.play_button.pressed.emit()
    while game.loading: await process_frame
    await physics_frame
    await physics_frame
    game.set_physics_process(false)
    var r := game.rules
    var a := game.arena
    var t := game.local_actor()
    var mates:Array = game.players.values().filter(func(p):return p.team==ATK and p!=t)
    var defenders:Array = game.players.values().filter(func(p):return p.team==DEF)
    var buddy:CityActor = mates[0]
    var d:CityActor = defenders[0]
    var other:CityActor = defenders[1]
    check(game.active and game.game_mode=="bomb" and a.map_id==map_id and a.sites.size()==2 and a.site_models.size()==2,"menu starts Bomb on "+map_id+" with A and B")
    check(r.phase==PHASE.BRIEFING and t.inventory.has("bomb") and game.bomb_carrier==t.actor_id and not buddy.inventory.has("bomb"),"single human attacker receives device")
    check(game.server_buy(t,"kit").contains("druhý tým") and t.buy("bomb").contains("není na prodej"),"kit and bomb restrictions")
    hold(t,3.2)
    check(r.phase==PHASE.BRIEFING and game.objective_progress==0,"cannot plant in freeze time")
    game.now = r.deadline
    game.handle_event(r.advance(game.now,BOTH,BOTH))
    t.equip("bomb")
    hold(t,3.5,{"fire":true})
    check(r.phase==PHASE.COMBAT and game.objective_operator==0,"cannot plant outside the sites")
    game.drop_equipped(t)
    game.update_objective(.01,{})
    check(game.bomb_dropped and game.bomb_carrier==0 and is_instance_valid(game.bomb_node) and not t.inventory.has("bomb"),"drop does not auto-return to owner")
    d.global_position=game.bomb_pos
    hold(d,1.0)
    check(game.bomb_dropped,"defender cannot take dropped device")
    buddy.global_position=game.bomb_pos
    game.update_objective(.01,{})
    check(game.bomb_carrier==buddy.actor_id and not is_instance_valid(game.bomb_node),"teammate recovers dropped device")
    buddy.global_position=a.sites[0]
    hold(buddy,1.2)
    if buddy.take_hit(2000,false):game.on_death(buddy,null,"test")
    check(game.bomb_dropped and game.objective_operator==0 and game.objective_progress==0,"death interrupts and drops device")
    t.global_position=game.bomb_pos
    game.update_objective(.01,{})
    check(game.bomb_carrier==t.actor_id,"human retrieves device")
    hold(t,1.2)
    check(game.objective_progress>.39 and t.equipped=="bomb","use selects the device and starts plant")
    hold(t,.1,{})
    check(game.objective_operator==0 and game.objective_progress==0,"release clears progress")
    hold(t,.4)
    hold(t,.1,{"use":true,"move":Vector2.UP})
    check(game.objective_progress==0,"movement interrupts plant")
    t.global_position+=Vector3.UP*1.1
    hold(t,3.1)
    check(r.phase==PHASE.COMBAT and game.objective_progress==0,"airborne plant rejected")
    t.global_position=a.sites[0]
    var credit := t.credits
    hold(t,2.95,{"fire":true})
    hud.update_game(.01)
    check(r.phase==PHASE.COMBAT and hud.objective_bar.visible and hud.objective_bar.value>.95,"slot 5 and primary trigger show elapsed progress")
    hold(t,.05,{"fire":true})
    check(r.phase==PHASE.PLANTED and game.bomb_site==0 and t.credits==credit+game.config.objective_credits and game.bomb_carrier==0 and not t.inventory.has("bomb"),"site A arms after 3s, gives credit once and removes item")
    check(is_equal_approx(r.deadline-game.now,35.0) and not game.can_buy(t),"custom menu timer and buy lock")
    check(r.advance(game.now,BOTH,{DEF:2,ATK:0})==CityRules.Event.NONE and r.advance(game.now,{DEF:2,ATK:0},{DEF:2,ATK:0})==CityRules.Event.NONE,"bomb live after all attackers die or leave")
    hold(t,1)
    hold(d,1)
    check(game.objective_progress==0,"attacker and distant defender cannot defuse")
    d.global_position=game.bomb_pos+Vector3.RIGHT*.7
    d.has_kit=false
    var wall:=StaticBody3D.new()
    var collision:=CollisionShape3D.new()
    collision.shape=BoxShape3D.new()
    collision.shape.size=Vector3(.1,2.4,2)
    wall.add_child(collision)
    game.add_child(wall)
    wall.global_position=game.bomb_pos+Vector3(.35,.8,0)
    await physics_frame
    await physics_frame
    hold(d,.5)
    check(game.objective_operator==0,"cannot defuse through solid cover")
    wall.queue_free()
    await process_frame
    await physics_frame
    other.has_kit=true
    other.global_position=game.bomb_pos-Vector3.RIGHT*.8
    hold(d,4)
    game.update_objective(.1,{d.actor_id:{"use":true},other.actor_id:{"use":true}})
    check(game.objective_operator==d.actor_id and game.objective_progress<.42,"second defender cannot steal or accelerate an active defuse")
    hold(other,.1)
    check(game.objective_operator==other.actor_id and game.objective_progress<.03,"new operator starts from zero")
    if other.take_hit(2000,false):game.on_death(other,null,"test")
    check(game.objective_operator==0 and game.kit_nodes.size()==1,"defuser death cancels work and drops kit")
    d.global_position=other.global_position
    game.update_objective(.1,{})
    check(d.has_kit and game.kit_nodes.is_empty(),"another defender can collect the kit")
    hold(d,4.9)
    check(r.phase==PHASE.PLANTED,"kit not complete too early")
    hold(d,.10)
    check(r.phase==PHASE.ROUND_RESULT and r.defender_wins==1 and not r.detonated and not is_instance_valid(game.bomb_node),"5s kit defuse wins, device cleared")
    game.now=r.deadline
    game.handle_event(r.advance(game.now,BOTH,BOTH))
    check(r.round_number==2 and t.inventory.has("bomb") and game.bomb_site==-1 and game.objective_progress==0 and buddy.alive and other.alive,"next round respawns and resets objective")
    game.now=r.deadline
    game.handle_event(r.advance(game.now,BOTH,BOTH))
    t.global_position=a.sites[1]
    hold(t,3)
    check(r.phase==PHASE.PLANTED and game.bomb_site==1,"site B arms with use")
    d.global_position=game.bomb_pos+Vector3.RIGHT*.8
    d.has_kit=false
    hold(d,4)
    d.global_position+=Vector3.RIGHT*4
    hold(d,.1)
    check(game.objective_operator==0,"leaving reach resets defuse")
    d.global_position=game.bomb_pos+Vector3.RIGHT*.8
    hold(d,9.9)
    check(game.objective_progress>.98 and r.phase==PHASE.PLANTED,"full defuse takes twice as long")
    hold(d,.1)
    check(r.defender_wins==2 and r.phase==PHASE.ROUND_RESULT,"10s unassisted defuse")
    combat()
    t.global_position=a.sites[1]
    hold(t,3)
    d.has_kit=true
    d.global_position=game.bomb_pos+Vector3.RIGHT*.8
    d.armor=100
    game.now=r.deadline-5
    credit=d.credits
    hold(d,4.9)
    game.now=r.deadline
    game.update_objective(.1,{d.actor_id:{"use":true}})
    check(d.credits==credit and r.phase==PHASE.PLANTED,"a tie with the fuse cannot give a defuse or reward")
    game.handle_event(r.advance(game.now,BOTH,BOTH))
    check(r.detonated and r.winner==ATK and not d.alive and other.alive and not is_instance_valid(game.bomb_node),"expiry explodes, lethal nearby through armor and safe at distance")
    check(r.advance(game.now+.1,BOTH,BOTH)==CityRules.Event.NONE and r.attacker_wins==1,"explosion scored once")
    combat()
    game.now=r.deadline
    game.handle_event(r.advance(game.now,BOTH,BOTH))
    check(r.winner==DEF and not r.detonated,"unplanted timeout awards defenders")
    combat()
    game.handle_event(r.advance(game.now,BOTH,{ATK:0,DEF:1}))
    check(r.winner==DEF,"attackers wiped before plant")
    combat()
    t.global_position=a.sites[0]
    hold(t,3)
    game.handle_event(r.advance(game.now,BOTH,{ATK:1,DEF:0}))
    check(r.winner==ATK and not r.detonated,"last defender eliminated after plant")
    r.defender_wins=int(game.config.rounds_to_win)-1
    combat()
    game.handle_event(r.advance(game.now,BOTH,{ATK:0,DEF:2}))
    check(r.phase==PHASE.MATCH_RESULT and r.defender_wins==game.config.rounds_to_win,"match closes at required score")
    game.now=r.deadline
    game.handle_event(r.advance(game.now,BOTH,BOTH))
    check(game.bomb_carrier==0 and r.defender_wins==0 and r.attacker_wins==0 and game.bomb_site==-1,"match reset clears bomb and scores")
    check(game.bomb_feedback.tick.get_length()>.05 and game.bomb_feedback.armed.get_length()>.30 and game.bomb_feedback.safe.get_length()>.40,"device sound streams are populated")
    game.leave_session()
    game.hud.menu_music.stop()
    game.queue_free()
    await process_frame
    # In fixed-fps tests the audio driver still drains in wall time.
    var drain := Time.get_ticks_msec()+150
    while Time.get_ticks_msec()<drain:
        await process_frame
        OS.delay_msec(4)
    print( "BOMB_"+map_id.to_upper()+" ",checks-failures.size(),"/",checks," passed")
    quit(0 if failures.is_empty() else 1)
