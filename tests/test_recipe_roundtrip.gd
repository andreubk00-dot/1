extends "res://tests/test_homestead.gd"

# Inventory fixtures isolate each recipe. Source reachability is checked in test_farm.
func run():
    Engine.set_meta("ostatok_new_game",true)
    g=Main.new()
    root.add_child(g)
    await frames(5)
    g._qa_clear_infected()
    g._open_hand_crafting()
    for id in g.recipe_defs:
        var recipe=g.recipe_defs[id]
        g.inventory_entries.clear()
        g.known_schematics.clear()
        g.crafting_station=recipe.station
        g.selected_recipe_id=id
        for item in recipe.ingredients:
            give(item,recipe.ingredients[item])
        for tool in recipe.tools:
            give(tool,1)
        if recipe.schematic!="":
            check(not g._can_craft(id),"requires schematic "+id)
            give(g.SCHEMATIC_ITEMS[recipe.schematic],1)
            g.selected_inventory_index=g.inventory_entries.size()-1
            g._use_selected_inventory()
        check(g._can_craft(id),"available "+id)
        g._craft_selected_recipe()
        check(g._inventory_count(recipe.output)==recipe.output_qty,"created "+id)
        for item in recipe.ingredients:
            check(g._inventory_count(item)==0,"spent "+id+" "+item)
        for tool in recipe.tools:
            check(g._inventory_count(tool)==1,"tool retained "+id)
        await process_frame
    g._close_crafting()
    await create_timer(1.5).timeout
    print("RECIPES ",g.recipe_defs.size()," recipes, ",checks," checks, ",failures," failures")
    g.queue_free()
    await frames(6)
    quit(1 if failures else 0)
