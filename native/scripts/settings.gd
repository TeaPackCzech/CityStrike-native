extends RefCounted

const PlayerProfile = preload("res://scripts/player_profile.gd")

const ACTIONS := {
    "forward": ["Vpřed", KEY_W], "back": ["Vzad", KEY_S],
    "left": ["Doleva", KEY_A], "right": ["Doprava", KEY_D],
    "jump": ["Skok", KEY_SPACE], "crouch": ["Skrčení", KEY_CTRL],
    "walk": ["Pomalá chůze", KEY_SHIFT], "reload": ["Přebít", KEY_R],
    "sight": ["Mířidla (klávesnice)", KEY_C], "inspect": ["Prohlédnout zbraň", KEY_F],
    "suppressor": ["Nasadit / sejmout tlumič", KEY_T], "fire_mode": ["Režim střelby", KEY_X],
    "use": ["Použít / sebrat", KEY_E], "drop": ["Odhodit", KEY_G],
    "shop": ["Obchod", KEY_B], "primary": ["Primární zbraň", KEY_1],
    "secondary": ["Sekundární zbraň", KEY_2], "melee": ["Nůž", KEY_3],
    "last_weapon": ["Poslední zbraň", KEY_Q],
    "grenade": ["HE granát", KEY_4], "bomb": ["Bomba", KEY_5],
    "flash": ["Oslepující granát", KEY_6], "smoke": ["Dýmovnice", KEY_7],
    "scores": ["Výsledky", KEY_TAB], "night": ["Noční vidění", KEY_N],
    "team_voice": ["Týmový hlas (držet)", KEY_V],
    "autobuy": ["Automatický nákup", KEY_F3], "rebuy": ["Opakovat nákup", KEY_F4],
    "fire": ["Střelba / sek nožem", MOUSE_BUTTON_LEFT, "mouse"],
    "aim": ["Mířidla / zoom AWP / bodnutí", MOUSE_BUTTON_RIGHT, "mouse"],
    "next_primary": ["Primární zbraň (kolečko)", MOUSE_BUTTON_WHEEL_UP, "mouse"],
    "next_secondary": ["Sekundární zbraň (kolečko)", MOUSE_BUTTON_WHEEL_DOWN, "mouse"],
}
const RESOLUTIONS := [Vector2i(1280,800), Vector2i(1440,900), Vector2i(1920,1080), Vector2i(2560,1440)]
const BUSES := {"master":"Master", "effects":"Effects", "music":"Music", "interface":"Interface", "voice":"Voice"}
# Only expose scalers verified on the Metal build. The profile is
# derived from effective values, so legacy files keep their own scale and AA.
const NATIVE := Viewport.SCALING_3D_MODE_BILINEAR
const FSR := Viewport.SCALING_3D_MODE_FSR
const FSR2 := Viewport.SCALING_3D_MODE_FSR2
const METAL := Viewport.SCALING_3D_MODE_METALFX_SPATIAL
const METAL_TEMPORAL := Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
const PROFILE_NAMES := ["Nativní · 100 %", "Kvalita · 77 %", "Vyvážený · 67 %", "Výkon · 50 %"]
const SCALES := [1.0, .77, .67, .5]
const PROFILE_KEYS := ["render_scale","upscaler","msaa","fxaa","shadows","ssao","glow","reflections"]

static func supported(method:int) -> bool:
    if method == NATIVE: return true
    var device := RenderingServer.get_rendering_device()
    if not device or RenderingServer.get_current_rendering_method() != "forward_plus": return false
    if method == METAL_TEMPORAL: return device.has_feature(RenderingDevice.SUPPORTS_METALFX_TEMPORAL)
    return method in [FSR,FSR2] or (method == METAL and device.has_feature(RenderingDevice.SUPPORTS_METALFX_SPATIAL))

static func supports_scale(method:int,scale:float) -> bool:
    if not supported(method):return false
    if method!=METAL_TEMPORAL:return true
    var device:=RenderingServer.get_rendering_device()
    var minimum:=device.limit_get(RenderingDevice.LIMIT_METALFX_TEMPORAL_SCALER_MIN_SCALE)/1000000.0
    var maximum:=device.limit_get(RenderingDevice.LIMIT_METALFX_TEMPORAL_SCALER_MAX_SCALE)/1000000.0
    return scale>=minimum and scale<=maximum

