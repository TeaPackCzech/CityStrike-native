extends Area3D

# Dedicated ray targets. Movement, bot visibility and grenades keep using
# the single character capsule. The head no longer spans shoulder width.
const LAYER := 16
const HEAD_RADIUS := 0.165
var skull := CollisionShape3D.new()
var chest := CollisionShape3D.new()
var stomach := CollisionShape3D.new()
var legs := CollisionShape3D.new()

func _init() -> void:
    collision_layer = LAYER
    collision_mask = 0
    monitoring = false
    monitorable = false
    skull.name = "head"
    var sphere := SphereShape3D.new()
    sphere.radius = HEAD_RADIUS
    skull.shape = sphere
    add_child(skull)
    chest.name = "chest"
    stomach.name = "stomach"
    legs.name = "legs"
    for zone in [chest,stomach,legs]:
        zone.shape = BoxShape3D.new()
        add_child(zone)
    resize(1.82)

func resize(height:float) -> void:
    skull.position.y = height-HEAD_RADIUS
    var pelvis := height*0.43
    var ribs := height*0.60
    set_box(legs,0.0,pelvis,0.44,0.34)
    set_box(stomach,pelvis,ribs,0.40,0.33)
    set_box(chest,ribs,height-0.30,0.54,0.39)

func set_box(zone:CollisionShape3D, low:float, high:float, width:float, depth:float) -> void:
    zone.position.y = (low+high)*0.5
    zone.shape.size = Vector3(width,high-low,depth)

func region(index:int) -> String:
    return str(shape_owner_get_owner(shape_find_owner(index)).name)
