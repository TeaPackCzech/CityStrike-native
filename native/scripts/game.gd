class_name CityGame
extends Node3D

const PORT = 27832
const Profile = preload("res://scripts/player_profile.gd")
const Battle = preload("res://scripts/domination/battle.gd")
var domination:Battle
var death_replay := preload("res://scripts/death_replay.gd").new()
var next_bot_id := -1
const OperatorAssets = preload("res://operators/operator.gd")
const Ballistics = preload("res://weapons/ballistics.gd")
const WeaponHandling = preload("res://weapons/handling.gd")
var config: Dictionary
var equipment: Dictionary
var rules: CityRules
var arena: CityArena
var hud
var players: Dictionary = {}
var remote_commands: Dictionary = {}
const BotBrain = preload("res://scripts/bot_brain.gd")
const BotTactics = preload("res://scripts/bot_tactics.gd")
var bot_tactics := BotTactics.new()
var bot_difficulty := 1
var observing := false
var watched_id := 0
var bot_brains: Dictionary[int,BotBrain] = {}
var bot_routes: Dictionary = {}
var remote_round: Dictionary = {}
var remote_profile_sent := false
# Interactive joins negotiate identity before admitting a player. Keep the
# existing RPC signatures so earlier LAN clients can still join new hosts.
const JOIN_PREFIX := "citystrike_join_identity_v1:"
const JOIN_OPTIONS := "join_options_v1"
const JOIN_ACCEPTED := "join_accepted_v1"
var choose_join_identity := false
var join_offer: Dictionary = {}
var join_map := ""
var join_waiting := false
var pickup_nodes: Array = []
var grenades: Array = []
var clouds: Array = []
var bomb_node: Node3D
var preview_camera: Camera3D
var active := false
var loading := false
var networked := false
var is_host := true
var skip_preview := false
var assets:=preload("res://scripts/map_assets.gd").new()
var cached_arenas:Dictionary[String,CityArena]={}
var prepared_draws:Dictionary={}
var prepared_match_draws:Dictionary={}
var prefetched_equipment:=false
var selection_revision:=0
var cache_limit:=3
var log_times:=OS.get_environment("CITYSTRIKE_TIMINGS")=="1"
var now := 0.0
var local_id := 1
var look_yaw := 0.0
var look_pitch := 0.0
var pending_slot := ""
var snapshot_clock := 0.0
var bot_count := 3
var bomb_carrier := 0
var bomb_dropped := false
var bomb_site := -1
var bomb_pos := Vector3.ZERO
var kit_nodes: Array[Node3D] = []
var operation_site := -1
var drop_owner := 0
var pickup_after := 0.0
var last_safe_bomb_pos := Vector3.ZERO
var blocked_triggers := {}
var bomb_feedback = preload("res://scripts/bomb_feedback.gd").new()
var objective_operator := 0
var objective_progress := 0.0
var loss_streak: Dictionary = {CityRules.DEFENDERS:0,CityRules.ATTACKERS:0}
var pending_peers: Array[int] = []
var audio_explosion: AudioStream
var user_team := CityRules.DEFENDERS
var game_mode := "bomb"
var hostages: Array = []
var rescue_marker: Node3D
var rescue_point := Vector3.ZERO
var bind_ip := "*"
var selected_operator := 0
var settings = preload("res://scripts/settings.gd").new()
var voice = preload("res://scripts/voice_chat.gd").new()
var step_distance: Dictionary = {}


func _ready() -> void:
    get_tree().auto_accept_quit=false
    config = JSON.parse_string(FileAccess.get_file_as_string("res://data/match.json"))
    equipment = JSON.parse_string(FileAccess.get_file_as_string("res://data/equipment.json"))
    rules = CityRules.new(config)
    audio_explosion = load("res://assets/explosion.wav")
    setup_input()
    settings.apply_video(self)
    settings.apply_audio()
    voice.name = "VoiceChat"
    voice.game = self
    add_child(voice)
    hud = load("res://scripts/hud.gd").new()
    add_child(hud)
    hud.configure(self)
    multiplayer.peer_connected.connect(on_peer_connected)
    multiplayer.peer_disconnected.connect(on_peer_disconnected)
    multiplayer.connected_to_server.connect(func(): hud.notice("Připojeno, čekám na server…"))
    multiplayer.connection_failed.connect(func(): leave_session("Nelze se připojit k serveru"))
    multiplayer.server_disconnected.connect(func(): leave_session("Server ukončil spojení"))
    var memory:=OS.get_memory_info()
    if int(memory.get("physical",0))>0 and int(memory.physical)<12*1024*1024*1024:cache_limit=1
    if not skip_preview:
        menu_ready.call_deferred()

func menu_ready()->void:
    # The home screen is full-screen artwork. No city sits behind that image.
    # An explicit map argument still requests the legacy 3D preview.
    if "--"+hud.selected_map() in OS.get_cmdline_user_args():
        await start_preview()
        return
    if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
    if log_times:print("CITYTIME menu ",Time.get_ticks_msec())
    if loading or active or hud.quitting:return
    # Compile the common draw variants offscreen while the player is choosing
    # settings, rather than in the first city's expensive material pass.
    prefetch_equipment()
    await get_tree().process_frame
    if loading or active or hud.quitting:return
    WeaponHandling.prepare_effects()
    CityModels.prepare_grenades()
    warm_shot_materials()

func prefetch_equipment()->void:
    if prefetched_equipment or DisplayServer.get_name()=="headless":return
    prefetched_equipment=true
    assets.common(OperatorAssets.ROSTER,CityModels.ANIMATED)

func prefetch_selection()->void:
    if skip_preview or loading or active or DisplayServer.get_name()=="headless":return
    selection_revision+=1
    var revision:=selection_revision
    await get_tree().create_timer(.18).timeout
    if revision!=selection_revision or active or loading or hud.quitting or not hud.setup_view.is_visible_in_tree():return
    var id:String=hud.selected_map()
    if (arena and arena.map_id==id) or cached_arenas.has(id):assets.select("")
    else:assets.select(id)

func _process(_delta:float)->void:
    assets.poll()
    if active and not loading and not is_host:
        var local := local_actor()
        if local and local.alive: local.set_look(look_yaw, look_pitch)

func _exit_tree()->void:
    if not skip_preview:get_viewport().disable_3d=false
    assets.close()
    free_inactive()

func free_inactive()->void:
    for old in cached_arenas.values():old.free()
    cached_arenas.clear()

func park_arena()->void:
    if not is_instance_valid(arena):return
    remove_child(arena)
    # Match actors, flags and effects belong to CityGame, outside CityArena.
    # Only the immutable world, its physics and navigation are kept.
    if arena.sites.size()!=2 or cache_limit==0:
        arena.free()
    else:
        if cached_arenas.size()>=cache_limit:
            var oldest:String=cached_arenas.keys()[0]
            cached_arenas[oldest].free()
            cached_arenas.erase(oldest)
        cached_arenas[arena.map_id]=arena
    arena=null

func _notification(what:int) -> void:
    if what==NOTIFICATION_OS_MEMORY_WARNING:
        cache_limit=0
        free_inactive()
    if what==NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(hud):hud.quit_game()

func setup_input() -> void:
    settings.apply_bindings()

func start_preview() -> void:
    if await load_arena(hud.selected_map()):
        show_preview()
        hud.notice(arena.map_title.get_slice(" · ",0)+" je připravena")

func show_preview() -> void:
    get_viewport().disable_3d=false
    if not is_instance_valid(preview_camera):
        preview_camera = Camera3D.new()
        add_child(preview_camera)
    preview_camera.position = arena.preview_point
    preview_camera.look_at(arena.preview_target)
    preview_camera.far = 900
    preview_camera.current = true

func load_arena(id: String) -> bool:
    if loading:
        return false
    if is_instance_valid(arena) and arena.map_id == id and arena.sites.size()==2:
        return true
    var started:=Time.get_ticks_msec()
    selection_revision+=1
    loading=true
    hud.set_loading(true)
    var restored:CityArena=cached_arenas.get(id)
    cached_arenas.erase(id)
    # The full-screen menu covers the previous map. Detach it now so that
    # its shadows, SSAO and reflections don't compete with the next upload.
    park_arena()
    if DisplayServer.get_name()!="headless":
        prefetch_equipment()
        assets.select("" if restored else id)
    await get_tree().process_frame
    while assets.waiting():await get_tree().process_frame
    if not assets.valid():
        if restored:cached_arenas[id]=restored
        assets.consumed()
        loading=false
        hud.set_loading(false)
        return false
    CityModels.prepare_arsenal()
    for variant in OperatorAssets.ROSTER:OperatorAssets.scene_for(variant)
    WeaponHandling.prepare_sounds()
    CityModels.prepare_grenades()
    var prepared:=Time.get_ticks_msec()
    arena=restored if restored else CityArena.new()
    arena.name="Arena"
    add_child(arena)
    arena.site_radius=float(config.site_radius)
    if restored:
        arena.site_visual(-1)
        if is_instance_valid(arena.pond_reflection):
            arena.pond_reflection.resume()
    else:
        arena.build(id)
    assets.consumed()
    arena.apply_video(settings.values)
    var built:=Time.get_ticks_msec()
    warm_shot_materials()
    if not restored:prepare_reflected_models()
    # Restored collision bodies still have to re-enter the physics world.
    await get_tree().physics_frame
    await get_tree().physics_frame
    var physics:=Time.get_ticks_msec()
    var result:=restored!=null or arena.finalize()
    loading=false
    hud.set_loading(false)
    if log_times:
        print("CITYTIME ",id," cached=",restored!=null," resources=",prepared-started," build=",built-prepared," sync=",physics-built," navigation=",Time.get_ticks_msec()-physics)
    return result

func warm_shot_materials()->void:
    var msaa:=get_viewport().msaa_3d
    if not prepared_draws.has(msaa):
        prepare_draws()
        prepared_draws[msaa]=true
    if is_instance_valid(arena) and DisplayServer.get_name()!="headless":
        var vp:=get_viewport()
        var key:=[arena.map_id,msaa,vp.screen_space_aa,vp.scaling_3d_mode,vp.scaling_3d_scale,arena.environment.ssao_enabled,arena.environment.glow_enabled,arena.light.shadow_enabled]
        if not prepared_match_draws.has(key):
            prepare_match_shot_materials()
            prepared_match_draws[key]=true

# Compile the actual line, muzzle and brass draw variants on an isolated
# target while the level loads. Nothing is spawned into the match.
func prepare_draws() -> void:
    if DisplayServer.get_name()=="headless":return
    var scratch:=SubViewport.new()
    scratch.name="PrepareShotMaterials"
    scratch.size=Vector2i(64,64)
    scratch.world_3d=World3D.new()
    scratch.msaa_3d=get_viewport().msaa_3d
    scratch.render_target_update_mode=SubViewport.UPDATE_ONCE
    add_child(scratch)
    var camera:=Camera3D.new()
    scratch.add_child(camera)
    camera.current=true
    var light:=OmniLight3D.new()
    scratch.add_child(light)
    prepare_shot_meshes(scratch,camera.position)
    RenderingServer.frame_post_draw.connect(scratch.queue_free,CONNECT_ONE_SHOT)

