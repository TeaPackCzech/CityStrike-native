extends SceneTree

var failures: Array[String] = []
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok:bool,msg:String) -> void:
    checks+=1
    if ok:print("PASS ",msg)
    else:failures.append(msg);push_error("FAIL "+msg)

func run() -> void:
    var game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    game.settings.path="/Volumes/CityStrikeBuild/settings/test-settings.cfg"
    var original=game.settings.values.duplicate(true)
    game.hud.open_settings()
    check(game.hud.settings_panel.visible,"settings accessible from main menu")
    var draft=game.hud.settings_panel.draft
    draft.sensitivity=1.65
    draft.invert_y=true
    draft.render_scale=.7
    draft.fov=90.0
    draft.master=.35
    draft.effects=.45
    draft.show_fps=true
    draft.bindings.forward={"type":"key","code":int(KEY_UP)}
    game.hud.settings_panel.apply()
    check(game.settings.values.sensitivity==1.65 and game.settings.values.invert_y,"mouse options applied")
    check(is_equal_approx(root.scaling_3d_scale,.7),"video render scale applied")
    check(game.hud.fps_text.visible,"FPS display enabled")
    check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Effects")),linear_to_db(.45)),"actual game effects audio bus changed")
    check(InputMap.action_get_events("forward")[0].physical_keycode==KEY_UP,"remapped physical movement key")
    var saved=ConfigFile.new()
    check(saved.load(game.settings.path)==OK and saved.get_value("settings","sensitivity")==1.65,"settings serialized on external volume")
    game.settings.values=game.settings.defaults()
    game.settings.read_saved()
    check(game.settings.values.bindings.forward.code==KEY_UP and game.settings.values.fov==90.0,"settings reload preserves bindings and FOV")
    check(game.settings.values.upscaler==Viewport.SCALING_3D_MODE_BILINEAR and is_equal_approx(game.settings.values.render_scale,.7),"manual legacy scale preserved")
    var cfg=game.settings
    var native_prefs=cfg.defaults()
    check(cfg.profile_index(native_prefs)==0 and native_prefs.render_scale==1.0 and native_prefs.msaa==2 and native_prefs.shadows and native_prefs.ssao and native_prefs.reflections and native_prefs.glow,"full fidelity defaults")
    for mode in [cfg.METAL,cfg.FSR,cfg.FSR2]:
        for index in range(1,cfg.SCALES.size()):
            var next=cfg.defaults()
            next.merge(cfg.profile(index,mode),true)
            var cleaned=cfg.validated(next)
            check(cfg.profile_index(cleaned)==index and cleaned.upscaler==mode and cleaned.render_scale==cfg.SCALES[index] and cleaned.msaa==2 and cleaned.ssao and cleaned.glow and cleaned.reflections and cleaned.shadows and cleaned.fxaa,"profile roundtrip %s/%s" % [mode,index])
    var saved_values=cfg.values.duplicate(true)
    if not cfg.supported(cfg.METAL):
        var unsupported=cfg.defaults()
        unsupported.merge(cfg.profile(3,cfg.METAL),true)
        check(cfg.apply(game,unsupported)==ERR_UNAVAILABLE and cfg.values==saved_values,"reject unavailable MetalFX without a silent change")
    var custom=cfg.defaults()
    custom.glow=false
    check(cfg.profile_index(custom)==-1,"individual controls report a custom configuration")
    game.settings.apply(game,original)
    game.hud.settings_panel.close()
    check(not game.hud.settings_panel.visible and game.hud.menu.visible,"settings close returns to menu")
    check(await game.start_local("training",2,CityRules.DEFENDERS),"match starts through ordinary game entry")
    game.hud.toggle_pause()
    game.hud.open_settings()
    check(game.hud.paused and game.hud.settings_panel.visible,"settings accessible in paused match")
    game.hud.settings_panel.close()
    check(game.hud.paused and game.hud.pause_panel.visible,"settings returns to pause menu")
    game.hud.toggle_pause()
    check(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name()=="headless","resume restores mouse capture")
    game.leave_session()
    game.hud.stop_audio()
    await create_timer(.25).timeout
    DirAccess.remove_absolute(game.settings.path)
    print("SETTINGS_CHECK ",checks-failures.size(),"/",checks," passed")
    quit(0 if failures.is_empty() else 1)
