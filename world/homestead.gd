extends Node2D

const Art = preload("res://world/homestead_art.gd")
const STEP = 48
const LAND = [Vector2i(-4,91),Vector2i(11,107),Vector2i(90,-99)]
const WIDTH = [9,10,9]
const DIR = [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]
const FRAME = ["floor","wall","window","door","fence","gate"]
const EXTRA = ["paving","palisade","signal","steel_door","grille","masonry"]
const PARTS = FRAME + EXTRA
const FLOORS = ["floor","paving"]
const OUTDOOR = ["fence","gate","palisade","signal"]
const DOORS = ["door","steel_door"]
const ENTRIES = DOORS + ["gate"]
const START_LEVEL = {"palisade":1,"steel_door":2,"grille":2,"masonry":3}
const DESCRIPTION = {
    "paving":"Кирпичный пол • продолжает настил",
    "palisade":"Ограда • 250 прочности • без крыши",
    "signal":"При ударе укажет сторону атаки • шум привлечёт заражённых",
    "steel_door":"Вход • 500 прочности",
    "grille":"Окно с решёткой • 500 прочности",
    "masonry":"Кирпичная стена • 900 прочности"}
const INTERIOR = ["stash","locker","cot","table","chair","lamp"]
const EQUIPMENT = ["workbench","generator","heater","campfire","rain_collector","barricade"]
const Farm = preload("res://world/farm.gd")
const FURNITURE = INTERIOR + EQUIPMENT + Farm.TYPES
const ACTIONS = ["wood","repair","upgrade","remove"]
const TABS = [FRAME,INTERIOR,EQUIPMENT,ACTIONS,EXTRA,Farm.TYPES]
const TITLE = {"paving":"Мостовая","palisade":"Частокол","signal":"Сигн. забор","steel_door":"Стальн. дверь","grille":"Окно с решёткой","masonry":"Кладка",
    "floor":"Настил","wall":"Стена","window":"Окно","door":"Дверь","fence":"Забор","gate":"Ворота",
    "wood":"Рубка","repair":"Ремонт","upgrade":"Усилить","remove":"Разбор"}
const PRICE = {"paving":{"brick":2},"palisade":{"firewood":3,"nails":1},
    "signal":{"firewood":1,"chime":1},"steel_door":{"hinges":1,"scrap":4},
    "grille":{"bars":1,"firewood":1},"masonry":{"brick":8,"scrap":1},
    "floor":{"firewood":1},"wall":{"firewood":2},"door":{"firewood":2,"scrap":1},
    "window":{"firewood":1,"scrap":1},"fence":{"firewood":1},"gate":{"firewood":2,"nails":1}}
const LEVEL = ["Дерево","Каркас","Сталь","Кирпич"]
const MAX_HP = [100,250,500,900]
const UPGRADE = [{"firewood":2,"nails":1},{"scrap":4,"nails":1},{"brick":4,"scrap":1}]
const REACH = 145.0
var game
var floors = {}
var edges = {}
var cut = {}
var rooms = {}
var anchor = Vector2i.ZERO
var floor_nodes = {}
var edge_nodes = {}
var roofs = Node2D.new()
var overlay = Node2D.new()
var panel
var detail
var line
var buttons = []
var tab_buttons = []
var selected = "floor"
var axis = -1
var target = {}
var flash = ""
var flash_time = 0.0
var last_drag = null
var constructing = false
var ghost = Art.new()
var prop_preview = Node2D.new()
var active = false
var old_zoom = Vector2.ONE

func setup(g):
    game = g
    name = "Homestead"
    g.add_child(self)
    add_child(roofs)
    roofs.z_index = 45
    add_child(overlay)
    overlay.z_index = 100
    overlay.draw.connect(_preview)
    overlay.hide()
    overlay.add_child(ghost)
    overlay.add_child(prop_preview)
    ghost.hide()
    prop_preview.hide()
    _make_ui()

func cell(pos):
    return Vector2i((pos / float(STEP)).floor())

func center(c):
    return Vector2(c)*STEP + Vector2(24,24)

func edge_pos(k):
    return Vector2(k.x,k.y)*STEP + (Vector2(24,0) if k.z == 0 else Vector2(0,24))

