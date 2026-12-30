extends Node2D
# Records live in base_objects. All timers use game minutes, including rest.
const TYPES = ["garden","greenhouse","tank","smoker","oven"]
const BEDS = ["garden","greenhouse"]
const COST = {
    "garden":{"firewood":2,"nails":1},
    "greenhouse":{"firewood":4,"wire":2,"tape":2},
    "tank":{"scrap":5,"tape":2,"wire":1},
    "smoker":{"scrap":3,"bars":1,"firewood":2},
    "oven":{"brick":6,"hinges":1,"scrap":2}}
const HINT = {
    "garden":"Семена из трав • полив при посеве • 12 ч",
    "greenhouse":"Урожай за 8 ч • рядом с генератором вдвое быстрее",
    "tank":"Собирает дождь • снабжает грядки в радиусе 3 клеток",
    "smoker":"2 овоща и дрова → копчёные овощи • 2 ч",
    "oven":"Овощи, крупа и вода → рагу • дрова или генератор • 1 ч"}
const DURATION = {"garden":720.0,"greenhouse":480.0,"smoker":120.0,"oven":60.0}
const MEALS = {"smoker":{"vegetables":2,"firewood":1},"oven":{"vegetables":1,"grain":1,"water":1}}
const YIELD = {"garden":{"vegetables":2,"seeds":1},"greenhouse":{"vegetables":3,"seeds":1},
    "oven":{"stew":1},"smoker":{"smoked":1}}
const FOOD = {"vegetables":[14,4],"stew":[60,10],"smoked":[40,-2]}
const CAPACITY = 24.0
const RANGE_SQ = 144*144
var kind = ""
var stage = 0

static func nearby(g,r,type,minimum):
    var field = "fuel" if type=="generator" else "stored_water"
    var best = null
    for other in g.base_objects:
        if other.kind!=type or (type=="generator" and not other.on):
            continue
        if Vector2(r.x,r.y).distance_squared_to(Vector2(other.x,other.y))>RANGE_SQ:
            continue
        if other[field]>=minimum and (best==null or other[field]>best[field]):
            best = other
    return best

static func prompt(g,r):
    var name_tag = g.BASE_BUILD_SHORT[r.kind]
    if r.kind=="tank":
        return "БАК • %d/24 • НАБРАТЬ" % int(r.stored_water)
    if r.has("minutes"):
        if r.minutes<=0:
            return name_tag+" • ЗАБРАТЬ"
        var fast = r.kind=="greenhouse" and nearby(g,r,"generator",0.001)!=null
        return "%s • %d%% %s" % [name_tag,int(100*(1.0-r.minutes/DURATION[r.kind])),"×2" if fast else ""]
    if r.kind in BEDS:
        return name_tag+" • ПОСЕЯТЬ"
    if r.kind=="oven":
        return "РАГУ • "+("ТОК" if nearby(g,r,"generator",10)!=null else "ДРОВА")
    return "КОПТИТЬ ОВОЩИ"

static func update_art(g,r):
    var node = g.base_object_nodes.get(r.id)
    if not is_instance_valid(node):
        return
    var art = node.get_node("FarmArt")
    var next = 0
    if r.kind=="tank":
        next = int(r.stored_water)
    elif r.has("minutes"):
        next = 3 if r.minutes<=0 else (2 if r.minutes<DURATION[r.kind]*0.5 else 1)
    if next!=art.stage:
        art.stage=next
        art.queue_redraw()

static func advance(g,dt):
    # Evaluate powered time before generators burn fuel, regardless of build order.
    for r in g.base_objects:
        if r.kind=="tank":
            var rate = g._rain_collector_fill_rate(g.weather_state,g._position_is_sheltered(Vector2(r.x,r.y)))
            r.stored_water = minf(CAPACITY,r.stored_water+rate*dt*2)
            update_art(g,r)
        elif r.kind in DURATION and r.get("minutes",0)>0:
            var powered = nearby(g,r,"generator",0.001) if r.kind=="greenhouse" else null
            var bonus = minf(dt,powered.fuel) if powered!=null else 0.0
            r.minutes = maxf(0,r.minutes-(dt+bonus)*g.day_speed)
            update_art(g,r)

