extends Control

var game
var sight = preload("res://scripts/bot_brain.gd").new(0,0.0)

func _draw() -> void:
    if game == null or not game.active: return
    var observer:CityActor = game.view_actor()
    if not observer or not observer.alive: return
    var camera:Camera3D = observer.camera
    if not camera.current: return
    for actor:CityActor in game.players.values():
        if not actor.alive or actor==observer: continue
        var point := actor.global_position + Vector3.UP*(actor.head.position.y+.43)
        var distance := camera.global_position.distance_to(point)
        if distance<10.0 or distance>200.0 or camera.is_position_behind(point): continue
        var screen := camera.unproject_position(point)
        if not Rect2(Vector2.ZERO,size).has_point(screen): continue
        var head := actor.eye_position()
        if not game.clear_reach(camera.global_position,head): continue
        if actor.team!=observer.team and sight.obscured(game,camera.global_position,head): continue
        var color := Color("58aaff") if actor.team==observer.team else Color("ff514b")
        draw_arc(screen,5.0,0,TAU,24,Color(0,0,0,.8),4.0,true)
        draw_arc(screen,5.0,0,TAU,24,color,2.0,true)
