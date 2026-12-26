extends CanvasLayer

const Otisk = preload("res://scripts/otisk.gd")
# Keep the saved/network identifiers independent of the order of the four tabs.
const MAP_IDS := ["policka","training","litomysl","kvetnice"]
const MAP_TABS := [0,2,3,1]
const INK = Otisk.INK
const PANEL = Otisk.PAPER
const TEXT = Otisk.INK
const MUTED = Otisk.MUTED
const ACCENT = Otisk.RED
const PAPER = Otisk.PAPER
var skin := Otisk.new()
var home_index:=0
var setup_view:Control
var lan_view:Control
var join_view:Control
var join_team_page:Control
var join_skin_page:Control
var join_wait_page:Control
var join_team_counts:Array[Label]=[]
var join_skin_buttons:Array[Button]=[]
var join_status:Label
var join_side_title:Label
var join_wait_text:Label
var join_preview
var join_team_index := 0
var join_skin_index := 0
var home_view:Control
var loading_view:Control
var setup_title:Label
var mode_hint:Label
var map_photo:TextureRect
var map_place:Label
var team_count:Label
var fuse_count:Label
var fuse_row:Control
var portrait:Control
var choices:Dictionary={}
var radar_caption:Label
var result_view:PanelContainer
var result_title:Label
var result_reason:Label
var score_red:Label
var ammo_reserve:Label
var knife_controls:Label
var last_alive:=[-1,-1]
var team_total:=[0,0]
var tally_timer:=0.0
var stats:Control
var shop_detail:VBoxContainer
var category_keys:Dictionary={}
var selected_item:String
var shop_title:Label
var shop_note:Label
var shop_price:Button
var shop_clock:Label
var game
var root: Control
var menu: Control
var profile_view: Control
var player_markers: Control
var death_caption:Label
const PlayerProfile = preload("res://scripts/player_profile.gd")
var main_actions: VBoxContainer
var match_setup: VBoxContainer
var connection_setup: VBoxContainer
var settings_panel
var credits_panel: Control
var menu_music: AudioStreamPlayer
var ui_audio: AudioStreamPlayer
var fps_text: Label
var shop_help: Label
var shop_footer: Label
var shop_autobuy: Button
var shop_rebuy: Button
var operator_select: OptionButton
var operator_card: PanelContainer
var operator_preview
var operator_name: Label
var selected_online := false
var quitting := false
var ingame: Control
var pause_panel: Control
var shop: Control
var score_panel: Control
var voice_panel: PanelContainer
var voice_status: Label
var voice_names: Label
var menu_status: Label
var notice_label: Label
var notice_left := 0.0
var map_select: OptionButton
var team_select: OptionButton
var mode_select: OptionButton
var difficulty: OptionButton
var team_size: SpinBox
var address: LineEdit
var saved_servers: OptionButton
var play_button: Button
var host_button: Button
var join_button: Button
var score: Label
var clock_text: Label
var phase_text: Label
var health_text: Label
var armor_text: Label
var ammo_text: Label
var equipped_text: Label
var credit_text: Label
var bomb_prompt: Label
var objective_bar: ProgressBar
var objective_detail: Label
var markers
var domination_overlay
var deployment
var top_panel:Control
var fuse_time: SpinBox
var buy_hint: Label
var feed: Label
var feed_lines: Array[String] = []
var feed_timer := 0.0
var crosshair: Control
var scope: Control
var white_flash: ColorRect
var damage_overlay: ColorRect
var night_overlay: ColorRect
var team_titles:Array[Label]=[]
var board_rows: Array=[[],[]]
var shop_balance: Label
var shop_rows: Dictionary = {}
var shop_fill: Dictionary = {}
var shop_list: VBoxContainer
var shop_category := "Pistole"
var shop_open := false
var paused := false
var night_on := false
var refresher := 0.0

func configure(controller) -> void:
    game = controller
    root = Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(root)
    skin.install(root)
    build_menu()
    build_hud()
    build_shop()
    build_pause()
    build_credits()
    settings_panel=preload("res://scripts/settings_menu.gd").new()
    root.add_child(settings_panel)
    settings_panel.setup(self)
    menu_music=AudioStreamPlayer.new()
    menu_music.bus="Music"
    var track=load("res://assets/menu_music.wav") as AudioStreamWAV
    track.loop_mode=AudioStreamWAV.LOOP_FORWARD
    track.loop_end=roundi(track.get_length()*track.mix_rate)
    menu_music.stream=track
    add_child(menu_music)
    ui_audio=AudioStreamPlayer.new()
    ui_audio.bus="Interface"
    ui_audio.stream=load("res://assets/ui_click.wav")
    add_child(ui_audio)
    fps_text=label("",14,PAPER,true)
    fps_text.name="FPSCounter"
    fps_text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    fps_text.add_theme_font_override("font",skin.mono)
    fps_text.add_theme_stylebox_override("normal",skin.box(INK,INK,4,0))
    root.add_child(fps_text)
    apply_preferences()
    show_menu()

func style(background:Color,border:Color=Otisk.LINE) -> StyleBoxFlat:
    return skin.sheet() if background==PAPER else skin.box(background,border)

func label(text: String, size: int = 20, color: Color = TEXT, centered: bool = false) -> Label:
    var l := Label.new()
    l.text=text
    if size>=20:l.add_theme_font_override("font",skin.heavy)
    l.add_theme_font_size_override("font_size",size)
    l.add_theme_color_override("font_color",color)
    l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
    l.mouse_filter=Control.MOUSE_FILTER_IGNORE
    return l

func button(text: String, callback: Callable, strong: bool = false) -> Button:
    var b:=Button.new()
    b.text=text
    b.custom_minimum_size=Vector2(0,47)
    b.add_theme_font_size_override("font_size",18)
    skin.paint(b,strong,strong)
    if strong:
        b.text=text.to_upper()
        b.add_theme_font_override("font",skin.heavy)
        b.add_theme_font_size_override("font_size",21)
    b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    b.focus_mode=Control.FOCUS_NONE
    b.pressed.connect(func():
        if is_instance_valid(ui_audio):ui_audio.play()
        callback.call())
    return b

func panel(parent: Control, a: Vector4, offsets: Vector4, background: Color=PANEL) -> PanelContainer:
    var p := PanelContainer.new()
    parent.add_child(p)
    p.anchor_left=a.x; p.anchor_top=a.y; p.anchor_right=a.z; p.anchor_bottom=a.w
    p.offset_left=offsets.x; p.offset_top=offsets.y; p.offset_right=offsets.z; p.offset_bottom=offsets.w
    p.add_theme_stylebox_override("panel",style(background))
    return p

func column(parent: Container, separation: int=8) -> VBoxContainer:
    var v:=VBoxContainer.new()
    v.add_theme_constant_override("separation",separation)
    parent.add_child(v)
    return v

func row(parent: Container, separation: int=10) -> HBoxContainer:
    var h:=HBoxContainer.new()
    h.add_theme_constant_override("separation",separation)
    parent.add_child(h)
    return h

func full_control() -> Control:
    var c:=Control.new()
    root.add_child(c)
    c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    c.mouse_filter=Control.MOUSE_FILTER_IGNORE
    return c

func block(parent:Control,a:Vector4,r:Vector4) -> Control:
    var node:=Control.new()
    parent.add_child(node)
    node.mouse_filter=Control.MOUSE_FILTER_IGNORE
    place(node,a,r)
    return node

func place(node:Control,a:Vector4,r:Vector4):
    node.anchor_left=a.x
    node.anchor_top=a.y
    node.anchor_right=a.z
    node.anchor_bottom=a.w
    node.offset_left=r.x
    node.offset_top=r.y
    node.offset_right=r.z
    node.offset_bottom=r.w

func backdrop(parent:Control,opacity:float=.77):
    skin.picture(parent,Otisk.ART)
    skin.shade(parent,opacity)

func heading(parent:Control,title:String,tag:String,back:Callable) -> Label:
    var b:=button("←   ZPĚT",back)
    parent.add_child(b)
    b.position=Vector2(0,13)
    b.size=Vector2(135,56)
    b.add_theme_font_override("font",skin.heavy)
    b.add_theme_font_size_override("font_size",22)
    var small:=label(tag,15,ACCENT)
    small.add_theme_font_override("font",skin.mono)
    parent.add_child(small)
    small.position=Vector2(161,1)
    var large:=label(title,47)
    parent.add_child(large)
    large.position=Vector2(160,16)
    return small

func frame(parent:Control) -> Control:
    return block(parent,Vector4(.5,.5,.5,.5),Vector4(-649,-394,649,394))

func mark(parent:Control):
    var badge:=block(parent,Vector4.ZERO,Vector4(1240,14,1296,70))
    badge.draw.connect(func():skin.crest(badge,Vector2(28,5),5.5))

func select_home(i:int):
    home_index=posmod(i,main_actions.get_child_count())
    for entry in main_actions.get_children():entry.queue_redraw()

func entry(title:String,cb:Callable):
    var i:=main_actions.get_child_count()
    var b:=button("",cb)
    b.accessibility_name=title
    b.custom_minimum_size=Vector2(430,55)
    for k in ["normal","hover","pressed","disabled","focus"]:
        b.add_theme_stylebox_override(k,StyleBoxEmpty.new())
    b.mouse_entered.connect(func():select_home(i))
    b.draw.connect(func():skin.home_row(b,i,title,i==home_index))
    main_actions.add_child(b)

func _unhandled_input(event:InputEvent):
    if not menu.visible or loading_view.visible or settings_panel.visible or not (event is InputEventKey and event.pressed):return
    if event.is_action_pressed("escape"):
        if credits_panel.visible:credits_panel.hide()
        elif join_view.visible:back_join()
        elif match_setup.visible and selected_online:show_connection()
        else:show_main_actions()
    elif main_actions.is_visible_in_tree() and not credits_panel.visible:
        match event.keycode:
            KEY_UP:select_home(home_index-1)
            KEY_DOWN:select_home(home_index+1)
            KEY_ENTER,KEY_KP_ENTER:
                if not event.echo:main_actions.get_child(home_index).pressed.emit()
            _:return
    else:return
    get_viewport().set_input_as_handled()

