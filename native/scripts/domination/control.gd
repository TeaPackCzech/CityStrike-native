extends RefCounted

# One signed meter per flag. Positive = police, negative = attackers.
# Ownership persists until the meter reaches zero. Either team must then
# raise its own flag all the way before that team scores.
const LIMIT := 2000
const SWEEP := 10.0
const CAPTURE := 8.0
const NEUTRALIZE := 6.0
const RESPAWN := 6.0
const DISTANT_SPAWN_MIN := 30.0
const DISTANT_SPAWN_MAX := 50.0
const MAX_TEAM := CityRules.MAX_TEAM
const BASE := -1
const LABELS := ["Šaffova", "Nám. B. Martinů", "Kostelní", "Hradební", "Palackého nám."]
const CENTERS := [Vector2(-82.5,-147.5),Vector2(-12.5,-10),Vector2(22.5,-80),Vector2(82.5,35),Vector2(110,-75)]
const RADII := [7.0,8.0,5.5,7.5,8.0]
const BASES := {2:Vector2(-137.5,47.5),3:Vector2(137.5,-150)}
const TEAMS := ["", "", "Policie", "Teroristé"]
const COLORS := [Color("dce5e6"),Color.WHITE,Color("53caff"),Color("ff825d")]
const EPS := 0.000001
var owners := PackedInt32Array([0,0,0,0,0])
var meters := PackedFloat64Array([0,0,0,0,0])
var held := PackedFloat64Array([0,0,0,0,0])
var blue := PackedInt32Array([0,0,0,0,0])
var red := PackedInt32Array([0,0,0,0,0])
var score := PackedInt32Array([0,0,0,0])
var sweep := 0.0
var elapsed := 0.0
var winner := 0
var reason := ""

static func rate(advantage:int) -> float:
    return sqrt(absi(advantage))

func count(team:int, index:int) -> int:
    return blue[index] if team == CityRules.DEFENDERS else red[index]

func can_spawn(team:int, index:int) -> bool:
    return team in [2,3] and (index == BASE or (index >= 0 and index < owners.size() and owners[index] == team))

# An owned flag remains deployable during neutralization. Use the outer
# positions until the flag is secure and has been raised fully again.
func uses_distant_spawn(team:int, index:int) -> bool:
    return index >= 0 and can_spawn(team,index) and (count(5-team,index)>0 or absf(meters[index])<1.0-EPS)

func full_control() -> int:
    return owners[0] if owners.count(owners[0]) == owners.size() else 0

func advance(delta:float) -> void:
    if winner: return
    elapsed += delta
    # Account for the preceding interval before awarding new ownership.
    var all_before := full_control()
    for i in owners.size():
        var previous := owners[i]
        var diff := blue[i]-red[i]
        var duration := delta
        if diff != 0:
            var direction := signi(diff)
            var work := rate(diff)*delta
            if direction*meters[i] < 0:
                var cost := absf(meters[i]) * (NEUTRALIZE if previous else CAPTURE)
                if work + EPS >= cost:
                    meters[i] = 0.0
                    owners[i] = 0
                    duration = cost/rate(diff)
                    work = maxf(0,work-cost)
                else:
                    meters[i] += direction*work/(NEUTRALIZE if previous else CAPTURE)
                    work = 0.0
            meters[i] = clampf(meters[i]+direction*work/CAPTURE,-1,1)
            if absf(meters[i]) >= 1.0-EPS:
                meters[i] = signf(meters[i])
                owners[i] = 2 if meters[i] > 0 else 3
        if previous:
            held[i] += duration
            var points := floori(held[i]+EPS)
            score[previous] += points
            held[i] -= points
        if previous != owners[i]: held[i] = 0.0
    var all_now := full_control()
    sweep = sweep+delta if all_now != 0 and all_before == all_now else 0.0
    if sweep+EPS >= SWEEP:
        winner = all_now
        reason = "Všech pět vlajek po dobu 10 s"
    elif maxi(score[2],score[3]) >= LIMIT and score[2] != score[3]:
        winner = 2 if score[2] > score[3] else 3
        reason = "Dosažen cíl %d bodů" % LIMIT

func snapshot() -> Array:
    return [owners, meters, blue, red, score, sweep, elapsed]

func sync(data:Array) -> void:
    owners = data[0]
    meters = data[1]
    blue = data[2]
    red = data[3]
    score = data[4]
    sweep = data[5]
    elapsed = data[6]
