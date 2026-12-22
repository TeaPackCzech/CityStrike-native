extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var actor := CityActor.new()
    actor.config = JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    actor.equipment = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    root.add_child(actor)
    var checked := 0
    var failures := 0
    for id in actor.equipment:
        var spec:Dictionary = actor.equipment[id]
        if spec.slot not in ["primary","secondary"]: continue
        actor.team = CityRules.ATTACKERS if spec.team == "attackers" else CityRules.DEFENDERS
        actor.credits = 12000
        actor.buy(id)
        actor.equip(id)
        actor.spawn_at(Vector3.ZERO,true)
        actor.step(1.0,{},false)
        var before := actor.aim_direction()
        var accepted := actor.try_fire(true)
        var actual := actor.aim_direction(0.0,true)
        var ok := accepted and actual.is_equal_approx(before)
        print("PASS " if ok else "FAIL ",spec.name,"  first ray at zero spread, deviation deg = ",rad_to_deg(before.angle_to(actual)))
        if not ok: failures += 1
        checked += 1
        await process_frame
    await create_timer(1.2).timeout
    actor.queue_free()
    await process_frame
    OS.delay_msec(350)
    await process_frame
    print("SHOT TIMING ",checked-failures,"/",checked)
    quit(0 if checked==24 and not failures else 1)