func sides(k):
    var a = Vector2i(k.x,k.y)
    return [a,a-(Vector2i.DOWN if k.z == 0 else Vector2i.RIGHT)]

func border(c,d):
    var a = c + Vector2i(maxi(d.x,0),maxi(d.y,0))
    return Vector3i(a.x,a.y,1 if d.x else 0)

func tree_key(t):
    return str(Vector2i(t.global_position.round()))

func register_chunk(ch):
    # Apply cuts after all seeded decoration so an old tree never shifts loot.
    for t in ch.get_children():
        if not t.has_meta("world_tree") or t.is_queued_for_deletion():
            continue
        var p = t.global_position
        var cleared = cut.has(tree_key(t))
        for i in LAND.size():
            var mid = (Vector2(LAND[i])+Vector2.ONE*WIDTH[i]*0.5)*STEP
            var r = p.distance_to(mid)
            if r < 108.0 + 14.0*sin(p.x*0.08+p.y*0.05):
                cleared = true
        if cleared:
            t.free()
        else:
            t.add_to_group("timber")

func pack():
    var data = {"floors":[],"edges":[],"cuts":cut.keys(),"anchor":[anchor.x,anchor.y]}
    for c in floors:
        data.floors.append([c.x,c.y] if floor_nodes[c].kind=="floor" else [c.x,c.y,"paving"])
    for k in edges:
        var e = edges[k]
        data.edges.append([k.x,k.y,k.z,e.kind,e.tier,e.hp,e.open])
    return data

func restore(data):
    if not data is Dictionary:
        data = {}
    for pair in data.get("floors",[]):
        if pair is Array and pair.size() in [2,3]:
            var c = Vector2i(int(pair[0]),int(pair[1]))
            if not floors.has(c):
                _floor(c,"paving" if pair.size()==3 and pair[2]=="paving" else "floor")
    var a = data.get("anchor",[])
    if a is Array and a.size()==2:
        anchor = Vector2i(int(a[0]),int(a[1]))
    for row in data.get("edges",[]):
        if not row is Array or row.size()!=7 or row[3] not in PARTS or row[3] in FLOORS:
            continue
        var k = Vector3i(int(row[0]),int(row[1]),int(row[2]))
        var tier = clampi(int(row[4]),0,3)
        edges[k] = {"kind":row[3],"tier":tier,"hp":clampf(float(row[5]),0,MAX_HP[tier]),"open":bool(row[6]) and row[3] in ENTRIES}
        _edge(k)
    for key in data.get("cuts",[]):
        cut[str(key)] = true
    recalculate()

func _floor(c,kind="floor"):
    var n = Art.new()
    n.kind = kind
    n.seed_id = hash(c)%997
    n.position = center(c)
    n.z_index = -2
    add_child(n)
    floors[c] = true
    floor_nodes[c] = n

func _edge(k):
    var e = edges[k]
    var n = edge_nodes.get(k)
    if n == null:
        n = Art.new()
        n.position = edge_pos(k)
        n.z_index = 12
        if k.z == 1:
            n.rotation = PI/2
            n.scale.y = -1 if floors.has(Vector2i(k.x,k.y)) else 1
        n.set_meta("structure",k)
        n.set_meta("interaction_footprint",Rect2(-24,-4,48,8))
        n.add_to_group("shelter_defense_points")
        add_child(n)
        edge_nodes[k] = n
        var body = game._add_static_rect(n,Vector2.ZERO,Vector2(48,8))
        body.name = "Solid"
        body.set_meta("structure_body",true)
    n.kind = e.kind
    n.tier = e.tier
    n.hp = e.hp / float(MAX_HP[e.tier])
    n.opened = e.open
    n.get_node("Solid").collision_layer = 0 if e.open or e.hp <= 0 else game.LAYER_WORLD
    var usable = e.kind in ENTRIES or n.hp < 1.0
    if usable and not n.is_in_group("interactable"):
        n.add_to_group("interactable")
        n.set_meta("interaction_type","structure")
    elif not usable and n.is_in_group("interactable"):
        n.remove_from_group("interactable")
    n.queue_redraw()