# Warm the actual Forward+ arena target, including the first muzzle light.
# The menu's generic material warmup has no arena environment or sunlight.
func prepare_match_shot_materials() -> void:
    var vp:=get_viewport()
    var scratch:=SubViewport.new()
    scratch.name="PrepareMatchShotMaterials"
    scratch.size=Vector2i(vp.get_texture().get_size())
    scratch.world_3d=World3D.new()
    scratch.msaa_3d=vp.msaa_3d
    scratch.screen_space_aa=vp.screen_space_aa
    scratch.scaling_3d_mode=vp.scaling_3d_mode
    scratch.scaling_3d_scale=vp.scaling_3d_scale
    scratch.render_target_update_mode=SubViewport.UPDATE_ONCE
    add_child(scratch)
    var camera:=Camera3D.new()
    camera.position=Vector3(0,1.1,4.0)
    camera.environment=arena.environment
    scratch.add_child(camera)
    camera.current=true
    scratch.add_child(arena.light.duplicate())
    for position in [camera.position+Vector3(0,0,-.2),Vector3(0,1.1,.35)]:
        var flash:=OmniLight3D.new()
        flash.light_color=Color("ffb365")
        flash.light_energy=2.2
        flash.omni_range=1.6
        flash.position=position
        scratch.add_child(flash)
    for i in [0,2]:
        var suit=OperatorAssets.scene_for(OperatorAssets.ROSTER[i]).instantiate()
        scratch.add_child(suit)
        suit.get_node("Operator/Skeleton3D/SleevesFP").hide()
        suit.position=Vector3(-.6 if i==0 else .6,0,0)
        suit.get_node("AnimationPlayer").active=false
    for id in CityModels.ANIMATED:
        var weapon=CityModels.weapon_scene(id).instantiate()
        scratch.add_child(weapon)
        weapon.position=Vector3(0,1.1,0)
    prepare_shot_meshes(scratch,camera.position)
    print("CITY_WARM_MATCH_EFFECTS ",arena.map_id," ",scratch.msaa_3d," ",scratch.size)
    RenderingServer.frame_post_draw.connect(scratch.queue_free,CONNECT_ONE_SHOT)

# The first shot may be visible in either the main or the reflected view.
# Both need pipelines for their own target format and sample count.
func prepare_shot_meshes(scratch:SubViewport,eye:Vector3) -> void:
    var index:=0
    for mesh in [WeaponHandling.flash_mesh,WeaponHandling.trace_mesh,WeaponHandling.casings[0],WeaponHandling.casings[1]]:
        var model:=MeshInstance3D.new()
        model.mesh=mesh
        model.position=eye+Vector3((index-1.5)*.045,0,-.2)
        model.rotation.x=.45
        if index==0:model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        scratch.add_child(model)
        index+=1
    for mesh in CityModels.grenade_clouds:
        var effect:=MeshInstance3D.new()
        effect.mesh=mesh
        effect.position=eye+Vector3(0,0,-6)
        scratch.add_child(effect)

# Reflection uses its own non-MSAA render pass. Submit common equipment and
# skinned vertex layouts offscreen before they can enter that view in play.
func prepare_reflected_models() -> void:
    if DisplayServer.get_name()=="headless" or not is_instance_valid(arena.pond_reflection):return
    var water=arena.pond_reflection
    if not water.is_processing():return
    var scratch=SubViewport.new()
    scratch.name="PrepareReflectedModels"
    scratch.size=Vector2i(128,72)
    scratch.world_3d=World3D.new()
    scratch.msaa_3d=water.mirror.msaa_3d
    scratch.render_target_update_mode=SubViewport.UPDATE_ONCE
    add_child(scratch)
    var camera=Camera3D.new()
    scratch.add_child(camera)
    camera.environment=water.camera.environment
    camera.make_current()
    camera.position=Vector3(0,1.0,5.0)
    var sun=arena.light.duplicate()
    scratch.add_child(sun)
    for slot in 2:
        var suit=OperatorAssets.scene_for(OperatorAssets.ROSTER[2*slot]).instantiate()
        scratch.add_child(suit)
        suit.get_node("Operator/Skeleton3D/SleevesFP").hide()
        suit.position=Vector3(-1+2*slot,0,0)
    for id in CityModels.ANIMATED:
        var model=CityModels.weapon_scene(id).instantiate()
        scratch.add_child(model)
        model.position=Vector3(0,1,1)
    prepare_shot_meshes(scratch,camera.position)
    RenderingServer.frame_post_draw.connect(scratch.queue_free,CONNECT_ONE_SHOT)


static func supports_mode(id:String, mode:String) -> bool:
    match id:
        "litomysl", "kvetnice": return mode in ["bomb","domination"]
        "policka": return mode in ["bomb","domination","hostage"]
        "training": return mode in ["bomb","hostage"]
        _: return false

func start_local(map_name: String, team_size: int, selected_team: int = CityRules.DEFENDERS, mode: String = "bomb", spectator:bool = false) -> bool:
    if loading or active or not supports_mode(map_name,mode): return false
    networked = false
    is_host = true
    local_id = 1
    observing = spectator
    user_team = selected_team
    game_mode = mode if mode in ["domination","hostage"] else "bomb"
    bot_count = clampi(team_size, 1, CityRules.MAX_TEAM)
    if not await load_arena(map_name):
        hud.notice("Mapa se nepodařila načíst")
        return false
    if not begin_session(): return false
    if not observing: add_actor(1, user_team, settings.values.player_name, false, true)
    add_bots(bot_count)
    hud.notice("Trénink proti botům")
    return true

func host_session(map_name: String, team_size: int, selected_team: int = CityRules.DEFENDERS, mode: String = "bomb") -> void:
    if loading or active or not supports_mode(map_name,mode): return
    var peer := ENetMultiplayerPeer.new()
    peer.set_bind_ip(bind_ip)
    var error := peer.create_server(PORT, 2 * CityRules.MAX_TEAM - 1)
    if error != OK:
        hud.notice("Server nelze spustit: " + error_string(error))
        return
    multiplayer.multiplayer_peer = peer
    networked = true
    is_host = true
    user_team = selected_team
    game_mode = mode if mode in ["domination","hostage"] else "bomb"
    local_id = multiplayer.get_unique_id()
    if not await load_arena(map_name):
        leave_session("Mapa není dostupná")
        return
    if not begin_session(): return
    add_actor(local_id, user_team, settings.values.player_name, false, true)
    bot_count = clampi(team_size, 1, CityRules.MAX_TEAM)
    if team_size > 1: add_bots(bot_count)
    for id in pending_peers:
        offer_join(id)
    pending_peers.clear()
    hud.notice("LAN server · UDP %d" % PORT)

func join_session(address: String, interactive: bool = false) -> void:
    if loading or active or networked: return
    address=address.strip_edges()
    if address.is_empty():
        hud.notice("Zadej IP adresu serveru")
        return
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_client(address,PORT)
    if error != OK:
        hud.notice("Spojení selhalo: " + error_string(error))
        return
    networked = true
    is_host = false
    choose_join_identity = interactive
    join_offer.clear()
    join_map = ""
    join_waiting = false
    multiplayer.multiplayer_peer = peer
    var saved:int=settings.remember_server(address)
    hud.refresh_saved_servers()
    if interactive: hud.show_join_waiting(true)
    hud.notice("Připojuji se na " + address if saved==OK else "Připojuji se, adresu se nepodařilo uložit")

@rpc("authority", "call_remote", "reliable")
func client_start(id: String, mode: String) -> void:
    if is_host: return
    if not supports_mode(id,mode):
        leave_session("Nepodporovaná mapa nebo režim")
        return
    game_mode=mode
    remote_profile_sent = false
    local_id = multiplayer.get_unique_id()
    if choose_join_identity:
        if join_offer.is_empty():
            leave_session("Server nepodporuje výběr týmu a skinu. Aktualizuj server.")
            return
        join_map = id
        hud.show_join_options(join_offer)
        return
    if not await load_arena(id):
        leave_session("Mapa není dostupná")
        return
    if not begin_session(): return
    client_ready.rpc_id(1,settings.values.player_name)

func join_capacity() -> Dictionary:
    var humans := {CityRules.DEFENDERS:0, CityRules.ATTACKERS:0}
    for actor:CityActor in players.values():
        if not actor.bot: humans[actor.team] += 1
    return {"humans":humans,"limit":CityRules.MAX_TEAM}

func offer_join(id:int) -> void:
    buy_result.rpc_id(id,JOIN_OPTIONS,join_capacity())
    client_start.rpc_id(id,arena.map_id,game_mode)

func confirm_join_identity(team:int, variant:int) -> void:
    if not choose_join_identity or not networked or is_host or active or loading or join_waiting or join_map.is_empty(): return
    if team not in [CityRules.DEFENDERS,CityRules.ATTACKERS] or variant not in [0,1]: return
    join_waiting = true
    hud.show_join_waiting()
    var peer := multiplayer.multiplayer_peer
    if not await load_arena(join_map):
        if multiplayer.multiplayer_peer == peer: leave_session("Mapa není dostupná")
        return
    if not networked or multiplayer.multiplayer_peer != peer: return
    client_ready.rpc_id(1,JOIN_PREFIX+JSON.stringify({"name":settings.values.player_name,"team":str(team),"skin":str(variant)}))

@rpc("any_peer", "call_remote", "reliable")
func client_ready(player_name:String) -> void:
    if not is_host or not active: return
    var id = multiplayer.get_remote_sender_id()
    if players.has(id): return
    var explicit_identity := player_name.begins_with(JOIN_PREFIX)
    var team:int = CityRules.DEFENDERS if count_team(CityRules.DEFENDERS) <= count_team(CityRules.ATTACKERS) else CityRules.ATTACKERS
    var variant := 0
    if explicit_identity:
        var identity:Variant = JSON.parse_string(player_name.trim_prefix(JOIN_PREFIX))
        if not identity is Dictionary or not identity.get("name") is String or identity.get("team") not in ["2","3"] or identity.get("skin") not in ["0","1"]:
            var offer := join_capacity()
            offer["reason"] = "Neplatná volba týmu nebo skinu."
            buy_result.rpc_id(id,JOIN_OPTIONS,offer)
            return
        team = int(identity.team)
        variant = int(identity.skin)
        player_name = identity.name
        if int(join_capacity().humans[team]) >= CityRules.MAX_TEAM:
            var offer := join_capacity()
            offer["reason"] = "Vybraný tým je plný. Zvol stranu znovu."
            buy_result.rpc_id(id,JOIN_OPTIONS,offer)
            return
        if domination or count_team(team) >= bot_count:
            make_room(team)
    elif domination or count_team(team) >= bot_count:
        team = make_room()
        if team == 0:
            multiplayer.multiplayer_peer.disconnect_peer(id)
            return
    var name_value=player_name.strip_edges().left(24)
    var actor = add_actor(id,team,name_value if not name_value.is_empty() else "Hráč %d" % id,false,false,variant)
    if explicit_identity:
        buy_result.rpc_id(id,JOIN_ACCEPTED,{"team":team,"skin":variant})
    if domination:
        send_snapshot()
        return
    if rules.live():
        actor.take_hit(2000.0,false)
    elif rules.phase == CityRules.Phase.BRIEFING:
        actor.played_round = rules.round_number
        if team == CityRules.ATTACKERS and players.has(bomb_carrier) and players[bomb_carrier].bot:
            give_bomb(actor)
    send_snapshot()

