extends Control

const Otisk = preload("res://scripts/otisk.gd")
const Profile = preload("res://scripts/player_profile.gd")
const Rules = preload("res://scripts/domination/control.gd")
const INK := Color("1c1714")
const TEXT := Color("1c1714")
const MUTED := Color("5b5146")
const LINE := Color("85735d")
const MAP_CENTER := Vector2(405,387)
var zoom := 1.69
var center := Vector2(32,-5)
var map_id := ""
var battle
const SIDE := 850.0
const WIDTH := 362.0
var hud
var outlines:Dictionary
var selected := Rules.BASE
var hover := -2
var team := 2
var delay := 0.0
var deploy:Button
var loadout_choice:OptionButton
var kit_summary:Label
var kit_price:Label
var state
var origin:Vector2

func setup(ui) -> void:
    hud = ui
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_STOP
    deploy = hud.button("Nasadit",confirm,true)
    add_child(deploy)
    deploy.size = Vector2(WIDTH,56)
    loadout_choice=OptionButton.new()
    for i in 3:loadout_choice.add_item("Loadout %d" % (i+1))
    add_child(loadout_choice)
    loadout_choice.size=Vector2(WIDTH,42)
    loadout_choice.item_selected.connect(func(i):
        hud.game.settings.values.selected_loadout=i
        hud.game.settings.save())
    kit_summary=hud.label("",15,TEXT)
    add_child(kit_summary)
    kit_summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    kit_summary.size=Vector2(WIDTH,56)
    kit_price=hud.label("",15,MUTED)
    add_child(kit_price)
    hide()

func refresh(actor:CityActor, show_map:bool) -> void:
    if show_map:
        battle = hud.game.domination
    if show_map and (not visible or map_id!=hud.game.arena.map_id):
        if map_id!=hud.game.arena.map_id:
            outlines.clear()
            map_id = hud.game.arena.map_id
        if outlines.is_empty():
            var data:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s_tactical.json" % map_id))
            var focus:Array = data.get("center",[32,-5])
            center = Vector2(focus[0],focus[1])
            zoom = float(data.get("zoom",1.69))
            for key in ["boundary","roads","water","buildings"]:
                outlines[key] = []
                for polygon in ([data[key]] if key=="boundary" else data[key]):
                    var path := PackedVector2Array()
                    for v in polygon: path.append(project(Vector2(v[0],v[1])))
                    if key=="boundary":
                        outlines[key].append(path)
                    elif key=="roads":
                        outlines[key].append_array(Geometry2D.intersect_polyline_with_polygon(path,outlines.boundary[0]))
                    else:
                        for piece in Geometry2D.intersect_polygons(path,outlines.boundary[0]):
                            if piece.size()<3 or Geometry2D.triangulate_polygon(piece).is_empty(): continue
                            piece.append(piece[0])
                            outlines[key].append(piece)
            outlines.boundary[0].append(outlines.boundary[0][0])
        selected = Rules.BASE
        hover = -2
    visible = show_map
    if not visible: return
    origin = (size*.5-Vector2(608,369)).round()
    deploy.position = origin+Vector2(SIDE,674)
    loadout_choice.position=origin+Vector2(SIDE,510)
    kit_summary.position=origin+Vector2(SIDE,555)
    kit_price.position=origin+Vector2(SIDE,637)
    if not actor:
        deploy.hide()
        queue_redraw()
        return
    team = actor.team
    state = hud.game.domination.state
    delay = hud.game.domination.wait_left(actor.actor_id)
    deploy.show()
    loadout_choice.select(hud.game.settings.values.selected_loadout)
    var supported:bool = hud.game.is_host or hud.game.remote_round.get("profile_loadouts",false)
    loadout_choice.disabled=not supported
    var kit:Dictionary = hud.game.settings.values.loadouts[loadout_choice.selected]
    kit_summary.text=Profile.description(kit,hud.game.equipment)
    var price:=Profile.cost(kit,hud.game.equipment)
    kit_price.text="%d cr / %d cr" % [price,actor.credits]
    if price>actor.credits: kit_price.text+="  ·  omezená výbava"
    if not supported:
        kit_summary.text="Loadouty vyžadují aktualizaci serveru."
        kit_price.text="Server spravuje výbavu a kredity"
    deploy.disabled = delay>.00001 or not state.can_spawn(team,selected)
    if delay>.00001: deploy.text = "Nasazení za %.1f s" % delay
    elif deploy.disabled: deploy.text = "Bod je nedostupný"
    else: deploy.text = "NASADIT   /   "+("ZÁKLADNA" if selected==Rules.BASE else "ABCDE"[selected])
    if not deploy.disabled and state.uses_distant_spawn(team,selected): deploy.text += "   ·   30–50 m"
    queue_redraw()

