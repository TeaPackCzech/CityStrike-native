extends SceneTree

# One unchanged driver for both archived and optimized packs. Includes the
# first presented game frame. Menu time includes any automatic preview load.
var app:CityGame
var ui
var out:String
var visual:bool
var t0:int
var pass_no:=0
var maps:=["policka","training","litomysl","kvetnice"]
var report:Dictionary={"matches":[]}
var focus:=""

func _initialize()->void:
    t0=Time.get_ticks_usec()
    run.call_deferred()

func ms(since:int)->float:
    return snappedf((Time.get_ticks_usec()-since)*.001,.01)

func draw_once()->void:
    if visual:await RenderingServer.frame_post_draw
    else:await process_frame

func record()->void:
    var file:=FileAccess.open(out.path_join("measure.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify(report,"  "))
    file.close()

func shot(label:String)->void:
    if not visual:return
    var image:=root.get_texture().get_image()
    if image.save_png(out.path_join(label+".png"))!=OK:
        push_error("Could not save frame "+label)
        quit(1)

func inspect_arena(a:CityArena)->Dictionary:
    var batches:=0
    var total:=0
    var entries:=PackedStringArray()
    for part in a.find_children("*","MultiMeshInstance3D",true,false):
        var m:MultiMesh=part.multimesh
        batches+=1
        total+=m.instance_count
        entries.append(str(m.instance_count)+":"+str(hash(m.buffer))+":"+str(part.layers)+":"+str(part.visibility_range_end))
    entries.sort()
    var ids:=a.navigation.get_point_ids()
    var nav:=PackedVector3Array()
    var neighbors:=PackedInt64Array()
    for id in ids:
        nav.append(a.navigation.get_point_position(id))
        neighbors.append_array(a.navigation.get_point_connections(id))
    return {"nodes":ids.size(),"positions":hash(nav),"links":hash(neighbors),"sites":str(a.sites),"spawns":str(a.spawns),"objects":total,"batches":batches,"matrix_digest":hash(entries),"meshes":a.find_children("*","MeshInstance3D",true,false).size(),"collisions":a.find_children("*","CollisionShape3D",true,false).size()}

func run()->void:
    out=OS.get_cmdline_user_args()[0]
    DirAccess.make_dir_recursive_absolute(out)
    visual=DisplayServer.get_name()!="headless"
    seed(742)
    app=load("res://scenes/main.tscn").instantiate()
    root.add_child(app)
    current_scene=app
    ui=app.hud
    report.setup_ms=ms(t0)
    await process_frame
    while app.loading or ui.loading_view.visible:await process_frame
    await draw_once()
    report.menu_ms=ms(t0)
    report.menu_arena=app.arena.map_id if is_instance_valid(app.arena) else "none"
    report.version=ProjectSettings.get_setting("application/config/version")
    print("BENCH menu ",report)
    record()
    # For performance comparisons, keep image readback out of the first match.
    if not "--timed-menu" in OS.get_cmdline_user_args():
        await draw_once()
        shot("menu")
    var order:=[0,3,2,1] if "--default-first" in OS.get_cmdline_user_args() else [3,0,2,1]
    for round_id in 2:
        for index in order:
            var id:String=maps[index]
            var open:=Time.get_ticks_usec()
            ui.show_setup(false)
            ui.map_select.select(index)
            ui.map_select.item_selected.emit(index)
            await draw_once()
            var select_ms:=ms(open)
            # Fixed time to choose team and settings, outside the match timer.
            if visual:await create_timer(1.0).timeout
            var start:=Time.get_ticks_usec()
            if not await app.start_local(id,3):
                push_error("Failed to start "+id)
                quit(1)
                return
            var ready:=ms(start)
            await draw_once()
            var wall:=ms(start)
            if report.matches.is_empty():report.first_match_ms=ms(t0)
            var row:={"map":id,"repeat":round_id,"select_ms":select_ms,"ready_ms":ready,"play_ms":wall,"vram":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}
            print("BENCH match ",row)
            if app.arena.map_id!=id or not app.active or app.players.size()!=6:
                push_error("Wrong arena/roster "+id)
                quit(1)
                return
            for i in 3:await draw_once()
            app.leave_session()
            await process_frame
            app.hud.hide()
            app.show_preview()
            for i in 4:await draw_once()
            if app.arena.pond_reflection:
                var water=app.arena.pond_reflection
                if not is_instance_valid(water.mirror) or not is_instance_valid(water.camera) or not water.material.get_shader_parameter("reflection_map") or water.mirror.world_3d!=app.arena.get_world_3d() or not water.camera.current or water.is_processing()!=app.settings.values.reflections:
                    push_error("Reflection state after loading "+id)
                    quit(1)
                    return
            shot(id if round_id==0 else id+"-repeat")
            row.arena=inspect_arena(app.arena)
            app.hud.show()
            report.matches.append(row)
            record()
            await draw_once()
    print("BENCH done")
    ui.quit_game()