# LAN clients take over a bot slot. Automatic joins retain the original balancing.
func make_room(requested_team:int = 0) -> int:
    var humans := {2:0,3:0}
    var bots := {}
    for actor:CityActor in players.values():
        if actor.bot: bots[actor.team] = actor
        else: humans[actor.team] += 1
    var team := requested_team if requested_team in [2,3] else (2 if humans[2]<=humans[3] else 3)
    if humans[team] >= Battle.Rules.MAX_TEAM: return 0
    if bots.has(team):
        var bot:CityActor = bots[team]
        if domination:
            domination.forget_orders(bot.actor_id)
            domination.respawn_at.erase(bot.actor_id)
        else:
            if objective_operator == bot.actor_id: cancel_operation()
            if bomb_carrier == bot.actor_id: drop_bomb(bot)
            bot_brains.erase(bot.actor_id)
            bot_routes.erase(bot.actor_id)
            step_distance.erase(bot.actor_id)
            blocked_triggers.erase(bot.actor_id)
        players.erase(bot.actor_id)
        bot.alive = false
        bot.collision_layer = 0
        bot.queue_free()
    return team

func on_peer_connected(id: int) -> void:
    if not is_host or not networked: return
    if active:
        offer_join(id)
    else:
        pending_peers.append(id)

func on_peer_disconnected(id: int) -> void:
    voice.forget_peer(id)
    pending_peers.erase(id)
    blocked_triggers.erase(id)
    if players.has(id):
        if objective_operator == id: cancel_operation()
        if bomb_carrier == id and is_host: drop_bomb(players[id])
        players[id].queue_free()
        players.erase(id)
    remote_commands.erase(id)
    if domination and is_host and active:
        domination.forget_orders(id)
        domination.respawn_at.erase(id)
        if bot_count>1: add_bots(bot_count)

func begin_session() -> bool:
    if game_mode != "domination" and not arena.prepare_round_slots(CityRules.MAX_TEAM if networked else bot_count):
        leave_session("Mapa nemá dost průchozích míst pro nasazení týmů.")
        return false
    get_viewport().disable_3d=false
    active = true
    now = 0.0
    death_replay.reset(self)
    rules.reset()
    rules.mode=game_mode
    next_bot_id = -1
    if game_mode=="domination":
        domination = Battle.new()
        add_child(domination)
        if not domination.build(self):
            leave_session("Chyba stanovišť na mapě " + arena.map_title)
            return false
    for node in arena.site_models:node.visible=game_mode=="bomb"
    if game_mode=="hostage":setup_rescue_marker()
    remote_round = rules.snapshot(now)
    loss_streak = {CityRules.DEFENDERS:0,CityRules.ATTACKERS:0}
    hud.show_game()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if domination else Input.MOUSE_MODE_CAPTURED
    return true

func leave_session(message: String = "") -> void:
    active = false
    death_replay.reset(self)
    voice.reset_session()
    observing = false
    watched_id = 0
    if networked and multiplayer.multiplayer_peer:
        multiplayer.multiplayer_peer.close()
        multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    networked = false
    is_host = true
    choose_join_identity = false
    join_offer.clear()
    join_map = ""
    join_waiting = false
    for actor in players.values(): actor.queue_free()
    players.clear()
    pending_peers.clear()
    if domination:
        domination.queue_free()
        domination = null
    remote_commands.clear()
    bot_routes.clear()
    step_distance.clear()
    clear_round_objects()
    if is_instance_valid(rescue_marker):rescue_marker.queue_free();rescue_marker=null
    if is_instance_valid(arena):
        for node in arena.site_models:node.visible=true
        show_preview()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    hud.show_menu()
    if not skip_preview:get_viewport().disable_3d=true
    if not message.is_empty(): hud.notice(message)

func count_team(team: int) -> int:
    var count = 0
    for actor in players.values():
        if actor.team == team: count += 1
    return count

func add_actor(id: int, team: int, label: String, is_bot: bool, is_local: bool, variant:int = -1) -> CityActor:
    var actor := CityActor.new()
    actor.name = "Actor_%d" % id
    actor.actor_id = id
    actor.team = team
    actor.display_name = label
    actor.bot = is_bot
    actor.local_view = is_local
    actor.equipment = equipment
    actor.config = config
    actor.base_fov = settings.values.fov
    actor.credits = 5000 if domination else int(config.start_credits)
    var spawn_list = arena.spawns[team] if domination else arena.round_slots[team]
    var count = count_team(team)
    # The local selection opens its roster. Subsequent teammates alternate.
    var first_variant := clampi(selected_operator,0,1) if team == user_team else 0
    actor.character_variant = (first_variant + count) % 2 if is_bot else (settings.values.player_skin if is_local else 0)
    if variant in [0,1]: actor.character_variant = variant
    if is_local: actor.domination_loadout = settings.values.loadouts[settings.values.selected_loadout].duplicate(true)
    players[id] = actor
    add_child(actor)
    var point: Vector3 = spawn_list[count % spawn_list.size()]
    if networked and is_host and not domination:
        # A newly joined human can replace a bot from the middle of the
        # roster. During briefing its free slot need not be the last one.
        for offset in spawn_list.size():
            var trial:Vector3 = spawn_list[(count+offset)%spawn_list.size()]
            if not players.values().any(func(a:CityActor):return a!=actor and a.alive and a.position.distance_squared_to(trial)<0.85*0.85):
                point = trial
                break
    var target: Vector3 = arena.sites[0]
    var dir = target - point
    actor.spawn_at(point,false,atan2(-dir.x,-dir.z))
    if is_local:
        look_yaw = actor.yaw
        look_pitch = 0.0
        actor.set_local_view(true)
    if domination: domination.bench(actor)
    if not is_host:
        actor.hit_zones.collision_layer = 0
        actor.collision_layer = 0
    return actor

func add_bots(team_size: int) -> void:
    var labels = ["Vlk","Marek","Jan","Lípa","Atlas","Nora","Borek","Jitka","Viktor","Tereza"]
    labels.append_array(["Robin","Pavel","Saša","Iveta","Karel","Anna","Otto","René","Petr","Eva"])
    labels.append_array(["Adam","Václav","Hana","Zora","Miloš","Milan","Lenka","Roman","Patrik","Petra","David","Tomáš","Lucie","Kamil","Ondra","Ema","Ivo","Zdeněk","Nela","Alex"])
    for team in [CityRules.DEFENDERS,CityRules.ATTACKERS]:
        while count_team(team) < team_size:
            add_actor(next_bot_id,team,labels[(-next_bot_id-1)%labels.size()],true,false)
            next_bot_id -= 1

func request_deployment(index:int) -> void:
    if not domination or hud.paused: return
    var kit:Dictionary = settings.values.loadouts[settings.values.selected_loadout]
    if is_host:
        if local_actor(): local_actor().domination_loadout = kit.duplicate(true)
        domination.deploy(local_actor(),index)
    elif remote_round.get("profile_loadouts",false):
        send_profile(kit)
        deploy_remote.rpc_id(1,index)
    else:
        hud.notice("Server vyžaduje aktualizaci pro loadouty")
        deploy_remote.rpc_id(1,index)

func send_profile(kit:Dictionary) -> void:
    remote_buy.rpc_id(1,"profile:"+JSON.stringify({"skin":settings.values.player_skin,"kit":kit,"death_replay":true}))

func apply_remote_profile(actor:CityActor, data:Dictionary) -> void:
    actor.peer_death_replay = bool(data.get("death_replay",false))
    var skin := int(data.get("skin",0))
    var kit = data.get("kit",{})
    actor.character_variant = clampi(skin,0,1)
    actor.body.select(actor.character_variant)
    if not actor.alive: actor.domination_loadout = Profile.normalize(kit,0,equipment)

@rpc("any_peer","call_remote","reliable")
func deploy_remote(index:int) -> void:
    if is_host and domination:
        domination.deploy(players.get(multiplayer.get_remote_sender_id()),index)

func local_actor() -> CityActor:
    return players.get(local_id) as CityActor

func physical_gameplay_buttons() -> int:
    # Cocoa translates Ctrl+left into a contextual right click. Captured
    # gameplay needs the physical buttons, which NSEvent reports separately.
    if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
        return -1
    if not DisplayServer.window_is_focused(): return 0
    return DisplayServer.mouse_get_button_state()

func gameplay_button(action:String, physical_buttons:int) -> bool:
    var binding:Dictionary = settings.values.bindings[action]
    if physical_buttons >= 0 and binding.type == "mouse":
        return (physical_buttons & (1 << (int(binding.code) - 1))) != 0
    return Input.is_action_pressed(action)

func _input(event:InputEvent) -> void:
    if active and domination and hud.deployment.is_visible_in_tree() and not hud.paused and not hud.settings_panel.visible:
        if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_SPACE:
            hud.deployment.confirm()
            get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
    if not active or hud.settings_panel.visible: return
    if event.is_action_pressed("escape"):
        hud.toggle_pause()
        get_viewport().set_input_as_handled()
    elif observing:
        if not hud.paused and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_LEFT,KEY_RIGHT]:
            cycle_observer(-1 if event.keycode == KEY_LEFT else 1)
            get_viewport().set_input_as_handled()
        return
    elif domination and (not local_actor() or not local_actor().alive): return
    elif event.is_action_pressed("shop") and not hud.paused:
        hud.toggle_shop()
        get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        var local=local_actor()
        var speed=0.0024*settings.values.sensitivity*(local.camera.fov/settings.values.fov if local else 1.0)
        look_yaw -= event.relative.x * speed
        look_pitch = clampf(look_pitch - event.relative.y * speed*(-1.0 if settings.values.invert_y else 1.0),-1.45,1.45)
    elif event.is_action_pressed("autobuy") and not hud.paused:
        purchase("autobuy")
    elif event.is_action_pressed("rebuy") and not hud.paused:
        purchase("rebuy")
    elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        if event.is_action_pressed("next_primary"): pending_slot = "primary"
        if event.is_action_pressed("next_secondary"): pending_slot = "secondary"

func read_input() -> Dictionary:
    var actor = local_actor()
    var enabled = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and actor != null and actor.alive
    var slot = pending_slot
    pending_slot = ""
    if enabled:
        for name in ["primary","secondary","melee","grenade","bomb","flash","smoke","last_weapon"]:
            if Input.is_action_just_pressed(name): slot = name
    var result = {"yaw":look_yaw,"pitch":look_pitch,"move":Vector2.ZERO,"jump":false,"walk":false,"crouch":false,"fire":false,"reload":false,"use":false,"drop":false,"slot":slot,"aim":false}
    if enabled:
        var physical_buttons := physical_gameplay_buttons()
        result.merge({"move":Input.get_vector("left","right","forward","back"),"jump":Input.is_action_just_pressed("jump"),"walk":Input.is_action_pressed("walk"),"crouch":Input.is_action_pressed("crouch"),"fire":gameplay_button("fire",physical_buttons),"reload":Input.is_action_just_pressed("reload"),"use":Input.is_action_pressed("use"),"drop":Input.is_action_just_pressed("drop"),"aim":gameplay_button("aim",physical_buttons),"sight":Input.is_action_pressed("sight"),"suppressor":Input.is_action_pressed("suppressor"),"fire_mode":Input.is_action_pressed("fire_mode"),"inspect":Input.is_action_just_pressed("inspect")},true)
    return result

@rpc("any_peer","call_remote","unreliable_ordered")
func send_input(command: Dictionary) -> void:
    if not is_host or not active: return
    var id = multiplayer.get_remote_sender_id()
    if not players.has(id) or not players[id].alive: return
    if not command.get("move") is Vector2: return
    if not is_finite(float(command.get("yaw",0))) or not is_finite(float(command.get("pitch",0))): return
    var move: Vector2 = command.move
    if not move.is_finite(): return
    command.move = move.limit_length(1.0)
    command.pitch = clampf(float(command.pitch),-1.45,1.45)
    # Several input packets can arrive between ticks. Preserve an unconsumed tap.
    if command.get("slot","")=="" and remote_commands.has(id) and now-remote_commands[id].time<0.3:
        command.slot = remote_commands[id].command.get("slot","")
    remote_commands[id] = {"command":command,"time":now}

