extends RefCounted

const FALL_TIME := 2.0
const REPLAY_TIME := 3.0
const SAMPLE_TIME := 0.05
var history:Dictionary = {}
var last_sample := -1.0
var started := -1.0
var killer_name := ""
var tracks:Dictionary = {}
var ghosts:Dictionary = {}
var track_indices:Dictionary = {}
var killer_id := 0
var victim_id := 0
var first_person:CityActor
var playing := false
var camera_placed := false
var death_count := 0

# Pre-replay servers send a reliable kill feed, a shot ray and separate
# actor updates. Join them only on a confirmed change of life state.
var reports:Array[Dictionary] = []
var shots:Dictionary = {}
var pending:Dictionary = {}

func note_shot(id:int, origin:Vector3, target:Vector3, now:float) -> void:
    shots[id] = {"time":now,"dir":target-origin,"target":target}

func note_kill(message:String, now:float) -> void:
    var fields := message.split("  /  ")
    if fields.size()==3:
        reports.append({"time":now,"source":fields[0],"victim":fields[2]})

func legacy_snapshot(game, actor:CityActor, state:Dictionary) -> void:
    if state.alive:
        pending.erase(actor.actor_id)
        return
    if actor.network_motion_active and actor.alive and int(state.deaths)>actor.deaths:
        state.death_age = 0.0
        state.death_turn = 0.0
        pending[actor.actor_id] = game.now
        if actor.actor_id==game.local_id:
            begin(game,actor,0,"",{})
            death_count = int(state.deaths)
    elif not actor.alive:
        state.death_age = actor.death_age
        state.death_turn = actor.death_turn

func update_legacy(game) -> void:
    record(game)
    while not reports.is_empty() and game.now-reports.front().time>1.0:
        reports.pop_front()
    for id in shots.keys():
        if game.now-shots[id].time>.5: shots.erase(id)
    for id in pending.keys():
        var victim:CityActor = game.players.get(id)
        var age:float = game.now-pending[id]
        if not victim or victim.alive or age>1.0:
            pending.erase(id)
            continue
        var source := ""
        for report in reports:
            if report.victim==victim.display_name and absf(report.time-pending[id])<1.0:
                source = report.source
                break
        var killer:CityActor
        var best := INF
        var direction := Vector3.ZERO
        for shooter:CityActor in game.players.values():
            if shooter==victim or (source!="" and shooter.display_name!=source): continue
            var shot:Dictionary = shots.get(shooter.actor_id,{})
            var distance := INF
            if not shot.is_empty() and absf(float(shot.time)-pending[id])<.35:
                distance = shot.target.distance_to(victim.global_position+Vector3.UP*.95)
            if source=="" and distance>1.15: continue
            if not killer or distance<best:
                best = distance
                killer = shooter
                direction = shot.dir if distance<1.15 else victim.global_position-shooter.global_position
        if killer:
            if id==game.local_id and killer_id==0: camera_placed = false
            victim.death_turn = angle_difference(victim.yaw,atan2(direction.x,direction.z))
        if id==game.local_id and active():
            if source!="": killer_name = source
            if killer:
                killer_name = killer.display_name
                killer_id = killer.actor_id
        # Wait through two snapshot intervals so the killer's final aim,
        # shot counter and ammunition can arrive after the victim packet.
        if age<.10 or (source=="" and age<.40) or (not killer and age<.95): continue
        if id==game.local_id and active() and killer:
            record(game,true)
            tracks = capture(victim,killer,game.now)
        pending.erase(id)


# Record the authoritative movement, aim, weapon and operator state. The
# bounded three-second window is copied at the moment of the lethal hit.
func record(game, force:bool=false) -> void:
    if game.observing and not game.networked: return
    if not force and game.now-last_sample<SAMPLE_TIME-0.00001: return
    last_sample = game.now
    for id in game.players:
        var actor:CityActor = game.players[id]
        if not actor.alive and not history.has(id): continue
        var track:Array = history.get(id,[])
        var sample := actor.snapshot().duplicate(true)
        if not game.is_host and actor.network_motion_active:
            sample.pos = actor.network_position
            sample.yaw = actor.network_yaw
            sample.pitch = actor.network_pitch
        sample["t"] = game.now
        if not track.is_empty() and is_equal_approx(float(track.back().t),game.now):
            track[-1] = sample
        else:
            track.append(sample)
        while track.size()>1 and float(track[1].t)<game.now-REPLAY_TIME:
            track.pop_front()
        history[id] = track
    for id in history.keys():
        if not game.players.has(id): history.erase(id)