func project(point:Vector2) -> Vector2:
    return MAP_CENTER+(point-center)*zoom

func slot_pos(i:int) -> Vector2:
    return project(battle.bases[team] if i<0 else battle.locations[i])

func item_rect(i:int) -> Rect2:
    return Rect2(SIDE,145+(i+1)*51,WIDTH,45)

func _gui_input(event:InputEvent) -> void:
    if not state or hud.paused or not (event is InputEventMouseMotion or event is InputEventMouseButton): return
    var mouse:Vector2 = event.position-origin
    hover = -2
    for i in range(-1,5):
        if slot_pos(i).distance_to(mouse)<31 or item_rect(i).has_point(mouse):
            hover = i
            break
    if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
        if state.can_spawn(team,hover):
            selected = hover
            hud.ui_audio.play()
            if event.double_click: confirm()
    mouse_default_cursor_shape = CURSOR_POINTING_HAND if state.can_spawn(team,hover) else CURSOR_ARROW
    queue_redraw()

func confirm() -> void:
    if visible and not hud.paused and state and delay<=.00001 and state.can_spawn(team,selected):
        hud.game.request_deployment(selected)

func caption(p:Vector2, value:String, px:int, tint:Color=TEXT, width:float=-1, align:int=HORIZONTAL_ALIGNMENT_LEFT) -> void:
    draw_string(hud.skin.heavy if px>21 else hud.skin.body,p,value,align,width,px,tint)

func badge(p:Vector2, i:int, color:Color, radius:float) -> void:
    var contrast:=INK if color==Otisk.PAPER else Otisk.PAPER
    if i == Rules.BASE:
        draw_rect(Rect2(p-Vector2.ONE*radius,Vector2.ONE*2*radius),color)
        draw_rect(Rect2(p-Vector2.ONE*radius,Vector2.ONE*2*radius),INK,false,1)
        draw_polyline(PackedVector2Array([p+Vector2(-8,4),p+Vector2(0,-4),p+Vector2(8,4)]),contrast,3,true)
    else:
        draw_rect(Rect2(p-Vector2.ONE*radius,Vector2.ONE*2*radius),color)
        draw_rect(Rect2(p-Vector2.ONE*radius,Vector2.ONE*2*radius),INK,false,1)
        caption(p+Vector2(-radius,6),"ABCDE"[i],17,contrast,2*radius,HORIZONTAL_ALIGNMENT_CENTER)

