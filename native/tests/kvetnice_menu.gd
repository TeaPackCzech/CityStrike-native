extends SceneTree

func _initialize() -> void: start.call_deferred()

func start() -> void:
    var app:Node = load("res://scenes/main.tscn").instantiate()
    root.add_child(app)
    current_scene=app
    for frame in 600:
        await process_frame
        if app.arena and app.arena.sites.size()==2 and not app.loading and app.preview_camera:
            break
    if not app.arena or app.arena.map_id!="kvetnice" or app.arena.sites.size()!=2 or app.hud.selected_map()!="kvetnice":
        push_error("Map did not become ready")
        quit(1)
        return
    for i in 12: await process_frame
    for control in app.hud.main_actions.get_children():
        if control is Button and control.accessibility_name=="UKONČIT HRU":
            print("MENU Kvetnice loaded, music active ",app.hud.menu_music.playing)
            control.pressed.emit()
            print("MENU quit requested, music stopped ",not app.hud.menu_music.playing)
            return
    push_error("Missing menu button")
    quit(1)