func _physics_process(delta: float) -> void:
    if not active or loading: return
    if hud.paused and not networked:return
    now += delta
    # Smoke has a single lifetime on both host and client. A separate
    # SceneTreeTimer can release its node a tick before simulation time.
    for i in range(clouds.size()-1,-1,-1):
        var cloud:Dictionary=clouds[i]
        if now>=float(cloud.until):
            clouds.remove_at(i)
            if is_instance_valid(cloud.node):cloud.node.queue_free()
    for actor:CityActor in players.values(): actor.advance_corpse(delta)
    var local_command = read_input()
    if not is_host:
        send_input.rpc_id(1,local_command)
        if not remote_round.get("death_replay",false):
            death_replay.update_legacy(self)
        var local := local_actor()
        if local: local.fade_damage_edges(delta)
        if not remote_round.get("tactical_audio",false):
            for actor:CityActor in players.values():
                if not actor.alive: continue
                var speed := Vector2(actor.velocity.x,actor.velocity.z).length()
                var walk_limit := float(config.walk_speed)*float(equipment.get(actor.equipped,{}).get("move_scale",1.0))
                if actor.body.grounded and not actor.crouched and speed>walk_limit+.15:
                    step_distance[actor.actor_id] = float(step_distance.get(actor.actor_id,0.0)) + speed*delta
                    if step_distance[actor.actor_id]>=1.55:
                        step_distance[actor.actor_id] -= 1.55
                        WeaponHandling.Audio.play(self,"","run",actor.global_position,actor.local_view)
                else: step_distance.erase(actor.actor_id)
        update_spectator()
        hud.update_game(delta)
        return
    if domination:
        domination.prepare()
    else:
        var roster = {CityRules.DEFENDERS:0,CityRules.ATTACKERS:0}
        var alive = roster.duplicate()
        for actor in players.values():
            roster[actor.team] += 1
            if actor.alive: alive[actor.team] += 1
        handle_event(rules.advance(now,roster,alive))
    var live = rules.live() or (not domination and rules.phase == CityRules.Phase.WAITING)
    var commands: Dictionary = {}
    for actor in players.values():
        if not actor.alive: continue
        var command: Dictionary
        if actor.actor_id == local_id:
            command = local_command
        elif actor.bot:
            command = bot_input(actor,delta) if live else {}
        else:
            var data = remote_commands.get(actor.actor_id,{})
            command = data.get("command",{}) if now-float(data.get("time",-100.0))<0.3 else {}
            # One tap of G drops one item, even if the next input packet is late.
            if command.get("drop",false) or command.get("slot","")!="":
                data.command = command.duplicate()
                data.command.drop = false
                data.command.slot = ""
        commands[actor.actor_id] = command
        # A held trigger must not fire the gun drawn automatically after planting.
        if not command.get("fire",false): blocked_triggers.erase(actor.actor_id)
        if actor.equipped=="bomb" and command.get("fire",false): blocked_triggers[actor.actor_id]=true
        if wants_operation(actor,command):
            command = command.duplicate()
            command.merge({"aim":false,"sight":false,"suppressor":false,"fire_mode":false,"inspect":false},true)
        if rules.phase == CityRules.Phase.BRIEFING:
            if command.get("slot","")!="": actor.select_slot(command.slot)
            if command.get("drop",false) and actor.equipped == "bomb": drop_bomb(actor)
        actor.step(delta,command,live)
        update_running_audio(actor,command,live,delta)
        if actor.global_position.y < -15:
            if actor.take_hit(500.0,false): on_death(actor,null,"pád")
        if live and actor.alive:
            if command.get("drop", false): drop_equipped(actor)
            if wants_operation(actor,command):
                if command.get("fire",false): blocked_triggers[actor.actor_id]=true
            else:
                pickup_near(actor)
                if actor.equipped != "bomb" and not blocked_triggers.has(actor.actor_id) and actor.try_fire(bool(command.get("fire",false)),bool(command.get("aim",false))):
                    fire_weapon(actor)
        else:
            actor.fire_was_down = false
    if rules.live():
        if game_mode=="bomb":update_objective(delta,commands)
        elif game_mode=="hostage":update_hostages(delta,commands)
    for actor in players.values():
        actor.body.using_item = rules.live() and actor.actor_id == objective_operator and actor.alive
    if game_mode == "bomb" and rules.phase == CityRules.Phase.BRIEFING: update_pickups(commands)
    update_grenades(delta)
    if domination:
        domination.tick(delta)
        if not pickup_nodes.is_empty() and now-float(pickup_nodes[0].available)>30.0:
            pickup_nodes.pop_front().node.queue_free()
    death_replay.record(self)
    update_spectator()
    hud.update_game(delta)
    if networked:
        snapshot_clock += delta
        if snapshot_clock >= 0.05:
            snapshot_clock = 0.0
            send_snapshot()

func update_running_audio(actor:CityActor, command:Dictionary, live:bool, delta:float) -> void:
    var running:bool = live and actor.is_on_floor() and not actor.crouched and not command.get("walk",false)
    var speed:float = Vector2(actor.velocity.x,actor.velocity.z).length()
    if running and speed>0.6:
        step_distance[actor.actor_id] = float(step_distance.get(actor.actor_id,0.0)) + speed*delta
        if step_distance[actor.actor_id]>=1.55:
            step_distance[actor.actor_id] -= 1.55
            actor.emit_audio("run","",true)
            hear_bots(actor,actor.global_position,10.0)
    else:
        step_distance.erase(actor.actor_id)

func view_actor() -> CityActor:
    if death_replay.playing and is_instance_valid(death_replay.first_person): return death_replay.first_person
    return players.get(watched_id) as CityActor if observing else local_actor()

func cycle_observer(direction:int) -> void:
    var live:Array[int] = []
    for actor:CityActor in players.values():
        if actor.alive: live.append(actor.actor_id)
    if live.is_empty():
        watched_id = 0
        return
    var current := live.find(watched_id)
    watched_id = live[posmod(current+direction,live.size())] if current >= 0 else live[0]

func follow_observed_bot() -> void:
    var subject := view_actor()
    if not subject or not subject.alive:
        cycle_observer(1)
        subject = view_actor()
    if not subject:
        show_preview()
        return
    if not is_instance_valid(preview_camera): show_preview()
    var eye := subject.eye_position()
    var behind := subject.global_basis.z
    var end := eye + behind * 3.2 + Vector3.UP * 0.85
    var ray := PhysicsRayQueryParameters3D.create(eye,end,1|4)
    var hit := get_world_3d().direct_space_state.intersect_ray(ray)
    preview_camera.position = end if hit.is_empty() else hit.position + hit.normal * 0.12
    preview_camera.look_at(eye - behind * 1.0)
    preview_camera.current = true

func show_death_camera(victim:CityActor,age:float) -> void:
    if not is_instance_valid(preview_camera): show_preview()
    # Cut immediately to a full-body view. A broadside angle shows the
    # impulse even for a straight hit from behind. Keep the shot stable.
    if not death_replay.camera_placed:
        var anchor := victim.global_position+Vector3.UP*.78
        var fall := victim.global_basis*Vector3(sin(victim.death_turn),0,cos(victim.death_turn))
        var side := Vector3.UP.cross(fall)
        if side.dot(victim.global_basis.z)<0: side = -side
        var space := get_world_3d().direct_space_state
        var best := -1.0
        for offset:Vector3 in [side*2.35+fall*.85+Vector3.UP*1.25,-side*2.35+fall*.85+Vector3.UP*1.25,
                -fall*2.25+Vector3.UP*1.6,fall*2.25+Vector3.UP*1.6,Vector3.UP*2.6+side*.25]:
            var end := anchor+offset
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(anchor,end,1|4|8))
            if not hit.is_empty(): end = hit.position+hit.normal*.15
            var distance := anchor.distance_to(end)
            if distance>best:
                best = distance
                preview_camera.global_position = end
            if hit.is_empty(): break
        preview_camera.fov = clampf(rad_to_deg(2.0*atan2(1.43,best)),58.0,98.0)
        death_replay.camera_placed = true
    var focus := victim.global_position+Vector3.UP*lerpf(.86,.34,smoothstep(.15,.88,age))
    var axis := (focus-preview_camera.global_position).normalized()
    if not axis.is_zero_approx():
        preview_camera.look_at(focus,Vector3.RIGHT if absf(axis.y)>.999 else Vector3.UP)
    preview_camera.current = true

func update_spectator() -> void:
    if observing:
        follow_observed_bot()
        return
    var actor = local_actor()
    if actor == null: return
    if death_replay.active() and death_replay.update(self,actor): return
    if actor.alive:
        if not actor.camera.current: actor.camera.current = true
        return
    for other in players.values():
        if other.alive and other.team == actor.team:
            other.camera.current = true
            return
    show_preview()

func handle_event(event: int) -> void:
    match event:
        CityRules.Event.NONE: return
        CityRules.Event.RESET:
            clear_round_objects()
            for actor in players.values(): actor.credits = int(config.start_credits)
            loss_streak = {CityRules.DEFENDERS:0,CityRules.ATTACKERS:0}
        CityRules.Event.ROUND_STARTED:
            death_replay.reset(self)
            clear_round_objects()
            if networked and is_host and bot_count > 1: add_bots(bot_count)
            var indices = {CityRules.DEFENDERS:0,CityRules.ATTACKERS:0}
            for actor in players.values():
                var carry = actor.alive and rules.round_number > 1
                if rules.round_number == 1: actor.credits = int(config.start_credits)
                var points = arena.round_slots[actor.team]
                var index = indices[actor.team]
                indices[actor.team] += 1
                var position_value: Vector3 = points[index % points.size()]
                var direction: Vector3 = arena.sites[index % arena.sites.size()] - position_value
                actor.spawn_at(position_value,carry,atan2(-direction.x,-direction.z))
                actor.played_round = rules.round_number
                if actor.actor_id == local_id:
                    look_yaw = actor.yaw
                    look_pitch = actor.pitch
                if actor.bot:
                    auto_buy(actor)
            if game_mode=="bomb":assign_bomb()
            else:create_hostages()
            hud.notice("Nákup výbavy · " + settings.action_text("shop"))
        CityRules.Event.COMBAT_STARTED:
            hud.close_shop()
            hud.notice("Kolo začíná")
        CityRules.Event.BOMB_PLANTED:
            hud.close_shop()
            hud.notice("Bomba položena · " + "AB"[bomb_site])
        CityRules.Event.ROUND_ENDED:
            cancel_operation()
            if game_mode == "bomb":
                hide_bomb()
                arena.site_visual(-1)
                bomb_dropped = false
                if rules.detonated:
                    explosion(bomb_pos,config.bomb_damage,config.blast_radius,0,"Bomba")
            for team in [CityRules.DEFENDERS,CityRules.ATTACKERS]:
                loss_streak[team] = 0 if team == rules.winner else mini(4,int(loss_streak[team])+1)
            for actor in players.values():
                if actor.played_round == rules.round_number:
                    var reward = int(config.win_credits) if actor.team == rules.winner else int(config.loss_credits)+int(config.loss_streak_bonus)*int(loss_streak[actor.team])
                    actor.credit(reward)
            hud.close_shop()
            hud.notice(rules.reason)

