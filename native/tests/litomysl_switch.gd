extends SceneTree

var issues := []
func _initialize() -> void: run.call_deferred()

func verify(ok:bool, message:String) -> void:
    if not ok: issues.append(message)
    print("PASS " if ok else "FAIL ",message)

func run() -> void:
    var game := CityGame.new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    var hud=game.hud
    var panel=hud.deployment
    hud.show_setup(false)
    print("Default map in setup ",hud.selected_map())
    hud.mode_select.select(1)
    hud.mode_select.item_selected.emit(1)
    hud.map_select.select(2)
    hud.map_select.item_selected.emit(2)
    verify(hud.selected_mode()=="bomb" and hud.mode_select.is_item_disabled(1) and not hud.mode_select.is_item_disabled(2),"Bomb and Domination selectable for Litomyšl")
    for index in [0,2,0]:
        var id:String = ["policka","training","litomysl"][index]
        hud.show_setup(false)
        hud.map_select.select(index)
        hud.map_select.item_selected.emit(index)
        hud.mode_select.select(2)
        hud.mode_select.item_selected.emit(2)
        verify(hud.selected_map()==id and hud.selected_mode()=="domination","menu "+id)
        if not await game.start_local(id,2,2,"domination"):
            quit(1)
            return
        await physics_frame
        await physics_frame
        var battle:=game.domination
        var expected:String="Radniční věž" if index==2 else "Kostelní"
        verify(panel.map_id==id and panel.visible and panel.outlines.buildings.size()>20,"deployment "+id)
        verify(battle.labels[2]==expected and panel.slot_pos(2)==panel.project(battle.locations[2]),expected)
        game.request_deployment(-1)
        await physics_frame
        verify(game.local_actor().alive,"local spawn "+id)
        game.leave_session()
        await process_frame
    hud.quitting=true
    hud.stop_audio()
    game.queue_free()
    await process_frame
    OS.delay_msec(160)
    print("MAP SWITCH issues ",issues)
    quit(0 if issues.is_empty() else 1)