func _draw() -> void:
    var art:Texture2D=Otisk.ART
    var bounds:=Vector2(art.get_size())
    var s:=maxf(size.x/bounds.x,size.y/bounds.y)
    draw_texture_rect(art,Rect2((size-bounds*s)*.5,bounds*s),false)
    draw_rect(Rect2(Vector2.ZERO,size),Color("f9ead1d7"))
    if not state:
        caption(size*.5,"Připojuji se…",22)
        return
    draw_set_transform(origin)
    var own:Color = Otisk.TEAMS[team]
    for rect in [Rect2(SIDE-18,80,WIDTH+36,670),Rect2(0,80,808,614)]:
        draw_rect(Rect2(rect.position+Vector2(6,6),rect.size),INK)
        draw_rect(rect,Otisk.PAPER)
        draw_rect(rect,INK,false,2)
    caption(Vector2(0,20),hud.game.arena.map_title.get_slice(" · ",0).to_upper()+"     /     DOMINATION",16,hud.ACCENT)
    caption(Vector2(0,65),"NASAZENÍ",43)
    caption(Vector2(520,52),"%04d" % state.score[2],28,Otisk.TEAMS[2])
    caption(Vector2(612,49),"CÍL  %d" % Rules.LIMIT,16,MUTED)
    caption(Vector2(728,52),"%04d" % state.score[3],28,Otisk.TEAMS[3])

    draw_colored_polygon(outlines.boundary[0],Color("e5cfad"))
    for path in outlines.water: draw_colored_polygon(path,Color("679ca6"))
    for path in outlines.roads: draw_polyline(path,Color("f9ead1"),5.0,true)
    for path in outlines.buildings:
        draw_colored_polygon(path,Color("bba88e"))
        draw_polyline(path,Color("544d46"),1.1,true)
    for x in range(32,808,76): draw_line(Vector2(x,80),Vector2(x,694),Color(.12,.08,.04,.16))
    for y in range(113,694,76): draw_line(Vector2(0,y),Vector2(808,y),Color(.12,.08,.04,.16))
    draw_polyline(outlines.boundary[0],Color("584d40"),1.7,true)
    draw_rect(Rect2(0,80,808,614),LINE,false,1)
    caption(Vector2(25,118),"S",14)
    draw_line(Vector2(30,124),Vector2(30,161),TEXT,1.5)
    draw_line(Vector2(30,124),Vector2(25,136),TEXT,2)
    draw_line(Vector2(30,124),Vector2(35,136),TEXT,2)
    if map_id=="policka": caption(Vector2(631,657),"SYNSKÝ RYBNÍK",13,Color("1c1714"))
    draw_line(Vector2(637,675),Vector2(637+50*zoom,675),MUTED,2)
    caption(Vector2(743,679),"50 m",13,MUTED)
    caption(Vector2(0,727),"Dvojklik na bod nebo vyber bod a stiskni MEZERNÍK.",17,TEXT)
    caption(Vector2(622,727),"© ČÚZK · CC BY 4.0",14,MUTED)
    caption(Vector2(SIDE,20),"TVŮJ TÝM",15,MUTED)
    caption(Vector2(SIDE,61),Rules.TEAMS[team].to_upper(),31,own)
    draw_line(Vector2(SIDE,80),Vector2(SIDE+WIDTH,80),own,2)
    caption(Vector2(SIDE,128),"VYBER MÍSTO NASAZENÍ",16,hud.ACCENT)
    var hostile := project(battle.bases[5-team])
    badge(hostile,Rules.BASE,Otisk.TEAMS[5-team].darkened(.32),15)
    caption(hostile+Vector2(-55,36),"Cizí základna",13,Otisk.TEAMS[5-team],110,HORIZONTAL_ALIGNMENT_CENTER)
    for p:CityActor in hud.game.players.values():
        if p.team==team and p.alive:
            draw_circle(project(Vector2(p.position.x,p.position.z)),3.6,own)
    for i in range(-1,5):
        var owner:int = team if i<0 else state.owners[i]
        var color:Color = Otisk.TEAMS[owner]
        var available:bool = state.can_spawn(team,i)
        var active := selected==i and available
        var point := slot_pos(i)
        var row := item_rect(i)
        var name_text:String = "Základna" if i<0 else battle.labels[i]
        var status:String = "Stálá" if i<0 else ("Vlastní" if available else ("Nepřítel" if owner else "Neutrální"))
        if state.uses_distant_spawn(team,i): status = "30–50 m"
        draw_rect(row,Color("e3ccb1") if active or (i==hover and available) else Color("f0e2cc"))
        draw_rect(row,hud.ACCENT if active else LINE,false,2 if active else 1)
        badge(row.position+Vector2(29,22),i,color,15)
        caption(row.position+Vector2(57,28),name_text,17,TEXT if available else MUTED)
        caption(row.position+Vector2(255,27),status,14,MUTED if owner==0 else color,90,HORIZONTAL_ALIGNMENT_RIGHT)
        draw_rect(Rect2(point-Vector2(22,22),Vector2(44,44)),INK)
        badge(point,i,color,19)
        if active or (hover==i and available): draw_rect(Rect2(point-Vector2(27,27),Vector2(54,54)),hud.ACCENT,false,2.4)
        if i>=0 and absf(state.meters[i])>.001 and absf(state.meters[i])<.99999:
            draw_arc(point,22,-PI/2,-PI/2+TAU*absf(state.meters[i]),48,Otisk.TEAMS[2 if state.meters[i]>0 else 3],3,true)
    draw_line(Vector2(SIDE,460),Vector2(SIDE+WIDTH,460),LINE)
    caption(Vector2(SIDE,493),"VÝBAVA PRO NASAZENÍ",16,hud.ACCENT)
