class_name CityActor
extends CharacterBody3D

const TacticalAudio = preload("res://weapons/tactical_audio.gd")

var actor_id: int = 0
var team: int = CityRules.DEFENDERS
var display_name := "Operator"
var bot := false
var local_view := false
var base_fov := 78.0
var alive := true:
    set(value):
        alive = value
        if not value: hit_zones.collision_layer = 0
var health := 100.0
var armor := 0.0
var credits := 1200
var death_age := -1.0
var death_turn := 0.0
var replay_hidden := false
var peer_death_replay := false
const CORPSE_HOLD := 5.0
const CORPSE_FADE := 1.0
var kills := 0
var deaths := 0
var played_round := 0
var has_kit := false
var has_helmet := false
var nightvision := false
var flash_left := 0.0
var last_purchases: Array[String] = []
var yaw := 0.0
var pitch := 0.0
var equipment: Dictionary = {}
var inventory: Dictionary = {}
var ammunition: Dictionary = {}
var equipped := "quiet"
var weapon_history: Array[String] = []
var slash_chain := 0.0
var knife_recovery := 0.0
var knife_stab := false
var handling = preload("res://weapons/handling.gd").new(self)
var fire_cooldown := 0.0
var reload_left := 0.0
var fire_was_down := false
var cadence_overrun := 0.0
var fire_control := preload("res://weapons/fire_control.gd").new()
const TAG_DURATION := 0.32
const TAG_SLOWDOWN := 0.24
const DAMAGE_FADE := 0.9
var tag_time := 0.0
# Left, right, front (top), rear (bottom) in the view at impact.
var damage_edges := Vector4.ZERO
var model_kind := ""
var head: Node3D
var camera: Camera3D
var mount: Node3D
const Operator = preload("res://operators/operator.gd")
var body: Operator
var character_variant := 0
var domination_loadout:Dictionary = {}
var domination_buy_until := 0.0
var third_mount: Node3D
var hit_zones := preload("res://weapons/hit_zones.gd").new()
var capsule: CapsuleShape3D
var headroom_probe: SphereShape3D
var shape_node: CollisionShape3D
var config: Dictionary
var crouched := false
var walk_phase := 0.0
var network_motion_active := false
var network_position := Vector3.ZERO
var network_age := 0.0
var network_interval := 0.05
var network_yaw := 0.0
var network_pitch := 0.0

func _ready() -> void:
    collision_layer = 2
    collision_mask = 1 | 2 | 4 | 8
    floor_snap_length = 0.33
    floor_max_angle = deg_to_rad(48.0)
    capsule = CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.82
    headroom_probe = SphereShape3D.new()
    headroom_probe.radius = capsule.radius - 0.01
    shape_node = CollisionShape3D.new()
    shape_node.shape = capsule
    shape_node.position.y = capsule.height * 0.5
    add_child(shape_node)
    add_child(hit_zones)
    body = Operator.new()
    body.setup(self,character_variant)
    body.name = "CharacterModel"
    add_child(body)
    third_mount = Node3D.new()
    third_mount.position = Vector3(0.22, 1.22, -0.33)
    body.add_child(third_mount)
    head = Node3D.new()
    head.position.y = 1.66
    add_child(head)
    camera = Camera3D.new()
    camera.fov = base_fov
    camera.near = 0.04
    camera.far = 900.0
    head.add_child(camera)
    mount = Node3D.new()
    mount.position = Vector3(0.29, -0.245, -0.55)
    mount.rotation = Vector3(0.02, -0.02, -0.035)
    camera.add_child(mount)
    mount.visible = local_view
    camera.current = local_view
    default_inventory()

func default_inventory() -> void:
    weapon_history.clear()
    inventory = {"secondary":"quiet" if team==CityRules.DEFENDERS else "burst", "melee":"utility"}
    ammunition.clear()
    for id in inventory.values():
        var item = equipment[id]
        ammunition[id] = {"mag":int(item.magazine), "reserve":int(item.get("initial_reserve",item.reserve))}
    equipped = str(inventory.secondary)
    armor = 0.0
    has_kit = false
    has_helmet = false
    nightvision = false
    reload_left = 0.0
    fire_cooldown = 0.0
    update_model()

