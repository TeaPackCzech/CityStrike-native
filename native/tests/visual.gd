extends SceneTree

func _initialize() -> void:
    run.call_deferred()

var failed := false

func capture(path:String) -> void:
    await RenderingServer.frame_post_draw
    var img=root.get_texture().get_image()
    var err=img.save_png(path)
    print("SCREENSHOT ",path," status=",err," size=",img.get_size())
    if err!=OK: failed=true

func run() -> void:
    var game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    if not await game.load_arena("policka"):
        quit(1);return
    game.show_preview()
    game.hud.notice("Polička je připravena")
    await create_timer(1.0).timeout
    await capture("res://dist/preview-menu.png".replace("res://",ProjectSettings.globalize_path("res://")))
    game.hud.show_setup(false)
    await create_timer(0.65).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-new-game.png"))
    game.hud.show_main_actions()
    game.hud.open_settings()
    await create_timer(0.5).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-settings.png"))
    game.hud.settings_panel.tabs.current_tab=1
    await create_timer(0.2).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-audio.png"))
    game.hud.settings_panel.tabs.current_tab=3
    await create_timer(0.2).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-controls.png"))
    game.hud.settings_panel.close()
    if not await game.start_local("policka",3,CityRules.DEFENDERS):
        quit(1);return
    await create_timer(1.0).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-game.png"))
    game.hud.toggle_shop()
    game.local_actor().credits=6000
    game.hud.select_category("Pušky")
    await create_timer(0.7).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-shop.png"))
    game.hud.shop_rows.carbine.button.pressed.emit()
    game.hud.select_category("Munice")
    await create_timer(0.4).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-ammunition.png"))
    game.hud.close_shop()
    await create_timer(1.0).timeout
    await capture(ProjectSettings.globalize_path("res://dist/preview-rifle.png"))
    print("VISUAL_NATIVE renderer=",RenderingServer.get_current_rendering_method()," driver=",RenderingServer.get_current_rendering_driver_name()," fps=",Engine.get_frames_per_second())
    game.hud.quitting=true
    game.leave_session()
    game.hud.stop_audio()
    game.queue_free()
    await process_frame
    await create_timer(.4).timeout
    quit(1 if failed else 0)