func build_menu() -> void:
    menu=full_control()
    skin.picture(menu,Otisk.ART)
    home_view=block(menu,Vector4(.068,.5,.068,.5),Vector4(0,-377,475,377))
    var logo:=block(home_view,Vector4.ZERO,Vector4(0,0,464,387))
    logo.draw.connect(func():skin.logo(logo))
    main_actions=VBoxContainer.new()
    home_view.add_child(main_actions)
    main_actions.position=Vector2(0,413)
    main_actions.add_theme_constant_override("separation",0)
    entry("NOVÁ HRA",func():show_setup(false))
    entry("HRA PO SÍTI",show_connection)
    entry("PROFIL HRÁČE",show_profile)
    entry("NASTAVENÍ",open_settings)
    entry("O HŘE",func():credits_panel.show())
    entry("UKONČIT HRU",quit_game)
    var version:=block(menu,Vector4(1,1,1,1),Vector4(-257,-87,-50,-46))
    version.rotation_degrees=-3.0
    version.draw.connect(func():skin.edition(version))
    setup_view=block(menu,Vector4(0,0,1,1),Vector4.ZERO)
    skin.shade(setup_view,.82)
    var canvas:=frame(setup_view)
    setup_title=heading(canvas,"NOVÁ HRA","MÍSTNÍ ZÁPAS",func():
        if selected_online:show_connection()
        else:show_main_actions())
    mark(canvas)
    var p=panel(canvas,Vector4.ZERO,Vector4(0,125,754,778))
    p.add_theme_stylebox_override("panel",skin.sheet(24,24))
    match_setup=column(p,14)
    map_select=OptionButton.new()
    map_select.add_item("Polička · Palackého náměstí")
    map_select.add_item("District Lab · výcvik")
    map_select.add_item("Litomyšl · Smetanovo náměstí")
    map_select.add_item("Květnice · Park Proutnice")
    map_select.custom_minimum_size.y=42
    setup_view.add_child(map_select)
    map_select.hide()
    mode_select=OptionButton.new()
    mode_select.add_item("Bomb · Položení a zneškodnění bomby")
    mode_select.add_item("Záchrana rukojmích")
    mode_select.add_item("Domination · 5 vlajek · až 20 proti 20")
    mode_select.custom_minimum_size.y=38
    setup_view.add_child(mode_select)
    mode_select.hide()
    team_select=OptionButton.new()
    team_select.add_item("Policie · obránci")
    team_select.add_item("Teroristé · útočníci")
    team_select.add_item("Divák · boti proti sobě")
    team_select.custom_minimum_size.y=38
    setup_view.add_child(team_select)
    team_select.hide()
    operator_select=OptionButton.new()
    operator_select.custom_minimum_size.y=38
    setup_view.add_child(operator_select)
    operator_select.hide()
    var map_names:=PackedStringArray()
    for i in MAP_TABS:
        map_names.append(map_select.get_item_text(i).get_slice(" · ",0))
    segments(match_setup,map_select,Array(map_names),MAP_TABS)
    var photo:=Control.new()
    photo.custom_minimum_size.y=176
    match_setup.add_child(photo)
    map_photo=skin.picture(photo,null)
    skin.print_photo(map_photo)
    var caption:=panel(photo,Vector4(0,1,1,1),Vector4(0,-42,0,0),Color("0a0b0dcc"))
    map_place=label("",17,PAPER)
    caption.add_child(map_place)
    segments(match_setup,mode_select,["Bomb","Záchrana rukojmích","Domination"])
    mode_hint=label("",16,MUTED)
    mode_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    mode_hint.custom_minimum_size.y=48
    match_setup.add_child(mode_hint)
    team_select.item_selected.connect(func(_i):refresh_operator_selection())
    refresh_operator_selection()
    team_size=SpinBox.new()
    team_size.min_value=1
    team_size.max_value=CityRules.MAX_TEAM
    team_size.value=3
    team_count=stepper("Počet hráčů",team_size,"%d na %d")
    var bot_row:=option_row("Obtížnost botů")
    difficulty=OptionButton.new()
    for title in ["Lehká","Normální","Těžká"]:difficulty.add_item(title)
    difficulty.select(game.bot_difficulty)
    setup_view.add_child(difficulty)
    difficulty.hide()
    segments(bot_row,difficulty,["Lehká","Normální","Těžká"])
    fuse_time=SpinBox.new()
    fuse_time.min_value=20
    fuse_time.max_value=60
    fuse_time.step=5
    fuse_time.value=game.config.bomb_time
    fuse_count=stepper("Odpočet bomby",fuse_time,"%d s")
    fuse_row=fuse_count.get_parent()
    mode_select.item_selected.connect(func(index):
        fuse_row.visible=index==0
        team_size.value=10 if index==2 else 3
        map_select.set_item_disabled(1,index==2)
        team_select.set_item_text(0,"Policie · modrá" if index==2 else "Policie · obránci")
        team_select.set_item_text(1,"Teroristé · oranžová" if index==2 else "Teroristé · útočníci"))
    map_select.item_selected.connect(func(_index):
        var id := selected_map()
        if not CityGame.supports_mode(id,selected_mode()):
            mode_select.select(0)
            mode_select.item_selected.emit(0)
        mode_select.set_item_disabled(2,not CityGame.supports_mode(id,"domination"))
        mode_select.set_item_disabled(1,not CityGame.supports_mode(id,"hostage")))
    mode_select.item_selected.connect(func(_i):update_setup())
    map_select.item_selected.connect(func(_i):
        update_setup()
        game.prefetch_selection())
    difficulty.item_selected.connect(func(_i):update_setup())
    operator_card=panel(canvas,Vector4.ZERO,Vector4(780,125,1298,778))
    operator_card.add_theme_stylebox_override("panel",skin.sheet(24,24))
    operator_card.rotation_degrees=.85
    var info=column(operator_card,14)
    segments(info,team_select,["Policie","Teroristé","Divák"])
    portrait=Control.new()
    portrait.size_flags_vertical=Control.SIZE_EXPAND_FILL
    info.add_child(portrait)
    portrait.draw.connect(func():
        var s:=portrait.size
        if team_select.selected==2:
            portrait.draw_rect(Rect2(Vector2.ZERO,s),Color("e4cbaa"))
            portrait.draw_arc(s*.5-Vector2(0,32),46,0,TAU,64,ACCENT,3,true)
            portrait.draw_circle(s*.5-Vector2(0,32),19,ACCENT)
            portrait.draw_string(skin.body,Vector2(0,s.y*.5+58),"←   Přepínání hráčů   →",HORIZONTAL_ALIGNMENT_CENTER,s.x,19,TEXT)
            return
        portrait.draw_rect(Rect2(Vector2.ZERO,s),Color("e4cbaa"))
        portrait.draw_circle(s*.5,minf(s.x,s.y)*.413,Otisk.VERMILION,true,-1,true))
    operator_preview=preload("res://scripts/operator_preview.gd").new()
    portrait.add_child(operator_preview)
    skin.print_photo(operator_preview)
    portrait.clip_contents=true
    place(operator_preview,Vector4(0,0,1,1),Vector4(-111,0,111,285))
    operator_select.item_selected.connect(func(_i):update_operator_preview())
    for direction in [-1,1]:
        var arrow:=button("‹" if direction<0 else "›",func():
            operator_select.select(posmod(operator_select.selected+direction,operator_select.item_count))
            update_operator_preview())
        arrow.add_theme_font_size_override("font_size",26)
        arrow.add_theme_color_override("font_color",ACCENT)
        portrait.add_child(arrow)
        var x:=10 if direction<0 else 408
        place(arrow,Vector4(0,.5,0,.5),Vector4(x,-25,x+50,25))
    var names:=panel(portrait,Vector4(0,1,1,1),Vector4(0,-72,0,0),Color("0b0c0dd9"))
    operator_name=label("",31,PAPER)
    names.add_child(operator_name)
    for i in MAP_TABS:
        if "--"+MAP_IDS[i] in OS.get_cmdline_user_args():
            map_select.select(i)
            map_select.item_selected.emit(i)
            break
    play_button=button("Založit zápas",func():
        game.config.bomb_time=fuse_time.value
        game.bot_difficulty=difficulty.selected
        game.selected_operator=operator_select.selected
        if team_select.selected!=2:
            game.settings.values.player_skin=operator_select.selected
            game.settings.save()
        game.start_local(selected_map(),int(team_size.value),selected_team(),selected_mode(),team_select.selected==2),true)
    play_button.text+="      →"
    info.add_child(play_button)
    host_button=button("Spustit LAN server",func():
        game.config.bomb_time=fuse_time.value
        game.bot_difficulty=difficulty.selected
        game.selected_operator=operator_select.selected
        if team_select.selected!=2:
            game.settings.values.player_skin=operator_select.selected
            game.settings.save()
        game.host_session(selected_map(),int(team_size.value),selected_team(),selected_mode()),true)
    info.add_child(host_button)
    lan_view=block(menu,Vector4(0,0,1,1),Vector4.ZERO)
    skin.shade(lan_view,.80)
    var lan=frame(lan_view)
    heading(lan,"HRA PO SÍTI","CITYSTRIKE    /    LAN",show_main_actions)
    mark(lan)
    var net=panel(lan,Vector4.ZERO,Vector4(0,145,630,710))
    net.add_theme_stylebox_override("panel",skin.sheet(32,28))
    connection_setup=column(net,20)
    connection_setup.add_child(label("MÍSTNÍ SÍŤ    /    UDP %d" % game.PORT,17,ACCENT))
    connection_setup.add_child(button("Vytvořit LAN server",func():show_setup(true),true))
    connection_setup.add_child(label("Připojení k serveru",17,MUTED))
    saved_servers=OptionButton.new()
    saved_servers.custom_minimum_size.y=45
    saved_servers.item_selected.connect(func(index):
        if index>0:
            address.text=saved_servers.get_item_text(index)
            address.grab_focus()
            address.caret_column=address.text.length())
    connection_setup.add_child(saved_servers)
    address=LineEdit.new();address.placeholder_text="IP adresa serveru";address.text="127.0.0.1";address.custom_minimum_size.y=45
    address.text_submitted.connect(func(value):game.join_session(value,true))
    connection_setup.add_child(address)
    join_button=button("Připojit",func():game.join_session(address.text,true));connection_setup.add_child(join_button)
    join_button.focus_mode=Control.FOCUS_ALL
    refresh_saved_servers()
    connection_setup.add_child(button("Zpět",show_main_actions))
    build_join_selection()
    menu_status=label("",15,ACCENT,true)
    menu_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    menu_status.add_theme_stylebox_override("normal",skin.box(PAPER,INK,10,5))
    menu_status.visible=false
    menu.add_child(menu_status)
    place(menu_status,Vector4(.5,1,.5,1),Vector4(-380,-39,380,-10))
    loading_view=full_control()
    backdrop(loading_view,.65)
    var load_box:=frame(loading_view)
    var text:=label("PŘÍPRAVA MAPY",54)
    text.position=Vector2(0,600)
    load_box.add_child(text)
    var bar:=ProgressBar.new()
    bar.indeterminate=true
    bar.show_percentage=false
    bar.position=Vector2(0,690)
    bar.size=Vector2(1298,10)
    bar.add_theme_stylebox_override("fill",skin.box(ACCENT,Color.TRANSPARENT,0,0))
    load_box.add_child(bar)
    loading_view.hide()