func update_model() -> void:
    if not is_instance_valid(mount) or not equipment.has(equipped):
        return
    var kind = str(equipment[equipped].model)
    if kind == model_kind and mount.get_child_count() > 0:
        return
    model_kind = kind
    for n in mount.get_children():
        mount.remove_child(n)
        n.queue_free()
    for n in third_mount.get_children():
        third_mount.remove_child(n)
        n.queue_free()
    mount.add_child(CityModels.gun(kind))
    var third := CityModels.gun(kind)
    third_mount.add_child(third)
    handling.bind(kind)
    body.advance(0.0)

func set_local_view(enabled: bool) -> void:
    local_view = enabled
    if is_instance_valid(body):
        mount.visible = enabled and alive
        camera.current = enabled
        handling.present()
        body.advance(0.0)

func spawn_at(point: Vector3, carry: bool, facing: float = 0.0) -> void:
    network_motion_active = false
    death_age = -1.0
    death_turn = 0.0
    set_corpse_fade(0.0)
    if not carry:
        default_inventory()
    else:
        for id in inventory.values():
            if ammunition.has(id) and int(equipment[id].magazine) > 0:
                var total = int(ammunition[id].mag) + int(ammunition[id].reserve)
                ammunition[id].mag = mini(total, int(equipment[id].magazine))
                ammunition[id].reserve = maxi(0, total - int(ammunition[id].mag))
    alive = true
    refresh_visibility()
    health = 100.0
    global_position = point
    velocity = Vector3.ZERO
    collision_layer = 2
    crouched = false
    hit_zones.collision_layer = hit_zones.LAYER
    hit_zones.resize(1.82)
    capsule.height = 1.82
    shape_node.position.y = .91
    head.position.y = 1.66
    mount.visible = local_view
    reload_left = 0.0
    fire_cooldown = 0.0
    fire_was_down = false
    slash_chain = 0.0
    knife_recovery = 0.0
    cadence_overrun = 0.0
    tag_time = 0.0
    damage_edges = Vector4.ZERO
    fire_control.reset()
    fire_control.airborne = false
    fire_control.landing = 0.0
    set_look(facing, 0.0)
    update_model()
    handling.reset()
    if handling.active(): handling.play("Draw")
    else: handling.play("Draw",0.30)
    body.reset_pose()

func set_look(new_yaw: float, new_pitch: float) -> void:
    yaw = wrapf(new_yaw, -PI, PI)
    pitch = clampf(new_pitch, -1.45, 1.45)
    rotation.y = yaw
    head.rotation = Vector3(fire_control.elevation(pitch),fire_control.kick.x,0.0)

func buy(id: String, free_weapon: bool = false) -> String:
    if not alive or not equipment.has(id):
        return "Předmět není dostupný"
    var item = equipment[id]
    if item.slot == "bomb" or item.slot == "melee": return "Předmět není na prodej"
    var price = 0 if free_weapon and item.slot in ["primary","secondary"] else int(item.price)
    var availability = str(item.get("team", "both"))
    if availability == "defenders" and team != CityRules.DEFENDERS or availability == "attackers" and team != CityRules.ATTACKERS:
        return "Předmět je určen pro druhý tým"
    if item.slot == "primary_ammo" or item.slot == "secondary_ammo":
        var weapon_slot = "primary" if item.slot == "primary_ammo" else "secondary"
        if not inventory.has(weapon_slot):
            return "Zbraň není ve výbavě"
        var weapon = str(inventory[weapon_slot])
        var spec = equipment[weapon]
        if int(ammunition[weapon].reserve) >= int(spec.reserve):
            return "Zásoba munice je plná"
        price = int(spec.ammo_price)
        if credits < price:
            return "Nedostatek kreditů"
        ammunition[weapon].reserve = mini(int(spec.reserve), int(ammunition[weapon].reserve) + int(spec.magazine))
        credits -= price
        if not last_purchases.has(id):last_purchases.append(id)
        return "Zakoupeny náboje " + str(spec.caliber)
    var slot = str(item.slot)
    if slot == "helmet" and armor >= 100.0 and not has_helmet:
        price = int(item.price) - int(equipment.armor.price)
    if credits < price:
        return "Nedostatek kreditů"
    if slot == "armor":
        if armor >= 100.0:
            return "Brnění je již plné"
        armor = 100.0
    elif slot == "helmet":
        if armor >= 100.0 and has_helmet: return "Výbava je již kompletní"
        armor = 100.0
        has_helmet = true
    elif slot == "kit":
        if team != CityRules.DEFENDERS or has_kit: return "Souprava dostupná obráncům"
        has_kit = true
    elif slot == "nightvision":
        if nightvision: return "Již ve výbavě"
        nightvision = true
    else:
        if inventory.get(slot, "") == id:
            if item.has("max_carry") and int(ammunition[id].mag) < int(item.max_carry):
                ammunition[id].mag += 1
                credits -= price
                if last_purchases.count(id)<int(item.max_carry):last_purchases.append(id)
                return "Zakoupen další granát"
            return "Již ve výbavě"
        var old = inventory.get(slot, "")
        if old != "":
            ammunition.erase(old)
        inventory[slot] = id
        ammunition[id] = {"mag":int(item.magazine), "reserve":int(item.get("initial_reserve",item.reserve))}
        equip(id)
    credits -= price
    for previous in last_purchases.duplicate():
        if equipment[previous].slot == slot: last_purchases.erase(previous)
    last_purchases.append(id)
    return "Zakoupeno"

