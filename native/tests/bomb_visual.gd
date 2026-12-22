extends SceneTree

var game: CityGame
var failed := false
var out := "/Volumes/CityStrikeBuild/bomb-work/"
var t:CityActor
var d:CityActor

func _initialize() -> void: run.call_deferred()

func capture(label:String) -> void:
    game.hud.notice_left=.001
    game.hud.update_game(.02)
    for i in 16: await process_frame
    await RenderingServer.frame_post_draw
    var image:=root.get_texture().get_image()
    var error := image.save_png(out+label+".png")
    print("CAPTURE ",label," ",image.get_size()," ",error_string(error)," ",game.hud.bomb_prompt.text)
    if error!=OK: failed=true

func look(p:CityActor, target:Vector3) -> void:
    var direction := target-p.eye_position()
    p.set_look(atan2(-direction.x,-direction.z),atan2(direction.y,Vector2(direction.x,direction.z).length()))
    game.look_yaw=p.yaw
    game.look_pitch=p.pitch

func run() -> void:
    var args=OS.get_cmdline_user_args()
    var map_id := "kvetnice" if "--kvetnice" in args else ("litomysl" if "--litomysl" in args else "policka")
    if not args.is_empty(): out=args[0].trim_suffix("/")+"/"
    if DirAccess.make_dir_recursive_absolute(out)!=OK:
        push_error("Could not prepare screenshot directory")
        quit(1)
        return
    game=CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.load_arena(map_id):quit(1);return
    game.show_preview()
    game.hud.show_setup(false)
    if map_id=="litomysl":
        game.hud.map_select.select(2)
        game.hud.map_select.item_selected.emit(2)
    game.hud.team_select.select(1)
    game.hud.refresh_operator_selection()
    game.hud.notice(game.arena.map_title)
    await capture("setup")
    if not await game.start_local(map_id,1,CityRules.ATTACKERS):quit(1);return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.now = game.rules.deadline
    game.handle_event(game.rules.advance(game.now,{2:1,3:1},{2:1,3:1}))
    t=game.local_actor()
    d=game.players[-1]
    d.bot=false
    var a:=game.arena
    t.step(.8,{},false)
    await capture("approach")
    var point:Vector3=a.sites[0]
    t.global_position=a.ground_at(point.x+5.0,point.z-7.5)
    if map_id=="litomysl": t.global_position=a.ground_at(point.x+7.5,point.z+4.0)
    if map_id=="kvetnice": t.global_position=a.ground_at(point.x+9.0,point.z)
    look(t,point+Vector3.UP*.43)
    await capture("plant-a")
    t.global_position=a.ground_at(point.x+1.0,point.z-2.0)
    look(t,point+Vector3.UP*.9)
    Input.action_press("bomb")
    await physics_frame
    game._physics_process(1.0/60)
    Input.action_release("bomb")
    for frame in 19:
        await physics_frame
        game._physics_process(1.0/60)
    await capture("ready")
    Input.action_press("fire")
    for frame in 100:
        await physics_frame
        game._physics_process(1.0/60)
    if game.objective_progress < .54 or t.equipped!="bomb":
        failed=true
        push_error("Physical input did not start plant")
    await capture("planting")
    for frame in 110:
        await physics_frame
        game._physics_process(1.0/60)
    Input.action_release("fire")
    if game.rules.phase!=CityRules.Phase.PLANTED or t.ammunition.burst.mag!=game.equipment.burst.magazine:
        failed=true
        push_error("Trigger hold or post-plant safety failed")
    var bomb:=game.bomb_pos
    t.global_position=a.ground_at(point.x,point.z-13.0)
    game.local_id=d.actor_id
    t.set_local_view(false)
    d.set_local_view(true)
    d.has_kit=true
    d.global_position=a.ground_at(bomb.x-2.2,bomb.z-2.6)
    look(d,bomb+Vector3.UP*.6)
    await capture("armed")
    d.global_position=a.ground_at(bomb.x-.8,bomb.z-.9)
    look(d,bomb)
    Input.action_press("use")
    for frame in 175:
        await physics_frame
        game._physics_process(1.0/60)
    if game.objective_operator!=d.actor_id:
        failed=true
        push_error("Physical use did not start defuse")
    await capture("defusing")
    for frame in 130:
        await physics_frame
        game._physics_process(1.0/60)
    Input.action_release("use")
    if game.rules.winner!=CityRules.DEFENDERS:
        failed=true
        push_error("Physical use did not complete defuse")
    await capture("result")
    game.handle_event(game.rules.start_round(game.now))
    game.now=game.rules.deadline
    game.handle_event(game.rules.advance(game.now,{2:1,3:1},{2:1,3:1}))
    point=a.sites[1]
    d.step(.8,{},false)
    d.global_position=a.ground_at(point.x-7,point.z+4.5)
    if map_id=="litomysl": d.global_position=a.ground_at(point.x-8.0,point.z+1.5)
    if map_id=="kvetnice": d.global_position=a.ground_at(point.x-8.5,point.z+1)
    look(d,point+Vector3.UP*.4)
    await capture("plant-b")
    t.global_position=point
    t.velocity=Vector3.ZERO
    game.update_objective(3.0,{t.actor_id:{"use":true}})
    game.now=game.rules.deadline
    d.global_position=a.ground_at(point.x+5,point.z+16.5)
    look(d,point+Vector3.UP*1.6)
    game.handle_event(game.rules.advance(game.now,{2:1,3:1},{2:1,3:1}))
    if not game.rules.detonated or game.rules.winner!=CityRules.ATTACKERS:failed=true
    await capture("explosion")
    for frame in 105: await process_frame
    print("BOMB_VISUAL ","FAIL" if failed else "PASS"," ",RenderingServer.get_current_rendering_driver_name())
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    # In fixed-fps tests the audio driver still drains in wall time.
    var drain := Time.get_ticks_msec()+150
    while Time.get_ticks_msec()<drain:
        await process_frame
        OS.delay_msec(4)
    quit(1 if failed else 0)