func clear_round_objects() -> void:
    for pickup in pickup_nodes:
        if is_instance_valid(pickup.node): pickup.node.queue_free()
    pickup_nodes.clear()
    for hostage in hostages:
        if is_instance_valid(hostage.node):hostage.node.queue_free()
    hostages.clear()
    for g in grenades:
        if is_instance_valid(g.node): g.node.queue_free()
    grenades.clear()
    for c in clouds:
        if is_instance_valid(c.node): c.node.queue_free()
    clouds.clear()
    for kit in kit_nodes: kit.queue_free()
    kit_nodes.clear()
    hide_bomb()
    bomb_carrier = 0
    bomb_dropped = false
    bomb_site = -1
    bomb_pos = Vector3.ZERO
    bot_brains.clear()
    bot_tactics.reset()
    blocked_triggers.clear()
    remote_commands.clear()
    cancel_operation()
    bomb_feedback.reset()
    bot_routes.clear()
    if is_instance_valid(arena): arena.site_visual(-1)
    for actor in players.values(): remove_bomb(actor)

func assign_bomb() -> void:
    var humans: Array[CityActor] = []
    var bots: Array[CityActor] = []
    for actor in players.values():
        if actor.team != CityRules.ATTACKERS or not actor.alive: continue
        if actor.bot: bots.append(actor)
        else: humans.append(actor)
    var candidates := humans if not humans.is_empty() else bots
    if not candidates.is_empty():
        give_bomb(candidates[(rules.round_number-1) % candidates.size()])

func give_bomb(actor: CityActor) -> void:
    if actor.team != CityRules.ATTACKERS or not actor.alive or bomb_site >= 0: return
    if players.has(bomb_carrier): remove_bomb(players[bomb_carrier])
    bomb_carrier = actor.actor_id
    bot_tactics.helpers.clear()
    bomb_dropped = false
    drop_owner = 0
    last_safe_bomb_pos = actor.global_position
    actor.inventory["bomb"] = "bomb"
    actor.ammunition["bomb"] = {"mag":-1,"reserve":-1}
    hide_bomb()
    bot_routes.clear()

func remove_bomb(actor: CityActor) -> void:
    actor.inventory.erase("bomb")
    actor.ammunition.erase("bomb")
    if actor.equipped == "bomb":
        actor.equip(str(actor.inventory.get("primary",actor.inventory.get("secondary","utility"))))

func hide_bomb() -> void:
    if is_instance_valid(bomb_node): bomb_node.queue_free()
    bomb_node = null

func show_bomb(point: Vector3) -> void:
    hide_bomb()
    bomb_node = CityModels.gun("bomb")
    add_child(bomb_node)
    # Center the terminal (as opposed to its hand socket) on the interaction point.
    bomb_node.get_node("Terminal").position = Vector3(0,.047,0)
    bomb_node.position = point
    var lamp := OmniLight3D.new()
    lamp.name = "Pulse"
    lamp.position.y = .20
    lamp.light_color = CityArena.ARMED
    lamp.omni_range = 1.65
    lamp.light_energy = 0.0
    bomb_node.add_child(lamp)

func drop_bomb(actor: CityActor) -> void:
    if bomb_carrier != actor.actor_id: return
    cancel_operation()
    bomb_carrier = 0
    var p := actor.global_position
    if actor.alive:
        var front := p - actor.global_basis.z * 1.35
        if clear_reach(p+Vector3.UP*.65,front+Vector3.UP*.15):
            var ground := arena.ground_at(front.x,front.z)
            if absf(ground.y-p.y)<.65: p = front
    bomb_pos = arena.ground_at(p.x,p.z)
    if bomb_pos.y < -90.0 or actor.global_position.y < -15:
        bomb_pos = last_safe_bomb_pos
    drop_owner = actor.actor_id
    pickup_after = now + .85
    bomb_dropped = true
    remove_bomb(actor)
    show_bomb(bomb_pos)
    bot_routes.clear()

func clear_reach(a:Vector3,b:Vector3) -> bool:
    var ray := PhysicsRayQueryParameters3D.create(a,b,1|4)
    return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func can_reach(actor:CityActor, point:Vector3, radius:float) -> bool:
    return actor.global_position.distance_to(point) <= radius and clear_reach(actor.eye_position(),point+Vector3.UP*.12)

func update_pickups(commands: Dictionary) -> void:
    if players.has(bomb_carrier):
        var carrier:CityActor = players[bomb_carrier]
        if carrier.is_on_floor(): last_safe_bomb_pos = carrier.global_position
    if not bomb_dropped and kit_nodes.is_empty(): return
    for actor in players.values():
        if not actor.alive: continue
        if actor.team == CityRules.DEFENDERS and not actor.has_kit:
            for kit in kit_nodes:
                if can_reach(actor,kit.position,config.pickup_radius):
                    actor.has_kit = true
                    kit_nodes.erase(kit)
                    kit.queue_free()
                    break
        if not bomb_dropped or actor.team != CityRules.ATTACKERS: continue
        if actor.actor_id == drop_owner:
            if actor.global_position.distance_to(bomb_pos)>float(config.pickup_radius):
                drop_owner = 0
            elif now < pickup_after or not commands.get(actor.actor_id,{}).get("use",false):
                continue
        if can_reach(actor,bomb_pos,config.pickup_radius):
            give_bomb(actor)

func place_kit(point:Vector3) -> void:
    var node := CityModels.kit_pack()
    add_child(node)
    node.position = point
    kit_nodes.append(node)

func cancel_operation() -> void:
    objective_operator = 0
    objective_progress = 0.0
    operation_site = -1

func wants_operation(actor:CityActor, command:Dictionary) -> bool:
    if game_mode != "bomb" or not actor.alive: return false
    if command.get("jump",false) or command.get("drop",false) or command.get("reload",false) or command.get("slot","")!="": return false
    if command.get("move",Vector2.ZERO).length_squared() > .001: return false
    if rules.phase == CityRules.Phase.COMBAT and actor.actor_id == bomb_carrier:
        return arena.site_at(actor.global_position)>=0 and (command.get("use",false) or (actor.equipped=="bomb" and command.get("fire",false)))
    if rules.phase == CityRules.Phase.PLANTED and actor.team == CityRules.DEFENDERS:
        return command.get("use",false) and actor.global_position.distance_to(bomb_pos)<=float(config.defuse_radius)
    return false

func can_operate(actor:CityActor, command:Dictionary) -> bool:
    if not wants_operation(actor,command): return false
    if actor.velocity.length_squared()>.09: return false
    var p := actor.global_position
    if absf(p.y-arena.ground_at(p.x,p.z).y)>.14: return false
    if rules.phase == CityRules.Phase.PLANTED:
        return can_reach(actor,bomb_pos,config.defuse_radius)
    return actor.team == CityRules.ATTACKERS and actor.inventory.has("bomb")

func update_objective(delta: float, commands: Dictionary) -> void:
    if game_mode != "bomb" or not rules.live() or now >= rules.deadline:
        cancel_operation()
        return
    update_pickups(commands)
    var chosen: CityActor
    var site := -1
    var duration := float(config.plant_time)
    if rules.phase == CityRules.Phase.COMBAT:
        var carrier: CityActor = players.get(bomb_carrier)
        if carrier and can_operate(carrier,commands.get(bomb_carrier,{})):
            chosen = carrier
            site = arena.site_at(carrier.global_position)
    else:
        for actor in players.values():
            if not can_operate(actor,commands.get(actor.actor_id,{})): continue
            if chosen == null or actor.actor_id == objective_operator: chosen = actor
        if chosen: duration = float(config.kit_defuse_time if chosen.has_kit else config.defuse_time)
    if chosen == null:
        cancel_operation()
        return
    if objective_operator != chosen.actor_id or site != operation_site:
        cancel_operation()
        objective_operator = chosen.actor_id
        operation_site = site
        chosen.reload_left = 0.0
        chosen.handling.reset()
        if site >= 0: chosen.equip("bomb")
    objective_progress += delta / duration
    if objective_progress < 1.0 - 0.000001: return
    cancel_operation()
    var event := rules.plant(now) if site >= 0 else rules.defuse(now)
    if event == CityRules.Event.NONE: return
    if site >= 0:
        bomb_site = site
        bomb_pos = arena.ground_at(chosen.global_position.x,chosen.global_position.z)
        bomb_carrier = 0
        remove_bomb(chosen)
        show_bomb(bomb_pos)
        arena.site_visual(bomb_site)
        bot_routes.clear()
    chosen.credit(int(config.objective_credits))
    handle_event(event)

func can_buy(actor: CityActor) -> bool:
    if actor == null or not actor.alive: return false
    if domination: return domination.buy_remaining(actor) > 0.0
    if not rules.can_buy(now): return false
    for point in arena.spawns[actor.team]:
        if actor.global_position.distance_to(point) <= float(config.buy_radius): return true
    return false

func purchase(id: String) -> void:
    if is_host:
        hud.notice(server_buy(local_actor(),id))
    else:
        remote_buy.rpc_id(1,id)

func server_buy(actor: CityActor,id: String) -> String:
    if not can_buy(actor):
        return "Nákup je dostupný po nasazení" if domination else "Nákup je dostupný v nákupní zóně"
    if domination:
        return domination.buy_gear(actor,id)
    if id == "autobuy":
        auto_buy(actor)
        return "Výbava nakoupena"
    if id == "rebuy":
        var history=actor.last_purchases.duplicate()
        for item in history:
            if item not in ["primary_ammo","secondary_ammo"]:buy_item(actor,item)
        for item in history:
            if item in ["primary_ammo","secondary_ammo"]:fill_ammo(actor,item)
        return "Opakovaný nákup dokončen"
    if id in ["primary_ammo_full","secondary_ammo_full"]:
        return fill_ammo(actor,id.trim_suffix("_full"))
    return buy_item(actor,id)

func buy_item(actor:CityActor,id:String) -> String:
    if not equipment.has(id):return actor.buy(id)
    var slot=str(equipment[id].slot)
    var previous=str(actor.inventory.get(slot,""))
    var ammo:Dictionary=actor.ammunition.get(previous,{}).duplicate(true)
    var result=actor.buy(id)
    if result=="Zakoupeno" and slot in ["primary","secondary"] and previous!="" and previous!=id:
        spawn_pickup(actor,previous,ammo)
    return result

@rpc("any_peer", "call_remote", "reliable")
func remote_buy(id: String) -> void:
    if not is_host: return
    var peer_id = multiplayer.get_remote_sender_id()
    if not players.has(peer_id): return
    var actor:CityActor=players[peer_id]
    if id.begins_with("profile:"):
        var data = JSON.parse_string(id.trim_prefix("profile:"))
        if data is Dictionary: apply_remote_profile(actor,data)
        return
    var result=server_buy(actor,id)
    buy_result.rpc_id(peer_id,result,actor.snapshot())
    send_snapshot()

