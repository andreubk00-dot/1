extends Node2D
# All parts use the same local origin as their collider. Only redraw when
# changing the structure, not on every frame of the day/night cycle.
var kind = ""
var tier = 0
var hp = 1.0
var opened = false
var seed_id = 0

func box(x,y,w,h,ink):
    draw_rect(Rect2(x,y,w,h),Color(ink))

func _draw():
    if kind == "paving":
        box(-24,-24,48,48,"514944")
        for row in 6:
            for col in 4:
                var x = col*16-(row%2)*8
                var w = mini(x+15,48)-maxi(0,x)
                if w>0:
                    var y = row*8-24
                    box(maxi(0,x)-24,y,w,7,["a46349","915941","865946"][abs(seed_id+row+col)%3])
                    box(maxi(0,x)-24,y,w,1,"bc8064")
        return
    if kind == "floor":
        box(-24,-24,48,48,"392f27")
        for i in 6:
            var y = -24 + 8*i
            var k = abs(seed_id*31+i*17)
            box(-24,y,48,7,["88694b","745940","806449","85684d"][k%4])
            box(-23,y,46,1,"997e5e")
            box(-17+k%14,y+3,8+k%10,1,"684f3a")
            for x in [-22,21]:
                box(x,y+3,1,1,"403a34")
        return
    if kind == "roof":
        box(-24,-24,48,48,"323939")
        for i in 6:
            var y = -24+i*8
            box(-24,y,48,7,"525e60" if i%2 else "596567")
            box(-24,y,48,1,"778080")
            for j in 3:
                box(-22+j*16+i%2*8,y,1,7,"404949")
                box(-20+j*16+i%2*8,y+5,1,1,"89948d")
        if seed_id==1:
            box(-24,20,48,4,"242c2b")
            box(-24,20,48,1,"849290")
        return
    if hp <= 0:
        for i in 6:
            box(i*8-23,-3+i%3,6,3+i%4,"644b38")
        return
    var fence = kind in ["fence","gate","signal"]
    var height = 10 if fence else 16
    var dark = ["493325","44352a","293739","4d342c"][tier]
    var face = ["926844","95724c","657678","975b46"][tier]
    var trim = ["be9462","d1b188","a1aba4","c18b6e"][tier]
    var entry = kind in ["door","gate","steel_door"]
    if not opened:
        box(-24,-height,48,height+4,dark)
        for i in 8:
            var x = i*6-24
            box(x,-height+1,5,height+1,face)
            box(x+1,-height+2,1,5+i%3,trim)
        if tier == 3:
            for y in range(-height,2,5):
                box(-24,y,48,4,face)
                for i in 4:
                    box(-24+i*12+abs(y%2)*6,y,1,4,dark)
        box(-24,-height,48,2,trim)
        box(-24,-height+2,48,1,dark)
        box(-24,0,48,3,dark)
        if tier >= 1 or fence:
            box(-24,-6,48,3,dark)
            for x in [-20,-8,8,20]:
                box(x,-5,2,1,trim)
        if kind=="palisade":
            for x in range(-24,24,6):
                box(x+1,-19,3,3,trim)
                box(x+2,-21,1,2,trim)
        if kind=="signal":
            box(-22,-13,44,1,"c9c6af")
            for x in [-14,-3,8]:
                box(x+2,-12,1,5,"ece0ba")
                box(x,-8,5,7,"bd6535")
                box(x,-8,5,2,"ffdc79")
                box(x+1,-1,3,2,"342a26")
        if kind in ["window","grille"]:
            box(-15,-14,30,13,"302e29")
            box(-13,-12,26,9,"54717b")
            box(-12,-11,23,2,"95b7b7")
            box(-1,-13,2,11,"302e29")
            box(-16,-2,32,2,"dec89b")
            if kind=="grille":
                for x in range(-12,13,6):
                    box(x,-13,2,12,"252f32")
                    box(x,-13,1,11,"acbcbc")
        if kind=="steel_door":
            box(-18,-13,36,13,"45585d")
            for x in [-16,13]:
                for y in [-12,-4]:
                    box(x,y,3,2,"b9c9bf")
            box(-7,-12,14,4,"21292e")
            box(-7,-12,14,1,"b0bcb2")
            box(9,-7,4,3,"ffca63")
        elif entry:
            draw_line(Vector2(-17,0),Vector2(17,2-height),Color(dark),3)
            box(12,-7,4,3,"ffca63")
    for x in [-24,19]:
        box(x,-height-2,5,height+6,dark)
        box(x+1,-height-1,3,4,trim)
    if hp < 0.99:
        draw_polyline(PackedVector2Array([Vector2(-6,-height),Vector2(-10,-8),Vector2(-5,-6),Vector2(-9,2)]),Color("231c19"),2)
        box(-18,5,36,2,"281a17")
        box(-18,5,int(36*hp),2,"ee9649" if hp > 0.35 else "e05239")
