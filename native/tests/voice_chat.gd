extends SceneTree

const Voice = preload("res://scripts/voice_chat.gd")
const ROLES = ["host", "attacker-1", "defender-2", "attacker-2"]

# Count actual deliveries before the receiver's own team and mute checks.
class Probe extends "res://scripts/voice_chat.gd":
    var arrivals:Dictionary = {}
    func receive_frame(id:int, sequence:int, packet:PackedByteArray) -> void:
        arrivals[id] = int(arrivals.get(id, 0)) + 1
        super.receive_frame(id, sequence, packet)

var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool, message:String) -> void:
    checks += 1
    if ok: print("PASS ", message)
    else:
        failures += 1
        push_error("FAIL " + message)

func tone(rate:int, frequency:float, phase:float = 0.0) -> PackedVector2Array:
    var buffer := PackedVector2Array()
    buffer.resize(roundi(rate * 0.02))
    for i in buffer.size():
        var value := sin(TAU * frequency * i / rate + phase) * 0.3
        buffer[i] = Vector2(value, value)
    return buffer

func unit_checks(game:CityGame) -> void:
    for rate in [8000,16000,44100,48000,96000]:
        var encoded := Voice.encode_pcm(tone(rate, 400.0))
        var decoded := Voice.decode_pcm(encoded)
        var expected := tone(Voice.SAMPLE_RATE, 400.0)
        var error := 0.0
        for i in decoded.size():
            error = maxf(error, absf(decoded[i].x - expected[i].x))
        check(encoded.size() == Voice.FRAME_BYTES and decoded.size() == Voice.FRAME_SAMPLES and error < 0.025,
            "20 ms PCM at %d Hz, peak error %.4f" % [rate,error])
    var full_scale := PackedVector2Array()
    full_scale.resize(Voice.FRAME_SAMPLES)
    full_scale.fill(Vector2(0.8,0.6))
    check(Voice.encode_pcm(full_scale,3.0).decode_s16(0)==32767,"microphone gain saturates safely")
    full_scale.fill(Vector2(0.8,-0.8))
    check(Voice.encode_pcm(full_scale).count(0)==Voice.FRAME_BYTES,"stereo downmix to mono")
    check(Voice.decode_pcm(PackedByteArray([1])).is_empty(),"reject truncated voice frame")
    var budget := Voice.new()
    var admitted := 0
    for i in 12:
        if budget.admit_frame(2,i+1,100): admitted+=1
    check(admitted==8 and not budget.admit_frame(2,8,121) and budget.admit_frame(2,13,121),"relay rate limit, duplicate rejection and refill")
    budget.free()

    var cfg = game.settings
    var legacy:Dictionary = cfg.defaults()
    for key in ["voice", "voice_enabled", "voice_gain"]: legacy.erase(key)
    legacy.bindings.erase("team_voice")
    legacy.bindings.jump = {"type":"key","code":int(KEY_V)}
    var migrated:Dictionary = cfg.validated(legacy)
    check(migrated.voice_enabled and migrated.bindings.jump.code==KEY_V and migrated.bindings.team_voice.code!=KEY_V,
        "legacy profile keeps custom V binding")
    check(not cfg.holdable_voice_binding({"type":"mouse","code":MOUSE_BUTTON_WHEEL_UP}),"voice binding must be a holdable control")

    game.hud.open_settings()
    var menu = game.hud.settings_panel
    check(menu.bindings.has("team_voice"),"voice action visible in settings")
    menu.draft.voice = 0.45
    menu.draft.voice_gain = 1.5
    menu.draft.voice_enabled = false
    menu.draft.bindings.team_voice = {"type":"key", "code":int(KEY_K)}
    menu.apply()
    var bus := AudioServer.get_bus_index("Voice")
    check(bus>=0 and AudioServer.is_bus_mute(bus) and is_equal_approx(AudioServer.get_bus_volume_db(bus),linear_to_db(0.45)),"voice bus volume and mute applied")
    cfg.values = cfg.defaults()
    cfg.read_saved()
    check(not cfg.values.voice_enabled and is_equal_approx(cfg.values.voice_gain,1.5) and cfg.values.bindings.team_voice.code==KEY_K,"voice settings saved and reloaded")
    check(InputMap.action_get_events("team_voice")[0].physical_keycode==KEY_K,"push-to-talk key remapped")
    menu.close()
    cfg.values=cfg.defaults()
    cfg.apply_bindings()
    cfg.apply_audio()
    Input.action_press("team_voice")
    await process_frame
    await process_frame
    check(not game.voice.microphone_active and not game.voice.session_available(),"menu cannot start microphone")
    Input.action_release("team_voice")
    check(await game.start_local("training",1,CityRules.DEFENDERS),"local match still starts")
    Input.action_press("team_voice")
    await process_frame
    await process_frame
    check(not game.voice.microphone_active and not game.hud.voice_panel.visible,"offline match has no voice capture or HUD")
    Input.action_release("team_voice")

func roster(game:CityGame) -> Array[CityActor]:
    var humans:Array[CityActor] = []
    for actor:CityActor in game.players.values():
        if not actor.bot: humans.append(actor)
    return humans

func barrier(game:CityGame, role:String, phase:String) -> bool:
    var directory:String = game.settings.path.get_base_dir()
    var marker := FileAccess.open(directory.path_join(phase + "-" + role), FileAccess.WRITE)
    if marker == null: return false
    marker.store_line("ready")
    marker.close()
    var deadline := Time.get_ticks_msec() + 15000
    while Time.get_ticks_msec() < deadline:
        var all_ready := true
        for peer_role in ROLES:
            if not FileAccess.file_exists(directory.path_join(phase + "-" + peer_role)):
                all_ready = false
        if all_ready: return true
        await process_frame
    return false

