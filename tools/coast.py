"""Draw the tidal basin from seed. All coordinates are original game pixels."""
from pathlib import Path
import numpy as np
import random,math,json
from PIL import Image,ImageDraw,ImageFilter
out=Path(__file__).resolve().parents[1]/'prototype'/'art'
r=random.Random(623)
R=np.random.default_rng(920)
pad=150
W,H=832+pad*2,480+pad*2
Y,X=np.mgrid[:H,:W].astype(float)
Y-=pad;X-=pad
def noise(f,h=1):
    a=R.uniform(-1,1,(int(H/f/h)+2,int(W/f)+2)).astype('f')
    return np.asarray(Image.fromarray(a).resize((W,H),Image.Resampling.BICUBIC))
def rgb(c): return tuple(bytes.fromhex(c))
def xy(x,y):return int(x+pad),int(y+pad)
def stampellipse(field,x,y,w,h,dx,dy):
    np.maximum(field,(1-(((X+dx-x)/w)**2+((Y+dy-y)/h)**2)**.5)*min(w,h),out=field)
P=[(169,149),(80,175),(248,104),(320,174),(224,213),
   (653,131),(756,147),(577,85),(510,167),(633,203),
   (674,340),(747,301),(574,386),(515,304),(619,276),
   (161,349),(79,322),(259,383),(318,307),(212,285),(415,241)]
sizes=[(78,61),(52,47),(72,43),(62,47),(54,34),(84,52),(48,50),(61,40),(68,52),(66,31),(76,61),(53,44),(81,39),(68,50),(55,33),(72,52),(50,45),(71,41),(56,43),(55,36),(44,32)]
edges=[]
for k in [0,5,10,15]:
    for a,b in [(0,1),(0,2),(0,3),(0,4),(2,3),(3,4)]:
        edges.append([a+k,b+k])
edges.extend([[1,16],[4,19],[2,7],[3,8],[8,13],[9,14],[6,11],[13,18],[12,17],[3,18],[3,20],[8,20],[13,20],[18,20]])
edges.pop(33)
# Elliptical grade, then wind-combed shoreline distortion.
dx=noise(49)*16+noise(18)*6+noise(8)*3+noise(3)*1.5
dy=noise(42)*11+noise(18)*6+noise(6)*2.5+noise(3)
d=np.full(X.shape,-1000.)
for (x,y),(w,h) in zip(P,sizes):stampellipse(d,x,y,w,h,dx,dy)
for a,b in edges[:24]:
    for t in [.26,.5,.75]:
        x,y=[int(i+(j-i)*t) for i,j in zip(P[a],P[b])]
        stampellipse(d,x,y,39,24,dx,dy)
for x,y,w,h in [(116,109,55,45),(36,95,32,49),(319,76,47,33),(367,131,28,30),(579,163,59,42),(706,99,47,42),(790,200,43,22),(560,267,29,16),(744,377,34,52),(502,402,40,32),(449,365,32,26),(285,345,53,44),(112,376,42,48),(41,383,42,48),(20,283,23,16),(402,54,22,13),(422,85,9,9),(827,125,20,38),(-32,159,53,45),(-35,352,30,39),(863,337,53,42),(369,445,31,24),(435,475,47,29),(382,367,18,9),(487,52,9,6),(97,252,19,9),(708,240,19,11),(815,260,16,6),(27,233,10,6),(455,146,15,18),(181,238,11,7),(394,184,12,9),(404,313,13,10)]:
    stampellipse(d,x,y,w,h,dx,dy)
d+=noise(9)*2.7+noise(3)*2.3+noise(1)*1.2
for x,y in P: np.maximum(d,19-np.hypot(X-x,Y-y),out=d)
# Define sites and walking paths before vegetation.
reg=np.full(d.shape,-1)
dist=np.full(d.shape,1e6)
for i,(x,y) in enumerate(P):
    f=((X+dx*.36-x)**2+((Y+dy*.36-y)*1.16)**2)**.5
    reg=np.where(f<dist,i,reg);np.minimum(f,dist,out=dist)
paths=[]
roads=Image.new('L',(W,H))
rd=ImageDraw.Draw(roads)
for ei,(a,b) in enumerate(edges):
    (x0,y0),(x1,y1)=P[a],P[b];points=[]
    mag=r.uniform(-8,8)
    for j in range(17):
        t=j/16
        f=math.sin(math.pi*t)*mag+math.sin(t*3.14*3)*2
        points.append([int(x0+t*(x1-x0)+f*.5),int(y0+t*(y1-y0)+f)])
    if ei<24:rd.line([xy(*p) for p in points],232,3)
    paths.append(points)
path=np.array(roads)>100
far=np.array(roads.filter(ImageFilter.MaxFilter(9)))==0
land=d>0
a=np.zeros((H,W,3),dtype=float)
def put(mask,col):
    a[mask]=rgb(col)
