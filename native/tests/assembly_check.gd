extends SceneTree

var checks:=0
var failures: Array[String]=[]
var variants: Dictionary={}

func _initialize() -> void: run.call_deferred()

func check(ok:bool,msg:String) -> void:
    checks+=1
    if ok:print("PASS ",msg)
    else:failures.append(msg);push_error("FAIL "+msg)

func check_character(actor:CityActor) -> void:
    var model=actor.body.get("visual")
    if not is_instance_valid(model):
        check(false,"operator model exists for %s" % actor.display_name)
        return
    var skeleton=model.get_node_or_null("Operator/Skeleton3D") as Skeleton3D
    var variant=int(actor.body.get("variant"))
    variants["%d/%d" % [actor.team,variant]]=true
    check(skeleton!=null and skeleton.get_bone_count()>=18,"animated character rig team %d variant %d" % [actor.team,variant])

func run() -> void:
    var game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    for team in [CityRules.DEFENDERS, CityRules.ATTACKERS]:
        for variant in [0,1]:
            game.selected_operator=variant
            check(await game.start_local("policka",2,team),"Polička match starts, team %d model %d" % [team,variant])
            await physics_frame
            await physics_frame
            game.set_physics_process(false)
            var actor:CityActor=game.local_actor()
            check(int(actor.body.get("variant"))==variant,"selected model applied to player")
            for member in game.players.values():check_character(member)
            check(game.arena.navigation.get_point_count()>=400 and game.arena.spawns[2].size()==5 and game.arena.spawns[3].size()==5,"city route and spawn contract")
            var visual=game.arena.get_node("Policka/RenderedCity")
            var batches=game.arena.get_node("Policka/CityInstances")
            check(visual.find_child("ART_mesh_0",true,false)!=null and visual.find_child("ART_mesh_4",true,false)!=null and batches.get_child_count()>180,"full original render geometry and instance groups are present")
            if variant==0:
                actor.credits=12000
                game.hud.toggle_shop()
                var items=["burst","heavy","carbine","marksman"] if team==CityRules.DEFENDERS else ["quiet","assault","marksman"]
                for id in items:
                    actor.credits=12000
                    game.hud.select_category(game.equipment[id].category)
                    game.hud.refresh_shop()
                    if actor.equipped!=id:game.hud.shop_rows[id].button.pressed.emit()
                    check(actor.equipped==id and actor.handling.active(),"shop purchase binds model %s" % game.equipment[id].name)
                    check(actor.mount.get_child_count()>0 and actor.handling.view_player.has_animation("Reload"),"equipped model and reload animation loaded")
                    var original=int(actor.ammunition[id].reserve)
                    var slot=game.equipment[id].slot
                    game.hud.select_category("Munice")
                    game.hud.refresh_shop()
                    if original<int(game.equipment[id].reserve):
                        game.hud.shop_rows[slot+"_ammo"].button.pressed.emit()
                        check(int(actor.ammunition[id].reserve)>original,"ammo bought for equipped %s" % game.equipment[id].name)
                game.hud.close_shop()
                actor.credits=12000
                check(game.server_buy(actor,"primary_ammo_full")=="Doplněna munice" and actor.ammunition[actor.inventory.primary].reserve==game.equipment[actor.inventory.primary].reserve,"full primary ammunition purchase")
                actor.step(1.0,{},false)
                actor.fire_was_down=false
                var previous=int(actor.ammunition[actor.equipped].mag)
                check(actor.try_fire(true) and actor.ammunition[actor.equipped].mag==previous-1,"real map equipped gun fires and consumes ammunition")
                actor.try_fire(false)
                # The last purchased rifle cycles its bolt for the duration of Fire.
                # Verify both the lock and the actual reload after the bolt closes.
                var cycle_seconds:float=actor.handling.duration
                actor.step(cycle_seconds*.5,{},false)
                actor.start_reload()
                check(actor.handling.busy() and actor.reload_left==0.0,"reload locked while the AWP bolt is cycling")
                actor.step(cycle_seconds*.5+1./60.,{},false)
                actor.start_reload()
                check(actor.reload_left>0.0 and actor.handling.action=="Reload","reload starts after the bolt closes")
                actor.step(float(game.equipment[actor.equipped].reload)+.1,{},false)
                check(actor.ammunition[actor.equipped].mag==game.equipment[actor.equipped].magazine,"real map equipped gun reloads")
            var start=actor.global_position
            for i in 45:
                actor.step(1.0/60,{"move":Vector2(0,-1),"yaw":actor.yaw,"pitch":0.0},true)
                await physics_frame
            check(actor.global_position.distance_to(start)>.65 and actor.global_position.y>0,"player walks on detailed city collision")
            game.leave_session()
            game.set_physics_process(true)
            await process_frame
            await process_frame
    check(variants.size()==4,"all four character variants exercised")
    game.hud.menu_music.stop()
    await create_timer(.48).timeout
    print("ASSEMBLY_CHECK ",checks-failures.size(),"/",checks," passed")
    quit(0 if failures.is_empty() else 1)
