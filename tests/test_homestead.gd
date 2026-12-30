extends SceneTree
const Main = preload("res://main_script_mod.gd")
var g
var h
var checks = 0
var failures = 0
var visual = ""
func check(ok,label):
    checks+=1
    if not ok:
        print("FAIL ",label)
        failures+=1
func _initialize():
    if OS.get_environment("OSTATOK_QA_SAVE_ROOT")=="" or not OS.get_user_data_dir().begins_with(OS.get_environment("OSTATOK_QA_SAVE_ROOT")+"/"):
        quit(2)
        return
    for s in OS.get_cmdline_user_args():
        if s.begins_with("--capture="):
            visual=s.trim_prefix("--capture=")
    call_deferred("run")
func frames(count=3):
    for i in count:
        await process_frame
func snap(label):
    if visual=="":
        return
    await frames(4)
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(visual+"/"+label+".png")
func click(pos,button=MOUSE_BUTTON_LEFT):
    for pressed in [true,false]:
        var event=InputEventMouseButton.new()
        event.button_index=button
        event.position=pos
        event.global_position=pos
        event.pressed=pressed
        root.push_input(event,true)
        await process_frame

func build(pos,kind):
    var ok=h.place(pos,kind)
    check(ok,kind+" "+str(pos)+" "+h.inspect(pos,kind).reason+" "+h.flash)
func give(id,n):
    check(g._grid_add(g.inventory_entries,id,n,g.INV_W,g.INV_H)==0,"items "+id)