func build_join_selection() -> void:
    join_view=block(menu,Vector4(0,0,1,1),Vector4.ZERO)
    skin.shade(join_view,.82)
    var canvas:=frame(join_view)
    heading(canvas,"VSTUP DO ZÁPASU","CITYSTRIKE    /    LAN",back_join)
    mark(canvas)
    join_team_page=block(canvas,Vector4(0,0,1,1),Vector4.ZERO)
    var title:=label("VYBER STRANU",32)
    join_team_page.add_child(title)
    title.position=Vector2(0,130)
    for i in 2:
        var x:=float(i)*668.0
        var card:=panel(join_team_page,Vector4.ZERO,Vector4(x,198,x+630,581))
        card.add_theme_stylebox_override("panel",skin.sheet(32,32))
        var content:=column(card,22)
        content.alignment=BoxContainer.ALIGNMENT_CENTER
        var team_color:=Otisk.BLUE if i==0 else Otisk.RED
        content.add_child(label("CT" if i==0 else "T",64,team_color))
        content.add_child(label("POLICIE" if i==0 else "TERORISTÉ",32,TEXT))
        var count:=label("",20,MUTED)
        join_team_counts.append(count)
        content.add_child(count)
        var choose:=button("Vybrat CT   →" if i==0 else "Vybrat teroristy   →",func():show_join_skin(i),true)
        choose.focus_mode=Control.FOCUS_ALL
        content.add_child(choose)
    join_status=label("",21,TEXT)
    join_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    join_team_page.add_child(join_status)
    place(join_status,Vector4.ZERO,Vector4(0,619,1298,700))
    join_skin_page=block(canvas,Vector4(0,0,1,1),Vector4.ZERO)
    var left:=panel(join_skin_page,Vector4.ZERO,Vector4(0,125,630,778))
    left.add_theme_stylebox_override("panel",skin.sheet(32,32))
    var options:=column(left,22)
    join_side_title=label("",20,MUTED)
    options.add_child(join_side_title)
    options.add_child(label("VYBER SKIN",39))
    for i in 2:
        var choice:=button("",func():select_join_skin(i))
        choice.custom_minimum_size.y=84
        choice.focus_mode=Control.FOCUS_ALL
        choice.add_theme_font_size_override("font_size",28)
        join_skin_buttons.append(choice)
        options.add_child(choice)
    var spacer:=Control.new()
    spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL
    options.add_child(spacer)
    options.add_child(button("Změnit stranu",func():show_join_team()))
    var confirm:=button("Připojit do zápasu   →",func():
        game.confirm_join_identity(CityRules.DEFENDERS if join_team_index==0 else CityRules.ATTACKERS,join_skin_index),true)
    confirm.focus_mode=Control.FOCUS_ALL
    options.add_child(confirm)
    var right:=panel(join_skin_page,Vector4.ZERO,Vector4(668,125,1298,778))
    right.add_theme_stylebox_override("panel",skin.sheet(24,24))
    var preview_frame:=Control.new()
    right.add_child(preview_frame)
    preview_frame.clip_contents=true
    preview_frame.draw.connect(func():
        preview_frame.draw_rect(Rect2(Vector2.ZERO,preview_frame.size),Color("e4cbaa"))
        var team_color:=Otisk.BLUE if join_team_index==0 else Otisk.RED
        preview_frame.draw_circle(preview_frame.size*.5,minf(preview_frame.size.x,preview_frame.size.y)*.413,team_color))
    join_preview=preload("res://scripts/operator_preview.gd").new()
    preview_frame.add_child(join_preview)
    join_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    skin.print_photo(join_preview)
    join_wait_page=block(canvas,Vector4(0,0,1,1),Vector4.ZERO)
    var waiting:=panel(join_wait_page,Vector4.ZERO,Vector4(0,198,630,490))
    var waiting_content:=column(waiting,20)
    waiting_content.alignment=BoxContainer.ALIGNMENT_CENTER
    join_wait_text=label("PŘIPOJUJI SE",32,TEXT,true)
    waiting_content.add_child(join_wait_text)
    waiting_content.add_child(button("Zrušit připojení",func():game.leave_session()))
    join_view.hide()

func show_join_view() -> void:
    home_view.hide()
    setup_view.hide()
    lan_view.hide()
    join_view.show()
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func show_join_options(offer:Dictionary) -> void:
    for i in 2:
        var count:int=offer.humans.get(CityRules.DEFENDERS if i==0 else CityRules.ATTACKERS,0)
        join_team_counts[i].text="%d / %d hráčů" % [count,int(offer.limit)]
    join_status.text=str(offer.get("reason",""))
    show_join_team()

func show_join_team() -> void:
    show_join_view()
    join_wait_page.hide()
    join_skin_page.hide()
    join_team_page.show()

func show_join_skin(team_index:int) -> void:
    join_team_index=team_index
    join_side_title.text="CT   /   POLICIE" if team_index==0 else "T   /   TERORISTÉ"
    join_side_title.add_theme_color_override("font_color",Otisk.BLUE if team_index==0 else Otisk.RED)
    var names: Array = ["Štít","Filtr"] if team_index==0 else ["Zmije","Mráz"]
    for i in 2: join_skin_buttons[i].text=names[i]
    join_team_page.hide()
    join_skin_page.show()
    join_preview.get_parent().queue_redraw()
    select_join_skin(game.settings.values.player_skin)

func select_join_skin(index:int) -> void:
    join_skin_index=index
    for i in 2: skin.paint(join_skin_buttons[i],i==index)
    if DisplayServer.get_name()!="headless": join_preview.select(join_team_index,index)

func show_join_waiting(connecting:bool=false) -> void:
    show_join_view()
    join_skin_page.hide()
    join_team_page.hide()
    join_wait_page.show()
    join_wait_text.text="PŘIPOJUJI SE" if connecting else "ČEKÁM NA NASAZENÍ"

func back_join() -> void:
    if join_skin_page.visible: show_join_team()
    else: game.leave_session()

func option_row(title:String) -> HBoxContainer:
    match_setup.add_child(HSeparator.new())
    var line:=row(match_setup,7)
    var caption:=label(title,18)
    caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    line.add_child(caption)
    return line

func stepper(title:String,field:SpinBox,fmt:String) -> Label:
    setup_view.add_child(field)
    field.hide()
    var line:=option_row(title)
    line.add_child(button("‹",func():field.value-=field.step))
    var value:=label("",18,TEXT,true)
    value.custom_minimum_size.x=125
    line.add_child(value)
    var changed:=func(v):value.text=fmt % [int(v),int(v)] if fmt.contains("na") else fmt % int(v)
    field.value_changed.connect(changed)
    changed.call(field.value)
    line.add_child(button("›",func():field.value+=field.step))
    return value

func segments(parent:Container,field:OptionButton,titles:Array,order:Array=[]):
    var line:=row(parent,3)
    choices[field]={}
    for i in titles.size():
        var idx:int=i if order.is_empty() else order[i]
        var b:=button(titles[i],func():
            field.select(idx)
            field.item_selected.emit(idx))
        b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        b.add_theme_font_size_override("font_size",16)
        line.add_child(b)
        choices[field][idx]=b

func update_setup():
    for field in choices:
        for i in choices[field]:
            var b:Button=choices[field][i]
            b.disabled=field.is_item_disabled(i)
            skin.paint(b,field.selected==i)
    map_place.text=Otisk.PLACES[map_select.selected]
    map_photo.texture=load("res://assets/prulom/"+Otisk.MAPS[map_select.selected])
    mode_hint.text=["Útočníci pokládají bombu na A nebo B. Obránci mají obě místa ubránit.","Policie evakuuje rukojmí. Útočníci se jí v tom snaží zabránit.","Získej %d bodů nebo drž všech pět vlajek 10 sekund." % preload("res://scripts/domination/control.gd").LIMIT][mode_select.selected]
    fuse_row.visible=mode_select.selected==0

func update_operator_preview() -> void:
    if is_instance_valid(operator_card) and operator_card.is_visible_in_tree() and team_select.selected!=2:
        operator_name.text=operator_select.get_item_text(operator_select.selected).to_upper()
        operator_preview.select(team_select.selected,operator_select.selected)

func refresh_operator_selection() -> void:
    operator_select.clear()
    var spectator := team_select.selected == 2
    operator_select.disabled = spectator
    if is_instance_valid(operator_card):
        update_setup()
        portrait.queue_redraw()
        for child in portrait.get_children():
            if child is Button or child==operator_preview:child.visible=not spectator
        if spectator:operator_name.text="DIVÁK   /   BOTI PROTI SOBĚ"
    if spectator:
        operator_select.add_item("Bez postavy")
        return
    if team_select.selected==0:
        operator_select.add_item("Štít")
        operator_select.add_item("Filtr")
    else:
        operator_select.add_item("Zmije")
        operator_select.add_item("Mráz")
    operator_select.select(game.settings.values.player_skin)
    update_operator_preview()

func show_main_actions() -> void:
    if is_instance_valid(profile_view): profile_view.hide()
    if is_instance_valid(join_view): join_view.hide()
    home_view.show()
    setup_view.hide()
    lan_view.hide()
    main_actions.show()
    match_setup.hide()
    connection_setup.hide()


func profile_choice(parent:VBoxContainer, title:String, ids:Array, selected:String, change:Callable) -> OptionButton:
    parent.add_child(label(title,15,MUTED))
    var choice := OptionButton.new()
    choice.custom_minimum_size.y=42
    for id in ids:
        choice.add_item(str(game.equipment[id].name))
        choice.set_item_metadata(choice.item_count-1,id)
        if id==selected: choice.select(choice.item_count-1)
    choice.item_selected.connect(func(i):change.call(choice.get_item_metadata(i)))
    parent.add_child(choice)
    return choice

