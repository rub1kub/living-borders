"""Miniatures for the nine cards of the straits. Draw at one game pixel per unit."""
from pathlib import Path
from random import Random
from math import sin, cos, pi
from PIL import Image, ImageDraw

DEST = Path(__file__).resolve().parents[1] / "prototype" / "art" / "cards"
W, H = 120, 58
night = "10222d"
deep = "0b1921"
snow = "e8ffec"
light = "fff3b3"
flame = "ffc660"
brass = "df923d"
wood = "6b3929"
earth = "392a2a"
ink = "171e24"


def rgb(c):
    return tuple(bytes.fromhex(c)) if isinstance(c, str) else c


def lerp(a, b, t):
    return tuple(round(x + (y-x)*min(1, max(0, t))) for x, y in zip(rgb(a), rgb(b)))


def pt(x, y, c):
    d.point((round(x),round(y)), rgb(c))


def box(x, y, x2, y2, c):
    d.rectangle((round(x),round(y),round(x2),round(y2)),rgb(c))


def line(c,*p,w=1):
    d.line([round(a) for a in p],rgb(c),w)


def poly(c,*p):
    d.polygon([round(a) for a in p],rgb(c))


def oval(x, y, rx, ry, c, edge=None):
    d.ellipse((round(x-rx),round(y-ry),round(x+rx),round(y+ry)),rgb(c) if c else None,rgb(edge) if edge else None)


def grad(a,b,y0,y1,levels=10):
    for y in range(y0, y1+1):
        t = (y-y0)*levels/(y1-y0)
        box(0, y, W, y, lerp(a,b,int(t)/levels))
        for x in range((y%2)*2,W,4):
            if t%1 >= rng.random():
                pt(x,y,lerp(a,b,(int(t)+1)/levels))


def shine(x,y,c=snow):
    line(c, x-1,y,x+1,y)
    line(c,x,y-2,x,y+2)


def birds(x,y,c,side=1):
    for dx,dy,k in [(0,0,3),(8,-3,2),(16,1,1),(5,5,1)]:
        xx=x+dx*side
        line(c,xx-k,y+dy-k+1,xx,y+dy,xx+k,y+dy-k+1)
        if k>1: pt(xx,y+dy+1,c)


