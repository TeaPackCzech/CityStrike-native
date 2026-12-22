extends RefCounted

# Cues are derived from round snapshots on both host and clients. Never
# advance a gameplay timer or inflict damage on the presentation side.
var tick := tone([1420],.075)
var keypad := tone([825,1080],.043)
var armed := tone([710,960,1420],.115)
var safe := tone([1160,870,580],.16)
var next_beep := 0.0
var previous_phase := -1
var last_step := -1
var last_operator := 0

static func tone(frequencies:Array, seconds:float) -> AudioStreamWAV:
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = 22050
    var count := roundi(seconds*stream.mix_rate)
    var samples := PackedByteArray()
    samples.resize(2*count*frequencies.size())
    for note in frequencies.size():
        for i in count:
            var phase:float = TAU*frequencies[note]*i/stream.mix_rate
            var envelope := smoothstep(0,.055,float(i)/count)*(1-smoothstep(.52,1,float(i)/count))
            samples.encode_s16(2*(count*note+i),roundi((sin(phase)+sin(2*phase)*.16)*envelope*22000))
    stream.data = samples
    return stream

func reset() -> void:
    previous_phase = -1
    next_beep = 0.0
    last_step = -1
    last_operator = 0

func update(game, state:Dictionary) -> void:
    var phase := int(state.phase)
    var op := int(state.get("operator",0))
    var progress := float(state.get("progress",0))
    var step := int(progress*8)
    var point:Vector3 = state.get("bomb_pos",Vector3.ZERO)
    if op != 0 and game.players.has(op) and (op != last_operator or step != last_step):
        var who:CityActor = game.players[op]
        if phase == CityRules.Phase.COMBAT or op != last_operator:
            game.play_3d(keypad,who.global_position,-12)
        if who.equipped == "bomb":
            for mount in [who.mount,who.third_mount]:
                CityModels.device_display(mount.get_child(0),"%d / 8" % (step+1),Color("ffb849"))
    if last_operator != op and game.players.has(last_operator):
        var old:CityActor = game.players[last_operator]
        if old.equipped == "bomb":
            for mount in [old.mount,old.third_mount]:
                CityModels.device_display(mount.get_child(0),"STBY",Color("ffb849"))
    last_step = step
    last_operator = op
    if phase == CityRules.Phase.PLANTED and is_instance_valid(game.bomb_node):
        var remaining := float(state.remaining)
        if previous_phase != phase:
            game.play_3d(armed,point,-7)
            next_beep = remaining - .50
        if remaining <= next_beep:
            game.play_3d(tick,point,-8)
            next_beep = remaining - lerpf(.14,1.05,clampf(remaining/float(state.bomb_time),0,1))
            game.bomb_node.get_node("Pulse").light_energy = 3.2
        var pulse:OmniLight3D = game.bomb_node.get_node("Pulse")
        pulse.light_energy = move_toward(pulse.light_energy,0.0,game.get_physics_process_delta_time()*21)
        CityModels.device_display(game.bomb_node,"%02d:%02d" % [ceili(remaining)/60,ceili(remaining)%60],Color("fff1db") if pulse.light_energy>1 else CityArena.ARMED)
    elif previous_phase == CityRules.Phase.PLANTED and int(state.winner)==CityRules.DEFENDERS:
        game.play_3d(safe,point,-6)
    previous_phase = phase

static func blast(parent:Node3D, point:Vector3) -> void:
    var effect := Node3D.new()
    parent.add_child(effect)
    effect.position = point + Vector3.UP*.26
    var flash := OmniLight3D.new()
    flash.light_color = Color("ffcb86")
    flash.omni_range = 18
    flash.light_energy = 18
    effect.add_child(flash)
    var tween := effect.create_tween().set_parallel()
    tween.tween_property(flash,"light_energy",0.0,.48)
    var plane := QuadMesh.new()
    for i in 14:
        var angle := TAU*i/14.0
        var axis := Vector3(cos(angle),randf_range(.15,1.35),sin(angle))
        var plume := MeshInstance3D.new()
        effect.add_child(plume)
        plume.mesh = plane
        plume.position = axis*.3
        plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var mat := ShaderMaterial.new()
        mat.shader = preload("res://scripts/bomb_plume.gdshader")
        mat.set_shader_parameter("phase",float(i)*7.3)
        mat.set_shader_parameter("age",0.0)
        plume.material_override = mat
        var time := randf_range(1.1,1.85)
        tween.tween_property(plume,"position",axis*randf_range(2.4,4.6),time).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
        tween.tween_property(plume,"scale",Vector3.ONE*randf_range(6,10),time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
        tween.tween_property(mat,"shader_parameter/age",1.0,time)
    tween.chain().tween_callback(effect.queue_free)
