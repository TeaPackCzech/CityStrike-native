extends Control

var game
const RANGE := 62.0
var redraw_time:=0.0

func _process(delta:float) -> void:
    redraw_time+=delta
    if is_visible_in_tree() and redraw_time>=0.1:
        redraw_time=0.0
        queue_redraw()

func projected(p:Vector3, origin:Vector3, yaw:float) -> Vector2:
    var local = Basis(Vector3.UP,-yaw)*(p-origin)
    return Vector2(local.x,local.z)*size.x/(2*RANGE)+size*.5

func _draw() -> void:
    if not is_instance_valid(game) or not is_instance_valid(game.arena):return
    var actor=game.view_actor()
    if not actor:return
    var center=size*.5
    var radius=size.x*.48
    var bg:=Color("0d1116e8")
    var area:=Rect2(Vector2.ZERO,size)
    draw_rect(area,bg)
    for i in range(1,6):
        var step:=size.x*i/6.0
        draw_line(Vector2(step,0),Vector2(step,size.y),Color("ffffff11"))
        draw_line(Vector2(0,step),Vector2(size.x,step),Color("ffffff11"))
    draw_rect(area,Color("ffb440"),false,1.4)
    var origin:=Vector2(actor.global_position.x,actor.global_position.z)
    var factor:=size.x/(2*RANGE)
    var segments:=nearby_lines(game.arena,origin,(size.x*.71)/factor)
    if not segments.is_empty():
        # One transform and one canvas command for all visible links.
        var transform:=Transform2D(actor.yaw,Vector2.ZERO).scaled(Vector2.ONE*factor)
        transform.origin=center-transform.basis_xform(origin)
        draw_multiline(transform*segments,Color("a7b3bfba"),2.0,true)
    var state:Dictionary = game.state_for_hud()
    var planted:bool = state.phase == CityRules.Phase.PLANTED
    for i in game.arena.sites.size():
        if game.game_mode != "bomb" or (planted and i!=int(state.bomb_site)): continue
        var p=projected(game.arena.sites[i],actor.global_position,actor.yaw)
        p=center+(p-center).limit_length(radius-13)
        draw_rect(Rect2(p-Vector2(11,11),Vector2(22,22)),CityArena.ARMED if planted else CityArena.SITE_COLORS[i])
        draw_string(ThemeDB.fallback_font,p+Vector2(-5,5),"AB"[i],HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("111b21"))
    if game.domination:
        var battle=game.domination
        var icons:Array[Vector2]=[]
        for i in battle.centers.size():
            var p:=projected(battle.centers[i],actor.global_position,actor.yaw)
            var bearing:=(p-center).angle()
            if p.distance_to(center)>radius-12:
                for step in 5:
                    p=center+Vector2.from_angle(bearing)*(radius-12)
                    var overlaps:=false
                    for icon in icons:
                        if icon.distance_to(p)<19: overlaps=true
                    if not overlaps: break
                    bearing+=.32
            icons.append(p)
            var color:Color=battle.Rules.COLORS[battle.state.owners[i]]
            draw_rect(Rect2(p-Vector2(9,9),Vector2(18,18)),color)
            draw_string(ThemeDB.fallback_font,p+Vector2(-9,5),"ABCDE"[i],HORIZONTAL_ALIGNMENT_CENTER,18,13,Color("111b21"))
    for teammate in game.players.values():
        if teammate==actor or teammate.team!=actor.team or not teammate.alive:continue
        var p=projected(teammate.global_position,actor.global_position,actor.yaw)
        if p.distance_to(center)<radius-5:draw_circle(p,4.0,Color("71ccf6") if actor.team==2 else Color("ff995e"))
        if teammate.actor_id==state.get("bomb_carrier",0):
            draw_arc(center+(p-center).limit_length(radius-8),6,0,TAU,20,Color("ffba49"),2,true)
    if state.get("bomb_dropped",false) and actor.team==CityRules.ATTACKERS:
        var p=projected(state.bomb_pos,actor.global_position,actor.yaw)
        p=center+(p-center).limit_length(radius-8)
        draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),Color("ffba49"))
    draw_colored_polygon(PackedVector2Array([center,center+Vector2(-24,45),center+Vector2(24,45)]),Color("ffffff44"))
    draw_colored_polygon(PackedVector2Array([center+Vector2(0,-8),center+Vector2(-6,6),center+Vector2(6,6)]),Color.WHITE)

static func nearby_lines(arena:CityArena,origin:Vector2,radius:float)->PackedVector2Array:
    var lines:=PackedVector2Array()
    var start:=Vector2i(((origin-Vector2.ONE*radius)/CityArena.RADAR_TILE).floor())
    var end:=Vector2i(((origin+Vector2.ONE*radius)/CityArena.RADAR_TILE).floor())
    var limit:=radius*radius
    for z in range(start.y,end.y+1):
        for x in range(start.x,end.x+1):
            var key:=Vector2i(x,z)
            if not arena.radar_segments.has(key):continue
            var tile:PackedVector2Array=arena.radar_segments[key]
            for i in range(0,tile.size(),2):
                if tile[i].distance_squared_to(origin)<=limit and tile[i+1].distance_squared_to(origin)<limit:
                    lines.append(tile[i])
                    lines.append(tile[i+1])
    return lines