def ramp(v,start,step,cols):
    pal=np.array([rgb(c) for c in cols.split()])
    a[:]=pal[np.clip(((v-start)/step).astype(int),0,len(pal)-1)]
ramp(d*.74+noise(40,.4)*2+noise(9,.25)*2,-37,5,'112f43 13374a 153e52 174459 184e61 1b5969 226f79 318788 4a9a91 67b4a1')
a+=np.stack([noise(92)*3,noise(81)*4,noise(65)*5],-1)
a+=(noise(10,.23)*3+noise(3,.38)*3)[...,None]
put((d>-3)&(d<0)&(noise(13,.5)>-.26),'92c9b1')
put((d>-1.55)&(d<1.3),'dbdfad')
cliff=(np.roll(d,5,axis=0)>0)&(d<0)
put(cliff,'3a4240')
put(cliff&(noise(3,2)>.15),'565144')
put(cliff&(np.roll(d,3,axis=0)>0),'76634a')
put(cliff&(np.roll(d,2,axis=0)>0),'988059')
put((np.roll(cliff,1,axis=0))&~cliff&(d<0),'a6ceba')
put((np.roll(cliff,2,axis=0))&~cliff&(d<0)&(noise(6)>.1),'589b93')
put(land,'b39860')
put(land&(d<3)&(noise(11)>.23),'dcc286')
prev=a.copy()
green=noise(50)*2.9+noise(22)*1.7+noise(8)*.8+noise(3)*.5+noise(1)*.35
ramp(green,-5.1,1.03,'314c3d 405f40 517046 698047 81964d 94a752 a7b35d b0b862 bdc16d c1bd77 cdbf75')
a+=(noise(10,.6)*3.5+noise(2,.56)*6)[...,None]
a[d<2.8]=prev[d<2.8]
put(path&(d>1.5),'aa8957')
put(path&(noise(4)>-.23)&(d>1.6),'d2b373')
im=Image.fromarray(np.clip(a,0,255).astype('uint8'));g=ImageDraw.Draw(im)
def line(p,c,w=1):g.line([xy(*q) for q in p],rgb(c),w)
def poly(p,c):g.polygon([xy(*q) for q in p],rgb(c))
def rect(x,y,x1,y1,c):g.rectangle([xy(x,y),xy(x1,y1)],rgb(c))
def oval(x,y,w,h,c):g.ellipse([xy(x-w,y-h),xy(x+w,y+h)],rgb(c))
def dot(x,y,c):g.point(xy(x,y),rgb(c))
# White caps, grass, shore stones.
for _ in range(16800):
    x=r.randrange(-140,966);y=r.randrange(-140,618)
    z=d[y+pad,x+pad]
    if z<-6:
        if r.random()>.53:continue
        l=r.choice([1,2,2,3,5,8])
        c=r.choice(['236073','26586a','246075','255567']) if z<-24 else r.choice(['539890','4b928a','3c8b87','6aaca1'])
        line([(x,y),(x+l,y)],c)
        if l>4:line([(x+1,y-1),(x+l-2,y-1)],'458790' if z<-24 else '81bfad')
    elif z>3:
        c=r.choice(['9ba652','89984c','bcc36c','748945','d2c878','677a45'])
        line([(x,y),(x+r.randrange(3),y)],c)
        if r.random()<.25:dot(x,y-1,c)
    elif z>-2 and z<2 and r.random()<.55:line([(x,y),(x+1,y)],'c7b37a')
# farm strips and ridged ground next to settled areas
for i,(x,y) in enumerate(P[:-1]):
    for k in range(4 if i%5==0 else 2):
        u=x+r.choice([-1,1])*r.randint(17,34);v=y+r.randint(3,17)
        if d[v+pad,u+pad]<10 or not far[v+pad,u+pad]:continue
        c=r.choice([('a87637','dca54e','f5c461'),('a08c40','c6ab50','ddc061'),('656b32','8f9937','b5b547')])
        w=r.randint(7,14);h=r.randint(4,7)
        poly([(u,v),(u+w,v-3),(u+w+6,v+h-3),(u+6,v+h)],c[0])
        for j in range(1,w,2):
            y0=v-round(j*3/w);line([(u+j,y0),(u+j+5,y0+h-1)],c[1])
            dot(u+j,y0,c[2])
