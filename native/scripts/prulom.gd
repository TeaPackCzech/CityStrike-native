extends RefCounted

const GOLD := Color("ffb440")
const WHITE := Color("fff9ed")
const GREY := Color("c2c0bb")
const BLACK := Color("101113")
const LINE := Color("464640")
const PLATE := Color("151719f5")
const BLUE := Color("71ccf6")
const RED := Color("ff995e")
const ART := preload("res://assets/prulom/a.png")
const MAPS := ["centrum.png","training.jpg","litomysl.jpg","kvetnice.jpg"]
const PLACES := ["Palackého náměstí","Výcvikový areál","Smetanovo náměstí","Park Proutnice"]
var display := SystemFont.new()
var heavy := SystemFont.new()
var body := SystemFont.new()
var mono := SystemFont.new()

func _init():
    display.font_names = PackedStringArray(["Impact","DIN Condensed"])
    heavy.font_names = PackedStringArray(["Avenir Next Condensed","Arial Narrow"])
    heavy.font_weight = 900
    body.font_names = PackedStringArray(["Helvetica Neue","Arial"])
    body.font_weight = 700
    mono.font_names = PackedStringArray(["Menlo"])
    mono.font_weight = 700

func box(bg:Color, edge:Color=LINE, pad:int=14, vertical:int=9) -> StyleBoxFlat:
    var s:=StyleBoxFlat.new()
    s.bg_color=bg
    s.border_color=edge
    s.set_border_width_all(1 if edge.a>0 else 0)
    s.content_margin_left=pad
    s.content_margin_right=pad
    s.content_margin_top=vertical
    s.content_margin_bottom=vertical
    return s

func install(root:Control):
    var theme:=Theme.new()
    root.theme=theme
    theme.default_font=body
    theme.default_font_size=17
    for kind in ["Button","LineEdit","OptionButton","PopupMenu","CheckButton","SpinBox","TabContainer"]:
        for key in ["font_color","font_pressed_color","font_focus_color","font_hover_color"]:
            theme.set_color(key,kind,WHITE)
        theme.set_color("font_disabled_color",kind,Color("999893"))
        theme.set_stylebox("normal",kind,box(Color("302d27")))
        theme.set_stylebox("hover",kind,box(Color("493a25"),GOLD))
        theme.set_stylebox("pressed",kind,box(BLACK,GOLD))
        theme.set_stylebox("focus",kind,box(Color.TRANSPARENT,GOLD))
    theme.set_stylebox("panel","PopupMenu",box(PLATE))
    theme.set_stylebox("panel","TabContainer",box(PLATE,LINE,21,18))
    theme.set_stylebox("slider","HSlider",box(LINE,Color.TRANSPARENT,0,3))
    for k in ["grabber_area","grabber_area_highlight"]:
        theme.set_stylebox(k,"HSlider",box(GOLD,Color.TRANSPARENT,0,3))
    theme.set_color("grabber_area_color","HSlider",GOLD)
    theme.set_color("button_checked_color","CheckButton",GOLD)
    theme.set_color("grabber_color","HSlider",GOLD)

func paint(b:Button,active:bool,action:bool=false):
    var normal:=box(GOLD if active else Color("202124e8"),GOLD if active else LINE)
    var hover:=box(Color("ffcb69") if active else Color("453929"),GOLD)
    var down:=box(Color("dd8b22"),GOLD)
    var off:=box(Color("191a1bee"),Color("353639"))
    if action:
        for state in [normal,hover,down,off]:
            state.skew=Vector2(.21,0)
            state.content_margin_left=24
            state.content_margin_right=24
    b.add_theme_stylebox_override("normal",normal)
    b.add_theme_stylebox_override("hover",hover)
    b.add_theme_stylebox_override("pressed",down)
    b.add_theme_stylebox_override("disabled",off)
    b.add_theme_color_override("font_color",BLACK if active else WHITE)
    b.add_theme_color_override("font_hover_color",BLACK if active else GOLD)
    b.add_theme_color_override("font_pressed_color",BLACK)
    b.add_theme_color_override("font_disabled_color",Color("94918c"))

func picture(parent:Control,tex:Texture2D) -> TextureRect:
    var art:=TextureRect.new()
    art.texture=tex
    art.mouse_filter=Control.MOUSE_FILTER_IGNORE
    art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
    parent.add_child(art)
    art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return art