func show_profile() -> void:
    home_view.hide()
    if is_instance_valid(profile_view): profile_view.queue_free()
    profile_view=block(menu,Vector4(0,0,1,1),Vector4.ZERO)
    skin.shade(profile_view,.84)
    var canvas:=frame(profile_view)
    heading(canvas,"PROFIL HRÁČE","CITYSTRIKE",show_main_actions)
    var draft:Dictionary=game.settings.values.duplicate(true)
    var identity:=panel(canvas,Vector4.ZERO,Vector4(0,94,1298,213))
    var identity_row:=row(identity,16)
    var names:=VBoxContainer.new()
    names.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    identity_row.add_child(names)
    names.add_child(label("PŘEZDÍVKA",15,MUTED))
    var nickname:=LineEdit.new()
    nickname.text=draft.player_name
    nickname.max_length=24
    nickname.custom_minimum_size.y=42
    names.add_child(nickname)
    var skins:=VBoxContainer.new()
    skins.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    identity_row.add_child(skins)
    skins.add_child(label("ZÁKLADNÍ SKIN",15,MUTED))
    var choices:=OptionButton.new()
    choices.add_item("Štít / Zmije")
    choices.add_item("Filtr / Mráz")
    choices.select(draft.player_skin)
    choices.custom_minimum_size.y=42
    skins.add_child(choices)
    choices.item_selected.connect(func(i):draft.player_skin=i)
    var primaries:Array=[]
    var secondaries:Array=[]
    for id in game.equipment:
        if PlayerProfile.weapon_allowed(game.equipment,id,"primary"):primaries.append(id)
        if PlayerProfile.weapon_allowed(game.equipment,id,"secondary"):secondaries.append(id)
    for i in 3:
        var kit:Dictionary=draft.loadouts[i]
        var x:=float(i)*438.0
        var card:=panel(canvas,Vector4.ZERO,Vector4(x,232,x+422,712))
        var fields:=column(card,9)
        fields.add_child(label("LOADOUT  %02d" % (i+1),28,ACCENT))
        profile_choice(fields,"PRIMÁRNÍ ZBRAŇ",primaries,kit.primary,func(id):kit.primary=id)
        profile_choice(fields,"SEKUNDÁRNÍ ZBRAŇ",secondaries,kit.secondary,func(id):kit.secondary=id)
        fields.add_child(label("NŮŽ  ·  standardní výbava",16,TEXT))
        profile_choice(fields,"GRANÁT 1",PlayerProfile.GRENADES,kit.grenades[0],func(id):kit.grenades[0]=id)
        profile_choice(fields,"GRANÁT 2",PlayerProfile.GRENADES,kit.grenades[1],func(id):kit.grenades[1]=id)
        var armor_box:=CheckBox.new()
        armor_box.text="Kevlar  ·  %d cr" % int(game.equipment.armor.price)
        armor_box.button_pressed=kit.armor
        armor_box.toggled.connect(func(value):kit.armor=value)
        fields.add_child(armor_box)
    var profile_status:=label("",16,ACCENT)
    canvas.add_child(profile_status)
    profile_status.position=Vector2(0,747)
    var save_button:=button("ULOŽIT PROFIL",func():
        for i in 3:
            if draft.loadouts[i].primary==draft.loadouts[i].secondary:
                profile_status.text="Loadout %d: vyber dvě různé zbraně." % (i+1)
                return
        draft.player_name=nickname.text
        game.settings.values=game.settings.validated(draft)
        if game.settings.save()==OK:show_main_actions()
        else:profile_status.text="Profil se nepodařilo uložit.",true)
    canvas.add_child(save_button)
    place(save_button,Vector4.ZERO,Vector4(942,730,1298,785))

func show_setup(online:bool) -> void:
    selected_online=online
    home_view.hide()
    setup_view.show()
    lan_view.hide()
    setup_title.text="SERVER LAN" if online else "MÍSTNÍ ZÁPAS"
    main_actions.hide();connection_setup.hide();match_setup.show()
    play_button.visible=not online
    host_button.visible=online
    team_select.set_item_disabled(2,online)
    if online and team_select.selected == 2: team_select.select(0)
    refresh_operator_selection()
    game.prefetch_selection()


func show_connection() -> void:
    home_view.hide()
    setup_view.hide()
    lan_view.show()
    main_actions.hide()
    match_setup.hide()
    connection_setup.show()
    refresh_saved_servers()
    address.grab_focus()

func refresh_saved_servers() -> void:
    saved_servers.clear()
    saved_servers.add_item("Uložené servery")
    saved_servers.set_item_disabled(0,true)
    for saved in game.settings.values.server_history:
        saved_servers.add_item(saved)
    saved_servers.disabled=saved_servers.item_count==1
    if saved_servers.item_count>1:
        saved_servers.select(1)
        address.text=saved_servers.get_item_text(1)
    else:
        saved_servers.select(0)


func build_credits() -> void:
    credits_panel=full_control()
    backdrop(credits_panel)
    var p=panel(credits_panel,Vector4(.5,.5,.5,.5),Vector4(-380,-250,380,250))
    var c=column(p,24)
    c.alignment=BoxContainer.ALIGNMENT_CENTER
    c.add_child(label("CITYSTRIKE",40,ACCENT,true))
    c.add_child(label("Taktická týmová hra v reálných městech",22,TEXT,true))
    c.add_child(label("Godot 4 · macOS ARM64 · Metal",18,MUTED,true))
    c.add_child(label("Mapové podklady: © ČÚZK, CC BY 4.0",17,MUTED,true))
    c.add_child(label("Modely a herní obsah: CityStrike",17,MUTED,true))
    c.add_child(button("Zpět",func():credits_panel.hide(),true))
    credits_panel.hide()

func open_settings() -> void:
    if shop_open:close_shop()
    if game.active:
        paused=true
        pause_panel.hide()
    settings_panel.open()

func stop_audio() -> void:
    for player in game.find_children("*","AudioStreamPlayer",true,false):player.stop()
    for player in game.find_children("*","AudioStreamPlayer3D",true,false):player.stop()

func quit_game() -> void:
    if quitting:return
    quitting=true
    if game.active or game.networked:game.leave_session()
    game.set_physics_process(false)
    stop_audio()
    await get_tree().create_timer(.40).timeout
    await get_tree().process_frame
    get_tree().quit()

func settings_closed(from_pause:bool) -> void:
    game.settings.apply_audio()
    if from_pause and game.active:
        pause_panel.show()
        paused=true
    else:
        menu.show()
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func preview_audio(draft:Dictionary) -> void:
    var previous=game.settings.values
    game.settings.values=draft
    game.settings.apply_audio()
    game.settings.values=previous
    var player:=AudioStreamPlayer.new()
    player.bus="Effects"
    player.stream=load("res://assets/shot.wav")
    add_child(player)
    player.finished.connect(func():player.queue_free();game.settings.apply_audio())
    player.play()

func apply_preferences() -> void:
    var prefs=game.settings.values
    if is_instance_valid(fps_text):
        # The top of the radar and kill feed leave 22 logical pixels clear.
        var right:bool=prefs.fps_corner in [1,3]
        var bottom:bool=prefs.fps_corner>=2
        var x:=1.0 if right else 0.0
        var y:=1.0 if bottom else 0.0
        var left:=-94 if right else 8
        var top:=-21 if bottom else 3
        place(fps_text,Vector4(x,y,x,y),Vector4(left,top,left+86,top+18))
        fps_text.visible=prefs.show_fps
    if is_instance_valid(shop_help):shop_help.text="%s · mířidla / zoom AWP     %s · tlumič     %s · režim střelby     %s · přebít     %s · prohlédnout" % [game.settings.action_text("aim"),game.settings.action_text("suppressor"),game.settings.action_text("fire_mode"),game.settings.action_text("reload"),game.settings.action_text("inspect")]
    if is_instance_valid(shop_footer):shop_footer.text="%s zavřít · %s odhodit" % [game.settings.action_text("shop"),game.settings.action_text("drop")]
    if is_instance_valid(buy_hint):buy_hint.text=game.settings.action_text("shop") + "  NÁKUP"
    if is_instance_valid(crosshair):
        var colors=[Color("e3fae8"),Color("71f06f"),Color("f1d45c"),Color("6ce9f5")]
        for child in crosshair.get_children():child.color=colors[prefs.crosshair_color]
        crosshair.scale=Vector2.ONE*prefs.crosshair_size

func _process(_delta:float) -> void:
    if menu.visible:
        menu_status.visible=not menu_status.text.is_empty()
    if menu.visible and notice_left>0:
        notice_left-=_delta
        if notice_left<=0:menu_status.text=""
    if is_instance_valid(fps_text) and fps_text.visible:
        fps_text.text="%d FPS" % Engine.get_frames_per_second()

func selected_map() -> String:
    return MAP_IDS[map_select.selected]

func selected_mode() -> String:
    return ["bomb","hostage","domination"][mode_select.selected]

func selected_team() -> int:
    return CityRules.DEFENDERS if team_select.selected==0 else CityRules.ATTACKERS

func set_loading(value: bool) -> void:
    if is_instance_valid(play_button):
        play_button.disabled=value
        host_button.disabled=value
        join_button.disabled=value
    loading_view.visible=value
    if value:notice("Načítám mapu…")
    else:menu_status.text=""

func draw_vitals():
    var actor=game.view_actor()
    if not actor:return

    for i in 2:
        var value:float=actor.health if i==0 else actor.armor
        for j in 10:
            stats.draw_rect(Rect2(21+131*i+10*j,77,9,4),Otisk.VERMILION if value>10*j else Color("deceb9"))
    if actor.has_helmet:
        stats.draw_string(skin.mono,Vector2(266,28),"H",HORIZONTAL_ALIGNMENT_LEFT,-1,15,ACCENT)

