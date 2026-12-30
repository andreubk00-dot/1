extends SceneTree

const Main = preload("res://main_script_mod.gd")
var failures = 0

func check(ok, label):
    if not ok:
        failures += 1
        print("FAIL ", label)

func _initialize():
    call_deferred("run")

func run():
    Engine.set_meta("ostatok_new_game", true)
    var game = Main.new()
    root.add_child(game)
    for i in 10:
        await process_frame
    game.developer_no_aggro = false
    game.weather_state = "clear"
    game.snow_cover = 0.0
    var feet = game.player.global_position + Vector2(0,10)
    var glass = Node2D.new()
    game.add_child(glass)
    glass.global_position = feet
    glass.add_to_group("road_glass")
    game.is_crouching = true
    check(not game._step_on_glass(feet), "quiet crouch")
    game.is_crouching = false
    check(game._step_on_glass(feet) and game.last_player_noise_kind == "glass", "glass sound")
    game.snow_cover = 0.8
    check(not game._step_on_glass(feet), "snow cover")
    for e in get_nodes_in_group("infected"):
        e.remove_from_group("infected")
    var origin = Vector2(-90000,-90000)
    var group = []
    for i in 5:
        var e = Node2D.new()
        game.add_child(e)
        e.add_to_group("infected")
        e.global_position = origin + Vector2(530, i*20)
        e.set_meta("hearing_radius",260.0)
        e.set_meta("ai_state","chase" if i == 0 else "idle")
        group.append(e)
    for i in 4:
        check(game._report_loud_shot(origin,300.0) == 0, "suppressed")
    check(game._report_loud_shot(origin,520.0) == 0, "first")
    check(game._report_loud_shot(origin,520.0) == 0, "second")
    check(game._report_loud_shot(origin,520.0) == 3, "group size")
    check(group[0].get_meta("ai_state") == "chase", "keep chase")
    check(group[1].get_meta("heard_position",Vector2.ZERO) == origin, "sound origin")
    for i in 4:
        check(game._report_loud_shot(origin,520.0) == 0, "cooldown")
    for e in group:
        e.free()
    print("NOISE failures ", failures)
    quit(1 if failures else 0)