func recalculate():
    # A door is a roof support even while open. A breach exposes just the
    # connected room. Fences never count as weather protection.
    rooms.clear()
    var unseen = floors.duplicate()
    while not unseen.is_empty():
        var stack = [unseen.keys()[0]]
        unseen.erase(stack[0])
        var group = []
        var enclosed = true
        var has_door = false
        while not stack.is_empty():
            var c = stack.pop_back()
            group.append(c)
            for d in DIR:
                var e = edges.get(border(c,d))
                if e != null and e.hp>0 and e.kind not in OUTDOOR:
                    has_door = has_door or e.kind in DOORS
                    continue
                var next = c+d
                if not floors.has(next):
                    enclosed = false
                elif unseen.erase(next):
                    stack.append(next)
        if enclosed and has_door:
            for c in group:
                rooms[c] = true
    for n in roofs.get_children():
        n.free()
    for c in rooms:
        var roof = Art.new()
        roof.position = center(c)-Vector2(0,15)
        roof.seed_id = 1 if not rooms.has(c+Vector2i.DOWN) else 0
        roof.kind = "roof"
        roofs.add_child(roof)
    if floors.is_empty():
        game.expedition_journal.home = {}
        game.home_navigation_active = false
        return
    if not floors.has(anchor):
        anchor = floors.keys()[0]
    var bounds = Rect2(center(anchor),Vector2.ZERO)
    for c in floors:
        bounds = bounds.expand(center(c))
    bounds = bounds.grow(24)
    var p = center(anchor)
    var coord = game._world_to_chunk(p)
    game.expedition_journal.home = {"name":"Свой дом","key":"camp:%s:%s" % [anchor.x,anchor.y],"chunk":[coord.x,coord.y],"position":[p.x,p.y],"bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y]}

func report():
    var rows = []
    for k in edges:
        var e = edges[k]
        var maximum = MAX_HP[e.tier]
        var side = game._home_defense_side(edge_pos(k),game._home_supply_bounds())
        rows.append({"kind":e.kind,"key":str(k),"name":TITLE[e.kind]+" • "+side+" • "+LEVEL[e.tier],"condition":e.hp,"maximum":maximum,"percent":100.0*e.hp/maximum,"reinforced":e.tier>0,"state":game._home_defense_element_state(e.hp,maximum,e.tier>0)})
    return rows

func _hits(pos,size,mask):
    var query = PhysicsShapeQueryParameters2D.new()
    query.shape = RectangleShape2D.new()
    query.shape.size = size
    query.transform = Transform2D(0,pos)
    query.collision_mask = mask
    return get_world_2d().direct_space_state.intersect_shape(query,24)

func _terrain(p,extent):
    for offset in [Vector2.ZERO,Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)]:
        var point = p+offset*extent
        var ch = game.loaded_chunks.get(game._world_to_chunk(point))
        if ch == null or ch.get_meta("poi_id","") != "":
            return "Особая территория"
        var local = point-ch.global_position
        if game._point_on_road_or_sidewalk(local,ch.get_meta("zone") in ["woodland","rural"]):
            return "Оставьте дорогу свободной"
        if ch.has_meta("pond_rect") and ch.get_meta("pond_rect").has_point(local):
            return "Здесь вода"
        for rec in game.roof_records:
            if rec.rect.grow(4).has_point(point):
                return "Здесь уже стоит здание"
    return ""

func _near_floor(p):
    for c in floors:
        if center(c).distance_to(p) <= 144:
            return true
    return false

func _connected_after(c):
    var left = floors.duplicate()
    left.erase(c)
    if left.is_empty():
        return true
    var stack = [left.keys()[0]]
    left.erase(stack[0])
    while not stack.is_empty():
        var a = stack.pop_back()
        for d in DIR:
            if left.erase(a+d):
                stack.append(a+d)
    return left.is_empty()

func _occupied(k):
    var size = Vector2(38,7) if k.z==0 else Vector2(7,38)
    return not _hits(edge_pos(k),size,game.LAYER_PLAYER|game.LAYER_ENEMY).is_empty()