func build_hud() -> void:
    ingame=full_control()
    markers=preload("res://scripts/bomb_markers.gd").new()
    markers.game=game
    ingame.add_child(markers)
    markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    markers.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var radar=preload("res://scripts/radar.gd").new()
    radar.game=game
    radar.position=Vector2(31,28)
    radar.size=Vector2(191,191)
    radar.rotation_degrees=-1.6
    radar.clip_contents=true
    radar.mouse_filter=Control.MOUSE_FILTER_IGNORE
    ingame.add_child(radar)
    radar_caption=label("",15,TEXT,true)
    radar_caption.add_theme_stylebox_override("normal",skin.sheet(3,7))
    ingame.add_child(radar_caption)
    place(radar_caption,Vector4.ZERO,Vector4(31,224,222,256))
    var top=panel(ingame,Vector4(.5,0,.5,0),Vector4(-209,23,209,82))
    top_panel=top
    top.rotation_degrees=-.7
    top.add_theme_stylebox_override("panel",skin.sheet(19,4))
    top.draw.connect(func():
        top.draw_rect(Rect2(144,0,130,top.size.y),INK)
        for i in 2:
            var color:=Otisk.BLUE if i==0 else Otisk.RED

            var x:int=i*277+70-team_total[i]*5
            for j in team_total[i]:
                top.draw_rect(Rect2(x+j*10,53,8,4),color if j<last_alive[i] else Color("dcc6af")))
    var line=row(top,8)
    line.alignment=BoxContainer.ALIGNMENT_CENTER
    score=label("",36,Otisk.BLUE,true)
    clock_text=label("02:00",34,PAPER,true)
    score_red=label("",36,Otisk.RED,true)
    for l in [score,clock_text,score_red]:
        l.add_theme_font_override("font",skin.display)
        l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        line.add_child(l)
    phase_text=label("",15,PAPER,true)
    ingame.add_child(phase_text)
    phase_text.add_theme_stylebox_override("normal",skin.box(INK,Color.TRANSPARENT,14,4))
    phase_text.add_theme_font_override("font",skin.mono)
    phase_text.grow_horizontal=Control.GROW_DIRECTION_BOTH
    place(phase_text,Vector4(.5,0,.5,0),Vector4(-62,86,62,115))
    buy_hint=label("",16,ACCENT,true)
    ingame.add_child(buy_hint)
    buy_hint.add_theme_stylebox_override("normal",skin.box(PANEL))
    place(buy_hint,Vector4(0,1,0,1),Vector4(196,-175,326,-137))
    stats=panel(ingame,Vector4(0,1,0,1),Vector4(31,-126,322,-32))
    stats.rotation_degrees=-1.6
    stats.add_theme_stylebox_override("panel",skin.sheet(17,5))
    var hp=row(stats,12)
    var plus:=label("+",45,ACCENT,true)
    hp.add_child(plus)
    health_text=label("100",45)
    hp.add_child(health_text)
    var shield:=Control.new()
    shield.custom_minimum_size.x=29
    hp.add_child(shield)
    shield.draw.connect(func():
        shield.draw_polyline(PackedVector2Array([Vector2(14,21),Vector2(26,26),Vector2(25,41),Vector2(14,50),Vector2(3,41),Vector2(2,26),Vector2(14,21)]),ACCENT,3,true)
        shield.draw_polyline(PackedVector2Array([Vector2(8,34),Vector2(13,39),Vector2(21,30)]),ACCENT,2,true))
    armor_text=label("0",45)
    hp.add_child(armor_text)
    for l in [health_text,armor_text]:
        l.add_theme_font_override("font",skin.display)
        l.custom_minimum_size.x=78
    stats.draw.connect(draw_vitals)
    credit_text=label("",19,PAPER,true)
    credit_text.add_theme_font_override("font",skin.mono)
    credit_text.add_theme_stylebox_override("normal",skin.box(INK,Color.TRANSPARENT,10,5))
    ingame.add_child(credit_text)
    place(credit_text,Vector4(0,1,0,1),Vector4(31,-175,182,-137))
    var right=panel(ingame,Vector4(1,1,1,1),Vector4(-290,-137,-31,-32))
    right.rotation_degrees=1.5
    right.grow_horizontal=Control.GROW_DIRECTION_BEGIN
    right.add_theme_stylebox_override("panel",skin.sheet(20,7))
    var rbox=column(right,1)
    equipped_text=label("",17,INK,true)
    rbox.add_child(equipped_text)
    knife_controls=label("",16,TEXT,true)
    knife_controls.hide()
    rbox.add_child(knife_controls)
    var rounds:=row(rbox,11)
    rounds.alignment=BoxContainer.ALIGNMENT_CENTER
    ammo_text=label("",49,Otisk.RED,true)
    ammo_text.add_theme_font_override("font",skin.display)
    rounds.add_child(ammo_text)
    ammo_reserve=label("",26,TEXT)
    rounds.add_child(ammo_reserve)
    var bullets:=Control.new()
    bullets.custom_minimum_size.x=35
    rounds.add_child(bullets)
    bullets.draw.connect(func():
        for i in 3:
            var x:=5+i*11
            bullets.draw_polyline(PackedVector2Array([Vector2(x,40),Vector2(x,25),Vector2(x+3,20),Vector2(x+6,25),Vector2(x+6,40),Vector2(x,40)]),ACCENT,1.5,true))
    var center=panel(ingame,Vector4(0.5,1,0.5,1),Vector4(-155,-109,155,-32),PANEL)
    center.grow_horizontal=Control.GROW_DIRECTION_BOTH
    center.grow_vertical=Control.GROW_DIRECTION_BEGIN
    var cbox=column(center,4)
    cbox.alignment=BoxContainer.ALIGNMENT_CENTER
    bomb_prompt=label("",18,ACCENT,true);cbox.add_child(bomb_prompt)
    objective_detail=label("",15,TEXT,true)
    cbox.add_child(objective_detail)
    objective_bar=ProgressBar.new();objective_bar.max_value=1.0;objective_bar.show_percentage=false;objective_bar.custom_minimum_size.y=9;cbox.add_child(objective_bar)
    var base := StyleBoxFlat.new()
    base.bg_color=Otisk.WASH
    var fill_style := StyleBoxFlat.new()
    fill_style.bg_color=ACCENT
    objective_bar.add_theme_stylebox_override("background",base)
    objective_bar.add_theme_stylebox_override("fill",fill_style)
    objective_bar.visible=false
    var textbar=panel(ingame,Vector4(0.5,0,0.5,0),Vector4(-240,130,240,175),PANEL)
    notice_label=label("",18,ACCENT,true);textbar.add_child(notice_label)
    textbar.hide()
    var fp=panel(ingame,Vector4(1,0,1,0),Vector4(-276,23,-31,68),PANEL)
    fp.grow_horizontal=Control.GROW_DIRECTION_BEGIN
    feed=label("",15,TEXT,true)
    fp.add_child(feed)
    fp.hide()
    scope=preload("res://weapons/scope.gd").new()
    ingame.add_child(scope)
    ingame.move_child(scope,0)
    scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    scope.mouse_filter=Control.MOUSE_FILTER_IGNORE
    scope.hide()
    crosshair=Control.new();ingame.add_child(crosshair);crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER);crosshair.mouse_filter=Control.MOUSE_FILTER_IGNORE
    crosshair.draw.connect(func():
        for dot in crosshair.get_children():
            crosshair.draw_rect(Rect2(dot.position-Vector2.ONE,dot.size+Vector2(2,2)),Color("000000ce")))
    for rect in [Rect2(-11,-1,7,2),Rect2(4,-1,7,2),Rect2(-1,-11,2,7),Rect2(-1,4,2,7),Rect2(-1,-1,2,2)]:
        var c:=ColorRect.new();c.color=Color(0.89,0.98,0.91,0.87);c.mouse_filter=Control.MOUSE_FILTER_IGNORE;c.position=rect.position;c.size=rect.size;crosshair.add_child(c)
    night_overlay=ColorRect.new();ingame.add_child(night_overlay);night_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);night_overlay.color=Color(0.14,0.75,0.28,0.13);night_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE;night_overlay.hide()
    damage_overlay=ColorRect.new()
    ingame.add_child(damage_overlay)
    # Render above the optics and scene, below the rest of the HUD.
    ingame.move_child(damage_overlay,1)
    damage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    damage_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var blood_material := ShaderMaterial.new()
    blood_material.shader=preload("res://scripts/damage_blood.gdshader")
    damage_overlay.material=blood_material
    damage_overlay.hide()
    white_flash=ColorRect.new();ingame.add_child(white_flash);white_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);white_flash.color=Color(1,1,1,0);white_flash.mouse_filter=Control.MOUSE_FILTER_IGNORE
    domination_overlay=preload("res://scripts/domination/overlay.gd").new()
    domination_overlay.game=game
    domination_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
    ingame.add_child(domination_overlay)
    domination_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ingame.move_child(domination_overlay,1)
    domination_overlay.hide()
    player_markers=preload("res://scripts/player_markers.gd").new()
    player_markers.game=game
    ingame.add_child(player_markers)
    player_markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    player_markers.mouse_filter=Control.MOUSE_FILTER_IGNORE
    deployment=preload("res://scripts/domination/deployment.gd").new()
    ingame.add_child(deployment)
    deployment.setup(self)
    death_caption=label("",24,PAPER,true)
    death_caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
    death_caption.add_theme_stylebox_override("normal",skin.box(INK,Color.TRANSPARENT,16,6))
    ingame.add_child(death_caption)
    place(death_caption,Vector4(.5,.18,.5,.18),Vector4(-270,-22,270,24))
    death_caption.hide()
    result_view=panel(ingame,Vector4(.5,.32,.5,.32),Vector4(-357,-78,357,78))
    result_view.add_theme_stylebox_override("panel",skin.sheet(20,14))
    var outcome:=column(result_view,3)
    outcome.alignment=BoxContainer.ALIGNMENT_CENTER
    result_title=label("",46,ACCENT,true)
    outcome.add_child(result_title)
    result_reason=label("",18,TEXT,true)
    outcome.add_child(result_reason)
    result_view.hide()
    voice_panel=panel(ingame,Vector4.ZERO,Vector4(31,294,295,330),PANEL)
    voice_panel.custom_minimum_size.x=264
    voice_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var voice_lines:=column(voice_panel,5)
    voice_lines.mouse_filter=Control.MOUSE_FILTER_IGNORE
    voice_status=label("",15,ACCENT)
    voice_status.clip_text=true
    voice_lines.add_child(voice_status)
    voice_names=label("",15,TEXT)
    voice_names.clip_text=true
    voice_lines.add_child(voice_names)
    voice_panel.hide()
    score_panel=panel(ingame,Vector4(.5,.5,.5,.5),Vector4(-590,-365,590,365))
    score_panel.add_theme_stylebox_override("panel",skin.sheet(30,20))
    var board:=column(score_panel,15)
    board.add_child(label("TABULKA ZÁPASU",38))
    var teams:=row(board,26)
    for i in 2:
        var side:=column(teams,6)
        side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        var title:=label("",26,Otisk.BLUE if i==0 else Otisk.RED)
        side.add_child(title)
        team_titles.append(title)
        var rows:=VBoxContainer.new()
        rows.add_theme_constant_override("separation",3)
        side.add_child(rows)
        for j in CityRules.MAX_TEAM:
            var board_line:=row(rows,6)
            var cols:Array[Label]=[]
            for width in [340,80,80]:
                var cell:=label("",17,TEXT,width==80)
                cell.custom_minimum_size=Vector2(width,25)
                cell.clip_text=true
                cols.append(cell)
                board_line.add_child(cell)
            board_rows[i].append(cols)
            board_line.hide()
    score_panel.hide()

