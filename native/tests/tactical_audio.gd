extends Node

const Audio = preload("res://weapons/tactical_audio.gd")
class Recorder extends CityActor:
    var events:Array[String] = []
    func emit_audio(cue:String, weapon:String="", at_feet:bool=false) -> void:
        events.append(cue)
        super.emit_audio(cue,weapon,at_feet)

var count:=0
var failed:=0
func check(ok:bool,what:String) -> void:
    count+=1
    if not ok: failed+=1
    print("PASS " if ok else "FAIL ",what)

func _ready() -> void:
    run.call_deferred()

func run() -> void:
    AudioServer.add_bus()
    AudioServer.set_bus_name(AudioServer.bus_count-1,"Effects")
    Audio.prepare()
    check(Audio.streams.size()==351,"351 imported original samples discoverable in the real pack")
    var actor:=Recorder.new()
    actor.config=JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    actor.equipment=JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    actor.local_view=true
    get_tree().root.add_child(actor)
    var shots:Dictionary={}
    for id in actor.equipment:
        var spec:Dictionary=actor.equipment[id]
        if spec.slot not in ["primary","secondary"]:continue
        actor.team=CityRules.ATTACKERS if spec.team=="attackers" else CityRules.DEFENDERS
        actor.credits=12000
        actor.buy(id)
        actor.equip(id)
        actor.spawn_at(Vector3.ZERO,true)
        actor.events.clear()
        actor.step(1,{},false)
        check(actor.events.has("draw"),id+" draw audio")
        actor.events.clear()
        check(actor.try_fire(true) and actor.events.has("shot"),id+" playing own unique shot")
        for variant in 3:
            var sample:AudioStreamWAV=Audio.stream(id+"_shot_"+str(variant))
            if sample: shots[sample.data.hex_encode().sha256_text()]=true
        actor.step(2,{},false)
        if id in ["marksman","light_sniper","scatter"]:
            check(actor.events.has("bolt_open") and actor.events.has("bolt_close"),id+" cycling mechanism after firing")
        actor.try_fire(false)
        actor.events.clear()
        actor.start_reload()
        for n in 12:actor.step(.5,{},false)
        var reload_ok:=actor.events.has("shell") if spec.has("shell_time") else actor.events.has("out") and actor.events.has("in")
        check(reload_ok,id+" loading mechanism")
        actor.ammunition[id].mag=0
        actor.ammunition[id].reserve=0
        actor.events.clear()
        actor.try_fire(true)
        actor.step(.3,{},false)
        check(actor.events.has("dry"),id+" dry fire")
        actor.try_fire(false)
        await get_tree().process_frame
    check(shots.size()==72,"all 72 standard firearm takes have distinct PCM data")
    actor.team=CityRules.DEFENDERS
    actor.credits=12000
    actor.buy("carbine")
    actor.equip("carbine")
    actor.spawn_at(Vector3.ZERO,true)
    actor.step(1,{},false)
    actor.events.clear()
    actor.handling.press_alt()
    actor.step(2.2,{},false)
    check(actor.handling.silenced() and actor.events.has("thread"),"M4 suppressor attachment sounds")
    actor.events.clear()
    actor.try_fire(true)
    check(actor.events.has("suppressed") and not actor.events.has("shot"),"suppressed shot replaces unsuppressed shot")
    actor.try_fire(false)
    actor.step(1,{},false)
    actor.events.clear()
    actor.handling.play("Inspect")
    actor.step(3,{},false)
    check(actor.events.has("inspect"),"inspect animation sounds")
    var stage:=CityGame.new()
    var floor:=StaticBody3D.new()
    floor.collision_layer=1
    var shape:=CollisionShape3D.new()
    var box:=BoxShape3D.new()
    box.size=Vector3(120,1,120)
    shape.shape=box
    floor.add_child(shape)
    get_tree().root.add_child(floor)
    floor.position.y=-.5
    actor.spawn_at(Vector3(0,.15,0),true)
    for n in 20:
        await get_tree().physics_frame
        actor.step(1.0/60,{},true)
    check(actor.is_on_floor(),"grounded for movement test")
    actor.events.clear()
    for n in 80:
        await get_tree().physics_frame
        var command={"move":Vector2(0,-1),"walk":true}
        actor.step(1.0/60,command,true)
        stage.update_running_audio(actor,command,true,1.0/60)
    check(not actor.events.has("run"),"walking is silent at real walking speed")
    actor.events.clear()
    for n in 90:
        await get_tree().physics_frame
        var command={"move":Vector2(0,-1)}
        actor.step(1.0/60,command,true)
        stage.update_running_audio(actor,command,true,1.0/60)
    print("RUN count=",actor.events.count("run")," speed=",actor.velocity," ground=",actor.is_on_floor()," distance=",stage.step_distance)
    check(actor.events.count("run")>=3,"running emits repeated footstep sounds")
    actor.events.clear()
    for n in 75:
        await get_tree().physics_frame
        var command={"jump":n==0,"walk":true}
        actor.step(1.0/60,command,true)
        stage.update_running_audio(actor,command,true,1.0/60)
    check(actor.events.count("jump")==1 and actor.events.count("land")==1,"one jump and landing sound, no repeated jumps")
    check(not actor.events.has("run"),"silence while airborne and walking")
    actor.events.clear()
    for n in 75:
        await get_tree().physics_frame
        var command={"move":Vector2(0,-1),"crouch":true}
        actor.step(1.0/60,command,true)
        stage.update_running_audio(actor,command,true,1.0/60)
    check(not actor.events.has("run"),"crouched movement is silent")
    actor.local_view=false
    Audio.play(actor,"assault","shot",Vector3(6,1,2),false)
    var last:Node=actor.get_child(actor.get_child_count()-1)
    print("SPATIAL ",last," bus=",last.bus," point=",last.global_position)
    check(last is AudioStreamPlayer3D and last.bus=="Effects" and last.global_position.is_equal_approx(Vector3(6,1,2)),"remote shot uses positional effects bus")
    stage.free()
    await get_tree().create_timer(1.5).timeout
    actor.queue_free()
    await get_tree().process_frame
    print("TACTICAL_AUDIO ",count-failed,"/",count)
    get_tree().quit(1 if failed>0 else 0)