func equip(id: String) -> void:
    if not inventory.values().has(id):
        return
    if equipped != id:
        # Record completed equips only. A consumed grenade or a replaced
        # gun must never displace the last weapon that is still carried.
        weapon_history.erase(id)
        if inventory.values().has(equipped):
            weapon_history.push_front(equipped)
        if equipment[equipped].slot == "melee":
            fire_cooldown = 0.0
        if not handling.active() and inventory.values().has(equipped): emit_audio("holster")
        equipped = id
        fire_control.reset()
        # Multiple rifles share a placeholder mesh. Equip must still cancel
        # any queued rounds and the previous weapon's reload.
        handling.reset()
        if reload_left > 0.0: fire_cooldown = 0.0
        reload_left = 0.0
        fire_cooldown = maxf(fire_cooldown, 0.18)
        if equipment[id].slot == "melee":
            fire_cooldown = maxf(fire_cooldown,knife_recovery)
        update_model()
        if not handling.active() and handling.action.is_empty(): handling.play("Draw",0.30)

func select_slot(slot: String) -> void:
    if slot == "last_weapon":
        while not weapon_history.is_empty():
            var previous: String = weapon_history.pop_front()
            if inventory.values().has(previous):
                equip(previous)
                return
    elif inventory.has(slot):
        equip(str(inventory[slot]))

func credit(amount: int) -> void:
    credits = clampi(credits + amount, 0, int(config.max_credits))

func emit_audio(cue:String, weapon:String="", at_feet:bool=false) -> void:
    if not alive or not is_inside_tree() or handling.replica: return
    var point := global_position + Vector3.UP * (0.12 if at_feet else 1.4)
    var source := "" if at_feet else (equipped if weapon.is_empty() else weapon)
    TacticalAudio.play(self,source,cue,point,local_view)
    var game := get_parent()
    if game.has_method("broadcast_actor_audio"):
        game.broadcast_actor_audio(actor_id,source,cue,point)

