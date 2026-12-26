extends RefCounted

# Queue only assets, never live nodes. Scene creation and physics stay on the
# main thread. A change of selection discards completed, unwanted requests.
# Load the compiled scene with its own texture references as one request.
# Never race independent requests for each of its dependent textures.
const FILES := {
    "policka": ["prepared/policka.res","prepared/policka_canopy.scn","policka_collision.glb",
        "visibility/opaque_walls.tres","architecture/architecture.glb","architecture/district.glb","architecture/shopfront.glb"],
    "kvetnice": ["prepared/kvetnice_city.scn","prepared/scenery.res","prepared/kvetnice.res",
        "kvetnice/layout.png","kvetnice/relief.png","kvetnice/contact.png","kvetnice/signs.png","kvetnice/markings.png"],
    "litomysl": ["prepared/litomysl_city.scn","prepared/scenery.res","prepared/litomysl.res",
        "litomysl/layout.png","litomysl/relief.png","litomysl/contact.png","litomysl/signs.png"],
    "training": []
}
var pending:Dictionary={}
var wanted:Dictionary={}
var loaded:Dictionary={}
var equipment:Dictionary={}
var failed:Dictionary={}

func request(path:String)->void:
    if loaded.has(path) or pending.has(path) or failed.has(path):return
    if ResourceLoader.has_cached(path):
        loaded[path]=ResourceLoader.get_cached_ref(path)
    # Large packed city scenes reference independent textures and buffers.
    # Let the engine schedule their dependent loads across worker threads.
    elif ResourceLoader.load_threaded_request(path,"",path.ends_with("_city.scn"))==OK:
        pending[path]=true
    else:
        failed[path]=true

func common(roster:Array,weapons:Array)->void:
    for name in roster:equipment["res://operators/"+name+".glb"]=true
    equipment["res://operators/fp_hands.glb"]=true
    for name in weapons:equipment["res://weapons/"+name+".glb"]=true
    for path in equipment:request(path)

func select(id:String)->void:
    wanted.clear()
    for file in FILES.get(id,[]):wanted["res://maps/"+file]=true
    if id!="training" and FILES.has(id):
        wanted["res://maps/art/horizon.hdr"]=true
        wanted["res://maps/art/reflections.hdr"]=true
    if id=="policka":wanted["res://maps/prepared/policka_city.scn"]=true
    for path in loaded.keys():
        if not wanted.has(path) and not equipment.has(path):loaded.erase(path)
    for path in wanted:request(path)

func poll()->void:
    if pending.is_empty():return
    for path in pending.keys():
        var state:=ResourceLoader.load_threaded_get_status(path)
        if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
        pending.erase(path)
        var asset:=ResourceLoader.load_threaded_get(path)
        if asset==null:
            failed[path]=true
        elif wanted.has(path) or equipment.has(path):
            loaded[path]=asset

func waiting()->bool:
    poll()
    for path in pending:
        if wanted.has(path) or equipment.has(path):return true
    return false

func valid()->bool:
    for path in failed:
        if wanted.has(path) or equipment.has(path):
            push_error("Could not load "+path)
            return false
    return true

func consumed()->void:
    wanted.clear()
    equipment.clear()
    loaded.clear()
    failed.clear()

func close()->void:
    # Pair outstanding requests with their get before Godot destroys loaders.
    for path in pending:ResourceLoader.load_threaded_get(path)
    pending.clear()
    consumed()
