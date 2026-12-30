extends SceneTree
# Survey the actual generated clearings, then exercise a cross-sector base.
var fails=0
var g
var h

func _initialize():
    var qa=OS.get_environment("OSTATOK_QA_SAVE_ROOT")
    if qa=="" or not OS.get_user_data_dir().begins_with(qa+"/"):
        quit(2)
        return
    call_deferred("run")

func put(p,kind):
    if not h.place(p,kind):
        print("FAIL ",kind," ",p," ",h.inspect(p,kind).reason," ",h.flash)
        fails+=1

func run():
    Engine.set_meta("ostatok_new_game",true)
    g=preload("res://main_script_mod.gd").new()
    root.add_child(g)
    h=g.homestead
    for i in 6: await process_frame
    g.inventory_entries.clear()
    g._grid_add(g.inventory_entries,"fire_axe",1,8,5)
    for i in [0,2,1]:
        var a=h.LAND[i]
        var w=h.WIDTH[i]
        var mid=h.center(a+Vector2i.ONE*int(w/2))
        g._qa_move_to_world_chunk(g._world_to_chunk(mid))
        for t in 4: await process_frame
        g._open_base_build()
        var trees=0
        for tree in get_nodes_in_group("timber"):
            if not Rect2(Vector2(a)*48,Vector2.ONE*48*w).grow(12).has_point(tree.global_position):
                continue
            g.stamina=100.0
            g.player.global_position=tree.global_position+Vector2(0,20)
            put(tree.global_position-Vector2(0,12),"wood")
            trees+=1
        for t in 3: await process_frame
        var clear=0
        for y in w:
            for x in w:
                var p=h.center(a+Vector2i(x,y))
                g.player.global_position=p
                if h.inspect(p,"floor").reason=="":
                    clear+=1
                else:
                    print("BLOCK ",p," ",h.inspect(p,"floor").reason)
        print("LAND ",i," free ",clear,"/",w*w," trees ",trees)
        if clear!=w*w:
            fails+=1
    var a=h.LAND[1]
    g.inventory_entries.clear()
    g._grid_add(g.inventory_entries,"firewood",205,8,5)
    g._grid_add(g.inventory_entries,"scrap",2,8,5)
    for y in 10:
        for x in 10:
            var p=h.center(a+Vector2i(x,y))
            g.player.global_position=p
            put(p,"floor")
    for d in h.DIR:
        for i in 10:
            var c=a+(Vector2i(0 if d.x<0 else 9,i) if d.x!=0 else Vector2i(i,0 if d.y<0 else 9))
            var p=h.center(c)
            g.player.global_position=p
            put(p+Vector2(d)*24,"door" if d==Vector2i.DOWN and i==5 else "wall")
    if h.rooms.size()!=100 or not g._player_is_sheltered():
        fails+=1
    print("LARGE ",h.rooms.size()," covered, ",h.edges.size()," walls, ",fails," failures")
    g._close_base_build()
    g._save_state()
    var before = h.pack()
    g.queue_free()
    for i in 3: await process_frame
    g=preload("res://main_script_mod.gd").new()
    root.add_child(g)
    h=g.homestead
    for i in 4: await process_frame
    if h.floors.size()!=100 or h.rooms.size()!=100 or h.edges.size()!=40 or h.cut.size()!=before.cuts.size():
        fails+=1
    print("RELOAD ",h.rooms.size()," covered, ",h.edges.size()," walls, ",fails," failures")
    g.queue_free()
    for i in 5: await process_frame
    quit(1 if fails else 0)