func run():
    Engine.set_meta("ostatok_new_game",true)
    g=Main.new()
    root.add_child(g)
    h=g.homestead
    await frames(6)
    g._qa_clear_infected()
    check(not g._has_home(),"new game")
    var key=InputEventKey.new()
    key.keycode=KEY_B
    key.physical_keycode=KEY_B
    key.pressed=true
    Input.parse_input_event(key)
    await frames()
    check(g.base_build_open,"B opens palette")
    if not g.base_build_open:
        g._open_base_build()
    g.player.global_position=g.roof_records[0].rect.get_center()
    give("firewood",1)
    check(not h.place(g.player.global_position,"floor"),"prebuilt house rejected")
    check(g._inventory_count("firewood")>=1,"no cost on failure")
    g._close_base_build()
    var c=Vector2i(0,95)
    var mid=h.center(c)
    var sector=g._world_to_chunk(mid)
    g._qa_move_to_world_chunk(sector)
    g.player.global_position=mid
    await frames()
    g._qa_force_daylight()
    g.inventory_entries.clear()
    g._open_base_build()
    check(not h.place(mid,"floor"),"no free foundation")
    give("firewood",50)
    give("scrap",24)
    give("wire",2)
    give("tape",3)
    give("nails",10)
    give("brick",4)
    give("fire_axe",1)
    var harvested = ""
    for t in get_nodes_in_group("timber"):
        if t.global_position.distance_to(mid)<145.0:
            var plan = h.inspect(t.global_position-Vector2(0,12),"wood")
            if plan.reason=="":
                harvested = h.tree_key(plan.tree)
                build(t.global_position-Vector2(0,12),"wood")
                break
    check(harvested!="" and h.cut.has(harvested),"axe")
    await frames()
    await click(h.tab_buttons[1].get_global_rect().get_center())
    check(h.selected=="stash","mouse furniture tab")
    await click(h.tab_buttons[0].get_global_rect().get_center())
    check(h.selected=="floor","mouse frame tab")
    await click(h.get_canvas_transform()*mid)
    check(h.floors.has(c),"mouse placement")
    if not h.floors.has(c):
        build(mid,"floor")
    check(not h.place(mid,"floor"),"no overlap")
    check(not h.place(mid+Vector2(96,0),"floor"),"no disconnected base")
    for d in h.DIR:
        build(mid+Vector2(d)*48,"floor")
    for x in [-1,1]:
        for y in [-1,1]:
            build(mid+Vector2(x,y)*48,"floor")
    check(g._has_home() and g._at_home() and not g._player_is_sheltered(),"first floor")
    for i in range(-1,2):
        build(mid+Vector2(i*48,-72),"window" if i==0 else "wall")
        build(mid+Vector2(72,i*48),"wall")
        build(mid+Vector2(-72,i*48),"wall")
        if i!=0:
            build(mid+Vector2(i*48,72),"wall")
    check(not g._player_is_sheltered(),"unfinished")
    var entry=mid+Vector2(0,72)
    build(entry,"wall")
    check(h.rooms.is_empty(),"no roof without door")
    build(entry,"remove")
    await frames()
    build(entry,"door")
    check(h.rooms.size()==9 and g._player_is_sheltered(),"roof")
    var k=h.border(c+Vector2i.DOWN,Vector2i.DOWN)
    var door=h.edge_nodes.get(k)
    if door==null:
        quit(1)
        return
    await frames()
    build(mid+Vector2(-48,-48),"stash")
    build(mid+Vector2(48,-48),"workbench")
    check(g._home_stashes().size()==1,"home storage")
    build(mid+Vector2(0,-48),"locker")
    build(mid+Vector2(48,0),"generator")
    var generator_id=g.next_base_id-1
    build(mid+Vector2(-48,0),"table")
    build(mid+Vector2(-48,32),"chair")
    var count=g._inventory_count("firewood")
    g.player.global_position=mid+Vector2(32,0)
    g.flashlight_battery=10
    g._close_base_build()
    g._interact()
    g._update_base_system(2.0)
    check(g._base_record(generator_id).on and g.flashlight_battery>10 and g._inventory_count("firewood")==count-2,"generator charges")
    g._interact()
    check(not g._base_record(generator_id).on,"generator off")
    g.player.global_position=mid
    g._open_base_build()
    h.select("fence")
    await frames(18)
    root.warp_mouse(h.get_canvas_transform()*(mid+Vector2(120,0)))
    await snap("construction")
    await click(Vector2(312,108),MOUSE_BUTTON_RIGHT)
    check(not g.base_build_open,"mouse exit")
    if g.base_build_open:
        g._close_base_build()
    await snap("interior")
    g.player.global_position=entry-Vector2(0,17)
    await frames()
    check(g._nearest_interactable()==door,"door prompt")
    g._interact()
    check(door.opened and door.get_node("Solid").collision_layer==0,"open")
    g.player.global_position=entry
    await frames()
    h.use(door)
    check(door.opened,"occupied")
    g.player.global_position=entry+Vector2(0,35)
    await frames()
    h.use(door)
    check(not door.opened,"closed")
    g.player.global_position=entry+Vector2(0,65)
    await frames(12)
    await snap("exterior")
    g.player.global_position=mid
    await frames()
    var enemy=CharacterBody2D.new()
    g.add_child(enemy)
    enemy.global_position=entry+Vector2(0,24)
    enemy.set_meta("heard_position",mid)
    check(g._enemy_breachable_obstacle(enemy,"investigate")==door,"enemy finds door")
    for i in 30:
        h.strike(door,enemy)
    enemy.free()
    check(not g._player_is_sheltered() and door.hp==0,"breach")
    check(g._home_defense_state().contains("ПРОЛОМ"),"journal breach")
    g._open_base_build()
    build(entry,"repair")
    check(g._player_is_sheltered(),"roof repaired")
    var north=mid-Vector2(0,72)
    for i in 3:
        build(north,"upgrade")
    check(h.edges[h.border(c+Vector2i.UP,Vector2i.UP)].tier==3,"upgrade")
    build(mid+Vector2(0,120),"gate")
    build(mid+Vector2(48,120),"fence")
    check(not h.place(mid,"remove"),"occupied or disconnect")
    build(mid+Vector2(48,120),"remove")
    g._close_base_build()
    g._open_region_map()
    await snap("map")
    g._open_home_journal()
    g.home_defense_view=true
    g._refresh_home_journal_ui()
    await snap("journal")
    g._close_region_map()
    g._save_state()
    var old=h.pack()
    g._qa_move_to_world_chunk(Vector2i.ZERO)
    await frames()
    g._qa_move_to_world_chunk(sector)
    await frames()
    check(h.rooms.size()==9,"sector")
    for t in get_nodes_in_group("timber"):
        if h.tree_key(t)==harvested:
            check(false,"tree returned")
    g.free()
    await frames()
    Engine.remove_meta("ostatok_new_game")
    g=Main.new()
    root.add_child(g)
    await frames()
    check(g.homestead.floors.size()==9 and g.homestead.rooms.size()==9,"disk floors")
    check(g.homestead.edges.size()==old.edges.size() and g.homestead.cut.has(harvested),"disk components")
    check(g._at_home() and g._home_stashes().size()==2,"disk storage")
    check(g._base_record(generator_id).fuel>0,"generator fuel saved")
    g.queue_free()
    await frames(6)
    print("CAMP ",checks," checks, ",failures," failures")
    quit(1 if failures else 0)
