extends Control

var hud
var game
var draft: Dictionary
var tabs: TabContainer
var status: Label
var waiting_action := ""
var bindings := {}
var video_resolution: OptionButton
var msaa_choice:OptionButton
var from_pause := false
class QualityPicker extends HBoxContainer:
    signal item_selected(index:int)

    func choose(index:int) -> void:
        item_selected.emit(index)

var profile_choice:QualityPicker
var quality_context:Label
var scale_slider:HSlider
var scale_value:Label
var scaler_buttons:Dictionary={}
var preferred_scaler:int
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
    tag=hud.heading(canvas,"NASTAVENÍ","CITYSTRIKE    /    OBRAZ",close)
    hud.mark(canvas)
    var rail=hud.column(hud.panel(canvas,Vector4.ZERO,Vector4(0,125,221,409)),8)
    for title in ["Obraz","Audio","Myš a hra","Ovládání"]:
        var i:=nav.size()
        var key:Button=hud.button("%02d    %s" % [i+1,title],func():tabs.current_tab=i)
        key.custom_minimum_size.y=58
        key.alignment=HORIZONTAL_ALIGNMENT_LEFT
        key.set_meta("list_entry",true)
        nav.append(key)
        rail.add_child(key)
    tabs = TabContainer.new()
    tabs.tabs_visible=false
    canvas.add_child(tabs)
    hud.place(tabs,Vector4.ZERO,Vector4(242,125,1017,683))
    tabs.tab_changed.connect(sync_nav)
    var info=hud.column(hud.panel(canvas,Vector4.ZERO,Vector4(1036,125,1298,431)),12)
    info.get_parent().rotation_degrees=1.2
    sample=TextureRect.new()
    sample.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    sample.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
    sample.custom_minimum_size.y=173
    sample.texture=load("res://assets/prulom/policka-2-0.jpg")
    info.add_child(sample)
    info.add_child(hud.label("VÝSTUP",15,hud.ACCENT))
    resolution=hud.label("",29)
    info.add_child(resolution)
    status=hud.label("",16,hud.ACCENT)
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
    var apply_button=hud.button("Použít   →",apply,true)
    apply_button.name="ApplySettings"
    footer.add_child(apply_button)
    hide()

func sync_nav(i:int):
    if i<0 or i>=nav.size():return
    tag.text="CITYSTRIKE    /    "+["OBRAZ","AUDIO","MYŠ A HRA","OVLÁDÁNÍ"][i]
    for j in nav.size():hud.skin.paint(nav[j],j==i)

func open() -> void:
    from_pause = game.active
    waiting_action = ""
    draft = game.settings.values.duplicate(true)
    preferred_scaler = game.settings.METAL if draft.upscaler==game.settings.NATIVE else draft.upscaler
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
    preferred_scaler = game.settings.METAL
    rebuild()
    status.text = "Výchozí hodnoty připraveny. Potvrď tlačítkem Použít."

func apply() -> void:
    waiting_action = ""
    var result: Error = game.settings.apply(game,draft)
    if result==ERR_DOES_NOT_EXIST:
        status.text="Vybraný monitor není připojený. Vyber dostupný monitor."
        return
    if result==ERR_UNAVAILABLE:
        status.text="Vybraný upscaler nebo měřítko není dostupné. Vyber jinou metodu nebo měřítko."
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
    if key in game.settings.PROFILE_KEYS or key in ["resolution","window_mode","monitor","fps_limit"]: control.item_selected.connect(func(_index):update_profile())
    line.add_child(control)
    return control

func toggle(parent:VBoxContainer, title:String,key:String) -> CheckButton:
    var line=field_row(parent,title)
    var toggle_button := CheckButton.new()
    toggle_button.button_pressed = draft[key]
    toggle_button.toggled.connect(func(on):draft[key]=on)
    if key in game.settings.PROFILE_KEYS or key=="vsync": toggle_button.toggled.connect(func(_on):update_profile())
    line.add_child(toggle_button)
    return toggle_button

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
    if key=="render_scale":
        scale_slider=control
        scale_value=value_label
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
    var method:int=preferred_scaler if draft.upscaler==game.settings.NATIVE else draft.upscaler
    if index>0 and not game.settings.supports_scale(method,game.settings.SCALES[index]):
        status.text="Vybraná metoda nebo měřítko není na zařízení dostupné."
        update_profile()
        return
    # A change in the 3D resolution must not reset AA, shadows or other choices.
    var target:Dictionary=game.settings.profile(index,method)
    draft.upscaler=target.upscaler
    draft.render_scale=target.render_scale
    scale_slider.set_value_no_signal(draft.render_scale)
    scale_value.text="%d %%" % roundi(draft.render_scale*100)
    update_profile()
    status.text="Změnu potvrď tlačítkem Použít."

