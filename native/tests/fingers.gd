extends "res://tests/lens.gd"
# Measure the actual deformed surface of each glove relative to the moving weapon.
# Store the bone deltas in local weapon space for the triangle test in Blender.
func values(t:Transform3D)->Array:
    var q=t.basis.orthonormalized().get_rotation_quaternion()
    return [t.origin.x,t.origin.y,t.origin.z,q.x,q.y,q.z,q.w]

func run():
    var camera=Camera3D.new()
    root.add_child(camera)
    camera.current=true
    var a=person(0)
    var samples={}
    for id in ["carbine","quiet","heavy","burst","assault","marksman"]:
        set_gun(a,id)
        var h=a.handling
        var sk=a.body.motion.sk
        var gun=h.world_pose
        var data={}
        for pair in [["",0.0],["Fire",.04],["Fire",.145],["Fire",.32],["Reload",.47],["ReloadEmpty",.77]]:
            pose(a,pair[0],pair[1])
            var basis_inv=gun.global_transform.affine_inverse()*sk.global_transform
            var info={}
            for i in sk.get_bone_count():
                var p=basis_inv*sk.get_bone_global_pose(i)*sk.get_bone_global_rest(i).inverse()
                info[str(sk.get_bone_name(i))]=values(p)
            for s in ["Magazine","Trigger","Receiver","Bolt"]:
                info[s]=values(gun.get_node(s).transform)
            data[pair[0]+str(pair[1])]=info
        samples[a.model_kind]=data
    var f=FileAccess.open(OS.get_environment("B")+"/fingers.json",FileAccess.WRITE)
    f.store_string(JSON.stringify(samples))
    f.close()
    print("SAMPLED ",samples.size()," weapons")
    quit()