func step(delta: float, command: Dictionary, move_enabled: bool) -> void:
    # Preserve the fraction of a tick between successive automatic shots.
    var repeating:bool = fire_was_down or handling.burst_remaining>0
    cadence_overrun = maxf(delta-fire_cooldown,0.0) if repeating and fire_cooldown>0.0 and delta<=0.05 else 0.0
    fire_cooldown = maxf(0.0, fire_cooldown - delta)
    slash_chain = maxf(0.0, slash_chain - delta)
    knife_recovery = maxf(0.0, knife_recovery - delta)
    if fire_cooldown < 0.000001: fire_cooldown = 0.0
    var item:Dictionary = equipment[equipped]
    tag_time = maxf(0.0,tag_time-delta)
    fade_damage_edges(delta)
    fire_control.advance(delta,item,crouched)
    if reload_left > 0.0:
        reload_left = maxf(0.0, reload_left - delta)
        if reload_left < 0.000001 and ammunition.has(equipped):
            reload_left = 0.0
            var data = ammunition[equipped]
            var count = mini(int(item.magazine) - int(data.mag), int(data.reserve))
            if item.has("shell_time"):
                count = mini(count,1)
                if count>0: emit_audio("shell")
            data.mag += count
            data.reserve -= count
            if item.has("shell_time") and data.mag < item.magazine and data.reserve>0:
                reload_left = float(item.shell_time)
    flash_left = maxf(0.0, flash_left - delta)
    if not alive:
        return
    handling.tick(delta,command,move_enabled)
    body.aiming = handling.aim_held or handling.zoom>0
    set_look(float(command.get("yaw", yaw)), float(command.get("pitch", pitch)))
    if not move_enabled:
        velocity = Vector3.ZERO
        return
    var movement: Vector2 = command.get("move", Vector2.ZERO)
    movement = movement.limit_length(1.0)
    crouched = bool(command.get("crouch", false))
    var wanted_height = 1.25 if crouched else 1.82
    var next_height = move_toward(capsule.height, wanted_height, delta * 3.5)
    if next_height > capsule.height and not can_expand_capsule(next_height):
        next_height = capsule.height
        crouched = true
    if not is_equal_approx(capsule.height,next_height): hit_zones.resize(next_height)
    capsule.height = next_height
    shape_node.position.y = capsule.height * 0.5
    var speed = float(config.crouch_speed) if crouched else (float(config.walk_speed) if command.get("walk", false) else float(config.normal_speed))
    speed *= float(equipment[equipped].get("move_scale", 1.0))
    speed *= 1.0 - TAG_SLOWDOWN * tag_time / TAG_DURATION
    var forward = Basis(Vector3.UP, yaw) * Vector3(movement.x, 0.0, movement.y)
    velocity.x = move_toward(velocity.x, forward.x * speed, delta * 28.0)
    velocity.z = move_toward(velocity.z, forward.z * speed, delta * 28.0)
    var was_grounded := is_on_floor()
    if not was_grounded:
        velocity.y -= 9.8 * delta
    elif command.get("jump", false) and not crouched:
        velocity.y = 4.1
        emit_audio("jump","",true)
    var impact_speed := maxf(-velocity.y,0.0)
    move_and_slide()
    if not was_grounded and is_on_floor() and impact_speed>2.2:
        emit_audio("land","",true)
    fire_control.contact(is_on_floor(),impact_speed)
    walk_phase += delta * velocity.length() * 2.5
    var bob = sin(walk_phase) * 0.018 if is_on_floor() and movement.length() > 0.05 else 0.0
    head.position.y = lerpf(head.position.y, (1.04 if crouched else 1.66) + bob, minf(delta * 12.0, 1.0))
    var slot = str(command.get("slot", ""))
    if slot != "" and not handling.slot_request(slot):
        select_slot(slot)
    if command.get("reload", false):
        start_reload()

func can_expand_capsule(height: float) -> bool:
    var query = PhysicsShapeQueryParameters3D.new()
    query.shape = headroom_probe
    query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (height - headroom_probe.radius))
    query.collision_mask = collision_mask
    query.exclude = [get_rid()]
    query.margin = 0.005
    return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func start_reload() -> void:
    if not alive or handling.busy() or not ammunition.has(equipped) or reload_left > 0.0:
        return
    var item = equipment[equipped]
    var data = ammunition[equipped]
    if int(item.magazine) > 0 and int(data.mag) < int(item.magazine) and int(data.reserve) > 0:
        if item.has("shell_time"):
            reload_left = 0.30 + float(item.shell_time)
            handling.reset()
            emit_audio("release")
            return
        reload_left = float(item.reload)
        handling.reload_begin(int(data.mag)==0,reload_left)
        fire_cooldown = maxf(fire_cooldown, reload_left)

func try_fire(down: bool, alternate: bool = false) -> bool:
    var item = equipment[equipped]
    var stab:bool = alternate and item.slot == "melee"
    down = down or stab
    var fresh := down and not fire_was_down
    var trigger = handling.trigger(down,fresh,bool(item.automatic))
    fire_was_down = down
    if not alive or not trigger or fire_cooldown > 0.0:
        return false
    var data = ammunition[equipped]
    if reload_left>0.0:
        if not item.has("shell_time") or data.mag<=0: return false
        reload_left = 0.0
    if int(item.magazine) > 0:
        if int(data.mag) <= 0:
            if int(data.reserve)>0:
                start_reload()
            elif fresh and handling.firearm():
                handling.play("Dry",0.22)
                fire_cooldown=0.25
            return false
        data.mag -= 1
    fire_cooldown = 60.0 / float(item.stab.rpm if stab else item.rpm)
    if item.automatic or handling.burst_remaining>0:
        fire_cooldown -= cadence_overrun
    fire_control.fire(self,item)
    if item.slot == "melee":
        knife_stab = stab
        knife_recovery = fire_cooldown
        body.fire("stab" if stab else "slash")
        emit_audio("stab" if stab else "slash")
        return true
    body.fire()
    if item.model == "grenade":
        emit_audio("pin")
        emit_audio("throw")
    handling.fired(int(data.mag)==0)
    set_look(yaw,pitch)
    return true