func shade(parent:Control,alpha:float):
    var veil:=ColorRect.new()
    veil.color=Color(.017,.023,.036,alpha)
    parent.add_child(veil)
    veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return veil

func crest(c:Control,p:Vector2,s:float):
    for side in [-1,1]:
        var pts:=PackedVector2Array()
        for v in [Vector2(0,0),Vector2(.5,0),Vector2(.5,7),Vector2(2,6),Vector2(2,2),Vector2(5,1),Vector2(5,7),Vector2(0,10)]:
            pts.append(p+v*Vector2(side,1)*s)
        c.draw_colored_polygon(pts,GOLD)
        c.draw_line(p+Vector2(3.5*side,2.7)*s,p+Vector2(3.5*side,6)*s,BLACK,maxf(1,.4*s))

func icon(c:Control,index:int,at:Vector2,col:Color):
    c.draw_set_transform(at)
    match index:
        0:
            c.draw_arc(Vector2.ZERO,8,0,TAU,32,col,1.8,true)
            for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
                c.draw_line(dir*4,dir*11,col,1.6,true)
            c.draw_circle(Vector2.ZERO,1.5,col)
        1:
            for v in [Vector2(0,-7),Vector2(-7,7),Vector2(7,7)]:
                c.draw_rect(Rect2(v-Vector2(4,2.5),Vector2(8,5)),col,false,1.7)
                c.draw_line(v-Vector2(0,signf(v.y)*2.5),Vector2(v.x,0),col,1.7)
            c.draw_line(Vector2(-7,0),Vector2(7,0),col,1.7)
        2:
            for i in [-1,0,1]:
                var x:float=4 if i==0 else -4
                c.draw_line(Vector2(-10,i*7),Vector2(x-2,i*7),col,1.6)
                c.draw_line(Vector2(x+2,i*7),Vector2(10,i*7),col,1.6)
                c.draw_circle(Vector2(x,i*7),2.5,col,false,1.6,true)
        3:
            c.draw_arc(Vector2.ZERO,9,0,TAU,32,col,1.7,true)
            c.draw_circle(Vector2(0,-4),1.2,col)
            c.draw_line(Vector2(0,-1),Vector2(0,5),col,2)
        4:
            c.draw_arc(Vector2.ZERO,9,-1,PI+1,36,col,1.7,true)
            c.draw_line(Vector2(0,-11),Vector2(0,-1),col,2)
    c.draw_set_transform(Vector2.ZERO)

func home_row(b:Button,i:int,title:String,active:bool):
    var col:=BLACK if active else WHITE
    var w:=b.size.x
    var y:=roundf(b.size.y*.5)
    if active:
        b.draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w,0),Vector2(w-19,2*y),Vector2(0,2*y)]),GOLD)
        b.draw_line(Vector2(w-68,y),Vector2(w-43,y),BLACK,2)
        b.draw_polyline(PackedVector2Array([Vector2(w-52,y-9),Vector2(w-43,y),Vector2(w-52,y+9)]),BLACK,2,true)
    var x:=10 if active else 1
    b.draw_rect(Rect2(x,11,4 if active else 2,2*y-22),col if active else Color("ffffff55"))
    icon(b,i,Vector2(x+34,y),col)
    b.draw_string(heavy,Vector2(x+69,y+11),title,HORIZONTAL_ALIGNMENT_LEFT,-1,31,col)

func logo(c:Control):
    crest(c,Vector2(18,6),3.4)
    c.draw_string(mono,Vector2(56,30),"T A K T I C K Á   T Ý M O V Á   H R A",HORIZONTAL_ALIGNMENT_LEFT,-1,14,GOLD)
    c.draw_line(Vector2(397,24),Vector2(487,24),GOLD,1)
    var t:=Transform2D(Vector2(1,0),Vector2(-.16,1),Vector2(-5,164))
    c.draw_set_transform_matrix(t)
    var px:=126
    c.draw_string(display,Vector2.ZERO,"CITY",HORIZONTAL_ALIGNMENT_LEFT,-1,px,WHITE)
    c.draw_string(display,Vector2(display.get_string_size("CITY",HORIZONTAL_ALIGNMENT_LEFT,-1,px).x,0),"STRIKE",HORIZONTAL_ALIGNMENT_LEFT,-1,px,GOLD)
    c.draw_set_transform(Vector2.ZERO)

