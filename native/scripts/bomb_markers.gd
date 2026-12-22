extends Control

var game
var state:Dictionary

func _draw() -> void:
    if state.is_empty() or not is_instance_valid(game.arena): return
    var actor:CityActor = game.local_actor()
    if not actor or not actor.alive: return
    var planted:bool = state.phase == CityRules.Phase.PLANTED
    var dropped:bool = state.get("bomb_dropped",false) and actor.team == CityRules.ATTACKERS
    if dropped or planted:
        var point:Vector3 = state.bomb_pos
        var distance := actor.global_position.distance_to(point)
        if distance < 3: return
        badge(actor, point + Vector3.UP*.62,"AB"[int(state.bomb_site)] if planted else "C4",CityArena.ARMED if planted else Color("ffc464"),distance,0)
        return
    var side := 0
    for i in game.arena.sites.size():
        var point:Vector3 = game.arena.sites[i]
        var distance := actor.global_position.distance_to(point)
        if distance < 12.0: continue
        side = badge(actor,point+Vector3.UP*4.3,"AB"[i],CityArena.SITE_COLORS[i],distance,side)

func badge(actor:CityActor, point:Vector3, text:String, tint:Color, distance:float, used_side:int) -> int:
    var camera := actor.camera
    var pos := camera.unproject_position(point)
    var side := 0
    if camera.is_position_behind(point) or pos.x<65 or pos.x>size.x-65:
        side = 1 if camera.to_local(point).x>=0 else -1
        pos = Vector2(68 if side<0 else size.x-68,size.y*.44+(75 if side==used_side else 0))
    else:
        pos.y = clampf(pos.y,270,size.y-186)
        if pos.distance_to(size*.5)<76: pos.y = size.y*.5-77
    pos = pos.round()
    var bg := Color("111215f2")
    draw_rect(Rect2(pos-Vector2(20,20),Vector2(40,40)),bg)
    draw_rect(Rect2(pos-Vector2(17,17),Vector2(34,34)),tint)
    draw_rect(Rect2(pos+Vector2(-26,22),Vector2(52,21)),bg)
    var font:Font=game.hud.skin.body
    draw_string(font,pos+Vector2(-17,7),text,HORIZONTAL_ALIGNMENT_CENTER,34,19,Color("101c24"))
    draw_string(font,pos+Vector2(-24,37),"%d m" % roundi(distance),HORIZONTAL_ALIGNMENT_CENTER,49,13,Color.WHITE)
    if side != 0:
        draw_colored_polygon(PackedVector2Array([pos+Vector2(side*36,0),pos+Vector2(side*24,8),pos+Vector2(side*24,-8)]),tint)
    return side
