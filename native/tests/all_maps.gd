extends SceneTree

# Run without map-specific arguments. Use the same buttons and application
# instance for each match, including returning to the main menu.
const CITIES := ["policka", "training", "litomysl", "kvetnice"]
const LABELS := ["Polička", "District Lab", "Litomyšl", "Květnice"]
const MODES := ["bomb","hostage","domination"]
const CASES := [[0,0],[3,0],[3,2],[2,2],[2,0],[1,0],[1,1],[0,1],[0,2]]
var game: CityGame
var ui
var bad := 0
var completed := 0
var output := ""
var visual := false

func _initialize() -> void: run.call_deferred()

func check(ok:bool,what:String) -> bool:
    if not ok:
        bad += 1
        push_error(what)
    return ok

func shot(key:String) -> void:
    if not visual:return
    for i in 4: await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    check(image.save_jpg(output.path_join(key+".jpg"),.95)==OK,key)
    print("CAPTURE ",key," ",image.get_size())

func click(b:Button) -> bool:
    if not check(b!=null and b.is_visible_in_tree() and not b.disabled, "inaccessible button "+str(b)):return false
    if not visual:
        b.pressed.emit()
    else:
        var p := b.get_global_rect().get_center()
        var motion := InputEventMouseMotion.new()
        motion.position=p
        motion.global_position=p
        root.push_input(motion,true)
        for down in [true,false]:
            var event:=InputEventMouseButton.new()
            event.button_index=MOUSE_BUTTON_LEFT
            event.position=p
            event.global_position=p
            event.pressed=down
            root.push_input(event,true)
    await process_frame
    await process_frame
    return true

func match_once(m:int,k:int) -> bool:
    var tag:String=CITIES[m]+" / "+MODES[k]
    if not await click(ui.main_actions.get_child(0)):return false
    var maps=ui.choices[ui.map_select]
    var modes=ui.choices[ui.mode_select]
    if not check(maps.size()==4 and ui.setup_view.visible,tag+" map list"):return false
    for i in 4:
        check(maps[i].text==LABELS[i] and maps[i].is_visible_in_tree(),tag+" tab "+LABELS[i])
    if not await click(maps[m]):return false
    if not check(ui.selected_map()==CITIES[m] and ui.map_photo.texture!=null,tag+" preview"):return false
    for j in 3:
        check(modes[j].disabled!=CityGame.supports_mode(CITIES[m],MODES[j]),tag+" mode availability")
    if not await click(modes[k]):return false
    if not check(ui.selected_mode()==MODES[k],tag+" choice"):return false
    if m==3 or k==0:await shot(CITIES[m]+"-"+MODES[k])
    if not await click(ui.play_button):return false
    var until:=Time.get_ticks_msec()+120000
    while not game.active and game.loading and Time.get_ticks_msec()<until:
        await process_frame
    if not check(game.active and game.arena.map_id==CITIES[m] and game.game_mode==MODES[k],tag+" start"):return false
    check(game.players.size()==int(ui.team_size.value)*2,tag+" roster")
    check(game.arena.sites.size()==2 and game.arena.navigation.get_point_count()>0,tag+" geometry")
    check(game.arena.site_models[0].visible==(k==0),tag+" correct site visibility")
    var worlds := 0
    for child in game.get_children():
        if child is CityArena and not child.is_queued_for_deletion():worlds+=1
    check(worlds==1,tag+" previous arena released")
    if k==2:
        if not check(game.domination and game.domination.flags.size()==5 and ui.deployment.visible,tag+" deployment"):return false
        if m==3:
            check(game.domination.labels[2]=="Altán" and game.domination.flags[2].compact,tag+" pavilion")
            await shot("kvetnice-deployment")
        if not await click(ui.deployment.deploy):return false
        for i in 5: await physics_frame
        check(game.local_actor().alive and not ui.deployment.visible,tag+" deploy")
    else:
        check(game.domination==null and not ui.deployment.visible,tag+" no stale deployment")
    print("MATCH ",tag," players=",game.players.size()," nodes=",game.arena.navigation.get_point_count()," title=",game.arena.map_title)
    completed+=1
    ui.toggle_pause()
    await process_frame
    for btn in ui.pause_panel.find_children("*","Button",true,false):
        if btn.text=="Ukončit zápas":
            if not await click(btn):return false
            return check(not game.active and game.players.is_empty() and ui.main_actions.is_visible_in_tree(),tag+" back")
    return check(false,tag+" no exit button")

func run() -> void:
    visual=DisplayServer.get_name()!="headless"
    if visual:
        output=OS.get_cmdline_user_args()[0]
        DirAccess.make_dir_recursive_absolute(output)
    game=load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    for frame in 4:await process_frame
    ui=game.hud
    var version:String=ProjectSettings.get_setting("application/config/version")
    print("MAIN ",version," driver=",RenderingServer.get_current_rendering_driver_name())
    check(not game.arena and not game.loading and not ui.loading_view.visible and ui.selected_map()=="policka" and ui.main_actions.is_visible_in_tree(),"default launch")
    await shot("home")
    for pair in CASES:
        if not await match_once(pair[0],pair[1]):break
    if completed==CASES.size():
        ui.show_setup(true)
        await process_frame
        if await click(ui.choices[ui.map_select][3]):
            check(ui.selected_map()=="kvetnice" and ui.host_button.visible and not ui.play_button.visible,"LAN host Kvetnice")
            for mode in [0,2]:
                await click(ui.choices[ui.mode_select][mode])
                check(ui.selected_mode()==MODES[mode],"LAN mode")
            print("LAN Kvetnice Bomb + Domination")
        ui.show_main_actions()
    print("ALL MAPS ",completed,"/",CASES.size()," failures=",bad)
    if bad or completed!=CASES.size():quit(1)
    else: ui.quit_game()
