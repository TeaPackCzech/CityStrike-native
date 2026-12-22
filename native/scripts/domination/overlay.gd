extends Control

const Rules = preload("res://scripts/domination/control.gd")
const Otisk = preload("res://scripts/otisk.gd")
const BG := Otisk.PAPER
const LIGHT := Otisk.INK
var game

func text_at(center:Vector2, text:String, width:float, font_size:int, tint:Color) -> void:
    draw_string(game.hud.skin.display if font_size>20 else game.hud.skin.body,center+Vector2(-width*.5,font_size*.34),text,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,tint)

func _draw() -> void:
    if not game.domination: return
    var battle = game.domination
    var state = battle.state
    var actor:CityActor = game.view_actor()
    if not actor: return
    var top := Vector2(size.x*.5,54)
    draw_rect(Rect2(top-Vector2(259,32),Vector2(526,80)),LIGHT)
    draw_rect(Rect2(top-Vector2(263,36),Vector2(526,80)),BG)
    draw_rect(Rect2(top-Vector2(263,36),Vector2(526,80)),LIGHT,false,2)
    for team in [2,3]:
        var color:Color = Otisk.TEAMS[team]
        var dir := -1 if team==2 else 1
        var center := top+Vector2(dir*200,0)
        text_at(center-Vector2(0,6),str(state.score[team]),100,26,color)
        text_at(center+Vector2(0,19),Rules.TEAMS[team].to_upper(),112,13,color)
        var progress := minf(1.0,float(state.score[team])/Rules.LIMIT)
        draw_rect(Rect2(center+Vector2(-51,33),Vector2(102,3)),Otisk.WASH)
        draw_rect(Rect2(center+Vector2(-dir*51,33),Vector2(dir*102*progress,3)).abs(),color)
    var elapsed := int(state.elapsed)
    text_at(top+Vector2(0,24),"%02d:%02d     /     CÍL  %d" % [elapsed/60,elapsed%60,Rules.LIMIT],230,14,LIGHT)
    for i in 5:
        var p := top+Vector2((i-2)*47,-9)
        var color:Color = Otisk.TEAMS[state.owners[i]]
        draw_rect(Rect2(p-Vector2(15,15),Vector2(30,30)),color)
        draw_rect(Rect2(p-Vector2(15,15),Vector2(30,30)),LIGHT,false,1)
        text_at(p,"ABCDE"[i],30,16,LIGHT if state.owners[i]==0 else BG)
        var amount := absf(state.meters[i])
        if amount > 0 and amount < 1:
            draw_arc(p,18,-PI/2,-PI/2+TAU*amount,48,Otisk.TEAMS[2 if state.meters[i]>0 else 3],3,true)
        if state.blue[i]>0 and state.red[i]>0: draw_circle(p+Vector2(13,-11),4,Color("ffcc5d"))
    if state.full_control() and not state.winner:
        var p := top+Vector2(0,65)
        draw_rect(Rect2(p-Vector2(193,17),Vector2(386,34)),BG)
        text_at(p,"%s   /   VŠECH 5 VLAJEK   /   %.1f s" % [Rules.TEAMS[state.full_control()].to_upper(),maxf(0,Rules.SWEEP-state.sweep)],380,16,Otisk.TEAMS[state.full_control()])
    if game.observing or not actor.alive or actor.handling.scoped(): return
    var placed:Array[Vector2] = []
    for i in 5:
        var point:Vector3 = battle.centers[i]+Vector3.UP*6.2
        if actor.camera.is_position_behind(point): continue
        var d := actor.global_position.distance_to(battle.centers[i])
        var p := actor.camera.unproject_position(point).round()
        if p.x<45 or p.x>size.x-45 or d<6: continue
        p.y = clampf(p.y,261,size.y-215)
        if p.distance_to(size*.5)<95: p.y = size.y*.5-95
        for j in 5:
            var prev := p
            for other in placed:
                if absf(p.x-other.x)<82 and absf(p.y-other.y)<34: p.y -= 36
            if prev==p: break
        if p.y<155: continue
        placed.append(p)
        draw_rect(Rect2(p-Vector2(39,15),Vector2(78,30)),LIGHT)
        draw_rect(Rect2(p-Vector2(37,13),Vector2(74,26)),BG)
        draw_rect(Rect2(p-Vector2(37,13),Vector2(26,26)),Otisk.TEAMS[state.owners[i]])
        text_at(p-Vector2(24,0),"ABCDE"[i],26,15,LIGHT if state.owners[i]==0 else BG)
        text_at(p+Vector2(13,0),"%d m" % roundi(d),48,13,LIGHT)

func update_prompt(ui, actor:CityActor, match_state:Dictionary) -> void:
    var battle = game.domination
    var state = battle.state
    ui.markers.hide()
    ui.objective_bar.hide()
    ui.objective_detail.show()
    var i:int = battle.site_at(actor.global_position)
    var color:Color = Otisk.TEAMS[actor.team]
    if match_state.phase == CityRules.Phase.MATCH_RESULT:
        color = Otisk.TEAMS[match_state.winner] if match_state.winner else LIGHT
        ui.bomb_prompt.text = "VÍTĚZÍ "+Rules.TEAMS[match_state.winner].to_upper()
        ui.objective_detail.text = "%s   ·   Další zápas za %d s" % [match_state.reason,ceili(match_state.remaining)]
    elif match_state.phase == CityRules.Phase.WAITING:
        ui.bomb_prompt.text = "Čeká se na nasazení druhého týmu"
        ui.objective_detail.text = "Po nasazení začne zápas automaticky"
    elif i < 0:
        ui.bomb_prompt.text = "DOMINATION   /   "+Rules.TEAMS[actor.team].to_upper()
        ui.objective_detail.text = "Vstup do kruhu u vlajky   ·   Vlastní body  %d / 5" % state.owners.count(actor.team)
    else:
        var friendly:int = state.count(actor.team,i)
        var hostile:int = state.count(5-actor.team,i)
        var amount := absf(state.meters[i])
        var lowering:bool = state.owners[i]==5-actor.team or (state.owners[i]==0 and state.meters[i]*(1 if actor.team==2 else -1)<0)
        var verb := "NEUTRALIZACE" if lowering else "OBSAZOVÁNÍ"
        if state.owners[i]==actor.team: verb = "OBRANA"
        if friendly==hostile: verb = "VYROVNÁNO"
        elif hostile>friendly: verb = "PŘEVAHA SOUPEŘE"
        ui.bomb_prompt.text = "%s   /   %s   ·   %s" % ["ABCDE"[i],battle.labels[i],verb]
        ui.objective_detail.text = "Naši %d   ·   Soupeř %d   ·   %.1f×   ·   %d %%" % [friendly,hostile,Rules.rate(friendly-hostile),roundi((1-amount if lowering else amount)*100)]
        ui.objective_bar.show()
        ui.objective_bar.value = 1-amount if lowering else amount
        if hostile>friendly: color = Otisk.TEAMS[5-actor.team]
        ui.objective_bar.get_theme_stylebox("fill").bg_color = color
    ui.bomb_prompt.add_theme_color_override("font_color",color)
    queue_redraw()
