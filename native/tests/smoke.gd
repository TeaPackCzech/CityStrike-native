extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
    run.call_deferred()

func check(condition:bool, message:String) -> void:
    checks+=1
    if condition:
        print("PASS ",message)
    else:
        failures.append(message)
        push_error("FAIL " + message)

func run() -> void:
    var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    var logic:=CityRules.new(config)
    var teams={CityRules.DEFENDERS:2,CityRules.ATTACKERS:2}
    check(logic.advance(0.0,teams,teams)==CityRules.Event.ROUND_STARTED,"round enters briefing")
    check(logic.advance(float(config.briefing),teams,teams)==CityRules.Event.COMBAT_STARTED,"briefing ends in combat")
    check(logic.can_buy(float(config.briefing)+1.0),"buy window continues after freeze time")
    check(logic.plant(float(config.briefing)+2.0)==CityRules.Event.BOMB_PLANTED,"plant enters bomb timer")
    check(logic.defuse(float(config.briefing)+5.0)==CityRules.Event.ROUND_ENDED and logic.winner==CityRules.DEFENDERS,"defuse wins round")
    logic.reset()
    logic.start_round(0.0)
    logic.advance(float(config.briefing),teams,teams)
    logic.plant(float(config.briefing)+2.0)
    check(logic.advance(logic.deadline,teams,teams)==CityRules.Event.ROUND_ENDED and logic.winner==CityRules.ATTACKERS,"bomb timeout wins for attackers")

    var game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    check(await game.start_local("policka",2,CityRules.DEFENDERS),"Polička native scene and collision initialized")
    await physics_frame
    await physics_frame
    game.set_physics_process(false)
    check(game.arena.navigation.get_point_count()>400,"real street navigation graph")
    check(game.arena.spawns[2].size()==5 and game.arena.spawns[3].size()==5 and game.arena.sites.size()==2,"real city spawn and bombsite contract")
    check(game.players.size()==4,"human and three bots spawned")
    var local:CityActor=game.local_actor()
    check(local.global_position.y>0.0 and local.global_position.y<30.0,"player placed on real city terrain")
    check(game.can_buy(local),"buy zone and briefing authorization")
    local.credits=5000
    check(game.server_buy(local,"compact")=="Zakoupeno","purchase primary weapon")
    check(local.inventory.primary=="compact" and local.credits==5000-int(game.equipment.compact.price),"server debits correct amount and equips gun")
    var before=int(local.ammunition.compact.reserve)
    check(game.server_buy(local,"primary_ammo").begins_with("Zakoupeny") and int(local.ammunition.compact.reserve)>before,"primary magazine ammunition purchase")
    check(game.server_buy(local,"secondary_ammo").begins_with("Zakoupeny"),"secondary ammunition purchase")
    check(game.server_buy(local,"armor")=="Zakoupeno" and local.armor==100,"vest purchase")
    check(game.server_buy(local,"helmet")=="Zakoupeno" and local.has_helmet,"helmet purchase")
    check(game.server_buy(local,"kit")=="Zakoupeno" and local.has_kit,"defuse kit purchase")
    check(game.server_buy(local,"flash")=="Zakoupeno" and game.server_buy(local,"flash")=="Zakoupen další granát","two flash grenades purchased separately")
    check(game.server_buy(local,"flash")=="Již ve výbavě","grenade carry limit enforced")
    var catalog_categories={}
    for spec in game.equipment.values():catalog_categories[spec.category]=true
    check(game.equipment.size()>=30 and catalog_categories.size()>=8,"expanded equipment catalog and ammunition categories")
    check(game.server_buy(local,"assault").contains("druhý tým"),"team-restricted weapon rejected")
    local.global_position+=Vector3(70,0,0)
    check(not game.can_buy(local),"purchase outside spawn zone denied")
    game.leave_session()
    await process_frame
    await process_frame
    check(await game.start_local("training",2,CityRules.ATTACKERS),"original training arena initialized")
    game.rules.start_round(game.now)
    game.handle_event(CityRules.Event.ROUND_STARTED)
    game.rules.phase=CityRules.Phase.COMBAT
    game.rules.deadline=game.now+120
    local=game.local_actor()
    check(game.bomb_carrier==local.actor_id,"bomb assigned to attacking player")
    local.global_position=game.arena.sites[0]+Vector3.UP*0.08
    local.velocity=Vector3.ZERO
    local.equip("bomb")
    game.update_objective(float(config.plant_time)+0.1,{local.actor_id:{"use":true}})
    check(game.rules.phase==CityRules.Phase.PLANTED and game.bomb_site==0,"in-world bomb planted at site A")
    var defender:CityActor=null
    for p in game.players.values():
        if p.team==CityRules.DEFENDERS: defender=p;break
    defender.global_position=game.bomb_pos+Vector3(0.5,0,0)
    defender.has_kit=true
    game.update_objective(float(config.kit_defuse_time)+0.1,{defender.actor_id:{"use":true}})
    check(game.rules.phase==CityRules.Phase.ROUND_RESULT and game.rules.winner==CityRules.DEFENDERS,"in-world kit defuse and win")
    game.rules.start_round(game.now)
    game.handle_event(CityRules.Event.ROUND_STARTED)
    game.rules.phase=CityRules.Phase.COMBAT
    game.rules.deadline=game.now+120
    local.global_position=Vector3(-8,0.08,-20)
    defender.global_position=Vector3(-2,0.08,-20)
    local.equip("burst")
    local.step(0.8,{},false)
    local.set_look(-PI/2,0.0)
    local.equipment.burst.spread=0.0
    local.fire_cooldown=0.0
    local.fire_was_down=false
    await physics_frame
    await physics_frame
    var hp=defender.health
    var selected_weapon=local.equipped
    var initial_mag=int(local.ammunition[selected_weapon].mag)
    var initial_reserve=int(local.ammunition[selected_weapon].reserve)
    check(local.try_fire(true),"fire consumes a loaded round")
    game.fire_weapon(local)
    check(defender.health<hp,"physical hitscan damages opponent")
    check(int(local.ammunition[selected_weapon].mag)==initial_mag-1,"shot consumes magazine ammunition")
    local.start_reload()
    check(local.reload_left>0,"reload starts")
    local.step(2.3,{"yaw":local.yaw,"pitch":0.0,"move":Vector2.ZERO},false)
    check(int(local.ammunition[selected_weapon].mag)==initial_mag and int(local.ammunition[selected_weapon].reserve)==initial_reserve-1,"reload transfers reserve into magazine")
    var old_pos=local.global_position
    for i in range(25):
        await physics_frame
        local.step(1.0/60,{"yaw":0.0,"pitch":0.0,"move":Vector2(0,-1)},true)
    check(local.global_position.distance_to(old_pos)>0.3,"native CharacterBody movement")
    game.smoke_grenade(Vector3(0,0,-12))
    check(not game.clouds.is_empty(),"smoke grenade creates obscuring cloud")
    game.leave_session()
    await process_frame
    await process_frame
    check(await game.start_local("training",2,CityRules.DEFENDERS,"hostage"),"hostage rescue mode initialized")
    game.rules.start_round(game.now)
    game.handle_event(CityRules.Event.ROUND_STARTED)
    game.rules.phase=CityRules.Phase.COMBAT
    game.rules.deadline=game.now+120
    local=game.local_actor()
    check(game.hostages.size()==2,"hostage actors spawned")
    local.global_position=game.hostages[0].node.global_position+Vector3(0.5,0,0)
    game.update_hostages(0.1,{local.actor_id:{"use":true}})
    check(int(game.hostages[0].escort)==local.actor_id,"defender can escort hostage")
    local.global_position=game.rescue_point
    for hostage in game.hostages:
        hostage.escort=local.actor_id
        hostage.node.global_position=game.rescue_point
    game.update_hostages(0.1,{local.actor_id:{"use":true}})
    check(game.rescued_count()==2 and game.rules.winner==CityRules.DEFENDERS,"evacuation completes rescue round")
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    # The headless fixed-FPS simulation advances faster than the real audio
    # thread. Drain it in wall time, as the normal application exit does.
    var drain=Time.get_ticks_msec()+400
    while Time.get_ticks_msec()<drain:
        await process_frame
        OS.delay_msec(4)
    print("CITYSTRIKE_SMOKE ",checks-failures.size(),"/",checks," passed")
    quit(0 if failures.is_empty() else 1)
