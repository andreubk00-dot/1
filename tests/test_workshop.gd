extends "res://tests/test_homestead.gd"

func craft(id,qty):
    var recipe=g.recipe_defs[id]
    var before=g._inventory_count(recipe.output)
    g._select_recipe(id)
    check(g._can_craft(id),"available "+id)
    g._craft_selected_recipe()
    check(g._inventory_count(recipe.output)==before+qty,"output "+id)
    check(g.inventory_panel.get_node("WeightLabel").text=="%.1f / %.1f кг" % [g._inventory_weight(),g._carry_limit()],"updated inventory "+id)
    check(g._make_item_icon(recipe.output)!=null and g._make_world_loot_texture(recipe.output)!=null,"art "+id)

func run():
    Engine.set_meta("ostatok_new_game",true)
    g=Main.new()
    root.add_child(g)
    h=g.homestead
    await frames(6)
    var c=Vector2i(0,95)
    var mid=h.center(c)
    g._qa_move_to_world_chunk(g._world_to_chunk(mid))
    g.player.global_position=mid
    await frames()
    g._qa_clear_infected()
    g._qa_force_daylight()
    g.inventory_entries.clear()
    give("scrap",22)
    give("wire",1)
    g._open_hand_crafting()
    check(not g._can_craft("fasteners"),"needs bench")
    craft("chime",1)
    g._close_crafting()
    g.crafting_station="bench"
    g._open_crafting()
    check(not g._can_craft("draw_wire"),"needs tools")
    give("tool_kit",1)
    craft("draw_wire",2)
    craft("fasteners",3)
    craft("hinges",1)
    craft("bars",1)
    await snap("craft")
    check(g._inventory_count("tool_kit")==1 and g._inventory_count("scrap")==13,"craft costs")
    g._close_crafting()
    g._open_base_build()
    await frames()
    await click(h.tab_buttons[4].get_global_rect().get_center())
    check(h.selected=="paving","yard tab")
    for i in h.EXTRA.size():
        await click(h.buttons[i].get_global_rect().get_center())
        check(h.selected==h.EXTRA[i],"select "+h.EXTRA[i])
    check(not h.place(mid,"paving"),"no bricks")
    give("brick",16)
    give("firewood",48)
    build(mid,"paving")
    for y in [0,-1,1]:
        for x in range(-1,2):
            if x!=0 or y!=0:
                build(mid+Vector2(x,y)*48,"paving" if y==1 else "floor")
    var entry=mid+Vector2(0,72)
    var alarm=mid+Vector2(48,120)
    var post=mid+Vector2(-48,120)
    var window=mid+Vector2(0,-72)
    var brick=mid+Vector2(-48,-72)
    build(window,"grille")
    build(brick,"masonry")
    for i in range(-1,2):
        for dx in [-72,72]:
            build(mid+Vector2(dx,i*48),"wall")
        if i!=0:
            build(mid+Vector2(i*48,72),"wall")
    build(mid+Vector2(48,-72),"wall")
    build(entry,"steel_door")
    check(h.rooms.size()==9,"steel door closes roof")
    build(post,"palisade")
    build(alarm,"signal")
    check(g._inventory_count("chime")+g._inventory_count("bars")+g._inventory_count("hinges")+g._inventory_count("brick")==0,"parts spent")
    var targets=[entry,window,brick,post,alarm]
    var hp=[500,500,900,250,100]
    for i in targets.size():
        var k=h.inspect(targets[i],"repair").edge
        check(h.edges.has(k) and h.edges[k].hp==hp[i],"strength "+str(i))
    h.select("signal")
    g.survival_feedback_time=0
    root.warp_mouse(h.buttons[2].get_global_rect().get_center())
    await snap("yard")
    var door_key=h.inspect(entry,"remove").edge
    var signal_key=h.inspect(alarm,"remove").edge
    var enemy=CharacterBody2D.new()
    g.add_child(enemy)
    enemy.global_position=alarm+Vector2(0,24)
    h.strike(h.edge_nodes[signal_key],enemy)
    check(g.survival_feedback.contains("ТРЕВОГА") and g.survival_feedback.contains("ЮГ"),"directional alert")
    g.survival_feedback=""
    h.strike(h.edge_nodes[signal_key],enemy)
    check(not g.survival_feedback.contains("ТРЕВОГА"),"no alarm spam")
    enemy.free()
    var damaged=h.edges[signal_key].hp
    h.use(h.edge_nodes[door_key])
    check(h.edges[door_key].open,"open")
    g._close_base_build()
    g._save_state()
    g.queue_free()
    await frames()
    Engine.remove_meta("ostatok_new_game")
    g=Main.new()
    root.add_child(g)
    h=g.homestead
    await frames(6)
    g._qa_clear_infected()
    check(h.floor_nodes[c].kind=="paving" and h.rooms.size()==9,"mixed floor save")
    check(h.edges[door_key].open and h.edges[signal_key].hp==damaged,"alarm and door save")
    g._open_base_build()
    build(alarm,"repair")
    check(h.edges[signal_key].hp==100,"repair")
    for kind in h.FURNITURE:
        var p=mid+Vector2(48,0) if kind not in ["rain_collector","garden","greenhouse","tank"] else mid+Vector2(0,96)
        for id in g._base_build_costs(kind):
            give(id,g._base_build_costs(kind)[id])
        h.select(kind)
        build(p,kind)
        await frames()
        h.select("remove")
        build(p,"remove")
        await frames()
        check(g.base_objects.is_empty(),"removed "+kind)
    for pos in targets:
        build(pos,"remove")
    check(h.rooms.is_empty(),"exposed")
    var before=g._inventory_count("brick")
    build(mid+Vector2(0,48),"remove")
    check(g._inventory_count("brick")==before+1,"paving refund")
    g._close_base_build()
    await create_timer(1.5).timeout
    g.queue_free()
    await frames(6)
    print("WORKSHOP ",checks," checks, ",failures," failures")
    quit(1 if failures else 0)
