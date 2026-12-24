extends Node

# Drive the actual client snapshot receiver at controlled packet and render rates.
const DT := 1.0 / 120.0
const SPEED := 4.0
var failures := 0
var game
var actor: CityActor

func _ready() -> void:
    run.call_deferred()

func check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    if not ok: failures += 1

func sample(state: Dictionary, point: Vector3, motion: Vector3) -> void:
    state.pos = point
    state.vel = motion
    game.remote_actor_state(state.duplicate(true))

func moving(rate: int, local: bool, jitter: bool) -> void:
    actor.local_view = local
    game.local_id = actor.actor_id if local else -1
    var state := actor.snapshot()
    var origin := Vector3(30.0 + rate, 0.0, 0.0)
    state.alive = true
    state.yaw = 0.0
    state.pitch = 0.0
    state.crouched = false
    sample(state, origin, Vector3.RIGHT * SPEED)
    var previous := actor.position.x
    var max_step := 0.0
    var min_step := INF
    var max_error := 0.0
    var interval := roundi(120.0 / rate)
    var last_packet_frame := 0
    var pending := []
    for frame in range(1, 481):
        if frame % interval == 0:
            # Jitter changes actual packet arrival independently of simulation time.
            if not jitter or frame % (interval * 17) != 0:
                var delay := posmod(floori(float(frame) / interval), 4) if jitter else 0
                pending.append([frame + delay, frame])
        while not pending.is_empty() and pending[0][0] <= frame:
            var packet = pending.pop_front()
            if packet[1] > last_packet_frame:
                sample(state, origin + Vector3.RIGHT * SPEED * DT * packet[1], Vector3.RIGHT * SPEED)
                last_packet_frame = packet[1]
        actor._process(DT)
        var step := actor.position.x - previous
        previous = actor.position.x
        if frame > 60:
            min_step = minf(min_step, step)
            max_step = maxf(max_step, step)
            max_error = maxf(max_error, absf(actor.position.x - (origin.x + SPEED * DT * frame)))
    var label := "%d Hz, %s, jitter=%s" % [rate, "local" if local else "remote", jitter]
    print("MOTION ", label, " min_step=", min_step, " max_step=", max_step, " error=", max_error)
    check(min_step > 0.005 and max_step < 0.065 and max_error < 0.28, label + " continuous movement at 120 FPS")
    var final_point := origin + Vector3.RIGHT * SPEED * DT * 480
    sample(state, final_point, Vector3.ZERO)
    for frame in 60:
        actor._process(DT)
    check(actor.position.distance_to(final_point) < 0.005, label + " settles at the authoritative position")
    # The next spawn must be visible immediately, without sliding across the map.
    state.alive = false
    sample(state, final_point, Vector3.ZERO)
    state.alive = true
    sample(state, Vector3.ZERO, Vector3.ZERO)
    check(actor.position.is_equal_approx(Vector3.ZERO), label + " respawn snaps")

func interruptions() -> void:
    game.local_id = actor.actor_id
    actor.local_view = true
    var state := actor.snapshot()
    sample(state, Vector3.ZERO, Vector3.RIGHT * SPEED)
    for frame in 120:
        actor._process(DT)
    check(actor.position.x > 0.0 and actor.position.x <= SPEED * 0.15 + 0.001, "packet loss caps extrapolation")
    var stopped := actor.position
    for frame in 120:
        actor._process(DT)
    check(actor.position.distance_to(stopped) < 0.001, "prolonged packet loss stops motion")
    sample(state, Vector3.ZERO, Vector3.ZERO)
    for frame in 60:
        actor._process(DT)
    check(actor.position.distance_to(Vector3.ZERO) < 0.001, "motion recovers after packet loss")
    game.look_yaw = 0.6
    game.look_pitch = -0.2
    game._process(DT)
    check(is_equal_approx(actor.yaw, 0.6) and is_equal_approx(actor.pitch, -0.2), "local look updates at render rate")
    state.crouched = true
    sample(state, Vector3.ZERO, Vector3.ZERO)
    check(is_equal_approx(actor.head.position.y, 1.66), "crouch packet does not jump the camera")
    actor._process(DT)
    check(actor.head.position.y < 1.66 and actor.head.position.y > 1.04, "crouch camera eases")
    for frame in 120:
        actor._process(DT)
    check(absf(actor.head.position.y - 1.04) < 0.001, "crouch reaches server height")

func run() -> void:
    game = load("res://scripts/game.gd").new()
    game.active = true
    game.is_host = false
    actor = load("res://scripts/actor.gd").new()
    actor.actor_id = 42
    actor.config = JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    actor.equipment = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    get_tree().root.add_child(actor)
    actor.set_process(false)
    game.players[actor.actor_id] = actor
    for rate in [20, 60]:
        for local in [true, false]:
            moving(rate, local, false)
            moving(rate, local, true)
    interruptions()
    actor.free()
    game.voice.free()
    game.free()
    print("NETWORK MOTION FAILURES ", failures)
    get_tree().quit(1 if failures else 0)