static func use(g,node):
    var r = g._base_record(node.get_meta("base_id"))
    if r.kind=="tank":
        g._collect_rainwater(node)
        update_art(g,r)
        return
    var bag = g.inventory_entries.duplicate(true)
    if r.has("minutes"):
        if r.minutes>0:
            g._set_survival_feedback(prompt(g,r))
            return
        for id in YIELD[r.kind]:
            if g._grid_add(bag,id,YIELD[r.kind][id],g.INV_W,g.INV_H)>0:
                g._set_survival_feedback("Освободите место • всё останется здесь")
                return
        r.erase("minutes")
        g._set_survival_feedback("Урожай и семена собраны" if r.kind in BEDS else "Блюдо в рюкзаке")
    else:
        var tank = null
        var power = null
        var price = {}
        if r.kind in BEDS:
            if g._inventory_count("seeds")==0:
                g._set_survival_feedback("Семена из трав • Крафт → Хозяйство",3)
                return
            price.seeds=1
            tank=nearby(g,r,"tank",1)
            if tank==null:
                if g._inventory_count("dirty_water")>0:
                    price.dirty_water=1
                elif g._inventory_count("water")>0:
                    price.water=1
                else:
                    g._set_survival_feedback("Для полива нужна вода в рюкзаке или баке")
                    return
        else:
            price=MEALS[r.kind].duplicate()
            if r.kind=="oven":
                power=nearby(g,r,"generator",10)
                if power==null:
                    price.firewood=1
        for id in price:
            if not g._consume_from_entries(bag,id,price[id]):
                g._set_survival_feedback("Нужно • %s ×%d" % [g.item_defs[id].name,price[id]])
                return
        if tank!=null:
            tank.stored_water-=1
            update_art(g,tank)
        if power!=null:
            power.fuel-=10
            if power.fuel<=0:
                power.on=false
            g._refresh_base_object_node(power.id)
        r.minutes=DURATION[r.kind]
        if r.kind in BEDS:
            var source = "бака" if tank!=null else "рюкзака"
            g._set_survival_feedback("Посеяно • полив из "+source)
        else:
            g._set_survival_feedback("Готовится • %d ч • %s" % [int(r.minutes/60),"генератор" if power!=null else "дрова"])
    g.inventory_entries=bag
    g._refresh_inventory_ui()
    g._play_ui_sfx("confirm")
    update_art(g,r)

func block(x,y,w,h,tint):
    draw_rect(Rect2(x,y,w,h),Color(tint))

func _draw():
    block(-13,-6,28,17,"181a1788")
    if kind=="generator":
        block(-14,-12,28,21,"222e2e")
        block(-12,-10,24,16,"596161")
        block(-11,-9,22,6,"ce8235")
        block(-10,-9,20,1,"f4c778")
        block(-7,-14,8,2,"343432")
        block(-10,-2,13,8,"283130")
        for x in [-9,-6,-3,0]:
            block(x,-1,1,6,"86897c")
        block(5,0,5,4,"302e2a")
        for x in [-13,10]:
            block(x,-11,2,20,"989888")
            block(x-1,8,4,2,"22241f")
    elif kind in BEDS:
        block(-14,-10,28,20,"463425")
        for y in [-9,0]:
            block(-13,y,26,8,"75513a")
            block(-12,y+2,24,3,"503327")
            for x in [-10,-3,5]:
                if stage>0:
                    block(x,y,5,3,"547539")
                    block(x+2,y-stage,3,3,"90b854")
                if stage==3:
                    block(x+1,y+1,3,3,"f28a36")
        for y in [-11,8]:
            block(-14,y,28,2,"be935e")
        if kind=="greenhouse":
            block(-14,-15,28,22,"99e0e43d")
            for x in [-14,-1,12]:
                block(x,-15,2,23,"95b8b2")
            for y in [-16,-9,6]:
                block(-14,y,28,1,"d9ecda")
            block(-11,-13,7,2,"def5ea")
    elif kind=="tank":
        block(-11,-16,22,25,"293f49")
        block(-9,-16,16,24,"477789")
        for y in [-16,-10,3]:
            block(-12,y,24,2,"97a69f")
        block(-6,-19,12,3,"353d40")
        block(4,-12,4,16,"25343a")
        var level=int(stage*14/24)
        block(5,3-level,2,level,"79ebff")
        block(-3,4,5,4,"d9aa57")
    else:
        block(5,-23,6,12,"363a38")
        block(4,-23,8,2,"78817e")
        block(-12,-14,24,23,"312d27")
        for y in range(-13,8,5):
            block(-11,y,22,4,"a25940" if kind=="oven" else "687578")
        block(-8,-9,16,13,"242722")
        for x in [-6,-2,2]:
            block(x,-6,2,7,"ff9c43" if stage in [1,2] else "444842")
        block(-6,3,12,1,"bea378")
    if kind in DURATION and stage==3:
        block(-4,-23,8,8,"212f21")
        draw_polyline(PackedVector2Array([Vector2(-3,-19),Vector2(-1,-17),Vector2(3,-21)]),Color("b8f789"),1.5)