static func effective_msaa(prefs:Dictionary) -> int:
    # MetalFX Temporal reconstructs and antialiases single-sample color/depth.
    return Viewport.MSAA_DISABLED if prefs.upscaler==METAL_TEMPORAL else prefs.msaa

static func profile(index:int,method:int) -> Dictionary:
    assert(index>=0 and index<SCALES.size())
    return {"render_scale":SCALES[index],"upscaler":NATIVE if index==0 else method,
        "msaa":2,"fxaa":true,"shadows":true,
        "ssao":true,"glow":true,"reflections":true}

static func profile_index(settings:Dictionary) -> int:
    if settings.render_scale<1.0 and settings.upscaler==NATIVE:return -1
    for i in SCALES.size():
        var candidate:=profile(i,settings.upscaler)
        var same:=true
        for key in PROFILE_KEYS:
            if key=="render_scale":
                if not is_equal_approx(settings[key],candidate[key]): same=false
            elif settings[key]!=candidate[key]: same=false
        if same: return i
    return -1

var values: Dictionary
var path: String

func _init() -> void:
    values = defaults()
    var dir = OS.get_environment("CITYSTRIKE_SETTINGS_DIR")
    if dir.is_empty():
        dir = ProjectSettings.globalize_path("res://dist/settings") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir().get_base_dir().path_join("CityStrikeSettings")
    if dir.begins_with("/Volumes/"):
        path = dir.path_join("settings.cfg")
    read_saved()

func defaults() -> Dictionary:
    var controls := {}
    for key in ACTIONS:
        var entry: Array = ACTIONS[key]
        controls[key] = {"type": entry[2] if entry.size() > 2 else "key", "code": int(entry[1])}
    return {"monitor":0, "window_mode":0, "resolution":2, "vsync":false, "fps_limit":120,
        "render_scale":1.0, "upscaler":NATIVE, "ssao":true, "glow":true, "reflections":true, "msaa":2, "fxaa":true, "shadows":true, "brightness":1.0,
        "fov":78.0, "show_fps":false, "fps_corner":0, "master":0.8, "effects":0.85, "music":0.35,
        "interface":0.7, "voice":0.85, "voice_enabled":true, "voice_gain":1.0,
        "sensitivity":1.0, "invert_y":false, "crosshair_size":1.0,
        "crosshair_color":0, "player_name":"Hráč", "player_skin":0, "loadouts":PlayerProfile.DEFAULTS.duplicate(true), "selected_loadout":0, "bindings":controls, "server_history":[]}

func read_saved() -> void:
    if path.is_empty(): return
    var cfg := ConfigFile.new()
    if cfg.load(path) != OK: return
    var raw := values.duplicate(true)
    for key in raw:
        if cfg.has_section_key("settings", key): raw[key] = cfg.get_value("settings", key)
    values = validated(raw)