@rpc("authority", "call_remote", "reliable")
func buy_result(message: String, snapshot:Dictionary) -> void:
    if message==JOIN_OPTIONS:
        if networked and not is_host and choose_join_identity and not active:
            join_offer = snapshot
            join_waiting = false
            if not join_map.is_empty(): hud.show_join_options(join_offer)
        return
    if message==JOIN_ACCEPTED:
        if networked and not is_host and choose_join_identity and join_waiting and not active:
            user_team = int(snapshot.team)
            selected_operator = int(snapshot.skin)
            settings.values.player_skin = selected_operator
            settings.save()
            join_waiting = false
            if begin_session(): hud.notice("Připojeno k týmu CT" if user_team==CityRules.DEFENDERS else "Připojeno k teroristům")
        return
    var actor=local_actor()
    # Use the existing reliable reply so older LAN builds keep RPC ordering.
    if message=="death_replay_v1":
        if not actor or int(snapshot.get("id",-1))!=local_id: return
        var data:PackedByteArray = snapshot.get("replay",PackedByteArray())
        var decoded_bytes := data.decompress_dynamic(8*1024*1024,FileAccess.COMPRESSION_DEFLATE) if not data.is_empty() else PackedByteArray()
        var replay:Variant = bytes_to_var(decoded_bytes) if not decoded_bytes.is_empty() else {}
        var count := int(snapshot.victim.deaths)
        if actor.deaths>count or (actor.alive and actor.deaths==count): return
        var continuing := death_replay.active() and death_replay.death_count==count
        var start := death_replay.started
        if not continuing: actor.apply_snapshot(snapshot.victim)
        death_replay.begin(self,actor,int(snapshot.killer_id),str(snapshot.killer_name),replay if replay is Dictionary else {})
        if continuing: death_replay.started = start
        return
    if actor and int(snapshot.get("id",-1))==local_id:
        # A reliable purchase reply is not a newer movement sample.
        actor.apply_snapshot(snapshot,true)
        actor.set_look(look_yaw,look_pitch)
        hud.refresh_shop()
    hud.notice(message)

func fill_ammo(actor:CityActor,id:String) -> String:
    var bought=false
    var result=actor.buy(id)
    while result.begins_with("Zakoupeny"):
        bought=true
        result=actor.buy(id)
    return "Doplněna munice" if bought else result

func auto_buy(actor: CityActor) -> void:
    if actor.bot:
        bot_tactics.purchase(self,actor)
        return
    if not actor.inventory.has("primary"):
        for id in ["assault" if actor.team==CityRules.ATTACKERS else "carbine","compact","micro"]:
            if actor.credits >= int(equipment[id].price):
                actor.buy(id)
                break
    actor.buy("armor")
    fill_ammo(actor,"primary_ammo")
    fill_ammo(actor,"secondary_ammo")
    if game_mode=="bomb" and actor.team==CityRules.DEFENDERS: actor.buy("kit")
    if not actor.inventory.has("grenade"): actor.buy("frag")

func drop_equipped(actor: CityActor) -> void:
    if actor.equipped == "bomb":
        drop_bomb(actor)
        return
    var item_id = actor.equipped
    if item_id == "utility": return
    var slot = str(actor.inventory.find_key(item_id))
    var data = actor.ammunition[item_id].duplicate(true)
    actor.inventory.erase(slot)
    actor.ammunition.erase(item_id)
    actor.equip(str(actor.inventory.get("primary",actor.inventory.get("secondary","utility"))))
    spawn_pickup(actor,item_id,data)

func spawn_pickup(actor:CityActor,item_id:String,data:Dictionary) -> void:
    var node = CityModels.gun(str(equipment[item_id].model))
    add_child(node)
    if data.get("suppressor",false):node.get_node("Weapon/Pose/Suppressor").scale=Vector3.ONE
    if item_id=="burst" and data.get("burst",false):node.get_node("Weapon/Pose/Selector").rotation.x=deg_to_rad(42)
    node.position = actor.global_position + actor.aim_direction()*0.55 + Vector3.UP*0.15
    node.rotation.z = PI / 2.0
    pickup_nodes.append({"node":node,"item":item_id,"ammo":data,"owner":actor.actor_id,"available":now+0.65})

func pickup_near(actor: CityActor) -> void:
    for record in pickup_nodes.duplicate():
        if not is_instance_valid(record.node) or actor.global_position.distance_to(record.node.global_position) > 1.15: continue
        if int(record.get("owner",0))==actor.actor_id and now<float(record.get("available",0.0)):continue
        var id = str(record.item)
        var slot = str(equipment[id].slot)
        if actor.inventory.has(slot) or actor.inventory.values().has(id): continue
        actor.inventory[slot] = id
        actor.ammunition[id] = record.ammo
        actor.equip(id)
        record.node.queue_free()
        pickup_nodes.erase(record)
        break

func on_death(victim: CityActor, attacker: CityActor, weapon: String, direction:Vector3=Vector3.ZERO) -> void:
    if direction.is_zero_approx() and attacker: direction = victim.global_position-attacker.global_position
    victim.begin_death(direction)
    if not victim.bot and (victim.actor_id==local_id or victim.peer_death_replay):
        death_replay.record(self,true)
        var killer_id := attacker.actor_id if attacker and attacker!=victim else 0
        var killer_name := attacker.display_name if killer_id!=0 else "Prostředí"
        var tracks := death_replay.capture(victim,attacker,now)
        if victim.actor_id==local_id:
            death_replay.begin(self,victim,killer_id,killer_name,tracks)
        elif networked:
            var encoded := var_to_bytes(tracks).compress(FileAccess.COMPRESSION_DEFLATE)
            buy_result.rpc_id(victim.actor_id,"death_replay_v1",{"id":victim.actor_id,"victim":victim.snapshot(),"killer_id":killer_id,"killer_name":killer_name,"replay":encoded})
    bot_routes.erase(victim.actor_id)
    if attacker and attacker.team!=victim.team:
        bot_tactics.danger(self,victim.team,victim.position,7.0)
        # Those behind the casualty may not be close to the bullet segment.
        for id in bot_brains:
            var mate:CityActor=players.get(id)
            if not mate or not mate.alive or mate.team!=victim.team or mate.position.distance_squared_to(victim.position)>81.0:continue
            if clear_reach(mate.eye_position(),victim.eye_position()):
                bot_brains[id].suppress(mate,-direction,now)
    bot_brains.erase(victim.actor_id)
    if victim.actor_id == objective_operator: cancel_operation()
    if bomb_carrier == victim.actor_id: drop_bomb(victim)
    if game_mode == "bomb" and rules.live() and victim.has_kit:
        var point := arena.ground_at(victim.global_position.x,victim.global_position.z)
        if point.y > -90.0: place_kit(point)
        victim.has_kit = false
    if domination:
        domination.bench(victim,Battle.Rules.RESPAWN)
    elif victim.inventory.has("primary"):
        victim.equip(str(victim.inventory.primary))
        drop_equipped(victim)
    if attacker and attacker != victim:
        if attacker.team != victim.team:
            attacker.kills += 1
            if rules.live(): attacker.credit(int(config.kill_credits))
        else:
            attacker.credit(-400)
    var source = attacker.display_name if attacker else "Prostředí"
    var message = source + "  /  " + weapon + "  /  " + victim.display_name
    hud.killfeed(message)
    if networked: remote_killfeed.rpc(message)

@rpc("authority","call_remote","reliable")
func remote_killfeed(message: String) -> void:
    hud.killfeed(message)
    if active and not remote_round.get("death_replay",false):
        death_replay.note_kill(message,now)

func fire_weapon(actor: CityActor) -> void:
    var weapon_id = actor.equipped
    var spec = equipment[weapon_id]
    if weapon_id in ["frag","flash","smoke"]:
        throw_grenade(actor,weapon_id)
        return
    if spec.slot == "melee":
        knife_attack(actor,spec)
        return
    var origin = actor.eye_position()
    var hearing_range := 13.0 if actor.handling.silenced() else 31.0
    hear_bots(actor,origin,hearing_range)
    var space := get_world_3d().direct_space_state
    var end_point: Vector3 = origin
    for i in int(spec.pellets):
        var direction := actor.aim_direction(actor.fire_control.shot_cone,true)
        var hit := Ballistics.trace(space,actor,spec,direction)
        if i==0: end_point = hit.point
        var victim:CityActor = hit.get("victim")
        if not victim or not victim.alive: continue
        if victim.team==actor.team and not config.friendly_fire: continue
        var killed := victim.take_bullet(hit.damage,hit.region,spec.armor_fraction,origin)
        if killed: on_death(victim,actor,str(spec.name),direction)
    bot_tactics.incoming(self,actor,origin,end_point)
    var animated=actor.handling.active()
    var start=actor.handling.muzzle() if animated else origin
    var visible_trace=not actor.handling.silenced()
    if visible_trace: shot_effect(start,end_point)
    if networked: remote_shot.rpc(actor.actor_id,start,end_point,false,visible_trace)

func hear_bots(source:CityActor, point:Vector3, radius:float) -> void:
    for id in bot_brains:
        var listener:CityActor = players.get(id)
        if listener and listener.alive and listener.team != source.team and listener.position.distance_squared_to(point) < radius*radius:
            bot_brains[id].hear(point,now)

func knife_attack(actor:CityActor, spec:Dictionary) -> void:
    var stab := actor.knife_stab
    var mode:Dictionary = spec.stab if stab else spec
    var damage:float = spec.repeat_damage if not stab and actor.slash_chain>0.0 else mode.damage
    actor.slash_chain = 0.0 if stab else 0.9
    var contact := Ballistics.knife_trace(get_world_3d().direct_space_state,actor,mode.range,stab)
    var victim:CityActor = contact.get("victim")
    var hit := victim != null and victim.alive and (victim.team!=actor.team or bool(config.friendly_fire))
    if hit:
        var toward := victim.global_position-actor.global_position
        toward.y = 0.0
        if toward.normalized().dot(-victim.global_basis.z)>0.5:
            damage = mode.back_damage
        # A knife deals uniform damage at any height with no bullet headshot bonus.
        if victim.take_bullet(damage,"chest",spec.armor_fraction,actor.global_position):
            on_death(victim,actor,str(spec.name))
    if hit: actor.emit_audio("hit")

func broadcast_actor_audio(id:int, weapon:String, cue:String, point:Vector3) -> void:
    if networked and is_host and active:
        remote_actor_audio.rpc(id,weapon,cue,point)

@rpc("authority","call_remote","unreliable")
func remote_actor_audio(id:int, weapon:String, cue:String, point:Vector3) -> void:
    if not active: return
    var actor:CityActor = players.get(id)
    var local := actor != null and actor.local_view
    WeaponHandling.Audio.play(self,weapon,cue,point,local)

@rpc("authority","call_remote","unreliable")
func remote_shot(id:int,origin:Vector3,target:Vector3,audible:bool,visible_trace:bool) -> void:
    if active and not remote_round.get("death_replay",false):
        death_replay.note_shot(id,origin,target,now)
    var shooter=players.get(id)
    if shooter and shooter.handling.active() and shooter.alive:
        shooter.handling.discharge(false)
        origin=shooter.handling.muzzle()
    if shooter and (audible or not remote_round.get("tactical_audio",false)) and equipment.get(shooter.equipped,{}).get("slot","") in ["primary","secondary"]:
        WeaponHandling.Audio.play(self,shooter.equipped,"suppressed" if shooter.handling.silenced() else "shot",origin,shooter.local_view)
    if visible_trace: shot_effect(origin,target)

func shot_effect(origin:Vector3,target:Vector3) -> void:
    var direction:=target-origin
    if direction.length_squared()<.000001:return
    WeaponHandling.prepare_effects()
    var tracer:=MeshInstance3D.new()
    tracer.mesh=WeaponHandling.trace_mesh
    var up:=Vector3.RIGHT if absf(direction.normalized().y)>.999 else Vector3.UP
    var frame:=Basis.looking_at(direction,up)
    frame.z=-direction
    tracer.transform=Transform3D(frame,origin)
    add_child(tracer)
    get_tree().create_timer(0.055).timeout.connect(tracer.queue_free)