func update_voice() -> void:
    voice_panel.visible=game.voice.session_available() and not paused
    if not voice_panel.visible: return
    var key:String=game.settings.action_text("team_voice")
    var status:=key+"  ·  TÝMOVÝ HLAS"
    var color:=MUTED
    if not game.settings.values.voice_enabled:
        status="TÝMOVÝ HLAS  ·  VYPNUTO"
    elif not game.voice.microphone_notice.is_empty():
        status=game.voice.microphone_notice
        color=ACCENT
    elif game.voice.microphone_active:
        status="VYSÍLÁM TÝMU" if game.voice.sending else "ČEKÁM NA MIKROFON"
        color=ACCENT
    if voice_status.text!=status:
        voice_status.text=status
        voice_status.add_theme_color_override("font_color",color)
    var names:PackedStringArray=game.voice.speaking_names()
    var has_speakers:=not names.is_empty()
    var speakers_text:="MLUVÍ\n"+"\n".join(names)
    if voice_names.text!=speakers_text or voice_names.visible!=has_speakers:
        voice_names.text=speakers_text
        voice_names.visible=has_speakers
        voice_panel.reset_size()

func refresh_board():
    for i in 2:
        var score_value:int=game.domination.state.score[i+2] if game.domination else int(game.state_for_hud().get("defenders" if i==0 else "attackers",0))
        var team_name:String=game.domination.Rules.TEAMS[i+2].to_upper() if game.domination else ["OBRÁNCI","ÚTOČNÍCI"][i]
        team_titles[i].text="%s   /   %d" % [team_name,score_value]
        var n:=0
        for p in game.players.values():
            if p.team!=i+2 or n>=board_rows[i].size():continue
            var cells=board_rows[i][n]
            cells[0].get_parent().show()
            cells[0].text=("›  " if p==game.local_actor() else "")+p.display_name+("" if p.alive else "   †")
            cells[0].add_theme_color_override("font_color",ACCENT if p==game.local_actor() else TEXT)
            cells[1].text="%d K" % p.kills
            cells[2].text="%d D" % p.deaths
            n+=1
        for j in range(n,board_rows[i].size()):board_rows[i][j][0].get_parent().hide()

func build_shop() -> void:
    shop=full_control()
    var dim=skin.shade(shop,.71)
    var blur:=ShaderMaterial.new()
    blur.shader=Shader.new()
    blur.shader.code="""
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
void fragment() {
    COLOR = vec4(mix(textureLod(scene, SCREEN_UV, 3.2).rgb, vec3(0.977,0.913,0.8), 0.74), 1.0);
}
"""
    dim.material=blur
    shop.visibility_changed.connect(func():
        if game.active:ingame.visible=not shop.visible)
    var canvas:=frame(shop)
    shop_clock=heading(canvas,"NÁKUP VÝBAVY","NÁKUPNÍ ZÓNA",close_shop)
    shop_balance=label("",34,ACCENT)
    shop_balance.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
    canvas.add_child(shop_balance)
    place(shop_balance,Vector4.ZERO,Vector4(950,15,1298,80))
    var categories=column(panel(canvas,Vector4.ZERO,Vector4(0,122,278,677)),9)
    for category in ["Pistole","Brokovnice","SMG","Pušky","Odstřelovací pušky","Kulomety","Vybavení","Munice"]:
        var b:=button("%02d   %s" % [categories.get_child_count()+1,category],func():select_category(category))
        b.alignment=HORIZONTAL_ALIGNMENT_LEFT
        b.add_theme_font_size_override("font_size",16)
        b.custom_minimum_size.y=57
        b.set_meta("list_entry",true)
        categories.add_child(b)
        category_keys[category]=b
    var items:=panel(canvas,Vector4.ZERO,Vector4(295,122,683,677))
    var scroll:=ScrollContainer.new()
    scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
    items.add_child(scroll)
    shop_list=VBoxContainer.new()
    shop_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    shop_list.add_theme_constant_override("separation",7)
    scroll.add_child(shop_list)
    var detail:=panel(canvas,Vector4.ZERO,Vector4(700,122,1298,677))
    detail.add_theme_stylebox_override("panel",skin.sheet(25,22))
    detail.rotation_degrees=-.75
    shop_detail=column(detail,10)
    var footer:=HBoxContainer.new()
    canvas.add_child(footer)
    place(footer,Vector4.ZERO,Vector4(0,707,1298,759))
    footer.add_theme_constant_override("separation",12)
    shop_autobuy=button("Automatický nákup",func():game.purchase("autobuy"))
    shop_rebuy=button("Opakovat nákup",func():game.purchase("rebuy"))
    footer.add_child(shop_autobuy)
    footer.add_child(shop_rebuy)
    shop_help=label("",14,MUTED,true)
    shop_help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    shop_help.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    footer.add_child(shop_help)
    shop_footer=label("",14,ACCENT,true)
    footer.add_child(shop_footer)
    select_category("Pistole")
    shop.hide()

func clear_list(parent:Container):
    for child in parent.get_children():
        parent.remove_child(child)
        child.queue_free()

func select_category(category:String) -> void:
    shop_category=category
    clear_list(shop_list)
    shop_list.get_parent().scroll_vertical=0
    shop_rows.clear()
    shop_fill.clear()
    for key in category_keys:skin.paint(category_keys[key],key==category)
    for id in game.equipment:
        var item=game.equipment[id]
        if str(item.category)!=category:continue
        var line=row(shop_list,4)
        var pick:=button(str(item.name),func():inspect_item(id))
        pick.set_meta("list_entry",true)
        pick.alignment=HORIZONTAL_ALIGNMENT_LEFT
        pick.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        pick.add_theme_font_size_override("font_size",16)
        pick.custom_minimum_size.y=55
        line.add_child(pick)
        var buy:=button("Koupit",func():game.purchase(id))
        buy.tooltip_text="Koupit · "+str(item.name)
        buy.custom_minimum_size.x=125
        buy.add_theme_font_size_override("font_size",15)
        line.add_child(buy)
        shop_rows[id]={"pick":pick,"button":buy,"detail":""}
    if category=="Munice":
        shop_fill.primary=button("Doplnit primární",func():game.purchase("primary_ammo_full"))
        shop_fill.secondary=button("Doplnit sekundární",func():game.purchase("secondary_ammo_full"))
        shop_list.add_child(shop_fill.primary)
        shop_list.add_child(shop_fill.secondary)
    if not shop_rows.is_empty():
        var actor=game.local_actor()
        var initial:String=shop_rows.keys()[0]
        if actor:
            for id in shop_rows:
                if game.equipment[id].get("model","") in CityModels.ANIMATED and game.equipment[id].get("team","both") in ["both","defenders" if actor.team==2 else "attackers"]:
                    initial=id
                    break
        inspect_item(initial)

func inspect_item(id:String):
    selected_item=id
    clear_list(shop_detail)
    for key in shop_rows:skin.paint(shop_rows[key].pick,key==id)
    var item:Dictionary=game.equipment[id]
    shop_title=label(str(item.get("caliber",shop_category)).to_upper(),16,ACCENT)
    shop_detail.add_child(shop_title)
    shop_detail.add_child(label(str(item.name).to_upper(),38))
    var wall:=PanelContainer.new()
    wall.size_flags_vertical=Control.SIZE_EXPAND_FILL
    wall.add_theme_stylebox_override("panel",skin.box(Otisk.WASH))
    shop_detail.add_child(wall)
    wall.draw.connect(func():
        wall.draw_circle(wall.size*.5,minf(wall.size.x,wall.size.y)*.44,Otisk.VERMILION,true,-1,true)
        for x in range(0,int(wall.size.x),36):wall.draw_line(Vector2(x,0),Vector2(x,wall.size.y),Color("1c171428"))
        for y in range(0,int(wall.size.y),36):wall.draw_line(Vector2(0,y),Vector2(wall.size.x,y),Color("1c171428")))
    if item.has("model"):
        add_shop_preview(wall,item.model)
    else:
        var glyph:=label({"primary_ammo":"▰ ▰ ▰","secondary_ammo":"▰ ▰","armor":"◇","helmet":"◈","nightvision":"◉ ◉","kit":"⊕"}.get(id,"+"),72,INK,true)
        wall.add_child(glyph)
    if item.has("reload"):
        var specs:=row(shop_detail,12)
        for stat in [["ZÁSOBNÍK",item.magazine],["REZERVA",item.reserve],["POŠKOZENÍ",item.damage],["PŘEBITÍ",("%.2f s" % item.reload).replace(".",",")]]:
            var col:=column(specs,0)
            col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
            col.add_child(label(stat[0],13,MUTED))
            col.add_child(label(str(int(stat[1])) if stat[1] is float else str(stat[1]),23))
    shop_note=label("",15,MUTED)
    shop_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    shop_detail.add_child(shop_note)
    shop_price=button("KOUPIT",func():game.purchase(id),true)
    shop_detail.add_child(shop_price)
    refresh_shop()

