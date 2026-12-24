class_name CityRules
extends RefCounted

const MAX_TEAM := 20
const DEFENDERS = 2
const ATTACKERS = 3
enum Phase { WAITING, BRIEFING, COMBAT, PLANTED, ROUND_RESULT, MATCH_RESULT }
enum Event { NONE, RESET, ROUND_STARTED, COMBAT_STARTED, BOMB_PLANTED, ROUND_ENDED }

var phase: int = Phase.WAITING
var round_number: int = 0
var deadline: float = 0.0
var buy_deadline: float = 0.0
var defender_wins: int = 0
var attacker_wins: int = 0
var winner: int = 0
var reason: String = ""
var cfg: Dictionary
var mode := "bomb"
var detonated := false

func _init(config: Dictionary = {}) -> void:
    cfg = config if not config.is_empty() else JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))

func reset() -> void:
    detonated = false
    phase = Phase.WAITING
    round_number = 0
    deadline = 0.0
    buy_deadline = 0.0
    defender_wins = 0
    attacker_wins = 0
    winner = 0
    reason = ""

func start_round(now: float) -> int:
    detonated = false
    phase = Phase.BRIEFING
    deadline = now + float(cfg.briefing)
    buy_deadline = deadline + float(cfg.buy_time)
    round_number += 1
    winner = 0
    reason = ""
    return Event.ROUND_STARTED

func finish(team: int, why: String, now: float) -> int:
    winner = team
    reason = why
    if team == DEFENDERS:
        defender_wins += 1
    elif team == ATTACKERS:
        attacker_wins += 1
    if maxi(defender_wins, attacker_wins) >= int(cfg.rounds_to_win):
        phase = Phase.MATCH_RESULT
        deadline = now + float(cfg.match_result)
    else:
        phase = Phase.ROUND_RESULT
        deadline = now + float(cfg.result)
    return Event.ROUND_ENDED

func advance(now: float, roster: Dictionary, alive: Dictionary) -> int:
    # A planted device stays live even if the last attacker leaves the server.
    if phase == Phase.PLANTED:
        if now >= deadline:
            detonated = true
            return finish(ATTACKERS, "Bomba explodovala", now)
        if int(alive.get(DEFENDERS,0)) == 0:
            return finish(ATTACKERS, "Obránci vyřazeni", now)
        return Event.NONE
    if phase in [Phase.ROUND_RESULT, Phase.MATCH_RESULT] and now < deadline:
        return Event.NONE
    if int(roster.get(DEFENDERS, 0)) == 0 or int(roster.get(ATTACKERS, 0)) == 0:
        if phase != Phase.WAITING:
            reset()
            return Event.RESET
        return Event.NONE
    match phase:
        Phase.WAITING:
            return start_round(now)
        Phase.BRIEFING:
            if now >= deadline:
                phase = Phase.COMBAT
                deadline = now + float(cfg.combat)
                return Event.COMBAT_STARTED
        Phase.COMBAT:
            var defenders_alive = int(alive.get(DEFENDERS, 0))
            var attackers_alive = int(alive.get(ATTACKERS, 0))
            if defenders_alive == 0 and attackers_alive == 0:
                return finish(0, "Oba týmy vyřazeny", now)
            if defenders_alive == 0:
                return finish(ATTACKERS, "Protivník vyřazen", now)
            if attackers_alive == 0:
                return finish(DEFENDERS, "Protivník vyřazen", now)
            if now >= deadline:
                return finish(ATTACKERS if mode == "hostage" else DEFENDERS, "Čas vypršel", now)
        Phase.ROUND_RESULT:
            if now >= deadline:
                return start_round(now)
        Phase.MATCH_RESULT:
            if now >= deadline:
                reset()
                return Event.RESET
    return Event.NONE

func plant(now: float) -> int:
    if mode != "bomb" or phase != Phase.COMBAT or now >= deadline:
        return Event.NONE
    phase = Phase.PLANTED
    deadline = now + float(cfg.bomb_time)
    return Event.BOMB_PLANTED

func defuse(now: float) -> int:
    if phase != Phase.PLANTED or now >= deadline:
        return Event.NONE
    return finish(DEFENDERS, "Bomba zneškodněna", now)

func live() -> bool:
    return phase == Phase.COMBAT or phase == Phase.PLANTED

func can_buy(now: float) -> bool:
    return (phase == Phase.BRIEFING or phase == Phase.COMBAT) and now < buy_deadline

func snapshot(now: float) -> Dictionary:
    return {"phase":phase,"round":round_number,"remaining":maxf(0.0, deadline-now),"defenders":defender_wins,"attackers":attacker_wins,"winner":winner,"reason":reason,"buy":can_buy(now),"mode":mode,"bomb_time":cfg.bomb_time,"detonated":detonated}