func play_3d(audio: AudioStream, point:Vector3,volume:float) -> void:
    if audio==null: return
    var player=AudioStreamPlayer3D.new()
    player.stream=audio
    player.bus="Effects"
    player.position=point
    player.volume_db=volume
    player.max_distance=100.0
    player.unit_size=8.0
    add_child(player)
    player.finished.connect(player.queue_free)
    player.play()

func throw_grenade(actor: CityActor,id:String) -> void:
    var node=CityModels.gun("grenade")
    add_child(node)
    node.position=actor.eye_position()
    grenades.append({"node":node,"owner":actor.actor_id,"id":id,"vel":actor.aim_direction()*14.0+Vector3.UP*3.4,"due":now+1.65})
    if int(actor.ammunition[id].mag)<=0:
        actor.inventory.erase(str(equipment[id].slot))
        actor.ammunition.erase(id)
        actor.equip(str(actor.inventory.get("primary",actor.inventory.get("secondary","utility"))))

func update_grenades(delta:float) -> void:
    for g in grenades.duplicate():
        var node: Node3D=g.node
        if now>=float(g.due):
            if g.id=="frag": explosion(node.position,90.0,7.5,int(g.owner),"Granát")
            elif g.id=="flash": flash_grenade(node.position)
            else: smoke_grenade(node.position)
            node.queue_free()
            grenades.erase(g)
            continue
        var vel:Vector3=g.vel
        vel.y-=9.8*delta
        var target=node.position+vel*delta
        var query=PhysicsRayQueryParameters3D.create(node.position,target,1|4)
        var hit=get_world_3d().direct_space_state.intersect_ray(query)
        if not hit.is_empty():
            node.position=hit.position+hit.normal*0.08
            if vel.length()>2.2:
                WeaponHandling.Audio.play(self,g.id,"bounce",node.position,false)
                broadcast_actor_audio(0,g.id,"bounce",node.position)
            vel=vel.bounce(hit.normal)*0.46
        else: node.position=target
        g.vel=vel

func explosion(point:Vector3,damage:float,radius:float,owner:int,weapon:String) -> void:
    if weapon=="Bomba": play_3d(audio_explosion,point,-5.0)
    var attacker=players.get(owner) as CityActor
    for victim in players.values():
        if not victim.alive: continue
        var distance=victim.global_position.distance_to(point)
        if distance>=radius:continue
        var ray=PhysicsRayQueryParameters3D.create(point+Vector3.UP*0.25,victim.eye_position(),1|4)
        if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
        if victim.take_hit(damage*(1.0-distance/radius),false,point): on_death(victim,attacker,weapon,victim.global_position-point)
    if weapon == "Bomba":
        bomb_feedback.blast(self,point)
    else:
        grenade_visual(point,0,0.24)
        if networked: remote_grenade.rpc(point,0,0.24)

func flash_grenade(point:Vector3) -> void:
    for actor in players.values():
        if not actor.alive or actor.eye_position().distance_to(point)>20.0: continue
        var direction=(point-actor.eye_position()).normalized()
        var ray=PhysicsRayQueryParameters3D.create(actor.eye_position(),point,1|4)
        if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
        actor.flash_left=maxf(actor.flash_left,clampf(actor.aim_direction().dot(direction)+0.4,0.12,1.0)*3.2)
    grenade_visual(point,1,0.25)
    if networked: remote_grenade.rpc(point,1,0.25)

func smoke_grenade(point:Vector3) -> void:
    grenade_visual(point,2,16.0)
    if networked: remote_grenade.rpc(point,2,16.0)

@rpc("authority","call_remote","unreliable")
func remote_grenade(point:Vector3,kind:int,duration:float) -> void:
    grenade_visual(point,kind,duration)

func grenade_visual(point:Vector3,kind:int,duration:float) -> void:
    WeaponHandling.Audio.play(self,["frag","flash","smoke"][kind],"detonate",point,false)
    var root=Node3D.new()
    add_child(root)
    root.position=point
    CityModels.prepare_grenades()
    var smoke:=kind==2
    for i in range(7 if smoke else 1):
        var effect:=MeshInstance3D.new()
        effect.mesh=CityModels.grenade_clouds[1 if smoke else 0]
        if smoke:effect.position=Vector3(randf_range(-1,1),1.2,randf_range(-1,1))
        root.add_child(effect)
    if smoke:clouds.append({"node":root,"until":now+duration,"point":point})
    else:get_tree().create_timer(duration).timeout.connect(root.queue_free)

func bot_input(actor:CityActor,delta:float) -> Dictionary:
    if not bot_brains.has(actor.actor_id):
        bot_brains[actor.actor_id] = BotBrain.new(actor.actor_id,now)
    var order:Dictionary
    if domination: order = domination.bot_order(actor)
    elif game_mode == "hostage": order = hostage_order(actor)
    else: order = bomb_order(actor)
    return bot_brains[actor.actor_id].command(self,actor,delta,order)

# Objective orders define the team task. The combat controller can react to
# a threat locally, while the interaction and capture roles stay committed.
func bomb_order(actor:CityActor) -> Dictionary:
    var attack := actor.team == CityRules.ATTACKERS
    var rank := bot_tactics.rank(self,actor,bomb_carrier if attack else 0)
    var radius:float = BotTactics.profile(arena.map_id).ring
    var index := posmod(rules.round_number-1,2)
    var carrier:CityActor = players.get(bomb_carrier)
    if attack and carrier and not carrier.bot and carrier != actor:
        index = 0 if carrier.position.distance_squared_to(arena.sites[0]) < carrier.position.distance_squared_to(arena.sites[1]) else 1
    var center := arena.sites[index]
    if rules.phase == CityRules.Phase.PLANTED:
        var remaining := rules.deadline-now
        if attack and remaining < 9.0:
            return {"target":bot_tactics.escape(self,actor),"stop":1.0,"role":"escape"}
        if not attack and remaining<float(config.defuse_time)+0.1:
            var fastest := float(config.defuse_time)
            if objective_operator!=0 and players.has(objective_operator):
                fastest=float(config.kit_defuse_time if players[objective_operator].has_kit else config.defuse_time)*(1.0-objective_progress)
            elif players.values().any(func(mate:CityActor):return mate.alive and mate.team==actor.team and mate.has_kit):
                fastest=float(config.kit_defuse_time)
            if remaining<=fastest+0.1:
                return {"target":bot_tactics.escape(self,actor),"stop":1.0,"role":"escape"}
        if not attack and bot_tactics.helper(self,actor,bomb_pos,true):
            var operate := can_reach(actor,bomb_pos,config.defuse_radius-.18)
            return {"target":bomb_pos,"stop":0.25,"operate":operate,"role":"defuse","urgent":remaining< float(config.defuse_time)+4.0}
        return bot_tactics.guard(self,actor,bomb_pos,rank,radius if attack else radius*0.72,5-actor.team,"postplant" if attack else "retake")
    if attack and bomb_dropped:
        if bot_tactics.helper(self,actor,bomb_pos,false):
            return {"target":bomb_pos,"stop":0.35,"use":can_reach(actor,bomb_pos,config.pickup_radius),"role":"recover","urgent":true}
        return bot_tactics.guard(self,actor,bomb_pos,rank,radius*0.7,5-actor.team,"support")
    if attack and actor.actor_id == bomb_carrier:
        var operate := arena.site_at(actor.position) == index and actor.position.distance_to(center) < 3.15
        return {"target":center,"stop":0.5,"operate":operate,"role":"plant","walk":not operate and bot_tactics.wait_for_entry(self,actor,center),"urgent":rules.deadline-now<12.0}
    if attack:
        var role := "entry" if rank%3==0 else "support"
        var order := bot_tactics.guard(self,actor,center,rank,radius,5-actor.team,role)
        if rank%3==1: return bot_tactics.flank(self,actor,order,center,rank)
        return order
    # Split the opening defense between A and B. Reserve operators can
    # rotate on a teammate's recent visual report.
    index = (rank+rules.round_number-1)%arena.sites.size()
    var role := "guard"
    if rank%3==2:
        role="reserve"
        index=bot_tactics.reserve_site(self,actor,index)
    return bot_tactics.guard(self,actor,arena.sites[index],floori(rank/2.0),radius,CityRules.ATTACKERS,role)

func hostage_order(actor:CityActor) -> Dictionary:
    var rank := bot_tactics.rank(self,actor)
    var radius:float = BotTactics.profile(arena.map_id).ring
    if actor.team == CityRules.DEFENDERS:
        for h in hostages:
            if h.rescued or h.escort != actor.actor_id: continue
            var point:Vector3 = h.node.global_position
            # The operator's speed matches the follower when escorting; stop
            # at turns if the hostage has fallen behind.
            var target := actor.position if actor.position.distance_to(point)>6.0 else rescue_point
            return {"target":target,"stop":1.2,"role":"escort","walk":actor.position.distance_to(point)>3.6,"urgent":true}
        bot_tactics.plan_hostages(self,actor)
        var index:int = bot_tactics.hostage_assignments.get(actor.actor_id,-1)
        if index>=0 and not hostages[index].rescued and hostages[index].escort==0:
            var point:Vector3 = hostages[index].node.global_position
            return {"target":point,"stop":1.35,"use":can_reach(actor,point,2.1),"role":"rescue","urgent":true}
        return bot_tactics.hostage_cover(self,actor,rank,radius)
    var waiting:Array[Vector3] = []
    for h in hostages:
        if not h.rescued and h.escort==0: waiting.append(h.node.global_position)
    if not waiting.is_empty() and (rank%3!=2 or waiting.size()==hostages.size()):
        return bot_tactics.guard(self,actor,waiting[rank%waiting.size()],rank,radius,CityRules.DEFENDERS,"guard")
    # Once a hostage is taken, cut off the evacuation route at its known exit.
    return bot_tactics.guard(self,actor,rescue_point,rank,radius,CityRules.DEFENDERS,"intercept")

func route_direction(actor:CityActor,target:Vector3,direct:bool=false) -> Vector3:
    var pos := actor.global_position
    var direction := target-pos
    var state:Dictionary = bot_routes.get(actor.actor_id,{})
    var replan:=state.is_empty()
    var blocked:=false
    if not replan:
        var prior_goal:Vector3=state.goal
        replan=target.distance_to(prior_goal)>.5 or (state.path.is_empty() and now>=float(state.next))
        if now>=float(state.next):
            blocked=pos.distance_to(state.get("last_position",pos))<.38
            replan=replan or blocked or state.get("unsafe",false)
            state.next=now+1.3
            state.last_position=pos
    if replan:
        var costs:Dictionary={}
        if not direct:
            costs=bot_tactics.route_costs(self,actor,state,blocked)
        var planned=arena.path_between(pos,target,costs)
        state = {"path":planned,"goal":target,"index":0,"next":now+(.25 if planned.is_empty() else 1.3),"last_position":pos}
        bot_routes[actor.actor_id] = state
    var path:PackedVector3Array = state.path
    state.index=arena.advance_route(path,int(state.index),pos)
    if int(state.index)<path.size(): direction = path[int(state.index)]-pos
    elif path.is_empty():
        return Vector3.ZERO
    var origin := pos+Vector3.UP*.8
    var ahead := Vector3(direction.x,0,direction.z).normalized()
    if not direct and pos.distance_squared_to(target)>6.25:
        ahead=bot_tactics.spacing(self,actor,ahead,state)
        direction=ahead
    var space := get_world_3d().direct_space_state
    var ray := PhysicsRayQueryParameters3D.create(origin,origin+ahead*1.10,1|2|8,[actor.get_rid()])
    if space.intersect_ray(ray).is_empty(): return direction
    # Keep a passing side until the obstruction is cleared. Probe both sides
    # before moving so two teammates do not repeatedly turn into the same wall.
    var side:float = state.get("side",1.0 if absi(actor.actor_id)%2==0 else -1.0)
    for angle in [0.62*side,0.62*-side,1.15*side,1.15*-side]:
        var detour := ahead.rotated(Vector3.UP,angle)
        ray.to=origin+detour*1.2
        if space.intersect_ray(ray).is_empty():
            state.side=signf(angle)
            return detour
    return Vector3.ZERO

