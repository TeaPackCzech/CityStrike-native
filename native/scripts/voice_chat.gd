extends Node

# Fixed 20 ms frames of signed 16-bit mono PCM. A voice RPC stays below
# ENet's MTU and uses its own unreliable channel, independent of game state.
const SAMPLE_RATE := 16000
const FRAME_SAMPLES := 320
const FRAME_BYTES := FRAME_SAMPLES * 2
const VOICE_CHANNEL := 1
const IDLE_MS := 500
const PADDING_PACKETS := 2
const MAX_CAPTURE_PACKETS := 4
const PACKETS_PER_SECOND := 55.0
const BURST_PACKETS := 8.0

class Speaker:
    var player: AudioStreamPlayer
    var playback: AudioStreamGeneratorPlayback
    var capacity := 0
    var sequence := 0
    var heard_at := 0

var game
var microphone_active := false
var sending := false
var microphone_notice := ""
var was_pressed := false
var last_signal_at := 0
var next_sequence := 0
var speakers: Dictionary[int, Speaker] = {}
var relay_limits: Dictionary = {}
var silence := PackedVector2Array()

func _ready() -> void:
    silence.resize(FRAME_SAMPLES)

func session_available() -> bool:
    if not game.active or game.loading or not game.networked or game.observing: return false
    var peer := multiplayer.multiplayer_peer
    return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and human_player(game.local_id) != null

func human_player(id:int) -> CityActor:
    var actor:CityActor = game.players.get(id)
    if id <= 0 or not is_instance_valid(actor) or actor.bot: return null
    if actor.team not in [CityRules.DEFENDERS, CityRules.ATTACKERS]: return null
    return actor

func _process(_delta:float) -> void:
    var pressed := Input.is_action_pressed("team_voice")
    if not session_available() or not game.settings.values.voice_enabled:
        stop_microphone()
        clear_speakers()
        was_pressed = pressed
        return

    var now := Time.get_ticks_msec()
    var local := human_player(game.local_id)
    for id in speakers.keys():
        var actor := human_player(id)
        if not actor or actor.team != local.team or now - speakers[id].heard_at >= IDLE_MS:
            drop_speaker(id)

    var can_talk:bool = get_window().has_focus() and not game.hud.paused and not game.hud.shop_open and not game.hud.settings_panel.visible
    if not pressed or not can_talk:
        stop_microphone()
    elif not was_pressed:
        start_microphone(now)
    if microphone_active:
        capture_voice(now)
    # A key held through a menu or focus change must be released first.
    was_pressed = pressed

