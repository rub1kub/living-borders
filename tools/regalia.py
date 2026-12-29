"""HUD glyphs for the islands, drawn directly at their intended pixel grid."""
from pathlib import Path

from PIL import Image, ImageDraw


OUT = Path(__file__).resolve().parents[1] / "prototype" / "art" / "icons"


def ramp(colours):
    return tuple("#" + c for c in colours.split())


INK, SHADE = ramp("121f28 212833")
G = ramp("4b3327 86542d c28840 ecb654 f4d577 fff1b2 fffce1")
W = ramp("332729 573727 795033 a86c3e c89054 e6b474 f5d190")
B = ramp("172333 1e3646 285166 42778a 67a0a5 acd1c9 e3eccb")
R = ramp("522a27 7e332b ac422c d45d32 e78947 f6b963 fbc985")
A = ramp("1b343e 235667 338a9b 62c6cb a4e6dd d6f7ea f7fff4")
V = ramp("1f3533 275143 3a7252 62904e 89ae58 bbd36a f0e78d")


class Tile:
    def __init__(self, w=22, h=22):
        self.base = Image.new("RGBA", (w, h))
        self.d = ImageDraw.Draw(self.base)

    def dot(self, c, x, y):
        self.d.point((x, y), c)

    def path(self, c, *pts, width=1):
        self.d.line(pts, c, width)

    def poly(self, c, *pts, edge=None):
        self.d.polygon(pts, c, edge)

    def rect(self, c, x1, y1, x2, y2, edge=None):
        self.d.rectangle((x1, y1, x2, y2), c, edge)

    def save(self, name):
        self.base.save(OUT / f"{name}.png")


def grain():
    t = Tile()
    # The cut stems splay at the bottom of the binding.
    for x, y, tip_x, c in ((4, 19, 15, G[2]), (8, 20, 6, G[3]), (5, 20, 19, G[4])):
        t.path(INK, x, y, 8, 15, tip_x, 5, width=3)
        t.path(c, x, y, 8, 15, tip_x, 5)
    t.poly(G[3], 8, 16, 5, 13, 2, 11, 1, 8, 6, 11, 9, 15, edge=INK)
    t.path(G[5], 2, 9, 6, 12, 7, 14)
    t.poly(G[2], 8, 16, 14, 13, 20, 13, 14, 17, 10, 17, edge=INK)
    t.path(G[4], 10, 16, 14, 14, 17, 14)
    for x, y, lean, dark in ((6, 4, 0, 1), (19, 5, 2, 1), (13, 1, 1, 0)):
        t.path(G[4], x, y, x-lean, y+3)
        for j in range(3):
            u = x-lean*j
            v = y+2+j*3
            t.poly(G[3-dark], u-2, v-1, u, v, u+2, v, u+2, v+2, u-1, v+4,
                   u-3, v+2, u-3, v, edge=G[0])
            t.path(G[5-dark], u-2, v, u-1, v+2)
            t.dot(G[4], u+1, v+1)
            t.dot(G[2], u, v+2)
    t.path(G[2], 4, 19, 10, 12, width=2)
    t.path(G[4], 7, 19, 9, 15, 13, 12)
    t.path(G[3], 9, 16, 14, 14)
    t.path(G[4], 6, 13, 8, 15)
    t.path(G[3], 6, 11, 7, 14, 9, 14, 15, 12)
    t.path(G[5], 8, 14, 10, 11)
    t.path(G[4], 10, 15, 14, 13)
    t.path(G[3], 5, 18, 7, 18)
    t.poly(R[2], 6, 13, 8, 13, 11, 15, 10, 18, 5, 16, edge=INK)
    t.path(R[4], 6, 14, 9, 16)
    t.dot(G[5], 6, 14)
    t.save("food")


def logs():
    t = Tile()
    for x, y, c in ((5, 14, W[2]), (12, 17, W[1]), (8, 9, W[3])):
        t.poly(c, x-3, y-2, x+5, y-7, x+8, y-7, x+9, y-5, x+9, y-2, x+2, y+3,
               x-2, y+3, edge=INK)
        t.path(W[4], x-1, y-2, x+5, y-6, x+7, y-6)
        t.path(W[1], x+2, y, x+7, y-3, x+8, y-3)
        t.path(W[5], x+1, y-3, x+4, y-5)
        t.path(W[0], x+3, y+1, x+8, y-2)
        t.poly(W[5], x-3, y-2, x-1, y-3, x+2, y-3, x+3, y-1, x+3, y+2,
               x+1, y+3, x-2, y+3, x-3, y+1, edge=INK)
        t.path(W[6], x-2, y, x-1, y-2, x+1, y-2)
        t.path(W[3], x+1, y, x, y-1, x-1, y, x, y+1, x+1, y+1, x+2, y)
        t.path(W[2], x, y+2, x+1, y+2)
    t.save("wood")


