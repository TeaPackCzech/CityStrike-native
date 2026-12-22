extends Control

var hud
var game
var draft: Dictionary
var tabs: TabContainer
var status: Label
var waiting_action := ""
var bindings := {}
var video_resolution: OptionButton
var from_pause := false
var profile_choice:OptionButton
var scaler_choice:OptionButton
var video_detail:Label
var video_effects:Label

var nav:Array[Button]=[]
var tag:Label
var resolution:Label
var sample:TextureRect

func setup(owner_hud) -> void:
    hud = owner_hud
    game = hud.game
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud.backdrop(self)
    var canvas=hud.frame(self)
    tag=hud.heading(canvas,"NASTAVENÍ","CITYSTRIKE    /    VIDEO",close)
    hud.mark(canvas)
    var rail=hud.column(hud.panel(canvas,Vector4.ZERO,Vector4(0,125,221,409)),8)
    for title in ["Video","Audio","Myš a hra","Ovládání"]:
        var i:=nav.size()
        var key:Button=hud.button("%02d    %s" % [i+1,title],func():tabs.current_tab=i)
        key.custom_minimum_size.y=58
        key.alignment=HORIZONTAL_ALIGNMENT_LEFT
        nav.append(key)
        rail.add_child(key)
    tabs = TabContainer.new()
    tabs.tabs_visible=false
    canvas.add_child(tabs)
    hud.place(tabs,Vector4.ZERO,Vector4(242,125,1017,683))
    tabs.tab_changed.connect(sync_nav)
    var info=hud.column(hud.panel(canvas,Vector4.ZERO,Vector4(1036,125,1298,431)),12)
    sample=TextureRect.new()
    sample.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    sample.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
    sample.custom_minimum_size.y=173
    sample.texture=load("res://assets/prulom/policka-2-0.jpg")
    info.add_child(sample)
    info.add_child(hud.label("VÝSTUP",15,hud.ACCENT))
    resolution=hud.label("",29)
    info.add_child(resolution)
    status=hud.label("",16,hud.AMBER)
    status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    canvas.add_child(status)
    hud.place(status,Vector4.ZERO,Vector4(0,705,725,780))
    var footer=HBoxContainer.new()
    canvas.add_child(footer)
    footer.add_theme_constant_override("separation",15)
    footer.alignment=BoxContainer.ALIGNMENT_END
    hud.place(footer,Vector4.ZERO,Vector4(732,716,1294,774))
    footer.add_child(hud.button("Výchozí nastavení",reset_defaults))
    footer.add_child(hud.button("Zrušit",close))
    footer.add_child(hud.button("Použít   →",apply,true))
    hide()

func sync_nav(i:int):
    if i<0 or i>=nav.size():return
    tag.text="CITYSTRIKE    /    "+["VIDEO","AUDIO","MYŠ A HRA","OVLÁDÁNÍ"][i]
    for j in nav.size():hud.skin.paint(nav[j],j==i)

func open() -> void:
    from_pause = game.active
    waiting_action = ""
    draft = game.settings.values.duplicate(true)
    status.text = ""
    rebuild()
    show()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
    waiting_action = ""
    hide()
    hud.settings_closed(from_pause)

func reset_defaults() -> void:
    draft = game.settings.defaults()
    rebuild()
    status.text = "Výchozí hodnoty připraveny. Potvrď tlačítkem Použít."

func apply() -> void:
    waiting_action = ""
    var result: Error = game.settings.apply(game,draft)
    if result==ERR_DOES_NOT_EXIST:
        status.text="Vybraný monitor není připojený. Vyber dostupný monitor."
        return
    if result==ERR_UNAVAILABLE:
        status.text="Vybraný upscaler není dostupný. Vyber jinou metodu nebo nativní režim."
        return
    draft = game.settings.values.duplicate(true)
    update_profile()
    status.text = "Nastavení uloženo na externí disk." if result == OK else "Nastavení použito. Uložení na disk se nezdařilo (%s)." % error_string(result)

func section(name_value:String) -> VBoxContainer:
    var scroll := ScrollContainer.new()
    scroll.name = name_value
    tabs.add_child(scroll)
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    var col := VBoxContainer.new()
    col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    col.add_theme_constant_override("separation",10)
    scroll.add_child(col)
    return col

func field_row(parent:VBoxContainer, title: String) -> HBoxContainer:
    var line = hud.row(parent,12)
    line.custom_minimum_size.y = 47
    var cap = hud.label(title,16,hud.TEXT)
    cap.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    line.add_child(cap)
    return line