func validated(raw: Dictionary) -> Dictionary:
    var out = defaults()
    for k in out:
        if raw.has(k) and typeof(raw[k]) == typeof(out[k]): out[k] = raw[k]
    out.monitor = maxi(out.monitor,0)
    out.window_mode = clampi(out.window_mode, 0, 2)
    out.resolution = clampi(out.resolution, 0, RESOLUTIONS.size()-1)
    out.fps_limit = clampi(out.fps_limit, 0, 240)
    out.fps_corner = clampi(out.fps_corner, 0, 3)
    out.msaa = clampi(out.msaa, 0, 2)
    out.render_scale = clampf(out.render_scale,.5,1.0)
    if out.upscaler not in [NATIVE,FSR,FSR2,METAL,METAL_TEMPORAL] or out.render_scale>=1.0: out.upscaler=NATIVE
    out.brightness = clampf(out.brightness,.7,1.5)
    out.fov = clampf(out.fov,65.0,100.0)
    out.sensitivity = clampf(out.sensitivity,.1,3.0)
    out.crosshair_size = clampf(out.crosshair_size,.6,1.8)
    out.crosshair_color = clampi(out.crosshair_color,0,3)
    var history:Array=[]
    for entry in out.server_history:
        if entry is String:
            var address:String=entry.strip_edges()
            if not address.is_empty() and not history.has(address): history.append(address)
    out.server_history=history
    out.player_name = out.player_name.strip_edges().left(24)
    if out.player_name.is_empty(): out.player_name = "Hráč"
    out.player_skin = clampi(out.player_skin,0,1)
    out.selected_loadout = clampi(out.selected_loadout,0,2)
    var equipment:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    var kits:Array = []
    for i in 3:
        kits.append(PlayerProfile.normalize(out.loadouts[i] if i<out.loadouts.size() else null,i,equipment))
    out.loadouts = kits
    for bus in BUSES: out[bus] = clampf(out[bus],0.0,1.0)
    out.voice_gain = clampf(out.voice_gain,.25,3.0)
    var controls = defaults().bindings
    for action in ACTIONS:
        var binding = out.bindings.get(action,{})
        if binding is Dictionary and binding.get("type", "") in ["key", "mouse"] and int(binding.get("code",0)) > 0 and int(binding.code) != KEY_ESCAPE:
            if action != "team_voice" or holdable_voice_binding(binding):
                controls[action] = {"type": str(binding.type), "code": int(binding.code)}
    # Keep custom bindings from profiles created before these actions existed.
    for action in ["suppressor", "fire_mode", "last_weapon", "team_voice"]:
        if out.bindings.has(action) and (action != "team_voice" or holdable_voice_binding(out.bindings[action])): continue
        var binding:Dictionary = controls[action]
        controls.erase(action)
        if controls.values().has(binding):
            for code in range(KEY_A,KEY_Z+1) + range(KEY_F5,KEY_F12+1):
                var candidate := {"type":"key", "code":code}
                if not controls.values().has(candidate):
                    binding = candidate
                    break
        controls[action] = binding
    out.bindings = controls
    return out

static func holdable_voice_binding(binding) -> bool:
    if not binding is Dictionary: return false
    var code := int(binding.get("code",0))
    if binding.get("type","") == "key": return code > 0 and code != KEY_ESCAPE
    return binding.get("type","") == "mouse" and code in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_XBUTTON1,MOUSE_BUTTON_XBUTTON2]

func save() -> Error:
    if path.is_empty(): return ERR_UNAUTHORIZED
    var err = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
    if err != OK: return err
    var cfg := ConfigFile.new()
    for key in values: cfg.set_value("settings", key, values[key])
    var staging = path + ".tmp"
    err = cfg.save(staging)
    if err != OK: return err
    return DirAccess.rename_absolute(staging,path)

func remember_server(address:String) -> Error:
    address=address.strip_edges()
    if address.is_empty(): return ERR_INVALID_PARAMETER
    values.server_history.erase(address)
    values.server_history.push_front(address)
    return save()

func apply(game, draft: Dictionary) -> Error:
    var next:=validated(draft)
    next.server_history=values.server_history.duplicate()
    if not supports_scale(next.upscaler,next.render_scale): return ERR_UNAVAILABLE
    if DisplayServer.get_name()!="headless" and next.monitor>DisplayServer.get_screen_count():return ERR_DOES_NOT_EXIST
    values = next
    apply_bindings()
    apply_video(game)
    apply_audio()
    if game.local_actor(): game.local_actor().base_fov = values.fov
    if is_instance_valid(game.arena): game.arena.apply_video(values)
    if is_instance_valid(game.hud): game.hud.apply_preferences()
    return save()

func apply_bindings() -> void:
    for action in ACTIONS:
        if not InputMap.has_action(action): InputMap.add_action(action)
        InputMap.action_erase_events(action)
        var b: Dictionary = values.bindings[action]
        if b.type == "mouse":
            var event := InputEventMouseButton.new()
            event.button_index = int(b.code)
            InputMap.action_add_event(action,event)
        else:
            var event := InputEventKey.new()
            event.physical_keycode = int(b.code)
            InputMap.action_add_event(action,event)
    if not InputMap.has_action("escape"):
        InputMap.add_action("escape")
        var esc := InputEventKey.new()
        esc.physical_keycode = KEY_ESCAPE
        InputMap.action_add_event("escape",esc)

