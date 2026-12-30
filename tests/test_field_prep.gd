extends SceneTree

const Main = preload("res://main_script_mod.gd")
var game
var failures = 0

func check(ok, label):
    if not ok:
        failures += 1
        print("FAIL ", label)

func _initialize():
    call_deferred("run")

func give(id, qty):
    return game._grid_add(game.inventory_entries, id, qty, game.INV_W, game.INV_H)

func run():
    Engine.set_meta("ostatok_new_game", true)
    game = Main.new()
    root.add_child(game)
    for i in 12:
        await process_frame
    game.developer_invulnerable = false
    game.inventory_entries.clear()
    give("cloth", 3)
    give("wire", 1)
    give("tape", 1)
    game.crafting_station = "hand"
    check(not game._can_craft("respirator"), "requires bench")
    game.crafting_station = "bench"
    game.selected_recipe_id = "respirator"
    check(game._can_craft("respirator"), "recipe")
    game._craft_selected_recipe()
    check(game._inventory_count("respirator") == 1, "crafted")
    check(game._make_item_icon("respirator").get_width() == 32, "icon")
    var here = game.player.global_position
    var chunk = game.loaded_chunks[game._world_to_chunk(here)]
    var pos = here - chunk.global_position
    var gas = game._hr_make_hazard(chunk, "gas", pos)
    game.health = 100.0
    game.stamina = 100.0
    game.bleeding = true
    game.wound_contamination = 0.0
    gas._process(1.0)
    check(is_equal_approx(game.health, 99.625), "reduced damage")
    check(is_equal_approx(game.stamina, 98.25), "reduced drain")
    check(is_equal_approx(game.wound_contamination, 3.5), "wound exposed")
    game.inventory_entries.clear()
    gas._process(1.0)
    check(is_equal_approx(game.health, 98.125), "protection removed")
    var wire = game._hr_make_hazard(chunk, "tripwire", pos)
    game.is_crouching = false
    check("35%" in wire.interaction_label(), "standing warning")
    give("tool_kit", 1)
    check("ИНСТРУМЕНТЫ" in wire.interaction_label(), "tool prompt")
    wire.disarm()
    check(wire.spent and game._inventory_count("tool_kit") == 1, "safe with tools")
    check(game._hr_make_hazard(chunk, "tripwire", pos) == null, "no duplicate after rebuild")
    var sensor = game._hr_make_hazard(chunk, "alarm", pos)
    give("cloth", 99999)
    var before = game.dropped_items.size()
    sensor.disarm()
    check(game.dropped_items.size() == before + 1 and game.dropped_items.back().id == "scrap", "overflow only")
    check(game._inventory_count("wire") == 2, "wire stacked")
    sensor.disarm()
    check(game.dropped_items.size() == before + 1, "no double drop")
    game._save_state()
    game.spent_hazards.clear()
    game._load_state()
    check(game.spent_hazards.has(wire.save_key), "trap persisted through save")
    print("FIELD PREP failures ", failures)
    quit(1 if failures else 0)
