extends "res://tests/lens.gd"
func run():
    var camera=Camera3D.new()
    root.add_child(camera)
    camera.current=true
    var a=person(0)
    var result={}
    for id in ["carbine","quiet","heavy","burst","assault","marksman"]:
        set_gun(a,id)
        var h=a.handling
        var sk=a.body.motion.sk
        var gun=h.world_pose
        var data=[]
        for i in 101:
            var u=i*.01
            pose(a,"ReloadEmpty",u)
            var inv=gun.global_transform.affine_inverse()*sk.global_transform
            var row={"u":u}
            for bone in ["HandL","PalmL","Digit0L","End0L","ArmL","ForearmL","Head","Chest"]:
                var t=sk.get_bone_global_pose(sk.find_bone(bone))
                var p=t.origin
                if bone=="Head":p=t*Vector3(0,.09,-.02)
                if bone=="Chest":p=t*Vector3(0,.21,0)
                row[bone]=[p.x,p.y,p.z]
                var q=inv*p
                row["local_"+bone]=[q.x,q.y,q.z]
            for part in ["Support","Magazine","Bolt"]:
                var p=gun.get_node(part).position
                row[part]=[p.x,p.y,p.z]
            data.append(row)
        result[a.model_kind]=data
    var f=FileAccess.open(out+"/transfer.json",FileAccess.WRITE)
    f.store_string(JSON.stringify(result))
    f.close()
    print("SAMPLED transfer ",result.size())
    quit()