func choose_scaler(method:int) -> void:
    if not game.settings.supported(method):return
    var target_scale:float=game.settings.SCALES[1] if method!=game.settings.NATIVE and draft.render_scale>=1.0 else draft.render_scale
    if not game.settings.supports_scale(method,target_scale):
        status.text="Tuto metodu nelze použít s vybraným měřítkem 3D. Zvol dostupné měřítko."
        return
    if method!=game.settings.NATIVE:
        preferred_scaler=method
    draft.upscaler=method
    if method!=game.settings.NATIVE and draft.render_scale>=1.0:
        choose_profile(1)
    else:
        update_profile()
        status.text="Změnu potvrď tlačítkem Použít."

func update_profile() -> void:
    var method:int=preferred_scaler if draft.upscaler==game.settings.NATIVE else draft.upscaler
    var preset:=-1
    for i in game.settings.SCALES.size():
        if is_equal_approx(draft.render_scale,game.settings.SCALES[i]) and (i==0 or draft.upscaler!=game.settings.NATIVE):
            preset=i
            break
    for i in profile_choice.get_child_count():
        var b:Button=profile_choice.get_child(i)
        b.disabled=i>0 and not game.settings.supports_scale(method,game.settings.SCALES[i])
        hud.skin.paint(b,i==preset)
    var method_name:String={game.settings.METAL:"Apple MetalFX Spatial",game.settings.METAL_TEMPORAL:"Apple MetalFX Temporal",game.settings.FSR:"AMD FSR 1",game.settings.FSR2:"AMD FSR 2.2"}.get(draft.upscaler,"")
    if draft.upscaler==game.settings.NATIVE:
        method_name="Bez upscalingu" if draft.render_scale>=1.0 else "Bilineární"
    quality_context.text=method_name
    if preset<0:quality_context.text="Vlastní  ·  "+method_name
    if not game.settings.supported(draft.upscaler):quality_context.text+="  ·  nedostupné"
    for id in scaler_buttons:
        hud.skin.paint(scaler_buttons[id],id==draft.upscaler)
    var size_px:Vector2i=game.settings.output_size(draft)
    var internal:=Vector2i(Vector2(size_px)*float(draft.render_scale))
    resolution.text="%d × %d" % [size_px.x,size_px.y]
    video_detail.text="3D   %d × %d    ·    %d %%      →      Výstup a HUD   %d × %d" % [internal.x,internal.y,roundi(draft.render_scale*100),size_px.x,size_px.y]
    if draft.render_scale<1.0 and (draft.vsync or draft.fps_limit>0):
        var limits:PackedStringArray=[]
        if draft.vsync:
            var rate:float=DisplayServer.screen_get_refresh_rate(game.settings.screen_index(draft)) if DisplayServer.get_name()!="headless" else 0.0
            limits.append("VSync (%d Hz)" % roundi(rate) if rate>0.0 else "VSync")
        if draft.fps_limit>0: limits.append("limit %d FPS" % draft.fps_limit)
        video_detail.text+="\n"+", ".join(limits)+" může omezit nárůst FPS. Pro měření vypni VSync a zvol Bez limitu."
    var off:PackedStringArray=[]
    for effect in [["shadows","stíny"],["ssao","SSAO"],["glow","záře"],["reflections","zrcadlení vody"]]:
        if not draft[effect[0]]:off.append(effect[1])
    var msaa:int=game.settings.effective_msaa(draft)
    var temporal:bool=draft.upscaler==game.settings.METAL_TEMPORAL
    var msaa_text:String="vypnuto (Temporal)" if temporal else ["vypnuto","2×","4×"][msaa]
    video_effects.text="MSAA %s    ·    FXAA %s    ·    %s" % [msaa_text,"zapnuto" if draft.fxaa else "vypnuto","Všechny efekty prostředí" if off.is_empty() else "Vypnuto — "+", ".join(off)]
    if is_instance_valid(msaa_choice):
        msaa_choice.disabled=temporal
        msaa_choice.select(msaa)
    if not game.settings.supports_scale(draft.upscaler,draft.render_scale):video_detail.text="Tento upscaler nebo měřítko není na zařízení dostupné."