func capture(victim:CityActor, killer:CityActor, timestamp:float) -> Dictionary:
    var result := {}
    if not killer or killer == victim: return result
    for id in history:
        var track:Array = history[id].duplicate(true)
        for sample in track: sample.t = float(sample.t)-timestamp
        if not track.is_empty(): result[id] = track
    return result

func begin(game, victim:CityActor, source:int, source_name:String, data:Dictionary) -> void:
    stop(game)
    started = game.now
    camera_placed = false
    death_count = victim.deaths
    victim_id = victim.actor_id
    killer_id = source
    killer_name = source_name
    tracks = data

func active() -> bool:
    return started>=0.0

func elapsed(game) -> float:
    return game.now-started

func stop(game) -> void:
    for ghost in ghosts.values():
        if is_instance_valid(ghost):
            ghost.hide()
            ghost.queue_free()
    ghosts.clear()
    track_indices.clear()
    tracks.clear()
    first_person = null
    if playing:
        for actor:CityActor in game.players.values():
            actor.replay_hidden = false
            actor.refresh_visibility()
    playing = false
    started = -1.0

func reset(game) -> void:
    stop(game)
    history.clear()
    pending.clear()
    reports.clear()
    shots.clear()
    last_sample = -1.0

func update(game, victim:CityActor) -> bool:
    if not active(): return false
    var age := elapsed(game)
    if age>=FALL_TIME+REPLAY_TIME:
        stop(game)
        return false
    if age<FALL_TIME or not tracks.has(killer_id):
        game.show_death_camera(victim,age)
        return true
    if not playing:
        start_playback(game)
    # Reach the lethal frame shortly before the three-second cut so its
    # muzzle flash and final pose can actually be displayed.
    var fraction := clampf((age-FALL_TIME)/(REPLAY_TIME-.08),0.0,1.0)
    var sample_time := lerpf(-REPLAY_TIME,0.0,fraction)
    for id in ghosts:
        var track:Array = tracks[id]
        var index:int = track_indices[id]
        var ghost:CityActor = ghosts[id]
        while index+1<track.size() and float(track[index+1].t)<=sample_time:
            index += 1
        if index!=track_indices[id]:
            var previous_shot:int = ghost.body.shot_serial
            apply_frame(ghost,track[index])
            if id==killer_id and ghost.body.shot_serial!=previous_shot and ghost.alive and ghost.handling.firearm():
                if ghost.handling.active(): ghost.handling.discharge(false)
                ghost.TacticalAudio.play(ghost,ghost.equipped,"suppressed" if ghost.handling.silenced() else "shot",ghost.eye_position(),true)
            track_indices[id] = index
        if id!=killer_id and id!=victim_id and sample_time<float(track[0].t): ghost.hide()
        else: ghost.refresh_visibility()
        if index+1<track.size():
            var a:Dictionary = track[index]
            var b:Dictionary = track[index+1]
            var t := clampf((sample_time-float(a.t))/maxf(.001,float(b.t)-float(a.t)),0.0,1.0)
            ghost.global_position = a.pos.lerp(b.pos,t)
            ghost.set_look(lerp_angle(a.yaw,b.yaw,t),lerpf(a.pitch,b.pitch,t))
    return true

func start_playback(game) -> void:
    playing = true
    for actor:CityActor in game.players.values():
        actor.replay_hidden = true
        actor.refresh_visibility()
    for id in tracks:
        var first:Dictionary = tracks[id][0]
        var ghost := CityActor.new()
        ghost.name = "Replay_%s" % id
        ghost.actor_id = int(id)
        ghost.team = int(first.team)
        ghost.display_name = str(first.name)
        ghost.character_variant = int(first.operator_pose[0])
        ghost.equipment = game.equipment
        ghost.config = game.config
        ghost.base_fov = game.settings.values.fov
        ghost.local_view = int(id)==killer_id
        game.add_child(ghost)
        ghost.collision_layer = 0
        ghost.collision_mask = 0
        ghost.hit_zones.collision_layer = 0
        ghosts[id] = ghost
        track_indices[id] = 0
        apply_frame(ghost,first)
        if id==killer_id:
            first_person = ghost
            ghost.camera.current = true

func apply_frame(ghost:CityActor, sample:Dictionary) -> void:
    ghost.set_look(float(sample.yaw),float(sample.pitch))
    ghost.apply_snapshot(sample)
    ghost.set_look(float(sample.yaw),float(sample.pitch))