func refresh_shop() -> void:
    var actor=game.local_actor()
    if actor==null:return
    var dom:bool=game.domination!=null
    shop_balance.text="%d cr" % actor.credits
    shop_clock.text="DOMINATION" if dom else "NÁKUPNÍ ZÓNA"
    if dom:
        shop_clock.text+="    /    %.1f s" % float(game.state_for_hud().get("buy_remaining",0.0))
    elif game.is_host:
        var seconds:=maxi(0,ceili(game.rules.buy_deadline-game.now))
        shop_clock.text+="    /    %02d:%02d" % [seconds/60,seconds%60]
    for id in shop_rows:
        var item=game.equipment[id]
        var ui=shop_rows[id]
        var price=int(item.price)
        var available=true
        var text=""
        var team=str(item.get("team","both"))
        if team=="defenders" and actor.team!=CityRules.DEFENDERS or team=="attackers" and actor.team!=CityRules.ATTACKERS:available=false
        if item.slot in ["primary_ammo","secondary_ammo"]:
            var slot="primary" if item.slot=="primary_ammo" else "secondary"
            if actor.inventory.has(slot):
                var weapon=str(actor.inventory[slot]);var spec=game.equipment[weapon]
                price=int(spec.ammo_price)
                var left=maxi(0,int(spec.reserve)-int(actor.ammunition[weapon].reserve))
                text="%s · +%d ran · zásoba %d/%d" % [spec.caliber,mini(int(spec.magazine),left),int(actor.ammunition[weapon].reserve),int(spec.reserve)]
                available=int(actor.ammunition[weapon].reserve)<int(spec.reserve)
            else:
                available=false;text="Nejprve kup zbraň"
        elif item.has("magazine"):
            text=str(item.category)
            if actor.inventory.values().has(id):
                if item.has("max_carry") and int(actor.ammunition[id].mag)<int(item.max_carry):
                    text += " · %d/%d" % [int(actor.ammunition[id].mag),int(item.max_carry)]
                else:
                    text+=" · ve výbavě";available=false
        else:
            text="Výbava pro toto kolo"
            if id=="kit":
                text="Zneškodnění za %.0f s místo %.0f s" % [game.config.kit_defuse_time,game.config.defuse_time]
                if actor.has_kit:available=false;text="Již ve výbavě"
            if id=="armor" and actor.armor>=100:available=false;text="Brnění plné"
            if id=="helmet" and actor.armor>=100:
                if actor.has_helmet:available=false;text="Výbava kompletní"
                else:price=int(item.price)-int(game.equipment.armor.price)
            if id=="nightvision" and actor.nightvision:available=false;text="Již ve výbavě"
        if team=="attackers": text+=" · Útočníci"
        if team=="defenders": text+=" · Obránci"
        if item.get("model","") in ["pistol","smg","rifle","marksman","shotgun"]:text+=" · Vývojový model"
        if dom:
            available=available and id in ["armor","frag","flash","smoke"]
            if id in PlayerProfile.GRENADES:
                available=game.domination.grenade_count(actor)<2
                if not available: text="Dva granáty ve výbavě"
        ui.detail=text
        ui.button.text=("%d cr" % price) if available else "Nedostupné"
        ui.button.disabled=not available or price>actor.credits

    if shop_rows.has(selected_item):
        var selection=shop_rows[selected_item]
        shop_note.text=selection.detail
        shop_price.text=("KOUPIT     /     "+selection.button.text) if not selection.button.disabled else ("NEDOSTUPNÉ" if selection.button.text=="Nedostupné" else "MÁLO KREDITŮ    /    "+selection.button.text)
        shop_price.disabled=selection.button.disabled
    for slot in shop_fill:
        var control:Button=shop_fill[slot]
        if not actor.inventory.has(slot):
            control.disabled=true
            continue
        var weapon:String=actor.inventory[slot]
        var spec=game.equipment[weapon]
        var missing=maxi(0,int(spec.reserve)-int(actor.ammunition[weapon].reserve))
        var clips=mini(ceili(float(missing)/float(spec.magazine)),actor.credits/int(spec.ammo_price))
        control.text=("Doplnit primární" if slot=="primary" else "Doplnit sekundární")+" (%d cr)" % (clips*int(spec.ammo_price))
        control.disabled=dom or clips<=0

func add_shop_preview(content:Container,model:String) -> void:
    var preview:=TextureRect.new()
    preview.custom_minimum_size=Vector2(127,55)
    preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    content.add_child(preview)
    if model in CityModels.ANIMATED:
        preview.texture=load("res://weapons/"+model+"_shop.png")
        return
    if DisplayServer.get_name()=="headless":return
    var vp:=SubViewport.new()
    vp.size=Vector2i(720,320)
    vp.own_world_3d=true
    vp.transparent_bg=true
    vp.render_target_update_mode=SubViewport.UPDATE_ONCE
    preview.add_child(vp)
    var group:=Node3D.new()
    vp.add_child(group)
    var gun=CityModels.gun(model)
    group.add_child(gun)
    var camera:=Camera3D.new()
    group.add_child(camera)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=.37 if model in ["pistol","grenade"] else .62
    var target=Vector3(0,0,-.12 if model in ["pistol","grenade"] else -.28)
    camera.position=target+Vector3(1.0,.22,.11)
    camera.look_at(target)
    camera.current=true
    var sun:=DirectionalLight3D.new()
    group.add_child(sun)
    sun.rotation_degrees=Vector3(-38,-54,0)
    sun.light_energy=2.1
    var fill:=DirectionalLight3D.new()
    group.add_child(fill)
    fill.rotation_degrees=Vector3(-20,110,0)
    fill.light_energy=.75
    preview.texture=vp.get_texture()

func build_pause() -> void:
    pause_panel=full_control()
    var dark:=ColorRect.new();dark.color=Color("19130fc0");pause_panel.add_child(dark);dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var p=panel(pause_panel,Vector4(.5,.5,.5,.5),Vector4(-240,-225,240,225))
    p.rotation_degrees=-1
    var c=column(p,19);c.alignment=BoxContainer.ALIGNMENT_CENTER;c.add_child(label("PAUZA",48,TEXT,true));c.add_child(button("Pokračovat",func():toggle_pause(),true));c.add_child(button("Nastavení",open_settings));c.add_child(button("Ukončit zápas",func():game.leave_session()));c.add_child(button("Ukončit hru",quit_game))
    pause_panel.hide()

func show_game() -> void:
    var dom:bool = game.domination != null
    if is_instance_valid(game.arena):
        var i:=MAP_IDS.find(game.arena.map_id)
        radar_caption.text=Otisk.PLACES[i] if i>=0 else game.arena.map_title
    stats.queue_redraw()
    deployment.hide()
    death_caption.hide()
    deployment.state=null
    domination_overlay.visible=dom
    top_panel.visible=not dom
    phase_text.visible=not dom
    result_view.hide()
    tally_timer=0
    credit_text.visible=not dom
    voice_panel.hide()
    objective_bar.get_theme_stylebox("fill").bg_color=ACCENT
    score_panel.hide()
    markers.hide()
    feed_lines.clear()
    feed_timer=0.0
    feed.text=""
    feed.get_parent().hide()
    night_on=false
    night_overlay.hide()
    damage_overlay.hide()
    menu.hide();ingame.show();shop.hide();pause_panel.hide();shop_open=false;paused=false
    settings_panel.hide();credits_panel.hide();menu_music.stop()
    Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func show_menu() -> void:
    menu_status.text=""
    menu.show();ingame.hide();shop.hide();pause_panel.hide();shop_open=false;paused=false
    settings_panel.hide();credits_panel.hide();show_main_actions()
    if not quitting and not menu_music.playing:menu_music.play()
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func toggle_shop() -> void:
    if settings_panel.visible:return
    if shop_open:close_shop();return
    var state=game.state_for_hud()
    if not bool(state.get("can_buy_local",false)):
        notice("Nákup je dostupný po nasazení" if game.domination else "Nákup je dostupný v nákupní zóně během nákupní doby")
        return
    paused=false
    pause_panel.hide()
    shop_open=true
    var dom:bool=game.domination!=null
    shop_autobuy.visible=not dom
    shop_rebuy.visible=not dom
    for category in category_keys:
        category_keys[category].disabled=dom and category!="Vybavení"
    if dom:select_category("Vybavení")
    shop.show()
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
    refresh_shop()

func close_shop() -> void:
    if not shop_open:return
    shop_open=false;shop.hide()
    if game.active and not paused and not deployment.visible:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func toggle_pause() -> void:
    if settings_panel.visible:return
    if shop_open:close_shop();return
    paused=not paused;pause_panel.visible=paused
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if paused or deployment.visible else Input.MOUSE_MODE_CAPTURED

func notice(message:String) -> void:
    if is_instance_valid(menu_status) and menu.visible:menu_status.text=message
    if is_instance_valid(notice_label):
        notice_label.text=message
        notice_label.get_parent().show()
        notice_left=3.0

func killfeed(message:String) -> void:
    feed_lines.append(message)
    if feed_lines.size()>5:feed_lines.pop_front()
    feed.text="\n".join(feed_lines);feed.get_parent().show();feed_timer=8.0