func apply_video(game) -> void:
    Engine.max_fps = values.fps_limit
    var vp: Viewport = game.get_viewport()
    if supports_scale(values.upscaler,values.render_scale):
        # Set the size and sample count before activating the next scaler.
        if vp.scaling_3d_mode!=values.upscaler:vp.scaling_3d_mode=NATIVE
        vp.msaa_3d = effective_msaa(values)
        vp.scaling_3d_scale = values.render_scale
        vp.scaling_3d_mode = values.upscaler
    else:
        push_warning("Uložený upscaler nebo měřítko není dostupné. Vyber jinou metodu nebo měřítko v nastavení videa.")
        vp.msaa_3d=values.msaa
    vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if values.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
    if DisplayServer.get_name() == "headless": return
    var screen:=screen_index(values)
    var mode: int = [DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][values.window_mode]
    var window:Window=game.get_window()
    if screen!=DisplayServer.window_get_current_screen():
        if DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_WINDOWED:
            DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
        DisplayServer.window_set_current_screen(screen)
    # On a mixed Retina / external desktop macOS may expose a 3840 × 2160
    # backing surface for a 1080p display. Size the actual game viewport once.
    if mode==DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
        window.content_scale_size=RESOLUTIONS[values.resolution]
        window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
        window.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
    else:
        window.content_scale_size=Vector2i(1440,900)
        window.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
        window.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    if DisplayServer.window_get_mode()!=mode:DisplayServer.window_set_mode(mode)
    if mode==DisplayServer.WINDOW_MODE_WINDOWED:
        var res:=output_size(values)
        var area:=DisplayServer.screen_get_usable_rect(screen)
        DisplayServer.window_set_size(res)
        DisplayServer.window_set_position(area.position+(area.size-res)/2)
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)

static func screen_index(prefs:Dictionary) -> int:
    if prefs.monitor>0 and prefs.monitor<=DisplayServer.get_screen_count():return prefs.monitor-1
    return DisplayServer.window_get_current_screen()

static func output_size(prefs:Dictionary) -> Vector2i:
    var res:Vector2i=RESOLUTIONS[prefs.resolution]
    if DisplayServer.get_name()=="headless" or prefs.window_mode==2:return res
    var screen:=screen_index(prefs)
    if prefs.window_mode==1:return DisplayServer.screen_get_size(screen)
    return res.min(DisplayServer.screen_get_usable_rect(screen).size-Vector2i(20,60))

func apply_audio() -> void:
    for key in BUSES:
        var index := AudioServer.get_bus_index(BUSES[key])
        if index < 0:
            AudioServer.add_bus()
            index = AudioServer.bus_count - 1
            AudioServer.set_bus_name(index, BUSES[key])
        var gain: float = values[key]
        AudioServer.set_bus_mute(index,gain <= 0.0001 or (key == "voice" and not values.voice_enabled))
        AudioServer.set_bus_volume_db(index,linear_to_db(maxf(gain,.0001)))

static func binding_text(b: Dictionary) -> String:
    if b.type == "mouse":
        return {MOUSE_BUTTON_LEFT:"Myš levá",MOUSE_BUTTON_RIGHT:"Myš pravá",MOUSE_BUTTON_MIDDLE:"Myš střed",MOUSE_BUTTON_WHEEL_UP:"Kolečko ↑",MOUSE_BUTTON_WHEEL_DOWN:"Kolečko ↓",MOUSE_BUTTON_XBUTTON1:"Myš 4",MOUSE_BUTTON_XBUTTON2:"Myš 5"}.get(int(b.code),"Myš %d" % int(b.code))
    return OS.get_keycode_string(int(b.code))

func action_text(action: String) -> String:
    return binding_text(values.bindings[action])