func choice(parent:VBoxContainer, title:String,key:String,options:Array,ids:Array=[]) -> OptionButton:
    var line = field_row(parent,title)
    var control := OptionButton.new()
    control.custom_minimum_size.x = 275
    for i in options.size(): control.add_item(str(options[i]),int(ids[i]) if not ids.is_empty() else i)
    if ids.is_empty(): control.select(int(draft[key]))
    else: control.select(ids.find(int(draft[key])))
    control.item_selected.connect(func(id): draft[key] = control.get_item_id(id))
    if key in game.settings.PROFILE_KEYS or key in ["resolution","window_mode","monitor"]: control.item_selected.connect(func(_index):update_profile())
    line.add_child(control)
    return control

func toggle(parent:VBoxContainer, title:String,key:String) -> void:
    var line=field_row(parent,title)
    var toggle_button := CheckButton.new()
    toggle_button.button_pressed = draft[key]
    toggle_button.toggled.connect(func(on):draft[key]=on)
    if key in game.settings.PROFILE_KEYS: toggle_button.toggled.connect(func(_on):update_profile())
    line.add_child(toggle_button)

func slider(parent:VBoxContainer,title:String,key:String,minimum:float,maximum:float,step:float,format_value:Callable) -> void:
    var line=field_row(parent,title)
    var control := HSlider.new()
    control.custom_minimum_size.x=300
    control.min_value=minimum
    control.max_value=maximum
    control.step=step
    control.value=draft[key]
    line.add_child(control)
    var value_label=hud.label(str(format_value.call(control.value)),17,hud.ACCENT,true)
    value_label.custom_minimum_size.x=84
    line.add_child(value_label)
    control.value_changed.connect(func(value):
        draft[key]=value
        value_label.text=str(format_value.call(value))
        if key=="render_scale":
            if value>=1: draft.upscaler=game.settings.NATIVE
            update_profile())

func prepare_120() -> void:
    if DisplayServer.get_name()=="headless":return
    var best:=-1
    var rate:=119.0
    for i in DisplayServer.get_screen_count():
        var hz:=DisplayServer.screen_get_refresh_rate(i)
        if hz>rate:
            best=i
            rate=hz
    if best<0:
        status.text="Pro tento profil je potřeba monitor s obnovovací frekvencí alespoň 120 Hz."
        return
    draft.merge({"monitor":best+1,"window_mode":2,"resolution":2,"fps_limit":120,"vsync":false},true)
    draft.merge(game.settings.profile(0,game.settings.NATIVE),true)
    rebuild()
    status.text="Monitor %d · %d Hz  /  Nativní Full HD · 100 %%  /  Výhradní celá obrazovka  /  Limit 120 FPS" % [best+1,roundi(rate)]

func choose_profile(index:int) -> void:
    if index<0 or index>=game.settings.SCALES.size():return
    var method:int=draft.upscaler
    if index>0 and method==game.settings.NATIVE:
        method=game.settings.METAL
    if index>0 and not game.settings.supported(method):
        status.text="Vyber podporovanou metodu zvětšení 3D obrazu."
        update_profile()
        return
    var target:Dictionary=game.settings.profile(index,method)
    if index==0:
        draft.merge(target,true)
    else:
        draft.upscaler=target.upscaler
        draft.render_scale=target.render_scale
    status.text="Profil připravený. Změny potvrď tlačítkem Použít."
    rebuild()

func update_profile() -> void:
    var preset:int=game.settings.profile_index(draft)
    profile_choice.select(preset if preset>=0 else game.settings.PROFILE_NAMES.size())
    scaler_choice.select(scaler_choice.get_item_index(draft.upscaler))
    var size_px:Vector2i=game.settings.output_size(draft)
    var internal:=Vector2i(Vector2(size_px)*float(draft.render_scale))
    resolution.text="%d × %d" % [size_px.x,size_px.y]
    video_detail.text="3D   %d × %d     →     Výstup a HUD   %d × %d" % [internal.x,internal.y,size_px.x,size_px.y]
    var off:PackedStringArray=[]
    for effect in [["shadows","stíny"],["ssao","SSAO"],["glow","záře"],["reflections","zrcadlení vody"]]:
        if not draft[effect[0]]:off.append(effect[1])
    video_effects.text="MSAA %s    ·    FXAA %s    ·    %s" % [["vypnuto","2×","4×"][draft.msaa],"zapnuto" if draft.fxaa else "vypnuto","Všechny efekty prostředí" if off.is_empty() else "Vypnuto — "+", ".join(off)]
    if draft.render_scale<1.0:video_detail.text+="    ·    Nižší rozlišení scény"
    if not game.settings.supported(draft.upscaler):video_detail.text="Tento upscaler není na zařízení dostupný."

