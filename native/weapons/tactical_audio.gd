extends RefCounted
## Field recordings and foley. Local and spatial views share the same action cues.
const PATH := "res://weapons/audio/tactical/"
const VARIATIONS := {"shot":3,"suppressed":3,"run":6,"jump":3,"land":3}
static var streams: Dictionary[String, AudioStream] = {}

static func prepare() -> void:
    for file in ResourceLoader.list_directory(PATH):
        if file.ends_with(".wav"):
            stream(file.trim_suffix(".wav"))

static func stream(key:String) -> AudioStream:
    if not streams.has(key):
        streams[key] = load(PATH + key + ".wav") as AudioStream
    return streams[key]

static func play(parent:Node, weapon:String, cue:String, point:Vector3, local:bool) -> void:
    var variations := int(VARIATIONS.get(cue,1))
    var key := cue if weapon.is_empty() else weapon + "_" + cue
    if variations > 1:
        var slot := StringName("_take_" + key + ("_local" if local else "_world"))
        var previous := int(parent.get_meta(slot, -1))
        var take := randi_range(0,variations-1) if previous < 0 else (previous + randi_range(1,variations-1)) % variations
        if cue == "run" and previous >= 0:
            # Paving samples are left/right pairs. Alternate feet, vary the stride.
            take = 2 * randi_range(0,2) + 1 - previous % 2
        parent.set_meta(slot, take)
        key += "_" + str(take)
    var sample := stream(key)
    if sample == null: return
    var gunshot := cue in ["shot","suppressed","detonate"]
    var suppressed := cue == "suppressed" or (weapon == "silent_smg" and gunshot)
    var movement := cue in ["run","jump","land"]
    var gain := -8.0 if gunshot else -15.0
    if cue == "detonate": gain = -9.0 if weapon != "smoke" else -17.0
    elif suppressed: gain = -16.0
    elif movement: gain = -14.0 if cue != "land" else -11.5
    elif cue in ["rack","bolt_open","bolt_close","in","shell","hit"]: gain = -12.0
    elif cue in ["aim","inspect","holster"]: gain = -21.0
    var pitch := randf_range(.991,1.009) if gunshot else randf_range(.974,1.026)
    if local:
        var player := AudioStreamPlayer.new()
        player.bus = "Effects"
        player.stream = sample
        player.volume_db = gain
        player.pitch_scale = pitch
        parent.add_child(player)
        player.finished.connect(player.queue_free)
        player.play()
    else:
        var player := AudioStreamPlayer3D.new()
        player.bus = "Effects"
        player.stream = sample
        player.volume_db = gain
        player.pitch_scale = pitch
        player.top_level = true
        player.max_db = gain - 2.0
        player.unit_size = 8.0 if gunshot else (3.0 if movement else 1.8)
        player.max_distance = 145.0 if gunshot and not suppressed else (46.0 if suppressed else (26.0 if movement else 15.0))
        player.attenuation_filter_cutoff_hz = 4200.0
        player.attenuation_filter_db = -18.0
        parent.add_child(player)
        player.global_position = point
        player.finished.connect(player.queue_free)
        player.play()