func _notification(what:int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        stop_microphone()

func start_microphone(now:int) -> void:
    microphone_notice = ""
    if AudioServer.get_driver_name() == "Dummy" or AudioServer.set_input_device_active(true) != OK:
        microphone_notice = "MIKROFON NEDOSTUPNÝ"
        return
    microphone_active = true
    last_signal_at = now

func stop_microphone() -> void:
    if microphone_active:
        AudioServer.set_input_device_active(false)
    microphone_active = false
    sending = false

func capture_voice(now:int) -> void:
    var frames_per_packet := roundi(AudioServer.get_input_mix_rate() * 0.02)
    if frames_per_packet <= 0:
        stop_microphone()
        microphone_notice = "MIKROFON NEDOSTUPNÝ"
        return
    var available := AudioServer.get_input_frames_available()
    # A long render stall must not become a long delay in the voice chat.
    var excess := available - frames_per_packet * MAX_CAPTURE_PACKETS
    if excess > 0:
        AudioServer.get_input_frames(excess)
        available -= excess
    for i in MAX_CAPTURE_PACKETS:
        if available < frames_per_packet: break
        var frames := AudioServer.get_input_frames(frames_per_packet)
        if frames.size() != frames_per_packet: break
        var packet := encode_pcm(frames, game.settings.values.voice_gain)
        if packet.count(0) < packet.size(): last_signal_at = now
        send_frame(packet)
        sending = true
        available -= frames_per_packet
    microphone_notice = "MIKROFON BEZ SIGNÁLU" if now - last_signal_at > 1500 else ""

static func encode_pcm(input:PackedVector2Array, gain:float = 1.0) -> PackedByteArray:
    var packet := PackedByteArray()
    if input.is_empty(): return packet
    packet.resize(FRAME_BYTES)
    var ratio := float(input.size()) / FRAME_SAMPLES
    for i in FRAME_SAMPLES:
        var start := i * ratio
        var value := 0.0
        if ratio < 1.0:
            var left := floori(start)
            var a := input[left]
            var b := a
            if left + 1 < input.size(): b = input[left + 1]
            elif left > 0: b = a + (a - input[left - 1])
            value = lerpf((a.x + a.y) * 0.5, (b.x + b.y) * 0.5, start - left)
        else:
            var finish := (i + 1) * ratio
            # Average the source interval, including fractional edge samples.
            # This also attenuates frequencies above the speech sample rate.
            for j in range(floori(start), mini(ceili(finish), input.size())):
                var weight := minf(finish, j + 1.0) - maxf(start, float(j))
                value += (input[j].x + input[j].y) * 0.5 * weight
            value /= ratio
        packet.encode_s16(i * 2, clampi(roundi(value * gain * 32768.0), -32768, 32767))
    return packet

static func decode_pcm(packet:PackedByteArray) -> PackedVector2Array:
    var frames := PackedVector2Array()
    if packet.size() != FRAME_BYTES: return frames
    frames.resize(FRAME_SAMPLES)
    for i in FRAME_SAMPLES:
        var sample := packet.decode_s16(i * 2) / 32768.0
        frames[i] = Vector2(sample, sample)
    return frames

func send_frame(packet:PackedByteArray) -> void:
    if not session_available() or not game.settings.values.voice_enabled or packet.size() != FRAME_BYTES: return
    next_sequence += 1
    if game.is_host:
        relay_frame(game.local_id, next_sequence, packet)
    else:
        submit_frame.rpc_id(1, next_sequence, packet)

@rpc("any_peer", "call_remote", "unreliable_ordered", VOICE_CHANNEL)
func submit_frame(sequence:int, packet:PackedByteArray) -> void:
    if game.is_host:
        relay_frame(multiplayer.get_remote_sender_id(), sequence, packet)

func relay_frame(sender_id:int, sequence:int, packet:PackedByteArray) -> void:
    if not game.is_host or not session_available(): return
    var sender := human_player(sender_id)
    if not sender or sequence <= 0 or packet.size() != FRAME_BYTES: return
    if not admit_frame(sender_id, sequence, Time.get_ticks_msec()): return

    # Only the host's roster determines the sender and team. Bots and
    # members of the opposing side never receive voice packets.
    var connected := multiplayer.get_peers()
    for id in game.players:
        if id == sender_id: continue
        var receiver := human_player(id)
        if not receiver or receiver.team != sender.team: continue
        if id == game.local_id:
            receive_frame(sender_id, sequence, packet)
        elif id in connected:
            deliver_frame.rpc_id(id, sender_id, sequence, packet)

func admit_frame(id:int, sequence:int, now:int) -> bool:
    var state:Dictionary = relay_limits.get(id, {"sequence":0, "at":now, "tokens":BURST_PACKETS})
    if sequence <= int(state.sequence): return false
    state.tokens = minf(BURST_PACKETS, float(state.tokens) + (now - int(state.at)) * PACKETS_PER_SECOND / 1000.0)
    state.at = now
    relay_limits[id] = state
    if state.tokens < 1.0: return false
    state.tokens -= 1.0
    state.sequence = sequence
    return true

@rpc("authority", "call_remote", "unreliable_ordered", VOICE_CHANNEL)
func deliver_frame(sender_id:int, sequence:int, packet:PackedByteArray) -> void:
    if not game.is_host:
        receive_frame(sender_id, sequence, packet)

func receive_frame(sender_id:int, sequence:int, packet:PackedByteArray) -> void:
    if not session_available() or not game.settings.values.voice_enabled: return
    if sender_id == game.local_id or sequence <= 0 or packet.size() != FRAME_BYTES: return
    var sender := human_player(sender_id)
    var receiver := human_player(game.local_id)
    if not sender or sender.team != receiver.team: return

    var speaker:Speaker = speakers.get(sender_id)
    if speaker == null:
        speaker = open_speaker(sender_id)
        if speaker == null: return
    if sequence <= speaker.sequence: return

    var room := speaker.playback.get_frames_available()
    var padding := 0
    if speaker.capacity - room < FRAME_SAMPLES:
        padding = PADDING_PACKETS
    elif speaker.sequence > 0:
        padding = mini(PADDING_PACKETS, sequence - speaker.sequence - 1)
    speaker.sequence = sequence
    speaker.heard_at = Time.get_ticks_msec()
    if room < FRAME_SAMPLES: return
    padding = mini(padding, floori(float(room - FRAME_SAMPLES) / FRAME_SAMPLES))
    for i in padding:
        speaker.playback.push_buffer(silence)
    speaker.playback.push_buffer(decode_pcm(packet))

func open_speaker(id:int) -> Speaker:
    var stream := AudioStreamGenerator.new()
    stream.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
    stream.mix_rate = SAMPLE_RATE
    stream.buffer_length = 0.12
    var speaker := Speaker.new()
    speaker.player = AudioStreamPlayer.new()
    speaker.player.bus = &"Voice"
    speaker.player.stream = stream
    add_child(speaker.player)
    speaker.player.play()
    speaker.playback = speaker.player.get_stream_playback() as AudioStreamGeneratorPlayback
    if not speaker.playback:
        speaker.player.queue_free()
        return null
    speaker.capacity = speaker.playback.get_frames_available()
    speakers[id] = speaker
    return speaker

func speaking_names() -> PackedStringArray:
    var names := PackedStringArray()
    for id in speakers:
        var actor := human_player(id)
        if actor and Time.get_ticks_msec() - speakers[id].heard_at < IDLE_MS:
            names.append(actor.display_name.replace("\n"," ").replace("\r"," "))
    return names

func drop_speaker(id:int) -> void:
    var speaker:Speaker = speakers.get(id)
    if speaker:
        speaker.player.stop()
        speaker.player.queue_free()
        speakers.erase(id)

func clear_speakers() -> void:
    for id in speakers.keys(): drop_speaker(id)

func forget_peer(id:int) -> void:
    drop_speaker(id)
    relay_limits.erase(id)

func reset_session() -> void:
    stop_microphone()
    clear_speakers()
    relay_limits.clear()
    next_sequence = 0
    microphone_notice = ""
    was_pressed = Input.is_action_pressed("team_voice")

func _exit_tree() -> void:
    stop_microphone()