func build_profiles(video:VBoxContainer) -> void:
    var line=field_row(video,"Rozlišení 3D · profil")
    if DisplayServer.get_name()!="headless":
        var fast=hud.button("Připravit pro 120 Hz",prepare_120)
        fast.name="Prepare120"
        fast.tooltip_text="Nastaví nejrychlejší monitor a nativní Full HD se všemi efekty. Potvrď tlačítkem Použít."
        video.add_child(fast)
    profile_choice=OptionButton.new()
    profile_choice.custom_minimum_size.x=300
    for title in game.settings.PROFILE_NAMES:profile_choice.add_item(title)
    profile_choice.add_item("Vlastní")
    profile_choice.set_item_disabled(game.settings.PROFILE_NAMES.size(),true)
    profile_choice.item_selected.connect(choose_profile)
    line.add_child(profile_choice)
    scaler_choice=choice(video,"Zvětšení 3D obrazu", "upscaler",["Bez / bilineární","Apple MetalFX Spatial","AMD FSR 1"],[game.settings.NATIVE,game.settings.METAL,game.settings.FSR])
    scaler_choice.custom_minimum_size.x=300
    for i in scaler_choice.item_count:
        scaler_choice.set_item_disabled(i,not game.settings.supported(scaler_choice.get_item_id(i)))
    scaler_choice.item_selected.connect(func(_id):
        if draft.upscaler!=game.settings.NATIVE and draft.render_scale>=1.0:
            draft.render_scale=.77
            rebuild())
    video_detail=hud.label("",17,hud.ACCENT,true)
    video_effects=hud.label("",16,hud.MUTED)
    video_effects.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    video_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    video.add_child(video_detail)
    video.add_child(video_effects)
    update_profile()

