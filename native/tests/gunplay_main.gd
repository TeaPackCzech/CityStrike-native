extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var scene := load("res://scenes/main.tscn") as PackedScene
    var game:CityGame = scene.instantiate()
    root.add_child(game)
    current_scene = game
    await process_frame
    await process_frame
    if game.loading or not game.hud.main_actions.is_visible_in_tree():
        quit(1)
        return
    print("Menu ",game.hud.selected_map())
    if not await game.start_local("training",1,CityRules.ATTACKERS):
        quit(1)
        return
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase = CityRules.Phase.COMBAT
    var shooter := game.local_actor() as CityActor
    var target:CityActor = game.players[-1]
    shooter.spawn_at(Vector3(0,.01,0),false)
    target.spawn_at(Vector3(0,.01,-8),false)
    shooter.fire_control.rng.seed = 1234
    for i in 60:
        await physics_frame
        shooter.step(1.0/60.0,{"pitch":-.045},true)
    if shooter.try_fire(true): game.fire_weapon(shooter)
    print("Actual scene Glock hp=",target.health," mag=",shooter.ammunition.burst.mag," cone=",shooter.current_cone())
    if not is_equal_approx(target.health,80.0) or shooter.ammunition.burst.mag!=19:
        quit(1)
        return
    await create_timer(0.7).timeout
    print("Calling HUD quit_game")
    await game.hud.quit_game()