func update_game(delta:float) -> void:
    update_voice()
    var state=game.state_for_hud()
    if game.game_mode == "bomb": game.bomb_feedback.update(game,state)
    var actor=game.view_actor()
    var seconds=maxi(0,ceili(float(state.get("remaining",0))))
    score.text="◈  %d" % int(state.get("defenders",0))
    score_red.text="%d  ▲" % int(state.get("attackers",0))
    clock_text.text="%02d:%02d" % [seconds/60,seconds%60]
    var phase=int(state.get("phase",0))
    var phases=["ČEKÁNÍ","NÁKUPNÍ FÁZE","KOLO PROBÍHÁ","BOMBA POLOŽENA","KONEC KOLA","KONEC ZÁPASU"]
    phase_text.text="KOLO %d · %s" % [int(state.get("round",0)),phases[clampi(phase,0,phases.size()-1)]]
    if phase==CityRules.Phase.COMBAT:phase_text.text="KOLO  %02d" % int(state.get("round",0))
    var local:CityActor = game.local_actor()
    var replaying:bool = game.death_replay.active()
    var edges := Vector4.ZERO
    if local and local.alive and not game.observing and not replaying:
        edges=local.damage_edges
    damage_overlay.visible=edges.length_squared()>0.0001 and not paused
    if damage_overlay.visible:
        (damage_overlay.material as ShaderMaterial).set_shader_parameter("edges",edges)
    buy_hint.visible=bool(state.get("can_buy_local",false)) and not replaying
    buy_hint.text=game.settings.action_text("shop")+("  %.1f s" % float(state.get("buy_remaining",0.0)) if game.domination else "  NÁKUP")
    if shop_open and not buy_hint.visible:close_shop()
    death_caption.visible=replaying
    if replaying:
        death_caption.text="ZABIL TĚ   %s" % game.death_replay.killer_name
        if game.death_replay.playing: death_caption.text="KILLCAM   /   %s   ·   %.1f s" % [game.death_replay.killer_name,maxf(0.0,5.0-game.death_replay.elapsed(game))]
    if game.domination:
        var show_map:bool = not game.observing and not replaying and phase!=CityRules.Phase.MATCH_RESULT and (not local or not local.alive)
        deployment.refresh(local,show_map)
        var desired = Input.MOUSE_MODE_VISIBLE if paused or shop_open or show_map or settings_panel.visible else Input.MOUSE_MODE_CAPTURED
        if Input.mouse_mode!=desired: Input.mouse_mode=desired
    player_markers.visible=actor!=null and actor.alive and not paused and not shop_open and not replaying
    player_markers.queue_redraw()
    if actor:
        var hp:=str(int(actor.health))
        var armor:=str(int(actor.armor))
        if hp!=health_text.text or armor!=armor_text.text or stats.get_meta("helmet",false)!=actor.has_helmet:
            stats.set_meta("helmet",actor.has_helmet)
            health_text.text=hp
            armor_text.text=armor
            health_text.add_theme_color_override("font_color",TEXT if actor.health>25 else Otisk.RED)
            stats.queue_redraw()
        credit_text.text="%d cr" % actor.credits
        var item=game.equipment.get(actor.equipped,{})
        equipped_text.text=str(item.get("name",""))
        var knife:bool = item.get("slot","")=="melee"
        ammo_text.get_parent().visible=not knife
        knife_controls.visible=knife
        if knife:
            equipped_text.text="%s   ·   NŮŽ" % game.settings.action_text("melee")
            knife_controls.text="%s   ·   Sek\n%s   ·   Bodnutí" % [game.settings.action_text("fire"),game.settings.action_text("aim")]
        var ammo=actor.ammunition.get(actor.equipped,{"mag":0,"reserve":0})
        ammo_text.text="—" if int(ammo.mag)<0 else str(int(ammo.mag))
        ammo_reserve.text="" if int(ammo.mag)<0 else "/  %d" % int(ammo.reserve)
        var h=actor.handling
        if actor.reload_left>0:equipped_text.text+=" · PŘEBÍJENÍ"
        elif h.action=="Attach":equipped_text.text+=" · NASAZUJI TLUMIČ"
        elif h.action=="Detach":equipped_text.text+=" · SNÍMÁM TLUMIČ"
        elif h.silenced():equipped_text.text+=" · TLUMIČ"
        elif h.kind=="glock":equipped_text.text+=" · DÁVKA" if h.bursting() else " · JEDNOTLIVĚ"
        elif actor.equipped=="economy_rifle":equipped_text.text+=" · DÁVKA" if h.bursting() else " · AUTO"
        elif h.scoped():equipped_text.text+=" · OPTIKA %d/2" % h.zoom
        if game.domination: domination_overlay.update_prompt(self,actor,state)
        else: objective_hud(actor,state,phase)
        scope.visible=h.scoped() and not shop_open and not paused
        crosshair.visible=actor.alive and (game.domination!=null or not objective_bar.visible) and not shop_open and not paused and not scope.visible and h.aim<0.92
        # Project the same tangent used by the server into the HUD canvas.
        var focal_length := ingame.size.y / (2.0*tan(deg_to_rad(actor.camera.fov)*0.5))
        var gap := clampf(actor.current_cone()*focal_length,3.0,ingame.size.y*0.16)
        for i in 4:
            crosshair.get_child(i).position=[Vector2(-11,-1),Vector2(4,-1),Vector2(-1,-11),Vector2(-1,4)][i]+[Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN][i]*(gap/crosshair.scale.x-4.0)
        if crosshair.visible:crosshair.queue_redraw()
        white_flash.color.a=clampf(actor.flash_left,0,1) if actor.alive else 0.0
        if Input.is_action_just_pressed("night") and actor.nightvision:night_on=not night_on
        night_overlay.visible=night_on and actor.nightvision and actor.alive
    if game.observing:
        bomb_prompt.text = "DIVÁK · " + (actor.display_name if actor else "Čekání na nasazení")
        objective_detail.text = str(state.reason) if phase in [CityRules.Phase.ROUND_RESULT,CityRules.Phase.MATCH_RESULT] else "←   Předchozí hráč     ·     Další hráč   →"
        night_overlay.hide()
        white_flash.color.a = 0
        objective_detail.show()
        objective_bar.hide()
        scope.hide()
        crosshair.hide()
        buy_hint.hide()
    result_view.visible=not replaying and phase in [CityRules.Phase.ROUND_RESULT,CityRules.Phase.MATCH_RESULT]
    if result_view.visible:
        var team:=int(state.get("winner",0))
        var winner:String=["REMÍZA","","OBRÁNCI","ÚTOČNÍCI"][team]
        if game.domination and team>=2:winner=game.domination.Rules.TEAMS[team].to_upper()
        var what:="ZÁPAS" if phase==CityRules.Phase.MATCH_RESULT else "KOLO"
        result_title.text=what+"   /   "+winner+(" VÍTĚZÍ" if team else "")
        result_reason.text=str(state.get("reason",""))
        notice_label.get_parent().hide()
    bomb_prompt.get_parent().get_parent().visible=not result_view.visible
    score_panel.visible=Input.is_action_pressed("scores") and not shop_open and not paused
    if score_panel.visible:
        refresh_board()
    if notice_left>0:
        notice_left-=delta
        if notice_left<=0:notice_label.get_parent().hide()
    tally_timer-=delta
    if not game.domination and tally_timer<=0:
        tally_timer=.2
        var live:=[0,0]
        var total:=[0,0]
        for player in game.players.values():
            var side:int=player.team-2
            if side<0 or side>1:continue
            total[side]+=1
            if player.alive:live[side]+=1
        if last_alive!=live or team_total!=total:
            last_alive=live
            team_total=total
            top_panel.queue_redraw()
    if feed_timer>0:
        feed_timer-=delta
        if feed_timer<=0:feed.get_parent().hide();feed_lines.clear()
    refresher+=delta
    if refresher>0.15 and shop_open:refresher=0;refresh_shop()

func objective_hud(actor:CityActor, state:Dictionary, phase:int) -> void:
    var live := phase in [CityRules.Phase.BRIEFING,CityRules.Phase.COMBAT,CityRules.Phase.PLANTED]
    var planted := phase == CityRules.Phase.PLANTED
    var bomb_mode:bool = state.get("mode","bomb")=="bomb"
    var progress := float(state.get("progress",0))
    var using := live and actor.alive and int(state.get("operator",0))==actor.actor_id and progress>0
    var defending := actor.team==CityRules.DEFENDERS
    var has_bomb := actor.actor_id==int(state.get("bomb_carrier",0))
    var use_key:String = game.settings.action_text("use")
    var site:int = game.arena.site_at(actor.global_position)
    var kit_time:float = game.config.kit_defuse_time if actor.has_kit else game.config.defuse_time
    var kit := "Se sadou" if actor.has_kit else "Bez sady"
    var tint := Otisk.RED if planted else INK
    markers.visible = bomb_mode and live and not using and not actor.handling.scoped()
    if markers.visible:
        markers.state = state
        markers.queue_redraw()
    objective_bar.visible = using
    objective_bar.value = progress
    objective_detail.text = ""
    if phase in [CityRules.Phase.ROUND_RESULT,CityRules.Phase.MATCH_RESULT]:
        var winners := ["Remíza","","Obránci vítězí","Útočníci vítězí"]
        bomb_prompt.text = winners[int(state.winner)].to_upper()
        objective_detail.text = state.reason
        tint = Otisk.BLUE if actor.team==int(state.winner) else Otisk.RED
    elif phase == CityRules.Phase.WAITING:
        bomb_prompt.text = "Čeká se na druhý tým"
    elif not actor.alive:
        bomb_prompt.text = "Vyřazen · sleduj tým do dalšího kola"
        if planted: objective_detail.text = "Bomba na " + "AB"[int(state.bomb_site)]
    elif not bomb_mode:
        bomb_prompt.text="Evakuuj rukojmí držením %s · %d/%d" % [use_key,int(state.get("rescued",0)),state.get("hostages",[]).size()] if defending else "Zabraň evakuaci rukojmích"
    elif using:
        var remaining := (1.0-progress)*(kit_time if planted else float(game.config.plant_time))
        bomb_prompt.text = ("ZNEŠKODŇOVÁNÍ" if planted else "POKLÁDÁNÍ") + "   /   %.1f s" % remaining
        tint = ACCENT
        if planted and remaining>=float(state.remaining):
            tint = Otisk.RED
            objective_detail.text = "Do výbuchu zbývá příliš málo času"
        else:
            objective_detail.text = (kit + "  ·  " if planted else "")+"Drž tlačítko a zůstaň stát"
    elif planted:
        var distance := actor.global_position.distance_to(state.bomb_pos)
        var location := "BOMBA  %s   /   %.1f m" % ["AB"[int(state.bomb_site)],distance]
        bomb_prompt.text = location
        if defending:
            var other := int(state.get("operator",0))
            if other != 0:
                objective_detail.text = "Spoluhráč zneškodňuje bombu · kryj ho"
            elif game.can_reach(actor,state.bomb_pos,game.config.defuse_radius):
                objective_detail.text = "Stůj a drž %s  ·  %s %.0f s" % [use_key,kit.to_lower(),kit_time]
            else:
                objective_detail.text = "Přibliž se k bombě  ·  %s %.0f s" % [kit.to_lower(),kit_time]
        elif float(state.remaining)<7 and distance<float(game.config.blast_radius):
            objective_detail.text = "Hrozí výbuch · ustup do bezpečí"
        else: objective_detail.text = "Zabraň obráncům ve zneškodnění"
    elif defending:
        bomb_prompt.text = "OBRANA   /   " + ("Hlídej " + "AB"[site] if site>=0 else "Hlídej A a B")
        objective_detail.text = "%s  ·  zneškodnění za %.0f s" % [kit,kit_time]
        tint = ACCENT
    elif bool(state.get("bomb_dropped",false)):
        var distance := actor.global_position.distance_to(state.bomb_pos)
        bomb_prompt.text = "BOMBA NA ZEMI   /   %.1f m" % distance
        objective_detail.text = "Stiskni %s pro sebrání" % use_key if distance<=float(game.config.pickup_radius) else "Dojdi k bombě a seber ji"
    elif has_bomb:
        if site>=0:
            tint = [Otisk.RED,Otisk.BLUE][site]
            bomb_prompt.text = "MÍSTO %s   /   Polož bombu" % "AB"[site]
            var key:String = game.settings.action_text("fire") if actor.equipped=="bomb" else use_key
            objective_detail.text = "Zastav se a drž %s  ·  %.0f s" % [held_button(key),game.config.plant_time]
        else:
            bomb_prompt.text = "NESEŠ BOMBU   /   Zvol A nebo B"
            objective_detail.text = "%s  Výběr bomby    ·    %s  Položit    ·    %d s" % [game.settings.action_text("bomb"),use_key,state.bomb_time]
            if actor.equipped=="bomb": objective_detail.text = "V kruhu drž %s   ·   %s  Odhodit" % [held_button(game.settings.action_text("fire")),game.settings.action_text("drop")]
    else:
        var carrier:CityActor = game.players.get(int(state.get("bomb_carrier",0)))
        bomb_prompt.text = "ÚTOK   /   Kryj nosiče bomby"
        if carrier: objective_detail.text = "%s  ·  %d m" % [carrier.display_name,roundi(actor.global_position.distance_to(carrier.global_position))]
    objective_detail.visible = not objective_detail.text.is_empty()
    bomb_prompt.add_theme_color_override("font_color",tint)
    clock_text.add_theme_color_override("font_color",Color("ff8569") if planted else PAPER)
    if planted: phase_text.text = "BOMBA  %s   /   DO VÝBUCHU" % "AB"[int(state.bomb_site)]

func held_button(key:String) -> String:
    return {"Myš levá":"levé tlačítko myši","Myš pravá":"pravé tlačítko myši","Myš střed":"kolečko myši"}.get(key,key)

