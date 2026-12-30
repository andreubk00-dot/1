extends "res://tests/test_homestead.gd"
const Farm = preload("res://world/farm.gd")
var ids = {}

func obj(kind):
    return g.base_object_nodes[ids[kind]]
func rec(kind):
    return g._base_record(ids[kind])
func act(kind):
    var n=obj(kind)
    g.player.global_position=n.position+Vector2(0,16)
    check(g._nearest_interactable()==n,"target "+kind)
    g._interact()
func make(id):
    g.selected_recipe_id=id
    check(g._can_craft(id),"craft "+id)
    g._craft_selected_recipe()
func eat(id):
    var before=g._inventory_count(id)
    var old=g.hunger
    for i in g.inventory_entries.size():
        if g.inventory_entries[i].id==id:
            g.selected_inventory_index=i
            g._use_selected_inventory()
            break
    check(g.hunger>old and g._inventory_count(id)==before-1,"eat "+id)
func reachable(known,price):
    for id in price:
        if not known.has(id):
            return false
    return true
func audit():
    # Only nonzero drops and gathering are starting sources. A crafted
    # bench, its tools and any required plans must be reachable first.
    var known={"firewood":true}
    for table in g.loot_tables:
        if "test" in table or "debug" in table:
            continue
        for i in 100:
            for drop in g._generate_loot("farm_%s_%d" % [table,i],table):
                if drop.qty>0:
                    known[drop.id]=true
    var proven={}
    var last=-1
    while known.size()!=last:
        last=known.size()
        if reachable(known,g._base_build_costs("workbench")):
            known.bench=true
        for id in g.recipe_defs:
            var r=g.recipe_defs[id]
            if r.station=="bench" and not known.has("bench"):
                continue
            if r.schematic!="" and not known.has(g.SCHEMATIC_ITEMS[r.schematic]):
                continue
            if reachable(known,r.ingredients) and reachable(known,r.tools):
                known[r.output]=true
                proven[id]=true
        if reachable(known,Farm.COST.garden) and known.has("seeds") and known.has("water"):
            known.vegetables=true
    for id in g.recipe_defs:
        check(proven.has(id),"unreachable recipe "+id+" "+str(g.recipe_defs[id]))
    for id in h.FURNITURE:
        check(reachable(known,g._base_build_costs(id)),"unreachable fixture "+id)
    for id in h.PARTS:
        check(reachable(known,h.PRICE[id]),"unreachable part "+id)
    for cost in h.UPGRADE+Farm.MEALS.values():
        check(reachable(known,cost),"materials "+str(cost))
    print("AUDIT ",proven.size(),"/",g.recipe_defs.size()," recipes")
func run():
    Engine.set_meta("ostatok_new_game",true)
    g=Main.new()
    root.add_child(g)
    h=g.homestead
    await frames(6)
    audit()
    var mid=h.center(Vector2i(0,95))
    g._qa_move_to_world_chunk(g._world_to_chunk(mid))
    g.player.global_position=mid
    await frames()
    g._qa_clear_infected()
    g._qa_force_daylight()
    g.inventory_entries.clear()
    for id in ["scrap","firewood","tape","wire","brick","nails","herbs"]:
        give(id,20 if id!="scrap" else 32)
    g._open_hand_crafting()
    make("sow_seeds")
    g._close_crafting()
    g._open_base_build()
    build(mid,"floor")
    for x in [-48,48]:
        build(mid+Vector2(x,0),"floor")
    build(mid+Vector2(-48,0),"workbench")
    ids.workbench=g.next_base_id-1
    g._close_base_build()
    act("workbench")
    check(g.crafting_open and g.crafting_station=="bench","real bench")
    make("bars")
    make("hinges")
    g._close_crafting()
    g.player.global_position=mid
    g._open_base_build()
    await frames()
    await click(h.tab_buttons[5].get_global_rect().get_center())
    check(h.selected=="garden","farm palette")
    check(not h.place(mid+Vector2(48,0),"garden"),"soil only")
    var points={"garden":Vector2(-48,-48),"tank":Vector2(0,-48),"greenhouse":Vector2(48,-48),"smoker":Vector2(-48,48),"oven":Vector2(48,48),"generator":Vector2(48,0)}
    for kind in points:
        h.select(kind)
        build(mid+points[kind],kind)
        ids[kind]=g.next_base_id-1
        if not g.base_object_nodes.has(ids[kind]) or rec(kind).kind!=kind:
            quit(1)
            return
    check(not h.place(mid+points.garden,"floor"),"protect bed")
    g._close_base_build()
    act("garden")
    check(not rec("garden").has("minutes") and g._inventory_count("seeds")==2,"no water no loss")
    g.weather_state="rain"
    g._update_base_system(500)
    g.weather_state="clear"
    check(rec("tank").stored_water==24,"rain capacity")
    act("garden")
    act("greenhouse")
    check(rec("tank").stored_water==22 and g._inventory_count("seeds")==0,"automatic watering")
    act("generator")
    g._advance_base_time_for_rest(4)
    check(rec("greenhouse").minutes==0 and rec("garden").minutes>0,"power growth")
    check(not rec("generator").on,"fuel exhausted")
    g.player.global_position=mid
    g._open_base_build()
    h.select("greenhouse")
    root.warp_mouse(h.buttons[1].get_global_rect().get_center())
    check(not h.place(mid+points.garden,"remove"),"protect planting")
    g.survival_feedback_time=0
    await snap("farm")
    g._close_base_build()
    act("greenhouse")
    check(g._inventory_count("vegetables")==3 and g._inventory_count("seeds")==1,"greenhouse yield")
    act("oven")
    check(g._inventory_count("vegetables")==3 and not rec("oven").has("minutes"),"incomplete meal")
    give("grain",2)
    give("water",2)
    act("generator")
    var fuel=rec("generator").fuel
    act("oven")
    check(rec("generator").fuel==fuel-10,"electric oven")
    act("smoker")
    check(g._inventory_count("vegetables")==0,"meal inputs")
    g._save_state()
    g.queue_free()
    await frames()
    Engine.remove_meta("ostatok_new_game")
    g=Main.new()
    root.add_child(g)
    h=g.homestead
    await frames()
    g._qa_clear_infected()
    check(rec("tank").stored_water>=22 and rec("garden").minutes>0,"stored water and growing crops")
    check(rec("smoker").minutes>0 and rec("oven").minutes>0,"saved meals")
    g._advance_base_time_for_rest(9)
    var bag=g.inventory_entries
    g.inventory_entries=[]
    give("nails",g.INV_W*g.INV_H*30)
    act("garden")
    check(rec("garden").minutes==0 and g._inventory_count("vegetables")==0,"full backpack retains harvest")
    g.inventory_entries=bag
    for kind in ["garden","smoker","oven","tank"]:
        act(kind)
    check(g._inventory_count("dirty_water")>=22 and rec("tank").stored_water<1,"collect tank")
    g.hunger=5
    eat("vegetables")
    eat("smoked")
    eat("stew")
    check(g.well_fed_time>0,"stew bonus")
    var wood=g._inventory_count("firewood")
    act("oven")
    check(rec("oven").minutes>0 and g._inventory_count("firewood")==wood-1,"wood fallback")
    act("garden")
    check(rec("garden").minutes>0,"manual watering")
    g._advance_base_time_for_rest(13)
    act("garden")
    g._open_hand_crafting()
    make("save_seeds")
    g._close_crafting()
    await create_timer(1.5).timeout
    g.queue_free()
    await frames(5)
    print("FARM ",checks," checks, ",failures," failures")
    quit(1 if failures else 0)
