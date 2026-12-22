extends SceneTree
var game
var actor
var folder:=(OS.get_environment("TEMPBASE") if OS.has_environment("TEMPBASE") else OS.get_user_data_dir())+"/reel/"
var number:=0
var record:=false

func _initialize():
    run.call_deferred()

func frame(label:String):
    actor.handling.present()
    game.hud.update_game(1.0/30)
    await RenderingServer.frame_post_draw
    if record and not Engine.get_write_movie_path().is_empty():
        number+=1
        return
    var img=root.get_texture().get_image()
    var path:=folder+("%05d"%number if record else label)+".png"
    if img.save_png(path)!=OK: push_error("Could not save "+path)
    number+=1

func run():
    record="--movie" in OS.get_cmdline_user_args()
    DirAccess.make_dir_recursive_absolute(folder)
    game=load("res://scripts/game.gd").new()
    game.skip_preview=true
    root.add_child(game)
    await process_frame
    game.set_physics_process(false)
    if not await game.load_arena("policka"):
        quit(1)
        return
    game.hud.notice_label.get_parent().hide()
    game.hud.notice_left=0
    game.hud.menu.hide()
    game.hud.ingame.show()
    game.rules.start_round(0)
    actor=game.add_actor(1,2,"Ty",false,true)
    actor.credits=12000
    game.hud.shop.show()
    game.hud.shop_open=true
    game.hud.select_category("Pistole")
    await process_frame
    print("SHOP ",Engine.get_frames_drawn())
    await frame("shop")
    if record:
        for i in 28: await frame("")
    game.hud.shop.hide()
    game.hud.shop_open=false
    game.rules.phase=CityRules.Phase.COMBAT
    game.rules.deadline=120.0
    for id in ["burst","quiet","heavy","assault","carbine","marksman"]:
        actor.team=3 if id=="assault" else 2
        actor.credits=12000
        actor.buy(id)
        var h=actor.handling
        var k:String=h.kind
        print("VIEW ",k," ",Engine.get_frames_drawn())
        if record:
            var dt=1.0/30.0
            for i in range(25):
                actor.step(dt,{},false)
                await frame("")
            if k in ["glock","m4a1","usp","awp"]:
                h.press_alt()
                print("ALT ",k," ",h.action," ",h.zoom)
                for i in range(66 if k in ["usp","m4a1"] else 24):
                    h.tick(dt,{},true)
                    await frame("")
            if k in ["ak47","deagle","glock"]:
                for i in 16:
                    h.tick(dt,{"sight":true},true)
                    await frame("")
            actor.try_fire(false)
            for i in range(52 if k=="awp" else 21):
                actor.step(dt,{"sight":i<10 and k in ["ak47","deagle","glock"]},true)
                if actor.try_fire(i==0 or (i<9 and k in ["ak47","m4a1"])):
                    print("SHOT ",k," ",h.action," ",Engine.get_frames_drawn())
                    game.fire_weapon(actor)
                await frame("")
            actor.start_reload()
            print("RELOAD ",k," ",actor.reload_left)
            for i in ceili(actor.reload_left/dt)+5:
                actor.step(dt,{},false)
                await frame("")
            if k in ["usp","m4a1"]:
                h.press_alt()
                for i in 59:
                    h.tick(dt,{},true)
                    await frame("")
            if k in ["usp","deagle","ak47","awp"]:
                h.tick(dt,{"inspect":true},true)
                for i in 72:
                    h.tick(dt,{},true)
                    await frame("")
            continue
        actor.step(1,{},false)
        await frame(k)
        h.tick(0.35,{"sight":true,"aim":k=="awp"},true)
        await frame(k+"_aim")
        h.tick(.3,{},true)
        if k=="awp":h.zoom=0
        h.tick(.3,{},true)
        actor.try_fire(false)
        actor.try_fire(true)
        h.advance(.033)
        await frame(k+"_fire")
        actor.step(1.6,{},false)
        actor.start_reload()
        for phase in [.17,.33,.46,.61,.78]:
            h.elapsed=phase*h.duration
            await frame(k+"_load"+str(roundi(100*phase)))
        actor.step(4.0,{},false)
        if k in ["usp","m4a1"]:
            h.press_alt()
            for phase in [.28,.58,.82]:
                h.elapsed=phase*h.duration
                await frame(k+"_attach"+str(roundi(100*phase)))
            actor.step(2,{},false)
            await frame(k+"_suppressed")
    print("FRAMES ",number," ",RenderingServer.get_current_rendering_driver_name())
    quit()

