"""Minute hand-drawn details of a village. All sprites stand on their last row."""
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "prototype" / "art" / "craft"
OUT.mkdir(parents=True, exist_ok=True)
palette = {
    "X":"1d2d2b", "x":"3f3632", "b":"65402d", "o":"91623e", "a":"c1884e",
    "k":"392d28", "d":"52362b", "w":"fcdfa0", "h":"e8b96d", "j":"ede1b8",
    "t":"627373", "s":"485254", "q":"9da398", "i":"c6c4ac", "c":"835440",
    "f":"d59a62", "e":"f6c08a", "r":"a3402a", "R":"d55c35", "A":"f89340",
    "Y":"ffbd30", "y":"f4dd68", "W":"fff7bd", "m":"657e42", "g":"86a846",
    "G":"bdc95e", "n":"345343", "N":"436747", "l":"234452", "L":"36667b",
    "U":"6091a3", "v":"403751", "V":"795068", "P":"b7766f", "H":"cf7c40",
    "B":"42342f", "J":"b3814a", "p":"503027", "T":"da8e30", "F":"f86521"
}
pal = {c: bytes.fromhex(k) for c, k in palette.items()}

def paint(name, w, h, data):
    im = Image.new("RGBA",(w,h))
    rows = data.strip().splitlines()
    assert len(rows)<=h, name
    for y,row in enumerate(rows,h-len(rows)):
        for x,c in enumerate(row.strip()):
            if c!=".":
                assert x<w, (name,row,x,w)
                im.putpixel((x,y),tuple(pal[c])+(255,))
    im.save(OUT/(name+".png"))

# Loose thatch on a stone sill, sod roof, red copper shop, fisher's cottage.
paint("hut0",16,12,"""
..........xxx
....XXXXXXxox
...XwhhhhhahX
..XhawhhaaaobX
..XhhohaoaaooX
.XwhahoaaobobbX
XahaaooaoobobbbX
.XobxxbxxbxbbxX
..XjixddxhwxbX
..XawxdoxihxoX
..XoaxdbxobxkX
.XtsqsbassxtsX
""")
paint("hut1",15,12,"""
...XX.....XX
...XqX..XXmmX
..XXhXXmGgmgX
..XwwhXgmgmNNX
.XhoobhXmNmnNX
XhbxwxbhXgnnnnX
XXobxboaXnXbXX
.XjwXbdXiaXfX
.XhwXodXihXRX
.XaaXobXaoxxX
.XbbXbbXbxbxX
.XssxahxtssxX
""")
paint("hut2",14,12,"""
.....XXX
....XstsX
....XqqsX
...XXXxxXX
..XHAARHHrX
.XARrHRrrbrX
XHRHrrRrrkrbX
XXbbbbxxxxxxxX
.XwxYxjaXddX
.XhxxxihXoaX
.XobobooXbbX
.XqssqssXhhX
""")
paint("hut3",16,12,"""
.......X
......XhX
.....XwihXXXXX
....XhbbbXhahbX
...XhbdobXaaaoX
..XhboxwxbXaoobX
.XaoobxYxbXbobxX
..XdxbbbbxxbxxX
..XhxddxjjXhwX
..XobobxiaXioX
.XXbxaoxooXbbXX
.XsxoobxtssstsX
""")
paint("market",19,14,"""
...XXXXXXXXXXXXX
..XRRAwwwARRwwwRX
..XRRHjjjRRRjjjRX
.XRRRwwwRRRwwwRRrX
XRRRiiiRRRiiiRRRrrX
XrrrqiqrrrqiqrrrppX
.XXbXXxXXXxxxXXbXX
..XhX.........XoX
..XaX.Gg.ARY..XoX
..XaYYgGgYRRWhhoX
.XhhhhhhhhaaaooobX
..XabobabobobbxbX
..XobbbobxbbxbobX
.XXxxXxxxxxxxXxxxX
""")
for frame, flames in enumerate((
    ("...R", "...F", "..FAr", ".rAYFr", ".AYWyF"),
    ("....R", "..r.F", "..FFF", ".FYAr", ".fyWYR"),
    ("..r", "..Fr", "..AY..R", ".FAFFR", ".YWWyR")
)):
    paint("fire"+str(frame),7,8,"\n".join([*flames,"xoxTYox","XtxRxsX",".xXxXx"]))