func _reason(t):
    var p = t.pos
    var k = t.edge
    var c = t.cell
    var kind = t.kind
    if p.distance_to(game.player.global_position)>REACH:
        return "Подойдите ближе"
    if kind == "wood":
        if not is_instance_valid(t.tree):
            return "Укажите на ствол дерева"
        if _axe() and game.stamina<6:
            return "Отдохните перед рубкой"
        var q = PhysicsRayQueryParameters2D.create(game.player.global_position,p,game.LAYER_WORLD)
        var hit = get_world_2d().direct_space_state.intersect_ray(q)
        if not hit.is_empty() and not t.tree.is_ancestor_of(hit.collider):
            return "Путь к дереву перекрыт"
        return ""
    if kind in FURNITURE:
        return game._base_build_block_reason(kind)
    if kind in ACTIONS:
        if t.obj >= 0:
            var obj = game.base_object_nodes.get(t.obj)
            if not is_instance_valid(obj) or not game._interactable_reachable(obj):
                return "Путь к предмету перекрыт"
            return "" if kind=="remove" else "Выберите стену или ограду"
        if not edges.has(k):
            if kind!="remove" or not floors.has(c):
                return "Укажите на секцию"
            if cell(game.player.global_position)==c:
                return "Сойдите с настила"
            if game.expedition_active:
                return "Сначала завершите вылазку"
            for d in DIR:
                if edges.has(border(c,d)):
                    return "Сперва разберите секции по краям"
            for rec in game.base_objects:
                if cell(Vector2(rec.x,rec.y))==c:
                    return "Уберите обстановку"
            if floors.size()==1 and not edges.is_empty():
                return "Сперва разберите ограду"
            if not _connected_after(c):
                return "Разделит основание"
            return ""
        var e = edges[k]
        if kind=="remove":
            return ""
        if kind=="repair" and e.hp>=MAX_HP[e.tier]:
            return "Повреждений нет"
        if kind=="upgrade" and e.hp<MAX_HP[e.tier]:
            return "Сначала отремонтируйте"
        if kind=="upgrade" and e.tier==3:
            return "Максимальное усиление"
        if e.hp<=0 and _occupied(k):
            return "Проём занят"
        if game._shelter_intruders_block_repair(edge_nodes[k]):
            return "Заражённые внутри"
        return ""
    if kind in FLOORS:
        if floors.is_empty() and game.expedition_active:
            return "Завершите вылазку"
        if floors.has(c):
            return "Здесь уже есть настил"
        for rec in game.base_objects:
            if rec.kind in Farm.BEDS and cell(Vector2(rec.x,rec.y))==c:
                return "Сначала уберите посадки"
        var adjacent = floors.is_empty()
        for d in DIR:
            adjacent = adjacent or floors.has(c+d)
        if not adjacent:
            return "Продолжите настил от края базы"
        if floors.size()>=256:
            return "Предел участка • 256 секций"
        var terrain = _terrain(p,Vector2(23,23))
        if terrain!="":
            return terrain
        for hit in _hits(p,Vector2(46,46),game.LAYER_WORLD|game.LAYER_WATER):
            if not hit.collider.has_meta("structure_body"):
                return "Расчистите участок"
    else:
        if edges.has(k):
            return "Край уже занят"
        if kind in OUTDOOR:
            if not _near_floor(p):
                return "Ограда только рядом с базой"
        elif not floors.has(sides(k)[0]) and not floors.has(sides(k)[1]):
            return "Нужен край настила"
        var size = Vector2(38,7) if k.z==0 else Vector2(7,38)
        var terrain = _terrain(p,size/2)
        if terrain!="":
            return terrain
        if not _hits(p,size,15).is_empty():
            return "Проём занят"
        for rec in game.base_objects:
            if Rect2(p-size/2,size).grow(13).has_point(Vector2(rec.x,rec.y)):
                return "Мешает обстановка"
    for n in get_tree().get_nodes_in_group("interactable"):
        if n.has_meta("structure") or n.has_meta("base_id") or n.is_in_group("world_items"):
            continue
        if p.distance_squared_to(n.global_position)<28*28:
            return "Оставьте доступ к объекту"
    return ""

