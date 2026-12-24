extends RefCounted

const GRENADES := ["frag", "flash", "smoke"]
const DEFAULTS := [
    {"primary":"carbine", "secondary":"quiet", "grenades":["frag","flash"], "armor":true},
    {"primary":"compact", "secondary":"scatter", "grenades":["flash","smoke"], "armor":true},
    {"primary":"marksman", "secondary":"heavy", "grenades":["smoke","frag"], "armor":true},
]

static func weapon_allowed(equipment:Dictionary, id:String, slot:String) -> bool:
    if not equipment.has(id): return false
    var item:Dictionary = equipment[id]
    if slot == "primary": return item.slot == "primary"
    return item.slot == "secondary" or item.category == "Brokovnice"

static func normalize(value:Variant, index:int, equipment:Dictionary) -> Dictionary:
    var result:Dictionary = DEFAULTS[clampi(index,0,2)].duplicate(true)
    if not value is Dictionary: return result
    for slot in ["primary","secondary"]:
        var id = value.get(slot,"")
        if id is String and weapon_allowed(equipment,id,slot): result[slot] = id
    if result.primary == result.secondary: result.secondary = "quiet"
    var grenades = value.get("grenades",[])
    if grenades is Array and grenades.size()==2 and grenades[0] in GRENADES and grenades[1] in GRENADES:
        result.grenades = grenades.duplicate()
    if value.get("armor") is bool: result.armor = value.armor
    return result

static func cost(kit:Dictionary, equipment:Dictionary) -> int:
    var total := int(equipment.armor.price) if kit.armor else 0
    for id in kit.grenades: total += int(equipment[id].price)
    return total

static func description(kit:Dictionary, equipment:Dictionary) -> String:
    return "%s + %s | Nůž\n%s + %s | %s" % [
        equipment[kit.primary].name,equipment[kit.secondary].name,
        equipment[kit.grenades[0]].name,equipment[kit.grenades[1]].name,
        "Kevlar" if kit.armor else "Bez kevlaru"]
