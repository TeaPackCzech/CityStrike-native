extends "res://tests/lens.gd"
# Recorded offscreen with Godot Metal. No interpolated pictures.
var frame_dir=OS.get_environment("FRAMES")
const STEP=1.0/30.0
var play_time:=.0
func roll():
    await RenderingServer.frame_post_draw
    var image=root.get_texture().get_image()
    var err=image.save_jpg(frame_dir+"/f%04d.jpg"%frames,.963)
    if err!=OK:
        push_error(error_string(err))
        quit(1)
        return
    frames+=1
    if frames%60==0:print("FRAMES ",frames)
    play_time+=STEP

func start(j:int):
    var a=exhibit(j)
    set_gun(a,IDs[j])
    a.body.reset_pose()
    a.set_process(false)
    return a

func tick(a:CityActor,fire:bool=false,start_reload:bool=false):
    a.fire_cooldown=maxf(0,a.fire_cooldown-STEP)
    a.reload_left=maxf(0,a.reload_left-STEP)
    a.handling.tick(STEP,{"sight":a.body.aiming},true)
    a.try_fire(fire)
    if start_reload:a.start_reload()
    a.body.advance(STEP)

func run():
    setup_stage()
    for i in 4:
        var p=person(i)
        set_gun(p,IDs[i])
    await process_frame
    await lineup()
    for i in 60:
        var u=i/59.
        for p in views:tick(p)
        focus(.018-.036*u,.025,.942,2.24-.06*u,0,0.)
        await roll()
    # Trigger and support hands from the right. Show the start and release of the index finger.
    var detail=start(0)
    for i in 66:
        var u=i/65.
        detail.body.aiming=i>=39
        tick(detail,i==20 or i==30)
        focus(.77+.49*u,.148,1.346+.086*smoothstep(.57,.74,u),.486,0,-.448)
        await roll()
    # Real metre displacement. Track the player at the game's walk and run speeds.
    var a=start(3)
    for i in 99:
        var s=i*STEP
        var speed:=2.35*smoothstep(0,.22,s)+2.65*smoothstep(.88,1.3,s)
        speed*=1.0-smoothstep(2.66,3.04,s)
        a.velocity=Vector3(0,0,-speed)
        a.position+=a.velocity*STEP
        a.set_look(0,.02-.17*smoothstep(.6,1.68,s))
        tick(a)
        focus(-.84-.68*smoothstep(.0,3.2,s),.046,.92,2.173,0,a.position.z-.215)
        await roll()
    # Controlled kneel, sight and a burst. The same magazine then leaves the well.
    a=start(0)
    for i in 165:
        var s=i*STEP
        a.crouched=i>=12 and i<151
        a.body.aiming=i>22 and i<53
        a.set_look(0.,-.18+.19*smoothstep(.18,.79,s))
        tick(a,i>=31 and i<41,i==54)
        var u=smoothstep(1.34,2.37,s)*(1.-smoothstep(4.38,5.08,s))
        focus(-1.09+.63*sin(s*.71),.09+.083*u,lerpf(.90,.77,u),lerpf(2.06,1.14,u),0.,-.213)
        await roll()
    # Bolt cycle and eye line.
    a=start(1)
    for i in 63:
        var u=i/62.
        a.set_look(.0,-.14+.15*smoothstep(.0,.21,u))
        tick(a,i==13)
        focus(.70+.62*u,.063,1.368,.986,0,-.402)
        await roll()
    a=start(2)
    for i in 105:
        var u=i/104.
        a.body.aiming=i<18
        tick(a,i==9 or i==17,i==27)
        focus(.87-1.84*smoothstep(.0,.95,u),.058,1.291,1.02,0,-.295)
        await roll()
    a=start(1)
    for i in 45:
        var u=i/44.
        a.set_look(0,.01)
        tick(a)
        focus(-.96+.4*u,.088,1.357,.61,0,-.487)
        await roll()
    # The player's own camera. Shots, then a complete magazine animation.
    a=start(3)
    a.set_local_view(true)
    for i in 132:
        a.body.aiming=i>=10 and i<39
        tick(a,i>=20 and i<28,i==43)
        await roll()
    print("REEL DONE ",frames)
    quit()

