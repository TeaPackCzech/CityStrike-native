extends Control

func _draw() -> void:
    var center:=size*.5
    var radius:=minf(center.x,center.y)*.95
    var black:=Color(0.002,0.004,0.005,1.0)
    var ext:=size.length()
    draw_arc(center,radius+ext*.5,0,TAU,256,black,ext+1.5,true)
    for i in 16:
        draw_arc(center,radius-2-i*1.7,0,TAU,192,Color(0,0,0,.68*pow(1.0-i/16.0,2)),2.0,true)
    for dir in [Vector2.RIGHT,Vector2.DOWN]:
        draw_line(center-dir*radius,center+dir*radius,black,1.5,true)
        for side in [-1,1]:
            draw_line(center+side*dir*radius*.65,center+side*dir*radius,black,4.0)
            for i in range(1,6):
                draw_circle(center+side*dir*radius*i*.094,1.75,black)