func aim_direction(spread: float = 0.0, shot: bool = false) -> Vector3:
    var frame := fire_control.shot_basis if shot else fire_control.basis(yaw,pitch)
    return fire_control.direction(frame,spread)

func current_cone() -> float:
    if handling.replica: return handling.remote_cone
    return fire_control.cone(self,equipment[equipped])

func eye_position() -> Vector3:
    return head.global_position

func take_hit(damage: float, headshot: bool, source: Vector3 = Vector3.INF) -> bool:
    if not alive:
        return false
    if headshot:
        damage *= 2.4
    var absorbed = minf(armor, damage * 0.45) if not headshot or has_helmet else 0.0
    armor -= absorbed
    return apply_damage(damage-absorbed,source,absorbed)

func take_bullet(damage:float, region:String, armor_fraction:float, source:Vector3=Vector3.INF) -> bool:
    if not alive: return false
    match region:
        "head": damage *= 4.0
        "stomach": damage *= 1.25
        "legs": damage *= 0.75
    var armor_before := armor
    if armor>0.0 and region!="legs" and (region!="head" or has_helmet):
        var saved := minf(armor*2.0,damage*(1.0-armor_fraction))
        armor = maxf(0.0, armor-saved*0.5)
        damage -= saved
    var loss := floorf(damage)
    return apply_damage(loss,source,armor_before-armor)

func register_damage(impact:float, source:Vector3) -> void:
    tag_time = TAG_DURATION
    var strength := clampf(0.62 + impact*0.012,0.62,1.0)
    var weights := Vector4.ONE*0.5
    if source.is_finite():
        var relative := Basis(Vector3.UP,-yaw)*(source-global_position)
        var horizontal := Vector2(relative.x,relative.z)
        if horizontal.length_squared()>0.0001:
            horizontal = horizontal.normalized()
            # Strongly favor the nearest cardinal edge; blend on diagonals.
            var x := horizontal.x*absf(horizontal.x)
            var z := horizontal.y*absf(horizontal.y)
            weights = Vector4(maxf(-x,0.0),maxf(x,0.0),maxf(-z,0.0),maxf(z,0.0))
            weights /= maxf(absf(x),absf(z))
    for i in 4:
        var pulse := strength*weights[i]
        damage_edges[i] = minf(1.0,maxf(damage_edges[i],pulse)+minf(damage_edges[i],pulse)*0.45)

func fade_damage_edges(delta:float) -> void:
    for i in 4:
        damage_edges[i] = move_toward(damage_edges[i],0.0,delta*DAMAGE_FADE)

func apply_damage(loss:float, source:Vector3=Vector3.INF, armor_loss:float=0.0) -> bool:
    if not alive: return false
    if loss>0.0 or armor_loss>0.0:
        register_damage(loss+armor_loss,source)
    health = maxf(0.0,health-loss)
    if loss>0.0: body.hit()
    if health <= 0.0:
        alive = false
        deaths += 1
        collision_layer = 0
        velocity = Vector3.ZERO
        mount.visible = false
        return true
    return false

func begin_death(direction:Vector3) -> void:
    death_age = 0.0
    var horizontal := Vector2(direction.x,direction.z)
    death_turn = angle_difference(yaw,atan2(horizontal.x,horizontal.y)) if horizontal.length_squared()>0.0001 else 0.0
    domination_buy_until = 0.0
    refresh_visibility()

func refresh_visibility() -> void:
    visible = not replay_hidden and (alive or (death_age >= 0.0 and death_age < CORPSE_HOLD + CORPSE_FADE))

func set_corpse_fade(amount:float) -> void:
    for node in body.find_children("*","MeshInstance3D",true,false):
        var mesh := node as MeshInstance3D
        mesh.transparency = amount