def sky(a,b,h,x,y,r,disk,cloud,count=11):
    grad(a,b,0,h)
    if r:
        oval(x,y,r+3,r+3,lerp(lerp(a,b,y/h),disk,.19))
        oval(x,y,r+1,r+1,lerp(lerp(a,b,y/h),disk,.38))
        oval(x,y,r,r,disk)
    for _ in range(count):
        cx=ri(-8,128)
        cy=ri(2,h-3)
        ww=ri(6,23)
        c=lerp(lerp(a,b,cy/h),cloud,rng.uniform(.21,.51))
        for k in range(5):
            xx=cx+ri(-ww//2,ww//2)
            yy=cy+(k%3)
            line(c,xx,yy,xx+ri(3,ww),yy)
        line(lerp(c,cloud,.37),cx,cy+3,cx+ww,cy+3)


def ridge(c, y, height, step, snowy=None):
    pts = []
    for x in range(-step,W+step,step):
        pts.append((x,y-ri(0,height)))
    poly(c, -step,H,*[a for p in pts for a in p], W+step,H)
    if snowy:
        for (_,la),(x,top),(_,ra) in zip(pts,pts[1:],pts[2:]):
            if top+4<min(la,ra):
                poly(snowy,x,top,x+step*.6,top+(ra-top)*.6,x+2,top+3,x+2,top+6,x-1,top+3,x-4,top+5)
                line(lerp(c,snowy,.4), x,top+4,x-5,top+9)


def pine(x,y,h,c,tip=None):
    h=int(h)
    w=max(1,round(h*.21))
    line(c,x,y,x,y-h,w=max(1,h//21))
    for j in range(2,h-1):
        width=round((j/h)**.8*w*(.67+(j%5)*.08))
        for sign in (-1,1):
            end=x+sign*(width-ri(0,1))
            line(c,x,y-h+j-1,end,y-h+j+width//4)
            if tip and sign<0 and j%5==2:
                line(tip,x-1,y-h+j-1,end,y-h+j+width//4)


def forest(c,y,h):
    for i in range(0,125,2):
        pine(i,y,ri(3,h),c)
    box(0,y-1,120,H,c)


def water(y,a,b,glint=None,x=60):
    grad(a,b,y,H)
    for _ in range((58-y)*5):
        xx,yy=ri(0,W),ri(y,H)
        cc=lerp(a,b,(yy-y)/(H-y))
        c=lerp(cc,deep if ri(0,1) else snow,rng.uniform(.04,.19))
        if glint and abs(xx-x)<ri(0,21):
            c=lerp(cc,glint,rng.uniform(.23,.85))
        line(c,xx,yy,xx+ri(1,9),yy)


def rocks(x,y,s,c,top):
    for _ in range(4):
        xx,yy=x+ri(-s,s),y+ri(-2,1)
        w=max(2,ri(s//3,s))
        h=ri(2,w+1)
        poly(c,xx-w,yy,xx-w//2,yy-h,xx+1,yy-h,xx+w,yy)
        line(top,xx-w,yy,xx-w//2,yy-h,xx+1,yy-h)


def wagon(x,y,ice=False):
    # The two-wheeled post coach, facing right.
    def l(c,*pts,w=1):
        line(c,*[p+(x if not i%2 else y) for i,p in enumerate(pts)],w=w)
    def p(c,*pts):
        poly(c,*[q+(x if not i%2 else y) for i,q in enumerate(pts)])
    oval(x+3,y+1,20,1,"447181" if ice else "67442b")
    edge="b6e2d4" if ice else "ffc673"
    # legs, body, mane
    l(ink, 10,-6,8,-3,6,0,5,0)
    l(ink, 12,-5,13,-3,12,0,11,0)
    l(ink, 16,-6,17,-3,17,0,16,0)
    l(ink, 17,-5,20,-3,21,-1,20,-1)
    p(ink,8,-7,11,-9,15,-9,18,-13,20,-13,20,-12,23,-10,23,-9,20,-9,19,-6,17,-4,12,-4,10,-5)
    l(ink,18,-12,18,-14)
    l(ink,9,-8,7,-7,4,-3,w=2)
    l(wood,10,-7,16,-7,18,-10,w=2)
    l(edge,10,-9,15,-9,17,-12)
    l("b27846",18,-11,18,-9,17,-5)
    l(edge,20,-12,21,-11)
    l(ink,-10,-5,14,-5)
    l(ink,20,-9,9,-10,4,-10)
    # cart and wheels
    p(ink,-17,-10,-13,-16,-4,-16,0,-11,2,-11,2,-5,-15,-5)
    p("5d3e35",-15,-11,-13,-14,-5,-14,-3,-11)
    l(edge,-16,-12,-13,-16,-7,-16,-4,-14)
    l("925f40",-13,-15,-10,-15,-8,-11)
    l("ae6335",-15,-10,1,-10)
    l(brass,-13,-8,-2,-8)
    for wx in (-12,-3):
        oval(x+wx,y-3,3,3,None,ink)
        l(ink,wx-2,-5,wx+2,-1)
        l(ink,wx+2,-5,wx-2,-1)
        pt(x+wx,y-3,edge)
    # courier with a red scarf
    oval(x+2,y-16,1,1,earth)
    p(ink,0,-10,1,-15,3,-15,5,-10)
    l("cf4930",3,-14,0,-14,-4,-17,-9,-17)
    l("ffa33e",1,-15,-2,-16,-5,-18)
    l(ink,1,-14,4,-11,6,-11)
    pt(x+3,y-16,light)
    l(ink,-14,-16,-14,-20,-17,-20,-17,-16)
    box(x-18,y-17,x-16,y-14,brass)
    box(x-17,y-16,x-17,y-15,light)


def white_trail():
    sky("163b50","b1d9ce",24,77,12,7,snow,"c2fff0")
    ridge("598c9a",24,12,12,"b7d4cd")
    ridge("24556a",25,6,8)
    water(25,"5795a8","123247",snow,75)
    for side in (0,120):
        for i in range(0,34):
            xx=abs(side-i)
            pine(xx,30-i//7,ri(4,15)-i//4+2,"143345")
    poly("133446",0,25,30,26,41,28,0,33)
    poly("183a50",120,21,89,25,78,27,120,32)
    line("acdad9",0,28,6,27,23,28,32,27,38,28)
    # S-shaped ice crossing.
    poly("5498b6",69,25,77,25,60,31,90,36,102,43,74,59,-3,59,54,42,43,32)
    poly("95d9e4",69,25,74,25,59,32,86,36,96,41,87,43,52,60,3,58,57,42,47,32)
    poly("d2f1e5",72,25,60,32,76,34,50,32)
    poly("d8f8ed",51,37,90,38,83,42,70,43,31,58,8,58,57,42)
    line(snow,0,58,45,45,54,44,45,37)
    line(snow,98,39,99,41,92,45,81,48,78,53)
    for _ in range(27):
        xx,yy=ri(10,110),ri(32,57)
        line("b0e4e5",xx,yy,xx+ri(1,6),yy)
    for xx,yy in [(5,41),(40,34),(99,42),(32,52),(70,47),(83,54),(110,33)]:
        shine(xx,yy)
    line("7eb6c9",60,57,52,52,51,50,44,49,35,46)
    line("73b6ca",79,41,76,44,72,45,70,49)
    wagon(62,41,True)
    for x,y in [(2,54),(13,60),(114,58),(119,49)]:
        rocks(x,y,8,night,"b1d7df")
    pine(2,56,34,night,"487390")
    pine(119,59,27,night,"5e8297")
    birds(31,7,night)


def cabin(x,y,big=False):
    w=9 if big else 6
    h=10 if big else 7
    # planks, cross-braces, dormer
    box(x-w,y-h,x+w+4,y,night)
    poly("73483c",x-w,y-2,x-w,y-h,x-1,y-2*h+3,x+3,y-h,x+3,y-2)
    for j in range(2,h,2):
        line("493339",x-w,y-j,x+3,y-j)
    line("352b31",x-w+1,y-10,x-w+1,y-1,x+1,y-1)
    line("ad6641",x-w+3,y-1,x-w+3,y-h)
    line("452b32",x-2,y-2*h+5,x-2,y-h,x+2,y-h)
    line("a86436",x+3,y-h+1,x+3,y-1)
    box(x-w-2,y-h*2-2,x-w,y-h,"344057")
    box(x-w-3,y-h*2-3,x-w,y-2*h-2,snow)
    poly("7dadc7",x-2,y-2*h,x+w,y-2*h,x+w+7,y-h+1,x+4,y-h+1)
    line(snow,x-w-2,y-h,x-2,y-2*h,x+w,y-2*h,x+w+5,y-h-2,w=2)
    line("44657b",x-2,y-2*h+1,x+5,y-h+1,x+w+5,y-h+1)
    line(snow,x-2,y-2*h,x+4,y-h,x+w+5,y-h)
    for dx in (-w+2,0,w):
        box(x+dx-1,y-7,x+dx+1,y-3,wood)
        box(x+dx-1,y-6,x+dx+1,y-4,flame)
        line(light,x+dx,y-6,x+dx,y-4)
        pt(x+dx,y-2,"f99d53")
    pt(x-2,y-h-1,light)
    line("aed8df",x-w-1,y,x-2,y,x+3,y-1,x+w+4,y)


def rime():
    sky("112b4b","8cbec9",33,17,15,7,snow,"609caf",6)
    # Bent northern lights
    for x in range(34,120):
        h=13+int(sin(x*.12)*5)-(x-34)//7
        n=ri(1,7)
        for k in range(n):
            yy=h-k
            if yy<0: continue
            a=im.getpixel((x,yy))
            pt(x,yy,lerp(a,"68efc9",(.52-k/(n*2))*(x-34)/86))
    ridge("426f87",32,9,11,"90b7bf")
    forest("264459",37,17)
    water(37,"5c91aa","143550","d5ecee",19)
    poly("243947",30,38,49,30,120,22,120,48)
    poly("b7e0e4",24,38,53,30,120,24,120,46,60,38)
    for x in range(84,128,4):
        pine(x,32,ri(13,34),"162d41","75a6b2")
    cabin(41,35)
    cabin(87,36)
    cabin(63,37,True)
    for x in [52,78]:
        pine(x,39,ri(10,19),night,"a6c8d1")
    for x in (37,44,57,63,71,83,91):
        for i in range(3):
            xx=x+ri(-2,2)
            line(("fbb263","bd7960","806273")[i],xx,39+i*2,xx+ri(1,3),39+i*2)
    line(night,16,43,41,43,46,46,71,46,w=2)
    line(snow,20,42,38,42,43,45,70,45)
    for x in (21,35,48,67):
        box(x,40 if x<40 else 42,x+1,48 if x<40 else 51,night)
        pt(x,40 if x<40 else 42,snow)
    lcol="73b3cf"
    for x in range(0,128,8):
        y=ri(48,58)
        poly(lcol,x-10,y,x+4,y-1,x+10,y+2,x+6,y+4,x-7,y+4)
        line(snow,x-10,y,x+4,y-1,x+8,y+1)
    for x in (109,118,5):
        pine(x,58,ri(28,53),night,"99bbd0")
    for i in range(70):pt(ri(0,119),ri(0,42),"d8edf1")
    for xx,yy in [(31,14),(79,9),(101,47)]:
        shine(xx,yy)


def glaciers():
    sky("214a67","ffc387",29,42,19,10,light,"ffdbc0",14)
    ridge("587391",32,12,11,"dbb0a3")
    ridge("395b78",32,6,6)
    water(31,"497e9c","122943","ffdaaa",37)
    def shard(x,y,w,h,slant):
        tx,ty=x+slant,y-h
        poly("24618a",x-w,y,tx,ty,tx+3,ty+5,x+w,y)
        poly("7bc7d8",x-w,y,tx,ty,x+w//3,y-3,x-2,y-1)
        poly("daeee3",x-w,y,tx,ty,x-w+4,y-3)
        poly("3a91b4",tx+1,ty+9,x+1,y-1,x+w-2,y-3)
        line(snow,tx,ty,x-w,y)
        line("a6e3e2",x-w,y,x-2,y-2,x+3,y,x+w,y)
    for x in range(84,131,6):
        shard(x,35,6,ri(6,16),ri(-2,7))
    shard(51,35,7,17,-1)
    shard(83,36,10,25,10)
    shard(68,37,15,35,9)
    shard(54,37,9,16,7)
    shard(78,39,7,17,8)
    shard(97,40,6,12,9)
    shard(36,39,5,10,2)
    for k in range(38):
        x,y=ri(0,120),ri(37,60)
        w=ri(1,8) + (y-38)//7
        poly("387d9d",x-w,y,x+w//2,y-2,x+w,y,x,y+3)
        poly("a1dbe0",x-w,y,x+w//2,y-2,x+w,y,x+1,y+1)
        line(snow,x-w,y,x+w//2,y-2)
    shard(0,54,13,29,-3)
    shard(14,56,11,17,7)
    shard(107,62,15,18,9)
    shard(119,54,8,25,-2)
    for x,y in [(7,18),(27,50),(57,23),(84,20),(88,41)]:
        shine(x,y)
    birds(7,10,night)

def grain():
    sky("558777","ffe082",25,64,17,8,"fffacb","ffe5b1")
    ridge("80915b",27,6,13)
    ridge("505e3c",29,4,7)
    forest("343f2e",30,6)
    # Four vanes on the ridge.
    poly("66452a",77,30,79,21,81,19,83,21,85,30)
    line("d68639",78,27,80,22,80,27)
    poly(earth,77,21,81,17,85,21)
    for i in range(4):
        a=i*pi*.5+.6
        u,v=cos(a),sin(a)
        line(earth,81,21,81+u*10,21+v*10)
        line(earth,81+u*4-v,21+v*4+u,81+u*9-v,21+v*9+u)
    pt(81,21,light)
    grad("f8c760","8f4821",30,58,7)
    poly("ffe49f",61,30,53,34,60,39,89,50,92,59,58,59,71,52,49,39,49,35,57,30)
    line("9e622f",60,30,52,35,55,38,78,48,81,52,72,58)
    for i in range(310):
        y=ri(32,58)
        x=ri(0,119)
        if y>36 and 46+y-36<x<60+(y-36)*2:continue
        if y<=36 and 49<x<61:continue
        line(rng.choice(["bb7228","ffdd75","8b5128","f4ac35"]),x,y,x+1,y-ri(1,4))
    birds(30,13,earth)
    def wheat(x,y,h,left):
        q=x+h*left//4
        t=y-h
        line("875228",x,y,x+(q-x)//3,t+h//2,q,t)
        for k in range(4):
            j=k*2
            for f in (-1,1):
                dx=q-(k//2)*left
                line("a65724",dx,t+j+2,dx+f*3,t+j-2)
                line("ffc347",dx,t+j+1,dx+f*3,t+j-2)
                line("fff1a0",dx+f,t+j-1,dx+f*2,t+j-2)
        line(flame,q,t,q+left,t-5)
        line(light,x,y,x-3*left,y-h//3)
    # Hemp sack with turned-over top.
    poly(earth,20,55,23,40,20,32,24,30,45,31,49,34,46,39,52,50,49,56,28,57)
    poly("10535a",22,53,24,40,23,34,45,34,45,39,50,50,46,55,29,56)
    poly("418584",42,37,45,39,48,48,45,54,40,54,41,44)
    poly("1b3434",25,41,29,37,29,47,31,55,25,54)
    line("8dac78",43,40,46,48,43,53)
    line("a9a874",25,42,28,45,29,53)
    poly(earth,20,33,20,31,24,29,44,29,49,32,47,37,25,37)
    oval(34,32,13,3,"dca148")
    for i in range(72):
        a=ri(23,45)
        b=ri(27+abs(a-34)//3,33)
        pt(a,b,rng.choice([brass,light,flame]))
    line("da9843",21,33,26,36,43,36,48,33)
    line(light,25,37,44,37,46,36)
    line(brass,26,38,43,38)
    # stitched ear mark
    line("cfb97a",36,51,36,43)
    for i in range(3):
        for j in (-1,1):
            line("cfb97a",36,48-i*2,36+j*2,46-i*2)
    for x in (30,41):
        wheat(x,33,ri(13,19),-1 if x==30 else 1)
    for x in (3,10,18,95,107,114,120):
        wheat(x,61,ri(15,31),-1 if x>80 else 1)
    for xx in (0,118):
        pine(xx,38,24,"2f3928")
    for i in range(24):
        x,y=ri(45,67),ri(51,57)
        line(flame,x,y,x+1,y-1)
    for x,y in [(38,15),(55,18),(13,23)]:shine(x,y,light)


def bough(x,y,l,a,width,c,tint,depth=3):
    """Gnarled trunk and tapering split branches."""
    x2=x+l*cos(a)
    y2=y+l*sin(a)
    line(c,x,y,x2,y2,w=width)
    oval(x,y,width//2,width//2,c)
    if width>3:
        line(tint,x+width*.31,y,x2+width*.31,y2)
    if depth<=0:
        for k in range(6):
            xx=x2+ri(-7,7)
            yy=y2+ri(-3,3)
            oval(xx,yy,ri(2,6),ri(2,4),c)
            if ri(0,2)==0:line(tint,xx,yy+3,xx+3,yy+3)
        return
    for turn in (rng.uniform(.13,.65),rng.uniform(-.9,-.3)):
        bough(x2,y2,l*.73,a+turn,max(1,int(width*.58)),c,tint,depth-1)


def post():
    sky("648c81","f9dc90",38,53,13,9,"ffef9b","fff093",5)
    forest("a3a866",35,14)
    for i in range(25):
        x=ri(0,119)
        h=ri(16,42)
        if abs(x-56)<18:continue
        pine(x,39,h,"66805a","bbaf65")
    for x in [5,10,21,33,75,83,87,99,105]:
        line("4c6a50",x,-4,x+3,43,w=ri(2,4))
    for x in (1,22,89,113):
        bough(x,33,20,-1.65,6,"3c5945","799654")
    poly("667439",0,33,40,36,60,38,103,32,119,35,120,58,0,58)
    poly("e6bd67",6,43,33,40,59,37,83,38,80,41,52,44,0,58)
    poly("ad7036",0,49,65,45,92,50,110,58,0,58)
    for x in (3,25,98,118):
        bough(x,49,21,-1.83 if x>60 else -1.35,ri(8,14),"183738","546139")
    for i in range(9):
        x=ri(17,93)
        line("f2bb5d",x,ri(47,55),x+ri(3,7),ri(48,52))
    for x in range(120):
        if abs(x-60)<28:continue
        y=50-abs(x-60)//6+ri(0,3)
        line("284530",x,59,x,y)
        for i in range(2):
            line(rng.choice(["a19037","e7b644","53733d"]),x,y,x+ri(-3,2),y-ri(1,5))
    for i in range(65):
        x,y=ri(22,95),ri(5,39)
        pt(x,y,rng.choice(["f4d771","f6c34b","af9c4d"]))
    wagon(60,46)
    # Wax-stamped envelope strapped to the side.
    box(49,35,55,38,"ffd978")
    line("855338",49,35,52,37,55,35)
    pt(52,37,"de5126")
    for i in range(2):
        x=ri(1,16) if i else ri(93,110)
        rocks(x,56,8,"102527","586339")
    for x in range(0,120,2):
        y=ri(58,62)-abs(x-60)//14
        for i in range(3):
            line("102422",x,61,x+ri(-3,4),y-ri(1,5))
    shine(37,33,light)
    shine(79,21,light)


def thicket():
    sky("164459","72ccb0",39,62,20,8,"c5efc2","559d96",5)
    forest("489588",42,12)
    for j in range(2):
        for x in range(-5,128,7):
            c=("2b706c","1b5152")[j]
            xx=x+ri(-2,2)
            if abs(x-62)<13+j*3:continue
            line(c,xx,49,xx+ri(-4,4),0,w=ri(1,3)+j*2)
            line(c,xx,26,xx+ri(-9,9),17)
    for x in (27,38,85,97):
        bough(x,43,17,-1.5 if x>60 else -1.6,5,"174747","488773")
    poly("196060",0,33,41,37,64,42,96,35,121,30,120,58,0,58)
    poly("489788",64,40,55,43,63,46,88,52,92,58,55,58,68,53,49,45)
    for j in range(24):
        x=ri(42,80)
        line("65c2a0",x,ri(45,54),x+ri(2,5),ri(44,52))
    for x in (12,108):
        bough(x,54,21,-1.9 if x>60 else -1.3,17,"102e34","295752")
        bough(x,40,20,-2.28 if x>60 else -.78,9,"102e34","2d6556")
        for k in range(6):
            x1=x+ri(-11,11)
            x2=x1+(1 if x<60 else -1)*ri(9,22)
            x3=x2+(1 if x<60 else -1)*ri(6,16)
            y=ri(36,52)
            line(night,x1,y-8,x2,y+2,x3,y+6,w=4)
            line("336456",x1,y-11,x2,y,x3,y+5)
    # Draping moss and pinpricks of cool light.
    for x in range(-2,123):
        y=14-int(abs(x-62)*-.06)-ri(0,5)
        if abs(x-61)<14:y=ri(0,7)
        line("0c2b2f",x,-5,x,y)
        if ri(0,2)==1:
            line("173e38",x,y-1,x,y+ri(1,10))
        y=ri(63,66)-abs(x-62)//3
        line(deep,x,60,x+ri(-2,2),y-ri(0,5))
    for i in range(93):
        x,y=ri(0,119),ri(14,57)
        pt(x,y,rng.choice(["39b79e","95e5ad","e8cf71"]))
    for x,y in [(34,39),(74,36),(89,24),(13,30),(54,44),(15,50)]:
        shine(x,y,"b4f4a8")
    for x,y in [(16,48),(22,51),(93,49),(100,48),(82,54),(33,55)]:
        oval(x,y-3,4,3,"14765f")
        line("8bdda6",x,y,x,y-4)
        oval(x,y-4,3,1,"4fd8a5")
        line("c2f8c1",x-2,y-5,x+1,y-5)
    # A gap in the canopy frames the antlers between the trunks.
    for yy in range(8,40):
        for xx in range(45,82):
            u=(xx-61)/16
            v=(yy-29)/17
            t=max(0,1-u*u-v*v)**.78
            if t:
                old=im.getpixel((xx,yy))
                pt(xx,yy,lerp(old,"a7efbe",int(8*t)*.094))
    poly("123434",54,42,56,39,64,39,67,33,69,34,71,36,68,36,66,42,62,43,58,42,55,44)
    line("153732",55,40,52,38)
    for x,sign in [(56,-1),(58,-1),(63,1),(65,1)]:
        line("133533",x,42,x+sign,44,x+sign,47)
    for sign in [1,-1]:
        line("1e5149",67,34,67+sign*4,30,67+sign*5,26)
        line("1e5149",67+sign*3,31,67+sign*2,26)
        line("1e5149",67+sign*4,30,67+sign*7,29)
    pt(68,35,light)


def bell():
    sky("454f68","fc9955",32,82,24,8,light,"ffc88c")
    ridge("94605e",36,10,15)
    water(37,"ae6550","243343","efb567",82)
    ridge("44394a",63,18,8)
    # Jagged slate roofs beyond the timber frame
    for i in range(15):
        x,y=ri(0,119),ri(37,52)
        poly("343245",x-9,y+7,x,y-4,x+11,y+7,x+11,58,x-9,58)
        line("df7958",x-9,y+6,x,y-4)
        pt(x,y+7,flame)
    birds(25,23,ink)
    # Bell frame cut close.
    for x in (1,106):
        box(x,0,x+13,57,ink)
        line(wood,x+11,0,x+11,57)
        line("995637",x+12,0,x+12,56)
        for k in range(4):
            y=ri(0,55)
            line("3f282b",x+6,y,x+6,y+ri(3,12))
    line(ink,2,36,37,3,w=9)
    line("8b432b",7,38,42,4)
    line(ink,82,2,118,36,w=9)
    line("a84f25",81,7,112,36)
    box(0,0,119,6,ink)
    line(wood,0,6,118,6)
    for x in (8,32,59,85,111):
        oval(x,3,1,1,wood)
        pt(x,2,"b36a35")
    # Ribbon tied to the yoke.
    poly("792725",42,4,54,6,42,13,34,12,23,20,26,15,19,14,32,9)
    line("d54825",23,18,33,11,40,12,50,6)
    poly("a53820",78,5,88,10,89,22,87,20,85,26,85,15,78,12)
    line("f77935",80,7,86,11,86,18)
    for x in (54,61,68):
        oval(x,11,3,6,night)
        oval(x,11,2,4,"593030",brass)
    # Seven polished ribs and green patina on a cast-bronze bell.
    tn=["291f24","493136","805032","aa642c","ce8a34","ffd171","e8a849","ba702e","805028","62432e","3e3431","2b3d37","374c40","507257","6a8360","aa7833"]
    vals=[(12,6),(13,8),(14,10),(15,12),(16,13),(17,13),(18,14),(19,14),(20,14),(21,14),(22,14),(23,14),(24,15),(25,15),(26,15),(27,15),(28,16),(29,16),(30,16),(31,17),(32,17),(33,18),(34,18),(35,19),(36,20),(37,21),(38,22),(39,23),(40,24),(41,24),(42,24)]
    for y,w in vals:
        for dx in range(-w,w+1):
            t=(dx/w+1)*.5
            j=int(t*15)
            c=tn[j]
            if j>10 and ri(0,8)==0:c="453633"
            if y in (17,22,35,38,42):c=lerp(c,ink,.56)
            if y in (16,21,34,37,41):c=lerp(c,flame,.58)
            if dx==w or dx==-w:c=ink
            elif dx==w-1:c=light
            pt(60+dx,y,c)
    line(light,48,16,51,14,57,12)
    line("ffd076",53,17,51,20,51,27,48,33)
    poly("47312a",58,25,63,25,65,28,60,33,55,28)
    line(flame,56,28,60,24,64,28,60,32,56,28)
    line("eeac3a",60,27,60,29)
    for x in (49,69):
        line("f1ab4a",x,31,x-2,27,x,26,x+2,27,x,31)
    oval(60,42,24,3,earth,"d1843c")
    oval(59,42,21,2,ink)
    line("88603c",60,42,60,47,w=3)
    oval(60,48,4,4,"563828",night)
    line(flame,58,46,57,48,59,50)
    line(wood,60,51,60,57,w=2)
    for x in [22,96]:
        for y in range(9,58,4):
            oval(x,y,1,2,None,ink)
    shine(53,16,light)
    shine(42,37,light)


def walker():
    sky("3e606f","eeb581",38,37,18,11,"ffe5a0","cdb292")
    ridge("8c7970",39,11,12,"abab89")
    ridge("475064",41,7,5)
    forest("39474b",43,7)
    water(44,"638487","173543",light,36)
    birds(78,9,ink)
    birds(29,24,night,-1)
    # articulated timber legs and iron ferrules
    for k,(hip,knee,elbow,foot,level) in enumerate([(52,37,37,30,49),(65,79,36,90,48),(54,46,42,49,54),(70,74,40,65,51)]):
        c="372d2c"
        line(c,hip,29,knee,elbow,foot,level-2,w=4)
        line("947151",hip-1,29,knee-1,elbow,foot-1,level-1)
        line("ba7538",hip,30,knee,elbow)
        oval(knee,elbow,3,3,"59362d",ink)
        pt(knee-1,elbow-1,flame)
        pt(knee,elbow,brass)
        line(ink,foot-3,level-2,foot+4,level-2,w=3)
        line("ba7538",foot-1,level-3,foot+3,level-3)
        line("f4e0ae",foot-5,level,foot+6,level)
        line("b9c9ad",foot-2,level+1,foot+2,level+1)
    line(ink,45,29,56,36,69,34,78,30,w=2)
    # Chimneys
    box(65,6,68,17,ink)
    box(64,5,69,7,"5b3934")
    line("eda45e",64,5,69,5)
    for x,y in [(67,4),(68,3),(70,2),(73,1),(78,0)]:
        oval(x,y,ri(1,3),1,"8c8982")
    box(76,12,78,21,ink)
    line(brass,76,12,78,12)
    # The steep gables, timbers and platform
    box(44,19,79,29,ink)
    poly("ba8954",46,26,46,18,52,10,60,19,60,26)
    poly("674034",61,18,78,18,78,27,61,27)
    for y in (20,24,27):line(earth,46,y,79,y)
    for x in (46,53,59,67,74,78):line(ink,x,17,x,28)
    for x in (49,56,63,70,76):
        box(x-1,21,x+1,24,"bb5524")
        line(light,x,21,x,23)
    poly("6c2931",53,8,71,8,82,19,60,19)
    poly("b24227",53,8,71,8,76,12,56,12)
    line(ink,42,19,53,7,62,19,82,19)
    line(light,43,17,53,7,70,7)
    line("dca057",45,18,53,9,61,18)
    for _ in range(16):
        x=ri(59,72)
        y=ri(10,17)
        line("d78339",x,y,x+ri(0,3),y)
    oval(53,15,2,2,ink)
    pt(53,15,flame)
    box(39,28,82,30,earth)
    line(brass,38,28,83,28)
    for x in range(39,84,4): pt(x,29,"b78356")
    line(ink,40,27,40,23,46,23)
    line(ink,80,28,80,23,83,23,83,29)
    line(ink,53,9,53,1)
    poly("aa3827",52,1,47,2,43,1,38,2,41,5,45,4,49,5,52,4)
    line("ed6938",42,2,46,3,51,2)
    for x in (41,79):
        line(ink,x,30,x,34)
        pt(x,34,flame)
    for x in (2,9,22,103,117):
        pine(x,55,ri(10,29),night,"396165")
        rocks(x,57,7,night,"546d62")
    for x in range(120):
        y=62-ri(1,5)-abs(x-61)//9
        line(deep,x,59,x+ri(-2,2),y)


def golden_town():
    sky("7b5366","ff9c4a",35,76,21,14,"ffdf83","ffbb60")
    ridge("bc6150",37,10,12)
    ridge("8e4848",40,8,6)
    water(42,"ce7335","473145","ffc554",82)
    def turret(x,y,w,h,c,gold,flag=False):
        top=y-h
        box(x-w,top,x+w,y,c)
        box(x+1,top,x+w,y,lerp(c,brass,.4))
        box(x+4 if w>3 else x,top,x+w,y,lerp(c,brass,.57))
        line("ffc45c",x+w,top,x+w,y)
        for cx in range(x-w+2,x+w,3):
            for cy in range(top+3,y-1,4):
                line("492633",cx,cy,cx,cy+1)
                if ri(0,2)==1:pt(cx,cy,light)
        peak=top-2*w-1
        poly("683a30",x-w-2,top,x,peak,x+w+2,top)
        poly(gold,x-w,top-1,x,peak,x+w+1,top-1)
        poly("fff09d",x+1,peak+1,x+2,top-2,x+w,top-2)
        line("ffa943",x-w-1,top-1,x+w+1,top-1)
        line("673335",x,peak,x,peak-3)
        if flag:
            poly("ab3322",x-1,peak-3,x-6,peak-4,x-11,peak-2,x-8,peak-2,x-10,peak,x-5,peak-1,x-1,peak)
            pt(x,peak-4,light)
    for x in range(0,120,4):
        y=ri(36,42)
        box(x,y,x+6,43,"894748")
        poly("894748",x-1,y,x+3,y-ri(2,10),x+6,y)
        line("ffa240",x+3,y-3,x+6,y)
        pt(x+2,y+2,flame)
    for x,w,h in [(99,3,12),(89,2,11),(28,3,15),(36,6,17),(61,4,17),(48,6,21),(56,3,15),(25,4,11),(42,3,13)]:
        turret(x,42,w,h,"4a2933","e58927",x==48 or x==28)
    for x in (3,14,20,30,40,49,62,71,106,117):
        y=ri(36,44)
        box(x-8,y,x+8,47,"432b32")
        poly("a3472c",x-9,y,x-4,y-6,x+3,y-6,x+9,y)
        poly("402338",x-9,y,x-5,y-6,x,y)
        line(flame,x-4,y-6,x+3,y-6,x+9,y)
        pt(x+2,y+2,flame)
    box(0,44,70,48,"352631")
    for x in range(0,70,4):
        box(x,43,x+2,44,"352631")
        pt(x+1,46,flame)
    for x in (10,24,56):
        turret(x,49,4,10,earth,"c86323",x==24)
    line("c7733d",0,49,72,49)
    # Two ships bound for port
    for x,y in [(84,51),(93,46)]:
        line(earth,x-3,y,x+3,y)
        line(earth,x,y,x,y-7)
        poly("ffe396",x+1,y-6,x+1,y-1,x+4,y-1)
    for x in (0,5,12,107,111,118):
        pine(x,59,ri(18,40),ink)
        rocks(x,59,7,ink,earth)
    shine(55,20,light)
    birds(98,11,earth)
    birds(25,10,ink,-1)


def render(index, fn):
    global im, d, ri, rng
    rng=Random(8314+index)
    ri=rng.randint
    im=Image.new("RGB",(W,H))
    d=ImageDraw.Draw(im)
    fn()
    return im


cards=[white_trail, rime, glaciers, grain, post, thicket, bell, walker, golden_town]
if __name__=="__main__":
    DEST.mkdir(exist_ok=True,parents=True)
    for i,fn in enumerate(cards):
        render(i,fn).save(DEST / f"{i}.png")