func inspect(pointer,kind):
    var c = cell(pointer)
    var delta = pointer-center(c)
    var vertical = (abs(delta.x)>abs(delta.y)) if axis < 0 or kind in ACTIONS else axis==1
    var d = (Vector2i.RIGHT if delta.x>0 else Vector2i.LEFT) if vertical else (Vector2i.DOWN if delta.y>0 else Vector2i.UP)
    var k = border(c,d)
    var t = {"pos":center(c),"cell":c,"edge":k,"kind":kind,"obj":-1,"tree":null,"price":PRICE.get(kind,{}),"label":TITLE.get(kind,"")}
    if kind in FURNITURE:
        t.pos = pointer.snapped(Vector2(8,8))
        t.label = game.BASE_BUILD_SHORT[kind]
        t.price = game._base_build_costs(kind)
        game.placement_position = t.pos
    elif kind=="wood":
        var best = 30.0
        t.pos = pointer
        for tree in get_tree().get_nodes_in_group("timber"):
            var dist = tree.global_position.distance_to(pointer+Vector2(0,12))
            if dist<best and not tree.is_queued_for_deletion():
                best = dist
                t.tree = tree
                t.pos = tree.global_position
        t.label = "Топор • 6 дров" if _axe() else "Собрать ветки • +1"
    elif kind not in FLOORS:
        if kind=="remove":
            for rec in game.base_objects:
                var pos = Vector2(rec.x,rec.y)
                if pointer.distance_to(pos)<14:
                    t.obj = int(rec.id)
                    t.pos = pos
                    t.label = "Разобрать • "+game._base_object_name(rec.kind)
                    break
        if t.obj<0:
            if kind in ACTIONS and max(abs(delta.x),abs(delta.y))<12:
                t.edge = Vector3i(c.x,c.y,2)
            else:
                t.pos = edge_pos(k)
            if kind in ACTIONS and edges.has(t.edge):
                var e = edges[t.edge]
                t.label = "%s • %s %d/%d" % [TITLE[e.kind],LEVEL[e.tier],e.hp,MAX_HP[e.tier]]
                if kind=="upgrade" and e.tier<3:
                    t.price = UPGRADE[e.tier]
                    t.label += " → "+LEVEL[e.tier+1]
                if kind=="repair":
                    t.price = {"firewood":1} if e.tier<2 else {"scrap":1}
            elif kind in ACTIONS:
                t.pos = center(c)
                t.label = "Разобрать настил" if kind=="remove" else TITLE[kind]
    t.reason = _reason(t)
    t.missing = false
    for id in t.price:
        if game._inventory_count(id)<t.price[id]:
            t.missing = true
    if t.reason.begins_with("Не хватает материалов"):
        t.reason = ""
    if kind=="wood" and t.tree!=null and not _axe() and cut.has("twigs"+tree_key(t.tree)):
        t.reason = "Ветки собраны • нужен топор"
    return t

func _axe():
    return game.equipped_melee_id=="fire_axe" or game._inventory_count("fire_axe")>0

func _give(id,count):
    var left = game._grid_add(game.inventory_entries,id,count,game.INV_W,game.INV_H)
    if left>0:
        game._leave_item_at(id,left,game.player.global_position)
        _notice("Рюкзак полон • остаток под ногами")

func _notice(message):
    flash = message
    flash_time = 1.7