paint("logs",11,7,"""
.....XXX
...XXhahX
..XahhbbxX
.XXoboahoxX
XhaXhahXhaX
XobXoboXobX
.XXbXXbbXX
""")
paint("wagon",14,9,"""
..X...X..X
.XahhhhhhoX
.XaoboooooX
.XhhXXXhhoX
..XXotsXxbXX
..XowXdoX..xbX
..XbbxobX
...XoobX
....XXX
""")
paint("scaff",19,17,"""
........X
.......XhX
......XhXoX
.....XhXaXoX
.XX.XhX.a.XoX..XX
.XhXhoX.a..Xox.XoX
.XaXo.X.a...XoxXbX
.XoXX.XXaX...XbXbX
XhhhhhhhhhhhaaaaaoX
XoobbbbbbbbbbbbbbX
.XhoXo..ao.XobbXbX
.Xhobho.aoXoao.XbX
.XhobbohXooXab.XbX
.XhaaaaaoXbbXX.XbX
.XaooooXbXhhhooxoX
.XoXbXahhXoooaXbbX
XssXssXttXstssXXssX
""")
paint("hive",9,9,"""
...XXX
..XwhhX
.XwaaaoX
.XhhhhbX
.XaaoobX
.XhaxahX
XxbbbbxxX
.XoX.XbX
.XbX.XxX
""")
paint("net",16,11,"""
.XX..........XX
.XoX.........XoX
.XaX........XibX
.XaXj......iqXbX
.XaXtiqiiiqstXbX
.XoXiXitqtXq.XbX
.XoX.tXsXqt..XbX
.XoX..qtiU...XbX
.XbX...tt....XbX
.XbX.........XbX
XsxxX.......XxxX
""")
paint("well",12,13,"""
....XXXXX
...XHRRAHX
..XHRRrbrbX
.XXoooobbbXX
..XaX.X.XbX
..XaXXoXXbX
..XaX.X.XbX
.XXoiiqiqXX
XqtXllllXstX
XiqtttqsttsX
XtiiXttsqtsX
XsttsqstsssX
.XXXXXXXXXX
""")
paint("stack",12,11,"""
.....xb
....XhaX
...XhwhbX
...Xhhaox
..Xwhohaox
..XhhahoabX
.XhhaaoaaobX
.XwahhaooobX
XhoaaaobobxX
XaoaoobbbbxX
.XXxxbxxxxX
""")

def worker(n, body, steps):
    for frame,feet in enumerate(steps):
        paint(f"villager{n}_{frame}",8,10,body+"\n"+feet)

stride = [".Xx.Xk\n.Xx..Xk","..XxXk\n..XkXkx"]
worker(0,"""
...XXX
..XhhaX
.Xwhhaox
..XoeeX
..XbfeX
.XmhihX
.XegmfX
..XbbX""",stride)
worker(1,"""
..XXX
.XwjjiX
.XiieX
.XqifeX
..XVjVX
.XPPVfha
.XjiiXob
.XVipVX""",stride)
worker(2,"""
..XXX
.XHHAx
.XrfeX
..XeeX
.XgGgfX
..XNnX""",stride)
worker(3,"""
.hX.XX
yhXhhaX
whhhaaoX
Yaooex
ahXbfeX
obXhmfX
whfmmNX
ahXbbX""",stride)
worker(4,"""
...XXX
..XrbRX
..XoeeX
..XbfeX
XhhhhhaX
XabobobX
.XfLlefX
..XbbX""",stride)
worker(5,"""
...XX
..XUULX
..XUbUbX
..XbeeX
..XbffX
.XUjULX
.XfLLeX
..XxbX""",stride)
