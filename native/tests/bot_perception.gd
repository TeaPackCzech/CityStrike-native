extends SceneTree

const DT := 1.0 / 60.0
var game := CityGame.new()
var observer:CityActor
var opponent:CityActor
var mate:CityActor
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool, title:String) -> void:
    if not ok: failures += 1
    print("PASS " if ok else "FAIL ",title)

# Hold the actors on their marks to test decisions independently of pathing.
func observe(frames:int, follow_look:bool = true) -> int:
    var pulls := 0
    for frame in frames:
        await physics_frame
        game.now += DT
        var command := game.bot_input(observer,DT)
        if follow_look: observer.set_look(command.get("yaw",observer.yaw),command.get("pitch",0))
        if command.get("fire",false): pulls += 1
        observer.fire_was_down = command.get("fire",false)
    return pulls

func run() -> void:
    game.skip_preview = true
    root.add_child(game)
    await process_frame
    if not await game.load_arena("training"):
        quit(1)
        return
    var hud = game.hud
    hud.show_setup(false)
    hud.map_select.select(1)
    hud.team_select.select(1)
    hud.team_size.value = 2
    hud.difficulty.select(2)
    hud.play_button.pressed.emit()
    check(game.active and game.bot_difficulty == 2,"match setup applies selected difficulty")
    game.set_physics_process(false)
    game.handle_event(game.rules.start_round(game.now))
    game.rules.phase = CityRules.Phase.COMBAT
    opponent = game.local_actor()
    for a:CityActor in game.players.values():
        if a.team == CityRules.DEFENDERS:
            if not observer: observer = a
            else: mate = a
        elif a != opponent:
            a.alive = false
            a.collision_layer = 0
    observer.global_position = Vector3(0,.01,0)
    observer.set_look(0,0)
    observer.equip(str(observer.inventory.secondary))
    observer.handling.reset()
    mate.global_position = Vector3(6,.01,5)
    opponent.global_position = Vector3(0,.01,8)
    check(await observe(60,false)==0,"silent opponent behind observer stays unnoticed")
    opponent.global_position = Vector3(0,.01,-8)
    check(await observe(6)==0,"first sight has a reaction delay")
    check(await observe(90)>0,"visible opponent can be engaged")
    mate.global_position = Vector3(0,.01,-4)
    check(await observe(45)==0,"teammate crossing the line inhibits fire")
    mate.global_position = Vector3(6,.01,5)
    game.smoke_grenade(Vector3(0,0,-4))
    check(await observe(45)==0,"smoke immediately inhibits fire")
    game.clouds[0].node.queue_free()
    game.clouds.clear()
    check(await observe(90)>0,"observer sees opponent again after smoke disperses")
    observer.flash_left = 1.0
    check(await observe(45)==0,"flash inhibits fire")
    observer.flash_left = 0
    game.arena.solid_box(Vector3(0,1.5,-4),Vector3(4,3,1),CityModels.material(Color.GRAY),1)
    check(await observe(60)==0,"solid geometry inhibits fire")
    # A real sound event behind a wall may turn the bot. It must not
    # produce a visual contact, even as the unseen source moves afterwards.
    observer.set_look(PI,0)
    await observe(110,false)
    opponent.set_look(PI/2,0)
    game.fire_weapon(opponent)
    var brain = game.bot_brains[observer.actor_id]
    var noise:Vector3 = brain.heard_point
    opponent.position.x = 1.0
    check(brain.heard_until > game.now and brain.target_id == 0,"shot produces a sound cue without identifying an opponent")
    var delta_yaw := absf(angle_difference(observer.yaw,game.bot_input(observer,DT).yaw))
    check(delta_yaw > 0.001 and delta_yaw < 0.1,"turn toward sound is gradual")
    check(await observe(80)==0 and brain.heard_point == noise and brain.heard_until < game.now,"sound location stays fixed and expires")

    opponent.position = Vector3(8,.01,0)
    observer.set_look(-PI/2,0)
    var delays := []
    for difficulty in 3:
        game.bot_brains.erase(observer.actor_id)
        game.bot_difficulty = difficulty
        var first := 0
        while first < 90:
            first += 1
            if await observe(1) > 0: break
        delays.append(first)
    print("first trigger in ticks per difficulty: ",delays)
    check(delays[2] < delays[1] and delays[1] < delays[0] and delays[0] < 90,"difficulty changes reaction time in the live controller")

    observer.credits = 10000
    observer.buy("carbine")
    observer.ammunition.carbine.mag = 0
    check(game.bot_input(observer,DT).slot == "secondary","empty primary yields to a loaded sidearm on contact")
    observer.equip(str(observer.inventory.secondary))
    observer.handling.reset()
    opponent.position = Vector3(0,.01,-8)
    await observe(120,false)
    check(game.bot_input(observer,DT).slot == "primary","quiet bot returns to its primary")
    observer.equip("carbine")
    observer.handling.reset()
    check(game.bot_input(observer,DT).reload,"quiet bot requests a reload")
    game.hud.quitting = true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(180)
    print("BOT PERCEPTION failures=",failures)
    quit(1 if failures else 0)