func advance_corpse(delta:float) -> void:
    if alive or death_age < 0.0: return
    death_age += delta
    refresh_visibility()
    if visible and death_age >= CORPSE_HOLD:
        set_corpse_fade(clampf((death_age-CORPSE_HOLD)/CORPSE_FADE,0.0,1.0))

func snapshot() -> Dictionary:
    return {"id":actor_id,"team":team,"name":display_name,"bot":bot,"pos":global_position,"vel":velocity,"yaw":yaw,"pitch":pitch,"alive":alive,"health":health,"armor":armor,"credits":credits,"equipped":equipped,"inventory":inventory,"ammo":ammunition,"reload":reload_left,"kills":kills,"deaths":deaths,"crouched":crouched,"kit":has_kit,"helmet":has_helmet,"nightvision":nightvision,"flash":flash_left,"damage_edges":damage_edges,"weapon_state":handling.snapshot(),"operator_pose":body.snapshot(),"death_age":death_age,"death_turn":death_turn}

func receive_network_motion(s: Dictionary) -> void:
    var point: Vector3 = s.pos
    # New actors, deaths and respawns must appear at the authoritative point.
    var snap := not network_motion_active or alive != bool(s.alive) or network_position.distance_to(point) > 1.5
    if network_motion_active and network_age > 0.0:
        network_interval = lerpf(network_interval, clampf(network_age, 1.0 / 120.0, 0.10), 0.15)
    network_motion_active = true
    network_position = point
    network_age = 0.0
    network_yaw = float(s.yaw)
    network_pitch = float(s.pitch)
    velocity = s.vel
    if snap:
        global_position = point
        head.position.y = 1.04 if bool(s.crouched) else 1.66
        if not local_view: set_look(network_yaw, network_pitch)

func advance_network_motion(delta: float) -> void:
    # Continue at the last authoritative velocity between packets. A bounded
    # prediction keeps the view responsive and prevents drifting on packet loss.
    var horizon := clampf(network_interval * 3.0, 0.075, 0.15)
    var previous_age := minf(network_age, horizon)
    network_age += delta
    var age := minf(network_age, horizon)
    var movement := velocity * (age - previous_age)
    var predicted := network_position + velocity * age
    var weight := 1.0 - exp(-18.0 * delta)
    # Spread position corrections over render frames instead of snapping on RPCs.
    global_position = (global_position + movement).lerp(predicted, weight)
    head.position.y = lerpf(head.position.y, 1.04 if crouched else 1.66, 1.0 - exp(-12.0 * delta))
    if not local_view:
        set_look(lerp_angle(yaw, network_yaw, weight), lerpf(pitch, network_pitch, weight))

func apply_snapshot(s: Dictionary, preserve_motion: bool = false) -> void:
    if not preserve_motion:
        network_motion_active = false
        global_position = s.pos
        velocity = s.vel
    var previously_alive := alive
    alive = bool(s.alive)
    death_age = float(s.get("death_age",-1.0))
    death_turn = float(s.get("death_turn",0.0))
    if alive and not previously_alive: set_corpse_fade(0.0)
    refresh_visibility()
    health = float(s.health)
    armor = float(s.armor)
    credits = int(s.credits)
    inventory = s.inventory.duplicate(true)
    ammunition = s.ammo.duplicate(true)
    reload_left = float(s.reload)
    kills = int(s.kills)
    deaths = int(s.deaths)
    crouched = bool(s.crouched)
    has_kit = bool(s.kit)
    has_helmet = bool(s.helmet)
    nightvision = bool(s.nightvision)
    flash_left = float(s.flash)
    damage_edges = s.get("damage_edges",Vector4.ZERO) if alive else Vector4.ZERO
    equipped = str(s.equipped)
    if not preserve_motion: head.position.y = 1.04 if crouched else 1.66
    mount.visible = local_view and alive
    collision_layer = 0
    hit_zones.collision_layer = 0
    update_model()
    handling.apply(s.get("weapon_state",[]))
    if not preserve_motion: set_look(yaw if local_view else float(s.yaw),pitch if local_view else float(s.pitch))
    body.sync(s.get("operator_pose",[]))
    if not alive and death_age>=CORPSE_HOLD: set_corpse_fade(clampf((death_age-CORPSE_HOLD)/CORPSE_FADE,0.0,1.0))

func _process(delta:float) -> void:
    if network_motion_active: advance_network_motion(delta)
    handling.replica_step(delta)
    body.advance(delta,true)
