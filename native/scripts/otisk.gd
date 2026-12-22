extends RefCounted

# Screen print on warm stock, with an opaque ink layer for fine type.
const PAPER := Color("f9ead1")
const INK := Color("1c1714")
const MUTED := Color("594d41")
const LINE := Color("9f8c74")
const WASH := Color("e6d6bd")
const VERMILION := Color("df2b12")
const BLUE := Color("154f72")
const RED := Color("af2413")
const TEAMS := [PAPER,PAPER,BLUE,RED]
const ART := preload("res://assets/otisk/c.png")
const MAPS := ["centrum.png","training.jpg","litomysl.jpg","kvetnice.jpg"]
const PLACES := ["Palackého náměstí","Výcvikový areál","Smetanovo náměstí","Park Proutnice"]
var display := SystemFont.new()
var heavy := SystemFont.new()
var body := SystemFont.new()
var mono := SystemFont.new()

func _init():
    display.font_names=PackedStringArray(["Impact","DIN Condensed"])
    heavy.font_names=PackedStringArray(["Helvetica Neue","Arial Black"])
    heavy.font_weight=900
    body.font_names=PackedStringArray(["Helvetica Neue","Arial"])
    body.font_weight=700
    mono.font_names=PackedStringArray(["Menlo"])
    mono.font_weight=700

func box(bg:Color,edge:Color=LINE,pad:int=14,vertical:int=9) -> StyleBoxFlat:
    var s:=StyleBoxFlat.new()
    s.bg_color=bg
    s.border_color=edge
    s.set_border_width_all(1 if edge.a>0 else 0)
    s.content_margin_left=pad
    s.content_margin_right=pad
    s.content_margin_top=vertical
    s.content_margin_bottom=vertical
    return s

func sheet(pad:int=14,vertical:int=9) -> StyleBoxFlat:
    var s:=box(PAPER,INK,pad,vertical)
    s.set_border_width_all(2)
    s.shadow_color=INK
    s.shadow_size=1
    s.shadow_offset=Vector2(5,5)
    return s

func install(root:Control):
    var theme:=Theme.new()
    root.theme=theme
    theme.default_font=body
    theme.default_font_size=17
    for kind in ["Button","LineEdit","OptionButton","PopupMenu","CheckButton","SpinBox","TabContainer"]:
        for key in ["font_color","font_pressed_color","font_focus_color","font_hover_color","font_hover_pressed_color","font_readonly_color"]:
            theme.set_color(key,kind,INK)
        theme.set_color("font_disabled_color",kind,MUTED)
        theme.set_color("font_placeholder_color",kind,MUTED)
        theme.set_color("caret_color",kind,RED)
        theme.set_stylebox("normal",kind,box(WASH))
        theme.set_stylebox("hover",kind,box(Color("f4d0ac"),RED))
        theme.set_stylebox("pressed",kind,box(WASH,RED))
        theme.set_stylebox("disabled",kind,box(Color("e5dac8")))
        theme.set_stylebox("focus",kind,box(Color.TRANSPARENT,RED))
    theme.set_stylebox("panel","PopupMenu",box(PAPER,INK))
    theme.set_stylebox("panel","TabContainer",sheet(21,18))
    theme.set_stylebox("slider","HSlider",box(Color("c3af93"),Color.TRANSPARENT,0,3))
    for k in ["grabber_area","grabber_area_highlight"]:
        theme.set_stylebox(k,"HSlider",box(VERMILION,Color.TRANSPARENT,0,3))
    theme.set_color("button_checked_color","CheckButton",RED)
    theme.set_color("button_unchecked_color","CheckButton",INK)
    theme.set_color("grabber_color","HSlider",RED)
    theme.set_constant("modulate_arrow","OptionButton",1)
    theme.set_stylebox("separator","HSeparator",box(LINE,Color.TRANSPARENT,0,1))
    theme.set_stylebox("grabber","VScrollBar",box(INK,Color.TRANSPARENT,5,4))
    theme.set_stylebox("scroll","VScrollBar",box(WASH,Color.TRANSPARENT,5,4))

