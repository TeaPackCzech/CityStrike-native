extends SceneTree
# Original map, HUD and actors from game.gd, without changing user input or stored preferences.
var proof=OS.get_environment("PROOF")
var game
func _initialize():run.call_deferred()
func capture(label):
    game.hud.update_game(.04)
    await process_frame
    await RenderingServer.frame_post_draw
    var im=root.get_texture().get_image()
    var error=im.save_png(proof+"/"+label+".png")
    print("SAVED ",label," ",im.get_size()," ",error)
func run():
    game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    root.position=Vector2i(-4000,0)
    if not await game.start_local("policka",2,CityRules.DEFENDERS):
        quit(1)
        return
    await physics_frame
    await physics_frame
    game.set_physics_process(false)
    var local=game.local_actor()
    var paths=[]
    for a in game.players.values():
        paths.append(a.body.visual.scene_file_path)
        print("SPAWN ",a.actor_id," ",a.team," ",a.body.variant," ",a.body.visual.scene_file_path)
        a.set_process(false)
        a.step(1.0,{},false)
        a.body.advance(.4)
    paths.sort()
    for i in 3:
        if paths[i]==paths[i+1]:push_error("duplicate model");quit(1);return
    local.credits=7000
    var result=game.server_buy(local,"carbine")
    print(result)
    if local.equipped!="carbine":quit(1);return
    local.step(.85,{},false)
    local.body.advance(.5)
    var buddy
    for a in game.players.values():
        if a.team==local.team and a!=local:buddy=a
    var initial=local.global_position
    var forward=local.aim_direction()
    var point=initial+forward*3.1-local.global_basis.x*1.25
    buddy.global_position=game.arena.ground_at(point.x,point.z)
    if absf(initial.y-buddy.global_position.y)>1.1:buddy.global_position=point
    buddy.set_look(local.yaw+PI+.67,-.29)
    buddy.body.reset_pose()
    buddy.body.advance(.17)
    local.set_look(local.yaw,-.09)
    local.body.advance(.2)
    # Allow shadow maps and view uniforms to settle before the first capture.
    for frame in 5:await RenderingServer.frame_post_draw
    print("AMMO ",local.ammunition[local.equipped])
    await capture("game")
    var fired=local.try_fire(true)
    local.step(.033,{},false)
    local.body.advance(.033)
    print("SHOT ",fired)
    await capture("game_fire")
    local.step(.39,{},false)
    local.start_reload()
    local.step(local.reload_left*.286,{},false)
    local.body.advance(.31)
    buddy.crouched=true
    buddy.body.advance(.35)
    print("RELOAD ",local.reload_left)
    await capture("game_reload")
    local.step(3.2,{},false)
    local.handling.tick(.31,{"sight":true},true)
    local.body.advance(.3)
    await capture("game_aim")
    print("CITYSTRIKE ON MAP ",paths.size()," ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_current_rendering_driver_name())
    game.leave_session()
    game.hud.menu_music.stop()
    await create_timer(.48).timeout
    await process_frame
    await process_frame
    quit(0 if fired else 1)