def buckler():
    t = Tile()
    t.poly(G[2], 2, 4, 7, 3, 11, 1, 15, 3, 20, 4, 19, 12, 16, 17,
           11, 21, 6, 17, 3, 12, edge=INK)
    t.path(G[4], 3, 5, 4, 12, 7, 16, 11, 19)
    t.path(G[5], 3, 5, 7, 4, 11, 2, 15, 4, 19, 5)
    t.path(G[3], 19, 5, 18, 12, 16, 15)
    t.poly(B[2], 4, 6, 11, 3, 18, 6, 17, 12, 15, 15, 11, 18,
           7, 15, 5, 12, edge=G[0])
    t.poly(B[1], 11, 4, 17, 7, 16, 12, 14, 15, 11, 17)
    t.path(B[3], 5, 7, 7, 6, 9, 5)
    t.path(G[3], 11, 5, 11, 15)
    t.path(G[5], 10, 6, 10, 13)
    t.path(G[4], 7, 9, 10, 8, 15, 9)
    t.path(G[2], 7, 10, 10, 9, 15, 10)
    t.rect(G[6], 10, 8, 11, 9)
    t.dot(G[6], 4, 5)
    t.dot(G[5], 18, 5)
    t.save("guard")


def cards():
    t = Tile()
    t.poly(G[4], 1, 5, 11, 1, 16, 15, 5, 19, edge=INK)
    t.poly(R[1], 3, 6, 10, 3, 14, 14, 6, 17)
    t.path(R[3], 4, 6, 6, 5)
    t.path(G[5], 2, 6, 5, 16)
    t.poly(G[4], 7, 1, 20, 2, 19, 21, 6, 20, edge=INK)
    t.poly(B[1], 9, 3, 18, 4, 17, 18, 8, 17)
    t.path(G[6], 8, 2, 15, 3)
    t.path(G[2], 7, 19, 18, 20, 19, 6)
    t.path(B[3], 9, 4, 14, 5)
    t.path(B[3], 16, 17, 11, 16)
    t.poly(G[3], 13, 5, 14, 9, 17, 10, 14, 11, 13, 15, 12, 11,
           9, 10, 12, 9)
    t.path(G[5], 13, 6, 13, 12)
    t.path(G[6], 10, 10, 14, 10)
    t.dot(G[3], 10, 7)
    t.dot(G[4], 16, 13)
    t.save("cards")


def flag():
    t = Tile()
    t.path(INK, 4, 2, 4, 20, width=3)
    t.path(G[3], 4, 2, 4, 20)
    t.rect(INK, 2, 19, 6, 21)
    t.path(G[3], 3, 19, 5, 19)
    t.poly(R[3], 5, 4, 11, 2, 16, 4, 21, 3, 18, 9, 21, 13, 15, 15,
           10, 12, 5, 14, edge=INK)
    t.poly(R[1], 12, 4, 15, 5, 18, 5, 16, 11, 18, 13, 15, 14, 12, 12)
    t.path(G[4], 6, 5, 11, 3, 15, 5, 19, 4)
    t.path(G[3], 6, 12, 10, 11, 15, 13, 19, 12)
    t.path(R[4], 7, 6, 10, 5)
    t.path(R[4], 16, 6, 15, 10)
    t.poly(G[5], 10, 6, 12, 8, 10, 10, 8, 8)
    t.poly(G[4], 4, 0, 6, 2, 4, 4, 2, 2, edge=G[0])
    t.dot(G[6], 4, 1)
    t.save("flag")


def crest():
    t = Tile(36, 42)
    # The paired wing feathers are drawn in mirrored steps and fork at the tail.
    t.poly(G[2], 0, 6, 10, 4, 17, 0, 18, 0, 25, 4, 35, 6, 34, 19, 32, 27,
           27, 34, 18, 41, 17, 41, 8, 34, 3, 27, 1, 19, edge=INK)
    t.path(G[4], 1, 7, 11, 5, 17, 1, 18, 1, 24, 5, 34, 7)
    t.path(G[5], 1, 7, 2, 19, 4, 27, 9, 33, 17, 39)
    t.path(G[4], 34, 7, 33, 19, 31, 27, 26, 33, 18, 39)
    t.poly(B[1], 3, 9, 11, 7, 17, 4, 18, 4, 24, 7, 32, 9, 31, 20, 29, 26,
           24, 32, 18, 37, 17, 37, 11, 32, 6, 26, 4, 20, edge=G[0])
    t.poly(B[0], 18, 5, 24, 8, 31, 10, 30, 20, 28, 26, 23, 32, 18, 36)
    t.path(B[2], 4, 10, 12, 8, 17, 5)
    t.path(B[2], 6, 21, 7, 25, 12, 31, 17, 35)
    t.path(B[2], 29, 21, 28, 25, 23, 31, 18, 35)
    t.poly(G[4], 17, 7, 18, 9, 20, 10, 18, 11, 17, 13, 16, 11, 14, 10, 16, 9)
    t.dot(G[6], 17, 10)
    for mirror in (False, True):
        def flip(points):
            return [35-v if mirror and i%2 == 0 else v for i,v in enumerate(points)]
        t.poly(G[2], *flip((5, 12, 11, 14, 16, 19, 17, 24, 13, 22, 11, 21,
                            8, 18, 11, 19, 7, 16, 10, 17)))
        t.poly(G[4] if not mirror else G[3],
               *flip((5, 11, 12, 14, 17, 19, 17, 23, 12, 21, 10, 19, 13, 20,
                      8, 16, 11, 17)))
        t.path(G[5], *flip((5, 11, 11, 14, 16, 19)))
        t.poly(G[3], *flip((17, 22, 18, 25, 12, 30, 15, 25)))
        t.path(G[5], *flip((17, 23, 12, 30)))
        for x,y in ((2, 8), (5, 26), (11, 34), (13, 5)):
            t.dot(G[6], 35-x if mirror else x, y)
    t.poly(G[4], 17, 16, 19, 16, 22, 18, 19, 18, 19, 22, 17, 26,
           16, 21, 16, 18)
    t.path(G[6], 16, 18, 17, 16, 19, 16)
    t.dot(G[0], 19, 17)
    t.save("banner")