func rebuild() -> void:
    var selected = tabs.current_tab
    for child in tabs.get_children(): tabs.remove_child(child);child.queue_free()
    bindings.clear()
    var video=section("Video")
    build_profiles(video)
    var monitors:=["Aktuální monitor"]
    if DisplayServer.get_name()!="headless":
        for i in DisplayServer.get_screen_count():
            monitors.append("Monitor %d   ·   %d Hz" % [i+1,roundi(DisplayServer.screen_get_refresh_rate(i))])
        if draft.monitor>=monitors.size():
            status.text="Uložený monitor není připojený. Hra teď používá aktuální monitor."
            draft.monitor=0
    choice(video,"Monitor","monitor",monitors)
    var display=choice(video,"Režim obrazovky","window_mode",["Okno","Celá obrazovka","Výhradní celá obrazovka"])
    video_resolution=choice(video,"Rozlišení výstupu","resolution",["1280 × 800","1440 × 900","1920 × 1080","2560 × 1440"])
    video_resolution.disabled = draft.window_mode == 1
    display.item_selected.connect(func(index):video_resolution.disabled=index==1)
    toggle(video,"Vertikální synchronizace (VSync)","vsync")
    choice(video,"Limit FPS","fps_limit",["Bez limitu","30","60","90","120","144","240"],[0,30,60,90,120,144,240])
    slider(video,"Rozlišení 3D vykreslení","render_scale",.5,1.0,.01,func(v):return "%d %%" % roundi(v*100))
    choice(video,"Vyhlazování hran MSAA","msaa",["Vypnuto","2×","4×"])
    toggle(video,"Vyhlazování FXAA","fxaa")
    toggle(video,"Dynamické stíny","shadows")
    toggle(video,"Kontaktní stíny (SSAO)","ssao")
    toggle(video,"Záře jasných ploch","glow")
    toggle(video,"Zrcadlení města na hladině","reflections")
    slider(video,"Jas","brightness",.7,1.5,.05,func(v):return "%d %%" % roundi(v*100))
    slider(video,"Zorné pole","fov",65,100,1,func(v):return "%d°" % roundi(v))
    toggle(video,"Zobrazovat FPS","show_fps")
    var audio=section("Audio")
    for item in [["Hlavní hlasitost","master"],["Zbraně a prostředí","effects"],["Hudba menu","music"],["Rozhraní","interface"],["Hlasitost spoluhráčů","voice"]]:
        slider(audio,item[0],item[1],0,1,.05,func(v):return "%d %%" % roundi(v*100))
    toggle(audio,"Týmová hlasová komunikace","voice_enabled")
    slider(audio,"Citlivost mikrofonu","voice_gain",.25,3.0,.05,func(v):return "%d %%" % roundi(v*100))
    var voice_help=hud.label("Ve hře po síti drž klávesu týmového hlasu. Hra používá systémový mikrofon. Klávesu změníš v Ovládání.",15,hud.MUTED)
    voice_help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    audio.add_child(voice_help)
    audio.add_child(hud.button("Přehrát ukázku efektu",func():hud.preview_audio(draft)))
    var mouse=section("Myš a hra")
    slider(mouse,"Citlivost myši","sensitivity",.1,3,.05,func(v):return "%.2f" % v)
    toggle(mouse,"Invertovat svislý pohyb","invert_y")
    slider(mouse,"Velikost zaměřovače","crosshair_size",.6,1.8,.1,func(v):return "%.1f×" % v)
    choice(mouse,"Barva zaměřovače","crosshair_color",["Světlá","Zelená","Žlutá","Azurová"])
    var name_row=field_row(mouse,"Jméno hráče")
    var name_input:=LineEdit.new()
    name_input.custom_minimum_size.x=275
    name_input.max_length=24
    name_input.text=draft.player_name
    name_input.text_changed.connect(func(value):draft.player_name=value)
    name_row.add_child(name_input)
    var keys=section("Ovládání")
    keys.add_child(hud.label("Klikni na přiřazení a stiskni novou klávesu nebo tlačítko myši. Esc zruší výběr.",15,hud.MUTED))
    for action in game.settings.ACTIONS:
        var line=field_row(keys,game.settings.ACTIONS[action][0])
        var b=hud.button(game.settings.binding_text(draft.bindings[action]),func():capture(action))
        b.custom_minimum_size.x=275
        line.add_child(b)
        bindings[action]=b
    keys.add_child(hud.label("Escape · menu / zavřít nabídku",17,hud.MUTED))
    tabs.current_tab=clampi(selected,0,tabs.get_tab_count()-1)
    sync_nav(tabs.current_tab)

func capture(action:String) -> void:
    if not waiting_action.is_empty(): bindings[waiting_action].text=game.settings.binding_text(draft.bindings[waiting_action])
    waiting_action=action
    bindings[action].text="Stiskni klávesu…"
    status.text="Přiřazení ovládání · Escape zruší výběr"

func _input(event:InputEvent) -> void:
    if not visible: return
    if waiting_action.is_empty():
        if event.is_action_pressed("escape"):
            close()
            get_viewport().set_input_as_handled()
        return
    var next: Dictionary = {}
    if event is InputEventKey and event.pressed and not event.echo:
        if event.physical_keycode == KEY_ESCAPE:
            bindings[waiting_action].text=game.settings.binding_text(draft.bindings[waiting_action])
            waiting_action=""
            status.text="Přiřazení zrušeno"
            get_viewport().set_input_as_handled()
            return
        next={"type":"key","code":int(event.physical_keycode)}
    elif event is InputEventMouseButton and event.pressed:
        next={"type":"mouse","code":int(event.button_index)}
    if next.is_empty():return
    if waiting_action=="team_voice" and not game.settings.holdable_voice_binding(next):
        status.text="Pro týmový hlas vyber klávesu nebo tlačítko, které lze držet."
        get_viewport().set_input_as_handled()
        return
    # Swap a duplicate binding, so every action remains reachable.
    for action in draft.bindings:
        if action!=waiting_action and draft.bindings[action]==next:
            if action=="team_voice" and not game.settings.holdable_voice_binding(draft.bindings[waiting_action]):
                status.text="Týmový hlas vyžaduje klávesu nebo tlačítko, které lze držet."
                get_viewport().set_input_as_handled()
                return
            draft.bindings[action]=draft.bindings[waiting_action].duplicate()
            bindings[action].text=game.settings.binding_text(draft.bindings[action])
            break
    draft.bindings[waiting_action]=next
    bindings[waiting_action].text=game.settings.binding_text(next)
    waiting_action=""
    status.text="Přiřazení připraveno"
    get_viewport().set_input_as_handled()