func place(pointer,kind):
    if not game.base_build_open or game._high_risk_floor_active() or game.player_death_time>0:
        return false
    var t = inspect(pointer,kind)
    if t.reason!="" or t.missing:
        _notice(t.reason if t.reason!="" else "Не хватает материалов")
        return false
    if kind in FURNITURE:
        var built = game._build_base_object(kind)
        if built:
            _notice("Готово • "+game._base_object_name(kind))
        return built
    if t.obj>=0:
        var ok = game._dismantle_nearest_base_object(t.obj)
        _notice(detail.text)
        return ok
    var bag = game.inventory_entries.duplicate(true)
    for id in t.price:
        if not game._consume_from_entries(bag,id,t.price[id]):
            return false
    game.inventory_entries = bag
    var k = t.edge
    var c = t.cell
    var was_roofed = rooms.size()
    if kind=="wood":
        if _axe():
            game.stamina = maxf(0,game.stamina-6)
            cut[tree_key(t.tree)] = true
            t.tree.queue_free()
            _give("firewood",6)
        else:
            cut["twigs"+tree_key(t.tree)] = true
            _give("firewood",1)
    elif kind in FLOORS:
        if floors.is_empty():
            anchor = c
            _notice("Дом отмечен на карте • замкните стены с дверью")
        _floor(c,kind)
    elif kind in PARTS:
        var level = START_LEVEL.get(kind,0)
        edges[k] = {"kind":kind,"tier":level,"hp":float(MAX_HP[level]),"open":false}
        _edge(k)
    elif kind=="remove":
        if edges.has(k):
            if edges[k].hp>0:
                _give({"masonry":"brick","steel_door":"scrap","grille":"scrap"}.get(edges[k].kind,"firewood"),1)
            edge_nodes[k].free()
            edge_nodes.erase(k)
            edges.erase(k)
        else:
            var material = "brick" if floor_nodes[c].kind=="paving" else "firewood"
            floor_nodes[c].free()
            floor_nodes.erase(c)
            floors.erase(c)
            _give(material,1)
    else:
        var e = edges[k]
        if kind=="upgrade":
            e.tier += 1
        e.hp = float(MAX_HP[e.tier])
        _edge(k)
    if kind!="wood":
        recalculate()
        if rooms.size()>was_roofed:
            _notice("Крыша готова • теперь можно обустроить комнату")
    game._emit_ai_sound(t.pos,165.0,"workbench",1.0)
    game._play_world_sfx("workbench",-12.0,0.04)
    return true

func prompt(n):
    if n.hp<=0:
        return "ПРОЛОМ • РЕМОНТ В СТРОИТЕЛЬСТВЕ"
    if n.kind in ENTRIES:
        return ("ЗАКРЫТЬ" if n.opened else "ОТКРЫТЬ")+" • "+TITLE[n.kind].to_upper()
    return "%s • %d%% • РЕМОНТ" % [TITLE[n.kind].to_upper(),n.hp*100]

func use(n):
    var k = n.get_meta("structure")
    var e = edges[k]
    if e.hp<=0 or e.kind not in ENTRIES:
        game._open_base_build()
        select("repair")
        return
    if e.open and _occupied(k):
        game._set_survival_feedback("Проём занят",1.5)
        return
    e.open = not e.open
    _edge(k)
    game._emit_ai_sound(n.position,68.0,"door",0.9)
    game._play_world_sfx("door_open" if e.open else "door_close",-12.0,0.03)

func strike(n,enemy):
    var k = n.get_meta("structure")
    var e = edges[k]
    if e.open or e.hp<=0:
        return false
    e.hp = maxf(0,e.hp-game.DOOR_HIT_DAMAGE)
    _edge(k)
    n.set_meta("breach_last_hit_ms",Time.get_ticks_msec())
    n.set_meta("breach_attack_dir",(enemy.global_position-n.position).normalized())
    game._register_shelter_assault_hit(n,enemy)
    game._play_distance_sfx("melee_hit",n.position,-11.0,360.0,0.08)
    if e.kind=="signal" and Time.get_ticks_msec() >= n.get_meta("next_ring",0):
        n.set_meta("next_ring",Time.get_ticks_msec()+5000)
        game._emit_ai_sound(n.position,320.0,"workbench",1.0)
        if n.position.distance_to(game.player.global_position)<600:
            game._play_ui_sfx("confirm")
            game._set_survival_feedback("ТРЕВОГА • "+game._home_defense_side(n.position,game._home_supply_bounds()).to_upper(),2.5)
    if e.hp==0:
        recalculate()
        if n.position.distance_to(game.player.global_position)<600:
            game._set_survival_feedback("ПРОЛОМ • "+TITLE[e.kind].to_upper(),2.0)
    return true