def lamp():
    t = Tile()
    t.poly(G[2], 9, 0, 12, 0, 14, 3, 11, 5, 7, 4, edge=INK)
    t.path(G[5], 10, 1, 12, 2)
    t.rect(INK, 5, 6, 16, 18)
    t.poly(G[3], 3, 7, 8, 3, 13, 3, 18, 7, 18, 8, 3, 8, edge=INK)
    t.path(G[5], 5, 6, 9, 4, 12, 4)
    t.path(G[1], 13, 5, 16, 7)
    t.rect(R[2], 7, 9, 14, 16)
    t.rect(R[4], 8, 10, 13, 16)
    t.path(G[3], 6, 9, 6, 16)
    t.path(G[2], 15, 9, 15, 16)
    t.poly(G[4], 9, 16, 8, 13, 10, 9, 11, 11, 12, 10, 13, 14, 12, 16)
    t.rect(G[6], 10, 12, 11, 15)
    t.poly(G[2], 5, 17, 16, 17, 18, 20, 3, 20, edge=INK)
    t.path(G[5], 6, 18, 12, 18)
    for x, dx in ((3, -1), (18, 1)):
        t.path(G[4], x, 11, x+2*dx, 10)
        t.path(G[3], x, 14, x+dx, 15)
    t.save("lamp")


def snow():
    t = Tile()
    # Six arms made of three crossing axes, each tipped with a pair of barbs.
    arms = []
    for dy in (-1, 1):
        arms.extend([(11, 10, 11, 10+dy*9), (8, 10+dy*8, 11, 10+dy*5, 14, 10+dy*8)])
        for dx in (-1, 1):
            arms.extend([(11, 10, 11+dx*8, 10+dy*5),
                         (11+dx*8, 10+dy*2, 11+dx*5, 10+dy*3, 11+dx*5, 10+dy*6)])
    for colour, w in ((INK, 3), (A[2], 2), (A[4], 1)):
        for arm in arms:
            t.path(colour, *arm, width=w)
    t.poly(A[5], 11, 6, 14, 10, 11, 14, 8, 10)
    t.poly(A[3], 11, 8, 13, 10, 11, 12, 9, 10)
    t.dot(A[6], 11, 10)
    t.save("ice")


def leaf():
    t = Tile()
    t.poly(V[2], 19, 1, 18, 6, 19, 10, 17, 9, 18, 12, 14, 16, 10, 17, 6, 17,
           4, 14, 5, 9, 8, 6, 8, 8, 11, 4, 15, 3, edge=INK)
    t.poly(V[3], 5, 14, 6, 10, 9, 8, 12, 5, 17, 3, 13, 9, 7, 15)
    t.path(V[5], 6, 11, 10, 8, 12, 5, 16, 4)
    t.path(V[4], 7, 14, 10, 11, 12, 8)
    t.path(V[1], 9, 14, 14, 13, 17, 11)
    t.path(V[4], 9, 13, 14, 12, 16, 10)
    t.path(V[4], 7, 16, 11, 15)
    t.path(INK, 2, 20, 7, 15, width=3)
    t.path(V[6], 2, 20, 11, 11, 16, 5)
    t.save("leaf")


def bell():
    t = Tile()
    t.rect(G[3], 8, 1, 13, 6, INK)
    t.path(G[5], 9, 2, 12, 2)
    t.rect(G[0], 10, 3, 11, 4)
    t.rect(G[3], 8, 16, 13, 20, INK)
    t.path(G[5], 9, 18, 11, 18)
    t.poly(G[2], 2, 15, 4, 13, 5, 8, 8, 5, 13, 5, 16, 8, 17, 13, 19, 15,
           19, 17, 2, 17, edge=INK)
    t.poly(G[3], 5, 14, 7, 8, 9, 6, 12, 6, 13, 13)
    t.path(G[1], 14, 8, 15, 13, 16, 14)
    t.path(G[5], 6, 13, 8, 8, 10, 6, 12, 6)
    t.path(G[4], 7, 13, 10, 8)
    t.path(G[1], 4, 14, 17, 14)
    t.path(G[5], 3, 15, 15, 15)
    t.path(G[3], 4, 16, 17, 16)
    t.save("bell")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for glyph in (grain, logs, buckler, cards, flag, crest, lamp, snow, leaf, bell):
        glyph()