func state_for_hud() -> Dictionary:
    var result=rules.snapshot(now) if is_host else remote_round.duplicate()
    if domination:
        result.defenders = domination.state.score[2]
        result.attackers = domination.state.score[3]
        if is_host:
            result["can_buy_local"]=can_buy(local_actor())
            result["buy_remaining"]=domination.buy_remaining(local_actor())
        return result
    if is_host:
        result.merge({"bomb_carrier":bomb_carrier,"bomb_dropped":bomb_dropped,"bomb_site":bomb_site,"bomb_pos":bomb_pos,"progress":objective_progress,"operator":objective_operator},true)
        result["kits"] = kit_nodes.map(func(kit): return kit.position)
        result["hostages"]=hostage_snapshot()
        result["rescued"]=rescued_count()
        result["can_buy_local"]=can_buy(local_actor())
    return result

func send_snapshot() -> void:
    if not networked or not is_host: return
    var state=state_for_hud()
    state["tactical_audio"] = true
    state["profile_loadouts"] = true
    state["death_replay"] = true
    if domination:
        state["flags"] = domination.state.snapshot()
    var allowed:Dictionary={}
    for actor in players.values(): allowed[actor.actor_id]=can_buy(actor)
    state["allowed"]=allowed
    if domination:
        var remaining := {}
        for actor in players.values(): remaining[actor.actor_id] = domination.buy_remaining(actor)
        state["buy_windows"] = remaining
    state["ids"]=players.keys()
    remote_round_state.rpc(state)
    # Keep state packets below ENet's MTU by sending each actor and equipment separately.
    for actor in players.values():
        var snapshot=actor.snapshot()
        if domination: snapshot["respawn"] = domination.wait_left(actor.actor_id)
        var inventory=snapshot.inventory
        var ammunition=snapshot.ammo
        snapshot.erase("inventory")
        snapshot.erase("ammo")
        remote_actor_state.rpc(snapshot)
        remote_equipment.rpc(actor.actor_id,inventory,ammunition)

@rpc("authority","call_remote","unreliable_ordered")
func remote_round_state(state:Dictionary) -> void:
    if not active or is_host or loading: return
    var previous := int(remote_round.get("phase",-1))
    remote_round=state
    remote_round["can_buy_local"]=bool(state.get("allowed",{}).get(local_id,false))
    if domination and state.has("buy_windows"): remote_round["buy_remaining"] = state.buy_windows.get(local_id,0.0)
    if state.get("profile_loadouts",false) and not remote_profile_sent and state.ids.has(local_id):
        remote_profile_sent = true
        send_profile(settings.values.loadouts[settings.values.selected_loadout])
    for id in players.keys():
        if not state.ids.has(id):
            voice.forget_peer(id)
            players[id].queue_free()
            players.erase(id)
    if domination:
        domination.state.sync(state.flags)
        domination.state.winner = state.winner
        domination.state.reason = state.reason
        domination.paint()
        return
    if game_mode=="hostage":
        apply_hostage_snapshot(state.get("hostages",[]))
        return
    var planted := int(state.phase)==CityRules.Phase.PLANTED
    var dropped := bool(state.bomb_dropped)
    if previous != int(state.phase):
        arena.site_visual(int(state.bomb_site) if planted else -1)
        if planted: hud.notice("Bomba položena · " + "AB"[int(state.bomb_site)])
        if int(state.phase) in [CityRules.Phase.ROUND_RESULT,CityRules.Phase.MATCH_RESULT]:
            hud.notice(state.reason)
            if state.detonated:
                play_3d(audio_explosion,state.bomb_pos,-5.0)
                bomb_feedback.blast(self,state.bomb_pos)
    if dropped or planted:
        if not is_instance_valid(bomb_node): show_bomb(state.bomb_pos)
        else: bomb_node.position=state.bomb_pos
    else: hide_bomb()
    var kits:Array = state.get("kits",[])
    while kit_nodes.size() > kits.size(): kit_nodes.pop_back().queue_free()
    for i in kits.size():
        if i >= kit_nodes.size(): place_kit(kits[i])
        else: kit_nodes[i].position = kits[i]

@rpc("authority","call_remote","unreliable_ordered")
func remote_actor_state(s:Dictionary) -> void:
    if not active or is_host or loading:return
    var id=int(s.id)
    var actor:CityActor=players.get(id)
    if actor==null:
        actor=add_actor(id,int(s.team),str(s.name),bool(s.bot),id==local_id)
        if id==local_id:
            look_yaw=float(s.yaw)
            look_pitch=float(s.pitch)
    if domination:
        domination.respawn_at[id] = now + float(s.respawn)
        if id==local_id and not actor.alive and s.alive:
            look_yaw = float(s.yaw)
            look_pitch = float(s.pitch)
    s["inventory"]=actor.inventory
    s["ammo"]=actor.ammunition
    if id==local_id and s.alive and death_replay.active() and int(s.deaths)<death_replay.death_count:
        return
    if not s.has("death_age"):
        death_replay.legacy_snapshot(self,actor,s)
    elif id==local_id and actor.alive and not s.alive and s.death_age>=0 and not death_replay.active():
        # A small state packet can arrive before the reliable replay.
        death_replay.begin(self,actor,0,"",{})
        death_replay.death_count = int(s.deaths)
    actor.receive_network_motion(s)
    actor.apply_snapshot(s,true)
    if not actor.alive: actor.set_look(float(s.yaw),float(s.pitch))
    elif id==local_id:
        actor.set_look(look_yaw,look_pitch)
        if death_replay.active() and int(s.deaths)==death_replay.death_count:
            death_replay.stop(self)

@rpc("authority","call_remote","unreliable_ordered")
func remote_equipment(id:int,inventory:Dictionary,ammunition:Dictionary) -> void:
    var actor:CityActor=players.get(id)
    if actor:
        actor.inventory=inventory.duplicate(true)
        actor.ammunition=ammunition.duplicate(true)

func setup_rescue_marker() -> void:
    rescue_point=arena.spawns[CityRules.DEFENDERS][0]
    if is_instance_valid(rescue_marker):rescue_marker.queue_free()
    rescue_marker=Node3D.new()
    add_child(rescue_marker)
    rescue_marker.global_position=rescue_point
    var mesh=MeshInstance3D.new()
    var ring=TorusMesh.new()
    ring.inner_radius=4.5
    ring.outer_radius=4.6
    mesh.mesh=ring
    mesh.material_override=CityModels.material(Color("86d49e"))
    rescue_marker.add_child(mesh)
    var marker=Label3D.new()
    marker.text="EVAKUACE"
    marker.position.y=2.2
    marker.font_size=42
    marker.pixel_size=.011
    marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
    marker.modulate=Color("b0fbd3")
    rescue_marker.add_child(marker)

func create_hostage_node(point:Vector3) -> Node3D:
    var node=CityModels.character(0)
    node.name="Hostage_%d" % hostages.size()
    add_child(node)
    node.global_position=point
    var marker=Label3D.new()
    marker.text="RUKOJMÍ"
    marker.position.y=2.08
    marker.font_size=30
    marker.pixel_size=.008
    marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
    marker.modulate=Color("fff3b0")
    node.add_child(marker)
    return node

func create_hostages() -> void:
    var positions=arena.spawns[CityRules.ATTACKERS]
    for i in [1,3]:
        var point:Vector3=positions[i%positions.size()]+Vector3(0,0,2.2)
        point=arena.ground_at(point.x,point.z)
        if point.y < -90.0:point=positions[i%positions.size()]
        var node=create_hostage_node(point)
        hostages.append({"node":node,"escort":0,"rescued":false,"path":PackedVector3Array(),"next":0.0,"index":0})

func update_hostages(delta:float,commands:Dictionary) -> void:
    for hostage in hostages:
        if bool(hostage.rescued):continue
        var node:Node3D=hostage.node
        var escort:CityActor=players.get(int(hostage.escort))
        if hostage.escort != 0 and (escort == null or not escort.alive):
            hostage.escort = 0
            escort = null
        if escort==null:
            for actor in players.values():
                if actor.alive and actor.team==CityRules.DEFENDERS and bool(commands.get(actor.actor_id,{}).get("use",false)) and actor.global_position.distance_to(node.global_position)<2.2:
                    hostage.escort=actor.actor_id
                    escort=actor
                    hud.notice("Rukojmí následuje obránce")
                    break
        if escort==null:continue
        var diff=escort.global_position-node.global_position
        if diff.length()>1.5:
            if now>=float(hostage.next):
                hostage.path=arena.path_between(node.global_position,escort.global_position)
                hostage.index=0
                hostage.next=now+0.9
            var path:PackedVector3Array=hostage.path
            hostage.index=arena.advance_route(path,int(hostage.index),node.global_position)
            var aim=path[int(hostage.index)] if int(hostage.index)<path.size() else escort.global_position
            var horizontal=aim-node.global_position
            horizontal.y=0
            if horizontal.length()>.1:
                var step_pos=node.global_position+horizontal.normalized()*minf(3.0*delta,horizontal.length())
                var grounded=arena.ground_at(step_pos.x,step_pos.z)
                if grounded.y>-90.0:
                    var ray=PhysicsRayQueryParameters3D.create(node.global_position+Vector3.UP*.7,grounded+Vector3.UP*.7,1)
                    if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():node.global_position=grounded
                node.rotation.y=atan2(-horizontal.x,-horizontal.z)
        if node.global_position.distance_to(rescue_point)<4.8:
            hostage.rescued=true
            node.hide()
            escort.credit(int(config.objective_credits))
            hud.notice("Rukojmí evakuován")
    if not hostages.is_empty() and rescued_count()==hostages.size():
        handle_event(rules.finish(CityRules.DEFENDERS,"Všechna rukojmí zachráněna",now))

func rescued_count() -> int:
    var number=0
    for hostage in hostages:
        if hostage.rescued:number+=1
    return number

func hostage_snapshot() -> Array:
    var snapshot:Array=[]
    for hostage in hostages:snapshot.append({"pos":hostage.node.global_position,"rescued":hostage.rescued,"escort":hostage.escort})
    return snapshot

func apply_hostage_snapshot(data:Array) -> void:
    while hostages.size()>data.size():
        var previous=hostages.pop_back()
        previous.node.queue_free()
    for i in range(data.size()):
        var item=data[i]
        if i>=hostages.size():hostages.append({"node":create_hostage_node(item.pos),"rescued":false,"escort":0})
        var hostage=hostages[i]
        hostage.node.global_position=item.pos
        hostage.node.visible=not bool(item.rescued)
        hostage.rescued=bool(item.rescued)
        hostage.escort=int(item.escort)
