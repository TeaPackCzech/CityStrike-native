extends SceneTree

const Rules = preload("res://scripts/domination/control.gd")
var failures := 0

func check(ok:bool, message:String) -> void:
    if not ok: failures += 1
    print("PASS " if ok else "FAIL ",message)

func step(s, seconds:float) -> void:
    for frame in roundi(60*seconds):
        s.advance(1.0/60)

func _initialize() -> void:
    var s = Rules.new()
    check(s.can_spawn(2,-1) and s.can_spawn(3,-1) and not s.can_spawn(2,-2) and not s.can_spawn(3,5),"fixed bases and index bounds")
    s.blue[0]=1
    s.blue[1]=4
    s.red[2]=3
    s.blue[2]=3
    s.red[3]=5
    s.blue[3]=1
    step(s,4)
    check(is_equal_approx(s.meters[0],.5) and s.owners[1]==2 and s.score[2]==0,"one vs four and no free point on capture")
    check(s.meters[2]==0 and s.owners[3]==3,"tie freezes, net advantage accelerates")
    step(s,4)
    check(s.owners[0]==2 and s.score[2]==4 and s.score[3]==4,"each full owned second scores")
    check(s.can_spawn(2,1) and not s.uses_distant_spawn(2,1) and not s.can_spawn(3,1),"fully owned flag deploys normally")
    s.blue.fill(0)
    s.red.fill(0)
    s.red[1]=1
    check(s.can_spawn(2,1) and s.uses_distant_spawn(2,1),"hostile presence immediately switches owner to distant spawn")
    step(s,5.9)
    check(s.owners[1]==2 and s.can_spawn(2,1) and s.uses_distant_spawn(2,1) and not s.can_spawn(3,1),"owner can deploy at distance until neutralization")
    step(s,.1)
    check(s.owners[1]==0 and s.meters[1]==0 and s.score[2]==16 and not s.can_spawn(2,1) and not s.can_spawn(3,1),"neutral after 6 s, no spawn")
    step(s,7.9)
    check(s.owners[1]==0 and not s.can_spawn(3,1) and not s.can_spawn(2,1),"partial flag does not give ownership")
    step(s,.1)
    check(s.owners[1]==3 and s.can_spawn(3,1) and s.score[3]==18,"new flag after 8 s, no neutral income")
    check(not s.uses_distant_spawn(3,1),"new owner deploys normally")
    s.red[1]=0
    s.blue[1]=1
    step(s,2)
    check(s.can_spawn(3,1) and s.uses_distant_spawn(3,1) and not s.can_spawn(2,1),"red owner also deploys at distance under attack")
    s.blue[1]=0
    check(s.uses_distant_spawn(3,1),"partially lowered flag remains threatened after enemies leave")
    s.red[1]=1
    step(s,3)
    check(s.can_spawn(3,1) and not s.uses_distant_spawn(3,1),"restoring own flag returns to normal deployment")
    s = Rules.new()
    s.blue.fill(4)
    step(s,4)
    step(s,9.9)
    check(s.winner==0 and is_equal_approx(s.sweep,9.9),"no early sweep")
    s.owners[4]=0
    s.meters[4]=0
    step(s,.1)
    check(s.sweep==0,"loss breaks sweep")
    step(s,3.9)
    step(s,10)
    check(s.winner==2 and s.sweep>9.999,"10 continuous seconds wins")
    s = Rules.new()
    for i in 3: s.red[i]=1
    step(s,674.9)
    check(s.score[3]==1998 and s.winner==0,"three flags before threshold")
    step(s,.1)
    check(s.score[3]==2001 and s.winner==3,"three flags win at 11:15")
    step(s,10)
    check(s.score[3]==2001,"score frozen after win")
    s = Rules.new()
    s.blue[0]=1
    s.red[1]=1
    s.score[2]=Rules.LIMIT-1
    s.score[3]=Rules.LIMIT-1
    step(s,9)
    check(s.winner==0 and s.score[2]==Rules.LIMIT,"simultaneous target stays tied")
    s.red[1]=0
    s.blue[1]=10
    step(s,2)
    check(s.winner==2,"first lead breaks tie")
    print("DOMINATION RULES failures=",failures)
    quit(1 if failures else 0)