func paint(b:Button,active:bool,action:bool=false):
    var normal:=box(INK if active else PAPER,INK if active or action else LINE)
    if not active and b.has_meta("list_entry"):
        normal=box(PAPER,LINE)
        normal.set_border_width_all(0)
        normal.border_width_bottom=1
    b.add_theme_stylebox_override("normal",normal)
    b.add_theme_stylebox_override("hover",box(RED,INK))
    b.add_theme_stylebox_override("pressed",box(INK,VERMILION))
    b.add_theme_stylebox_override("disabled",box(Color("eadfcf"),Color("cbbca6")))
    b.add_theme_color_override("font_color",PAPER if active else INK)
    b.add_theme_color_override("font_hover_color",PAPER)
    b.add_theme_color_override("font_pressed_color",PAPER)
    b.add_theme_color_override("font_disabled_color",Color("75685b"))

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
    veil.color=Color(PAPER,alpha)
    parent.add_child(veil)
    veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return veil

func crest(c:Control,p:Vector2,s:float,color:Color=INK):
    c.draw_set_transform(p,0,Vector2.ONE*s)
    c.draw_rect(Rect2(-5,2,10,6),color)
    c.draw_rect(Rect2(-2,1,4,2),color)
    c.draw_rect(Rect2(-.75,-.4,1.5,2),color)
    c.draw_colored_polygon(PackedVector2Array([Vector2(1,.7),Vector2(-2.2,5.3),Vector2(-.35,5.3),Vector2(-1,7.8),Vector2(2.4,3.8),Vector2(.6,3.8)]),PAPER)
    c.draw_set_transform(Vector2.ZERO)

func home_row(b:Button,i:int,title:String,active:bool):
    var col:=PAPER if active else INK
    var w:=b.size.x
    var y:=roundf(b.size.y*.5)
    if active:
        b.draw_rect(Rect2(Vector2.ZERO,b.size),INK)
        b.draw_line(Vector2(w-48,y),Vector2(w-18,y),VERMILION,4)
        b.draw_polyline(PackedVector2Array([Vector2(w-31,y-12),Vector2(w-18,y),Vector2(w-31,y+12)]),VERMILION,4,true)
    b.draw_rect(Rect2(0,b.size.y-2,w,2),INK)
    b.draw_string(mono,Vector2(13,y+6),"%02d" % (i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,17,col)
    b.draw_string(heavy,Vector2(57,y+11),title,HORIZONTAL_ALIGNMENT_LEFT,-1,29,col)

func logo(c:Control):
    for y in [0,54]:c.draw_rect(Rect2(0,y,430,3),INK)
    crest(c,Vector2(18,12),3.6,VERMILION)
    c.draw_string(mono,Vector2(49,33),"POLIČKA  /  LITOMYŠL  /  KVĚTNICE",HORIZONTAL_ALIGNMENT_LEFT,-1,16,INK)
    # The two lines have equal optical width despite different letter counts.
    for i in 2:
        var word:="CITY" if i==0 else "STRIKE"
        var px:=162
        var sx:float=(418 if i==0 else 446)/display.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
        c.draw_set_transform(Vector2(-4+6*i,243+137*i),-.065,Vector2(sx,1))
        c.draw_string(display,Vector2.ZERO,word,HORIZONTAL_ALIGNMENT_LEFT,-1,px,INK if i==0 else VERMILION)
    c.draw_set_transform(Vector2.ZERO)

func edition(c:Control):
    c.draw_rect(Rect2(Vector2.ZERO,c.size),INK)
    c.draw_string(mono,Vector2(15,27),"CS  "+str(ProjectSettings.get_setting("application/config/version")),HORIZONTAL_ALIGNMENT_LEFT,-1,16,PAPER)
    var x:=127
    for w in [3,1,2,5,1,3,2,1,4,3,1,5,2,1]:
        c.draw_rect(Rect2(x,10,w,21),PAPER)
        x+=w+2

func print_photo(photo:TextureRect):
    var ink:=ShaderMaterial.new()
    ink.shader=Shader.new()
    ink.shader.code="""
shader_type canvas_item;
render_mode unshaded;
void fragment() {
    vec4 tex = texture(TEXTURE, UV);
    float v = dot(tex.rgb, vec3(.299, .587, .114));
    COLOR = vec4(mix(tex.rgb, vec3(v) * vec3(1.05, 1.0, .92), .76), tex.a);
}
"""
    photo.material=ink

