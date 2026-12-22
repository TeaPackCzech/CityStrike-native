extends SceneTree
# Select each entry using the game's own controls. Run against the exported pack.
func _initialize():run.call_deferred()

func run():
    var game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    root.position=Vector2i(-4000,0)
    var hud=game.hud
    var folder=OS.get_environment("PROOF")
    var expected=["policie_stit","policie_filtr","terorista_zmije","terorista_mraz"]
    var ids=[]
    await game.start_preview()
    if not is_instance_valid(game.arena):
        push_error("Map")
        quit(1)
        return
    hud.show_setup(false)
    for team in 2:
        hud.team_select.select(team)
        hud.team_select.item_selected.emit(team)
        for selection in 2:
            var i=2*team+selection
            hud.operator_select.select(selection)
            hud.operator_select.item_selected.emit(selection)
            for j in 4:await RenderingServer.frame_post_draw
            var actor=hud.operator_preview.current
            var model=actor.body.visual.scene_file_path
            if model!="res://operators/"+expected[i]+".glb" or not actor.is_visible_in_tree() or not hud.operator_card.visible:
                push_error("Unexpected preview model "+model)
                quit(1)
                return
            ids.append(model)
            var img=root.get_texture().get_image()
            var status=img.save_png(folder+"/menu_"+str(i)+".png")
            if status!=OK:push_error(error_string(status))
            print("MENU ",hud.operator_select.get_item_text(selection)," ",model," ",img.get_size())
    print("OPERATOR MENU ",ids.size()," selections")
    hud.quit_game()