func build_profiles(video:VBoxContainer) -> void:
    video.add_child(hud.label("Metoda zvětšení 3D",22,hud.TEXT))
    scaler_buttons.clear()
    for group in [[[game.settings.NATIVE,"Bez / bilineární"],[game.settings.FSR,"AMD FSR 1"],[game.settings.FSR2,"AMD FSR 2.2"]],[[game.settings.METAL,"MetalFX Spatial"],[game.settings.METAL_TEMPORAL,"MetalFX Temporal"]]]:
        var methods=hud.row(video,7)
        for pair in group:
            var method:int=pair[0]
            var b:Button=hud.button(pair[1],choose_scaler.bind(method))
            b.name="Scaler%d"%method
            b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
            b.disabled=not game.settings.supported(method)
            methods.add_child(b)
            scaler_buttons[method]=b
    var heading=hud.row(video)
    var title=hud.label("Kvalita obrazu",22,hud.TEXT)
    title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
    heading.add_child(title)
    quality_context=hud.label("",16,hud.MUTED)
    heading.add_child(quality_context)
    profile_choice=QualityPicker.new()
    profile_choice.name="ImageQuality"
    profile_choice.add_theme_constant_override("separation",7)
    profile_choice.item_selected.connect(choose_profile)
    video.add_child(profile_choice)
    var hints:=["Plné rozlišení bez zvětšení.","Nejvyšší detail při zvětšení obrazu.","Rovnováha mezi detailem a výkonem.","Nejnižší rozlišení 3D scény pro vyšší výkon."]
    for caption in ["Nativní","Quality","Balanced","Performance"]:
        var index:=profile_choice.get_child_count()
        var b:Button=hud.button(caption,profile_choice.choose.bind(index))
        b.name="QualityMode%d"%index
        b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
        b.tooltip_text=hints[index]+"  ·  %d %%" % roundi(game.settings.SCALES[index]*100)
        profile_choice.add_child(b)
    video_detail=hud.label("",17,hud.ACCENT,true)
    video_effects=hud.label("",16,hud.MUTED,true)
    video_effects.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    video_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    video.add_child(video_detail)
    video.add_child(video_effects)
    video.add_child(HSeparator.new())
    update_profile()

func rebuild() -> void:
    var selected = tabs.current_tab
    msaa_choice=null
    for child in tabs.get_children(): tabs.remove_child(child);child.queue_free()
    bindings.clear()
    var video=section("Obraz")
    build_profiles(video)
    var fps_switch=toggle(video,"Zobrazovat FPS","show_fps")
    fps_switch.name="ShowFPS"
    var corner=choice(video,"Umístění počítadla FPS","fps_corner",["Vlevo nahoře","Vpravo nahoře","Vlevo dole","Vpravo dole"])
    corner.name="FPSCorner"
    corner.tooltip_text="Vybraný roh zůstane uložený i po vypnutí počítadla."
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
    msaa_choice=choice(video,"Vyhlazování hran MSAA","msaa",["Vypnuto","2×","4×"])
    msaa_choice.tooltip_text="MetalFX Temporal používá vlastní temporální vyhlazování."
    msaa_choice.disabled=draft.upscaler==game.settings.METAL_TEMPORAL
    msaa_choice.select(game.settings.effective_msaa(draft))
    toggle(video,"Vyhlazování FXAA","fxaa")
    toggle(video,"Dynamické stíny","shadows")
    toggle(video,"Kontaktní stíny (SSAO)","ssao")
    toggle(video,"Záře jasných ploch","glow")
    toggle(video,"Zrcadlení města na hladině","reflections")
    slider(video,"Jas","brightness",.7,1.5,.05,func(v):return "%d %%" % roundi(v*100))
    slider(video,"Zorné pole","fov",65,100,1,func(v):return "%d°" % roundi(v))
    if DisplayServer.get_name()!="headless":
        var fast=hud.button("Připravit pro 120 Hz",prepare_120)
        fast.name="Prepare120"
        fast.tooltip_text="Nastaví nejrychlejší monitor a nativní Full HD se všemi efekty. Potvrď tlačítkem Použít."
        video.add_child(fast)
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