func _make_ui():
    var layer = CanvasLayer.new()
    layer.layer = 27
    layer.name = "BuildPalette"
    add_child(layer)
    panel = Panel.new()
    panel.position = Vector2(8,266)
    panel.size = Vector2(624,88)
    layer.add_child(panel)
    var style = StyleBoxFlat.new()
    style.bg_color = Color("101513f7")
    style.border_color = Color("88704b")
    style.set_border_width_all(1)
    panel.add_theme_stylebox_override("panel",style)
    for i in TABS.size():
        var b = game._make_button(panel,Vector2(7+i*50,5),Vector2(49,19),["КАРКАС","МЕБЕЛЬ","ТЕХНИКА","РАБОТЫ","ДВОР","ФЕРМА"][i],_tab.bind(i))
        b.focus_mode = Control.FOCUS_NONE
        tab_buttons.append(b)
    var x = game._make_button(panel,Vector2(591,5),Vector2(26,19),"×",game._close_base_build)
    x.focus_mode = Control.FOCUS_NONE
    line = game._hud_make_label(panel,Vector2(311,9),Vector2(276,12),"",7,Color("d9d3bb"))
    detail = game._hud_make_label(panel,Vector2(10,62),Vector2(603,18),"",8,Color("dcc493"))
    for i in 6:
        var b = game._make_button(panel,Vector2(7+102*i,30),Vector2(99,24),"",_clicked.bind(i))
        b.focus_mode = Control.FOCUS_NONE
        buttons.append(b)
    panel.hide()
    game.base_build_panel = panel
    game.base_build_status = detail

func _clicked(i):
    select(buttons[i].get_meta("kind"))

func _tab(i):
    select(TABS[i][0])

func select(kind):
    selected = kind
    for child in prop_preview.get_children():
        child.free()
    if kind in Farm.TYPES or kind=="generator":
        var art = Farm.new()
        art.kind = kind
        prop_preview.add_child(art)
    elif kind in FURNITURE:
        var texture = {"table":"dining_table","stash":"crate","lamp":"base_lamp","cot":"old_mattress"}.get(kind,kind)
        game._world_prop_sprite(texture,prop_preview,Vector2(0,-3),0,0.7)
    flash_time = 0
    axis = -1
    constructing = false
    var tab = 0
    for i in TABS.size():
        if kind in TABS[i]:
            tab = i
            break
    var list = TABS[tab]
    for i in TABS.size():
        tab_buttons[i].modulate = Color("ffce79") if tab==i else Color("abaeaa")
    for i in buttons.size():
        var b = buttons[i]
        b.visible = i<list.size()
        if b.visible:
            var id = list[i]
            b.text = TITLE.get(id,game.BASE_BUILD_SHORT.get(id,"")).to_upper()
            b.set_meta("kind",id)
            b.modulate = Color("ffd481") if id==kind else Color("c4cbc6")
    line.text = "ЛКМ • поставить   R • поворот   Shift • ряд   ПКМ • выход"
    if kind in FLOORS:
        line.text = "ЛКМ • поставить    Shift • ряд    ПКМ • выход"
    if kind in FURNITURE and kind!="barricade":
        line.text = "ЛКМ • поставить    ПКМ • выход"
    if kind in ACTIONS:
        line.text = "ЛКМ • применить к секции или предмету    ПКМ • выход"
    if kind=="wood":
        line.text = "Ствол • собрать ветки или срубить дерево топором"
    if kind=="remove":
        line.text = "Край • стена    Центр • настил    Предмет • разобрать"

func toggle(on):
    active = on
    panel.visible = on
    overlay.visible = on
    constructing = false
    game.placement_position = null
    if on:
        old_zoom = game.camera.zoom
        game.camera.zoom = Vector2.ONE
        select("floor")
    else:
        game.camera.zoom = old_zoom
        target = {}

func handle(event):
    if event is InputEventKey and event.pressed and not event.echo:
        if game._is_escape(event) or game.InputBindings.pressed(event,"base_build") or game.InputBindings.pressed(event,"inventory"):
            game._close_base_build()
        elif game.InputBindings.pressed(event,"dismantle"):
            select("remove")
        elif event.physical_keycode==KEY_R or event.keycode==KEY_R:
            axis = 1-int(target.get("edge",Vector3i.ZERO).z==1) if axis<0 else 1-axis
    if event is InputEventMouseButton:
        if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
            game._close_base_build()
        elif event.button_index==MOUSE_BUTTON_LEFT:
            constructing = event.pressed and event.shift_pressed and selected in PARTS
            if event.pressed and not panel.get_global_rect().has_point(event.position):
                var pointer = get_canvas_transform().affine_inverse()*event.position
                last_drag = inspect(pointer,selected).pos
                place(pointer,selected)

