extends "res://tests/lens.gd"
func run():
    setup_stage()
    var a=person(0)
    await process_frame
    for id in ["carbine","assault","burst","marksman"]:
        set_gun(a,id)
        for t in [["",.0,1.45,-.5,"R"],["",.0,-.96,-.41,"R"],["",.0,.48,-2.14,"L"],["",.0,-1.34,.174,"L"],["Fire",.04,1.1,-.28,"R"],["Reload",.47,.96,-.24,"L"],["Reload",.47,-1.47,.15,"L"],["Reload",.102,1.46,-.3,"L"],["Reload",.102,-1.33,-.28,"L"]]:
            pose(a,t[0],t[1])
            var sk=a.body.motion.sk
            var l=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("End1"+t[4])).origin
            var r=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("Hand"+t[4])).origin
            var p=l.lerp(r,.45)
            focus(t[2],t[3],p.y,.175,p.x,p.z)
            await snap("palm_"+a.model_kind+"_"+str(t[2]))
    quit()