func voice_burst(game:CityGame, probe:Probe, packet:PackedByteArray, mate_id:int, duration:int = 1200) -> bool:
    var end := Time.get_ticks_msec() + duration
    var next_send := Time.get_ticks_msec()
    var played := false
    var hud_name := false
    var queue_filled := false
    var peak := -100.0
    var bus := AudioServer.get_bus_index("Voice")
    while Time.get_ticks_msec() < end:
        var now := Time.get_ticks_msec()
        if now >= next_send:
            probe.send_frame(packet)
            next_send = maxi(next_send + 20,now)
        var speaker:Voice.Speaker = probe.speakers.get(mate_id)
        if speaker:
            var playback := speaker.playback
            queue_filled = queue_filled or playback.get_frames_available() < speaker.capacity
            played = played or (speaker.player.playing and playback.get_playback_position() > 0.02)
            hud_name = hud_name or game.hud.voice_names.text.contains(game.players[mate_id].display_name)
        peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(bus,0))
        await process_frame
    print("VOICE PLAYBACK queued=",queue_filled," played=",played," hud=",hud_name," peak_db=",peak)
    return played and queue_filled and hud_name and peak > -40.0

func lan_checks(game:CityGame, role:String) -> void:
    var probe:Probe = game.voice
    if role=="host":
        game.bind_ip = "127.0.0.1"
        await game.host_session("training",2,CityRules.DEFENDERS)
    else:
        game.join_session("127.0.0.1")
    var end := Time.get_ticks_msec() + 45000
    while not game.voice.session_available() and Time.get_ticks_msec() < end:
        await process_frame
    if not game.voice.session_available():
        check(false,"LAN ready " + role)
        return
    print("VOICE JOINED ",role," team=",game.local_actor().team)
    while roster(game).size() < 4 and Time.get_ticks_msec() < end:
        await process_frame
    if roster(game).size() != 4:
        check(false,"four human peers in " + role)
        return
    var mate_id := 0
    for actor in roster(game):
        if actor.actor_id != game.local_id and actor.team==game.local_actor().team: mate_id=actor.actor_id
    check(mate_id>0,"one human teammate in " + role)
    print("VOICE ROSTER ",role," mate=",mate_id)
    if not await barrier(game,role,"roster"):
        check(false,"LAN roster barrier " + role)
        return
    if role!="host":
        probe.submit_frame.rpc_id(1,500000,PackedByteArray([1,2,3]))
    var packet := Voice.encode_pcm(tone(48000,400.0))
    check(await voice_burst(game,probe,packet,mate_id),"real voice playback and HUD " + role)
    check(probe.arrivals.size()==1 and int(probe.arrivals.get(mate_id,0))>=15,"only teammate packets delivered to " + role)
    var received := int(probe.arrivals.get(mate_id,0))
    if not await barrier(game,role,"first-burst"):
        check(false,"first burst barrier " + role)
        return
    await create_timer(0.65).timeout
    check(probe.speakers.is_empty(),"silence clears speaker and buffer " + role)
    if not await barrier(game,role,"idle"):
        check(false,"idle barrier " + role)
        return

    if role=="host":
        game.settings.values.voice_enabled=false
        game.settings.apply_audio()
    var second_played := await voice_burst(game,probe,packet,mate_id)
    if role=="host":
        check(not second_played and probe.speakers.is_empty() and int(probe.arrivals.get(mate_id,0))>received,"muted host does not play received voice")
    elif game.local_actor().team==CityRules.ATTACKERS:
        check(second_played and int(probe.arrivals.get(mate_id,0))>received,"host mute does not stop opposing team's own voice relay")
    else:
        check(not second_played and probe.speakers.is_empty(),"disabled host does not transmit")
    check(probe.arrivals.size()==1,"team isolation persists through mute " + role)
    if not await barrier(game,role,"complete"):
        check(false,"completion barrier " + role)
        return
    if role=="host":
        game.leave_session()
    else:
        var disconnected := Time.get_ticks_msec() + 4000
        while game.networked and Time.get_ticks_msec() < disconnected:
            await process_frame
        check(not game.networked and probe.speakers.is_empty(),"server disconnect clears voice " + role)

func run() -> void:
    var role := OS.get_environment("CITY_VOICE_TEST_ROLE")
    var game := CityGame.new()
    game.name = "VoiceTest"
    game.skip_preview = true
    game.settings.values = game.settings.defaults()
    game.settings.values.player_name = role
    game.settings.path = OS.get_environment("CITY_VOICE_TEST_SETTINGS")
    if role!="unit":
        game.voice.free()
        game.voice = Probe.new()
    root.add_child(game)
    await process_frame
    if role=="unit": await unit_checks(game)
    else: await lan_checks(game,role)
    game.hud.quitting = true
    game.leave_session()
    check(game.voice.speakers.is_empty() and game.voice.relay_limits.is_empty() and not game.voice.microphone_active,"session cleans up all voice resources")
    game.hud.stop_audio()
    await create_timer(0.25).timeout
    game.queue_free()
    await process_frame
    print("VOICE CHECK ",role," ",checks-failures,"/",checks)
    quit(0 if failures==0 else 1)