func _process(delta):
    if game.player==null:
        return
    var under = rooms.has(cell(game.player.global_position))
    roofs.visible = not active and not under
    if roofs.visible:
        var nearby = false
        var here = cell(game.player.global_position)
        for d in DIR:
            if rooms.has(here+d):
                nearby = true
                break
        roofs.modulate.a = move_toward(roofs.modulate.a,0.24 if nearby else 1.0,delta*6)
    if not active:
        return
    if game.player_death_time>0:
        game._close_base_build()
        return
    flash_time -= delta
    var mouse = get_viewport().get_mouse_position()
    if panel.get_global_rect().has_point(mouse):
        target = {}
        var hover = selected
        for button in buttons:
            if button.visible and button.get_global_rect().has_point(mouse):
                hover = button.get_meta("kind")
                break
        var hint = TITLE.get(hover,game.BASE_BUILD_SHORT.get(hover,""))
        if hover in Farm.TYPES:
            hint += " • "+Farm.HINT[hover]
        elif hover in EXTRA:
            hint += " • "+DESCRIPTION[hover]
            if hover in ["signal","grille","steel_door"]:
                hint += " • Крафт → Стройка"
        elif hover=="floor":
            hint += " • первая секция задаёт точку дома"
        game._hud_set_fitted_text(detail,hint,8,6)
        overlay.queue_redraw()
        return
    var pointer = get_global_mouse_position()
    target = inspect(pointer,selected)
    if constructing and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.is_key_pressed(KEY_SHIFT):
        if target.pos!=last_drag and not target.missing and target.reason=="":
            last_drag = target.pos
            place(pointer,selected)
    else:
        constructing = false
    var parts = [target.label]
    for id in target.price:
        parts.append("%s %d/%d" % [game.item_defs[id].name,game._inventory_count(id),target.price[id]])
    if flash_time>0:
        parts.append(flash)
    elif target.reason!="":
        parts.append(target.reason)
    elif target.missing:
        parts.append("Крафт → Стройка" if selected in ["grille","signal","steel_door"] else "Не хватает материалов")
    elif selected in Farm.TYPES:
        parts.append(Farm.HINT[selected])
    elif selected in EXTRA:
        parts.append(DESCRIPTION[selected])
    elif selected=="generator":
        parts.append("Печь, теплица, фонарь • шум привлекает заражённых")
    elif selected=="floor":
        parts.append("Замкните стены с дверью для крыши")
    game._hud_set_fitted_text(detail,"   •   ".join(parts),8,6)
    overlay.queue_redraw()

func _preview():
    ghost.hide()
    prop_preview.hide()
    if target.is_empty():
        return
    var c = cell(game.player.global_position)
    for y in range(-3,4):
        for x in range(-3,4):
            var p = center(c+Vector2i(x,y))
            if p.distance_to(game.player.global_position)<REACH+24:
                overlay.draw_rect(Rect2(p-Vector2(24,24),Vector2(48,48)),Color(0.90,0.87,0.74,0.19),false,1)
    var tone = Color("df7560") if target.reason!="" else (Color("ffc65c") if target.missing else Color("8fd19b"))
    var size = Vector2(46,46)
    if selected in FURNITURE or selected=="wood" or target.obj>=0:
        size = Vector2(28,24)
    elif selected not in FLOORS and (selected in PARTS or edges.has(target.edge)):
        size = Vector2(48,9) if target.edge.z==0 else Vector2(9,48)
    if selected in PARTS:
        ghost.position = target.pos
        ghost.kind = selected
        ghost.tier = START_LEVEL.get(selected,0)
        ghost.rotation = PI/2 if selected not in FLOORS and target.edge.z==1 else 0.0
        ghost.modulate = Color(tone,0.76)
        ghost.queue_redraw()
        ghost.show()
    elif selected in FURNITURE:
        prop_preview.position = target.pos
        prop_preview.rotation = PI/2 if selected=="barricade" and axis==1 else 0.0
        prop_preview.modulate = Color(tone,0.72)
        prop_preview.show()
    var box = Rect2(target.pos-size/2,size)
    overlay.draw_rect(box,Color(tone,0.38))
    overlay.draw_rect(box,tone,false,1.5)