# Mountain faces, scree and snow.
def mount(x,y,w):
    h=int(w*r.uniform(1,1.32));t=y-h;xx=x-r.randint(0,w//3)
    pts=[(x-w,y-1),(xx-3,t+6),(xx,t),(xx+3,t+3),(x+w,y),(x+w//2,y-1),(x+1,y+2),(x-w//2,y)]
    poly(pts,'374542')
    poly([(x-w+2,y-2),(xx,t+1),(xx+5,t+9),(x+2,y-4),(x-5,y)],'858276')
    poly([(x-w+3,y-2),(xx,t+1),(xx-3,t+10),(xx-2,t+9),(x-6,y-5),(x-6,y-8)],'b8ac88')
    poly([(x+1,y),(xx+3,t+9),(xx+2,t+4),(x+w-1,y-1),(x+7,y-4)],'505e5e')
    line([(xx+4,t+7),(x+w-6,y-4)],'78837c')
    if h>=13:
        poly([(xx-6,t+10),(xx,t),(xx+6,t+8),(xx+2,t+6),(xx+1,t+10),(xx-1,t+6),(xx-3,t+9),(xx-3,t+6)],'f5e2b4')
        poly([(xx,t),(xx+6,t+8),(xx+2,t+6)],'b3beb0')
    for j in range(w*2):
        q=x+r.randint(-w,w);s=y+r.randrange(-2,3)
        dot(q,s,r.choice(['5f684f','73745c','4c5844','90905b']))
def pine(x,y,h):
    w=max(2,h//3)
    oval(x+1,y,w,1,'404d2d')
    line([(x,y-4),(x,y)],'493e2a')
    col=r.choice([('193933','235040','37704c','699451'),('203d32','335736','50743d','91a94e'),('163536','214437','345f40','567d41')])
    for j in range(3):
        yy=y-1-int(j*h/4.8); ww=max(1,w-j)
        tt=yy-h//2+1
        poly([(x-ww,yy),(x,tt),(x+ww,yy),(x+2,yy),(x,yy+1)],col[0])
        poly([(x-ww+1,yy-1),(x,tt),(x+ww-1,yy-1),(x,yy)],col[1])
        line([(x-ww+1,yy-1),(x,tt)],col[2])
        if h>7:dot(x-ww+1,yy-2,col[3])
def oak(x,y,w):
    oval(x+1,y,w,1,'51572e');line([(x,y),(x,y-w-2)],'423529')
    c=r.choice([('324529','597838','85a349','afbc58'),('47452a','86692f','b99236','deb64c'),('2b432b','426437','698a37','8fa74a')])
    for q,v,s in [(x+1,y-w-1,w),(x-w//2,y-w,w-1),(x,y-w-3,w-1)]:
        oval(q,v,s,s,c[0]);oval(q,v-1,s-1,s-1,c[1]);oval(q-1,v-2,max(1,s-2),max(1,s-2),c[2]);dot(q-1,v-s,c[3])
wood=noise(29)+noise(9)*.42
stuff=[]
for u,v,w in [(74,101,46),(330,83,35),(581,131,28),(716,87,41),(583,341,35),(747,389,23),(112,389,26),(250,338,24),(36,361,12),(350,143,12)]:
    for j in range(16):
        x=u+r.randrange(-w,w);y=v+r.randrange(-13,14);s=r.randrange(6,21)
        if d[y+pad,x+pad]>6 and dist[y+pad,x+pad]>29 and far[y+pad,x+pad]:stuff.append((y,x,0,s))
for j in range(15000):
    x=r.randrange(-32,864);y=r.randrange(16,465);k=(y+pad,x+pad)
    if d[k]<4 or dist[k]<22 or not far[k] or wood[k]<.02+r.random()*.43:continue
    if r.random()<.82:stuff.append((y,x,1,r.randint(6,14)))
    else:stuff.append((y,x,2,r.randint(3,5)))
for y,x,t,s in sorted(stuff):[mount,pine,oak][t](x,y,s)
# weathering in the light
pix=np.array(im).astype(float);light=noise(105,.55)*.085+noise(58,.45)*.035+noise(1)*.024
pix*=(.985+light)[...,None]
pix[:,:,2]+=np.maximum(0,-light*80)
Image.fromarray(np.clip(pix,0,255).astype('uint8')).save(out/'basin.png')
# small region textures: contour and a very subtle wash
(out/'regions').mkdir(exist_ok=True)
bounds=[]
for i in range(len(P)):
    mask=land&(reg==i)
    border=mask&~(np.roll(mask,1,0)&np.roll(mask,-1,0)&np.roll(mask,1,1)&np.roll(mask,-1,1))
    img=np.full((*d.shape,4),255,np.uint8);img[:,:,3]=np.where(border,255,np.where(mask,38,0))
    y,x=np.where(mask);x0=x.min();y0=y.min()
    bounds.append([int(x0-pad),int(y0-pad)])
    Image.fromarray(img[y0:y.max()+1,x0:x.max()+1]).save(out/'regions'/f'{i}.png')
gd='extends RefCounted\n\n# Generated by tools/coast.py\n'
for key,arr in [('SITES',P),('BOUNDS',bounds)]:
    gd+='const '+key+' = ['+', '.join('Vector2(%d,%d)'%tuple(p) for p in arr)+']\n'
gd+='const EDGES = '+str(edges)+'\n'
(out.parent/'basin.gd').write_text(gd)
print('paths',edges)
