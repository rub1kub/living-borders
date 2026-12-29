"""Draw the villages and vessels of the northern coast, one logical pixel at a time."""
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw


OUT = Path(__file__).resolve().parents[1] / "prototype" / "art" / "village"


def colors(ramp):
    return tuple("#" + c for c in ramp.split())


# The contours are blue-black, even on warm roofs. Sunlight comes from the upper left.
INK, CHAR, DARK = colors("202b2e 333533 403630")
MASON = colors("394548 536060 7e8275 aca78e d7c9a3 fbe8b9")
TIMBER = colors("382f2a 604435 8f6040 b88753 e4b86f fce2a0")
PLASTER = colors("4c4741 7b6954 b99970 e5c48b ffe5af")
FIRE = colors("c15c26 ffaa37 fff494 fffbd9")
COPPER = colors("64321f 97471f c67a31 e8a446 f9da82 fff3ca")
ROOFS = (
    colors("502c27 823728 a84429 d15b2b ea803b ffba66"),
    colors("222e44 2a425f 375e81 4d80a7 75aac3 c8e6e1"),
    colors("462433 6a2c42 952f4c b4415c de6972 f7b38e"),
    colors("1f3435 25504c 296e64 359176 65b687 bcda97"),
)


class Sprite:
    def __init__(self, w, h):
        self.img = Image.new("RGBA", (w, h))
        self.draw = ImageDraw.Draw(self.img)
        self.rand = Random(122)

    def rect(self, x, y, r, b, color):
        self.draw.rectangle((x, y, r, b), color)

    def box(self, x, y, r, b, color, edge=INK):
        self.draw.rectangle((x, y, r, b), color, edge)

    def dot(self, x, y, color):
        self.draw.point((x, y), color)

    def line(self, x, y, r, b, color):
        self.draw.line((x, y, r, b), color)

    def shade(self, x, y, r, b):
        self.draw.ellipse((x, y, r, b), (15, 26, 24, 104))

    def write(self, filename):
        self.img.save(OUT / (filename + ".png"))

    def pillar(self, x, y, r, b, ramp=MASON):
        """Broken courses of dressed stone and a narrow edge in sunlight."""
        self.box(x, y, r, b, ramp[3])
        side = r - max(1, (r - x) // 4)
        self.rect(side, y + 1, r - 1, b - 1, ramp[1])
        self.line(x + 1, y + 1, x + 1, b - 1, ramp[4])
        self.line(x + 1, b - 1, r - 1, b - 1, ramp[0])
        self.line(x + 1, y + 1, r - 1, y + 1, ramp[1])
        for row in range(y + 2, b - 1, 2):
            for col in range(x + 2 + (row // 2 % 2), side - 1, 3):
                if self.rand.random() < .68:
                    self.line(col, row, col+1, row, self.rand.choice([ramp[2], ramp[4]]))
            if side < r-1:
                self.dot(self.rand.randrange(side, r), row, ramp[2])

    def battlements(self, x, y, r):
        self.box(x, y + 2, r, y + 4, MASON[2])
        self.line(x+1, y+3, r-3, y+3, MASON[4])
        for col in range(x, r-2, 4):
            self.box(col, y, col + 3, y+3, MASON[3] if col < r - 4 else MASON[1])
            self.line(col+1, y+1, col+2, y+1, MASON[5] if col < r - 4 else MASON[3])
            self.dot(col + 1, y + 3, MASON[3])

    def tiles(self, x, y, r, b, ridge_left, ridge_right, ramp):
        """Rows of tiles on a pitched roof, cropped to pixel-stepped hips."""
        for j in range(y, b+1):
            t = (j-y)/(b-y)
            a = round(ridge_left * (1-t) + x*t)
            d = round(ridge_right * (1-t) + r*t)
            mid = round(ridge_right*(1-t) + (r-max(2, (r-x)*.29))*t)
            sun = round(ridge_left*(1-t) + (x+max(1, (r-x)*.22))*t)
            if j == y or j == b or d-a < 2:
                self.line(a, j, d, j, INK)
                continue
            self.line(a, j, d, j, INK)
            self.line(a+1, j, d-1, j, ramp[3 if (j-y)%2 else 2])
            if sun > a:
                self.line(a + 1, j, sun, j, ramp[4 if (j-y)%3 else 3])
            for col in range(a+2+(j-y)%3, mid, 3):
                self.dot(col, j, ramp[self.rand.choice([2, 3, 4])])
            if mid < d:
                self.line(mid, j, d-1, j, ramp[1 if (j-y)%2 else 0])
                self.dot(mid, j, ramp[2])
            if j < b-1 and (j-y)%3 != 0:
                self.dot(a + 1, j, ramp[5])
            if j == y+1:
                self.line(a+1, j, d-1, j, ramp[5])
        self.line(x+1, b-1, r-1, b-1, ramp[1])
        self.line(x+1, b-1, x+(r-x)//2, b-1, ramp[2])

    def slit(self, x, y, n=3, lit=True):
        self.line(x, y, x, y+n-1, "#141f24")
        if lit:
            self.dot(x, y+1, FIRE[2])
            if n > 3:
                self.dot(x, y+2, FIRE[1])
        self.dot(x, y+n, MASON[4])

    def chimney(self, x, y):
        self.box(x, y+1, x+3, y+6, MASON[2])
        self.line(x+1, y+2, x+1, y+5, MASON[4])
        self.line(x-1, y, x+4, y, INK)
        self.line(x, y+1, x+3, y+1, DARK)
        self.line(x, y+1, x+1, y+1, TIMBER[3])

    def gate(self, x, y, n):
        self.rect(x-2, y+1, x+2, y+n, INK)
        self.line(x-1, y, x+1, y, INK)
        self.rect(x-1, y+2, x+1, y+n-1, TIMBER[1])
        self.line(x-1, y+2, x-1, y+n-1, TIMBER[2])
        self.line(x, y+1, x, y+n-1, TIMBER[0])
        self.dot(x+1, y+n-2, COPPER[4])
        for a in (-1, 1):
            self.line(x+3*a, y+2, x+3*a, y+n-1, MASON[4])
            self.dot(x+2*a, y, MASON[5])
        self.line(x-2, y+n, x+2, y+n, MASON[2])

    def steeple(self, x, y, r, b, roof, tip=8):
        c = (x+r)//2
        self.pillar(x, y+tip, r, b)
        self.line(x-1, y+tip+1, r+1, y+tip+1, DARK)
        self.line(x, y+tip+2, r-1, y+tip+2, MASON[2])
        self.tiles(x-1, y, r+1, y+tip, c, c, roof)
        self.dot(c, y-1, COPPER[4])
        self.dot(c, y, DARK)
        for j in range(y+tip+3, b-3, 6):
            for i in range(x+2, r-1, 3):
                self.slit(i, j, 3, j == y+tip+3)
        self.line(x, b-3, r, b-3, MASON[1])
        self.line(x+1, b-2, r-2, b-2, MASON[3])


def keep(i):
    roof = ROOFS[i]
    s = Sprite(44, 40)
    s.shade(0, 30, 43, 39)
    s.shade(3, 31, 40, 38)
    s.pillar(5, 19, 37, 36)
    s.chimney(29, 10)
    s.rect(29, 15, 32, 18, INK)
    s.rect(30, 15, 31, 18, MASON[2])
    s.line(30, 15, 30, 18, MASON[4])
    s.steeple(12, 2, 26, 26, roof, 10)
    s.dot(19, 0, INK)
    s.line(13, 20, 25, 20, MASON[1])
    s.line(13, 21, 25, 21, MASON[4])
    s.pillar(8, 23, 34, 36)
    s.tiles(5, 18, 37, 26, 12, 32, roof)
    for x in (12, 15, 28, 31):
        s.slit(x, 28, 4)
    for x in (12, 27):
        s.box(x, 22, x+3, 24, DARK)
        s.line(x+1, 21, x+2, 21, INK)
        s.line(x+1, 22, x+2, 22, roof[4])
        s.line(x+1, 23, x+2, 23, FIRE[2])
    s.steeple(1, 12, 10, 34, roof, 9)
    s.steeple(33, 13, 42, 34, roof, 9)
    s.pillar(14, 27, 28, 38)
    s.tiles(12, 20, 30, 28, 21, 21, roof)
    s.gate(21, 30, 7)
    for x in (16, 26):
        s.slit(x, 30, 4, False)
    s.line(17, 38, 25, 38, MASON[1])
    s.line(16, 39, 26, 39, CHAR)
    s.line(19, 27, 23, 27, DARK)
    s.line(20, 28, 22, 28, COPPER[4])
    s.dot(21, 29, COPPER[3])
    s.write(f"keep{i}")


def town(i):
    roof = ROOFS[i]
    s = Sprite(26, 23)
    s.shade(0, 18, 25, 22)
    s.chimney(16, 2)
    s.pillar(1, 12, 23, 21, PLASTER)
    s.tiles(0, 6, 25, 14, 5, 19, roof)
    s.line(1, 15, 22, 15, TIMBER[1])
    for x in (3, 6, 17, 20):
        s.slit(x, 16, 3)
    s.steeple(3, 2, 9, 19, roof, 7)
    s.pillar(8, 14, 18, 22)
    s.tiles(7, 9, 19, 16, 13, 13, roof)
    s.gate(13, 16, 5)
    s.dot(13, 13, FIRE[2])
    s.write(f"town{i}")


def house(i):
    roof = ROOFS[i]
    s = Sprite(18, 17)
    s.shade(1, 12, 17, 16)
    s.chimney(11, 1)
    s.box(1, 9, 16, 15, PLASTER[3])
    s.rect(13, 10, 15, 14, PLASTER[1])
    s.line(1, 11, 16, 11, TIMBER[2])
    for x in (2, 7, 12):
        s.line(x, 10, x, 14, TIMBER[1])
    s.box(8, 11, 11, 15, TIMBER[2])
    s.line(10, 12, 10, 14, TIMBER[1])
    s.dot(9, 13, COPPER[4])
    s.box(3, 11, 6, 14, FIRE[1])
    s.line(4, 12, 5, 12, FIRE[2])
    s.tiles(0, 3, 17, 10, 5, 12, roof)
    s.line(5, 6, 5, 8, DARK)
    s.line(4, 7, 6, 7, DARK)
    s.dot(5, 7, PLASTER[4])
    s.line(8, 15, 11, 15, MASON[2])
    s.write(f"house{i}")


def store():
    s = Sprite(22, 19)
    s.shade(0, 13, 21, 18)
    s.pillar(1, 8, 20, 16, TIMBER)
    s.box(3, 10, 9, 16, TIMBER[1])
    s.line(4, 11, 8, 15, TIMBER[3])
    s.line(8, 11, 4, 15, TIMBER[3])
    s.line(6, 11, 6, 15, TIMBER[2])
    s.box(11, 10, 16, 15, INK)
    s.line(12, 12, 15, 12, FIRE[1])
    s.line(14, 11, 14, 13, TIMBER[0])
    s.tiles(0, 1, 21, 9, 4, 16, MASON)
    for x, c in zip((2, 5, 8, 11, 14, 17),
                    (PLASTER, COPPER, PLASTER, COPPER, PLASTER, COPPER)):
        s.rect(x, 8, x+2, 10, c[2])
        s.line(x, 9, x+2, 9, c[4])
        s.line(x, 10, x+1, 10, c[3])
        s.line(x, 11, x+1, 11, DARK)
    for x, y in ((16, 11), (13, 13), (17, 14)):
        s.box(x, y, x+4, y+4, TIMBER[2])
        s.line(x+1, y+1, x+3, y+1, TIMBER[4])
        s.line(x+1, y+3, x+3, y+1, TIMBER[3])
    s.write("store")


def tower():
    s = Sprite(18, 24)
    s.shade(0, 19, 17, 23)
    s.pillar(1, 16, 16, 22)
    s.pillar(3, 6, 14, 20)
    s.gate(8, 15, 6)
    for x in (5, 8, 11):
        s.slit(x, 9, 4, x == 8)
    s.pillar(2, 3, 15, 8)
    s.battlements(1, 1, 16)
    for x in (3, 7, 11, 14):
        s.line(x, 6, x, 7, TIMBER[0])
    s.line(2, 20, 4, 20, MASON[2])
    s.line(12, 20, 14, 20, MASON[2])
    s.write("tower")


def windmill():
    s = Sprite(26, 30)
    s.shade(2, 25, 25, 29)
    s.pillar(4, 23, 22, 28)
    s.draw.polygon(((8, 9), (18, 9), (21, 26), (5, 26)), PLASTER[3], INK)
    s.draw.polygon(((15, 10), (17, 10), (20, 25), (16, 25)), PLASTER[1])
    s.line(8, 15, 6, 25, PLASTER[4])
    for row in (13, 18, 20):
        s.line(6, row, 20, row, TIMBER[1])
    s.gate(12, 21, 6)
    s.tiles(5, 3, 21, 12, 13, 13, ROOFS[0])
    s.rect(4, 18, 21, 19, TIMBER[0])
    s.line(4, 18, 19, 18, TIMBER[3])
    s.slit(13, 14, 3)
    cx, cy = 12, 12
    for b in range(4):
        dx = (1, 1, -1, -1)[b]
        dy = (-1, 1, 1, -1)[b]
        def xy(distance, cross=0):
            return cx + dx*distance - dy*cross, cy + dy*distance + dx*cross
        s.line(cx, cy, *xy(10), INK)
        sail = (xy(3), xy(9), xy(9, 2), xy(3, 2))
        s.draw.polygon(sail, PLASTER[4], DARK)
        s.line(*xy(3, 1), *xy(9, 1), PLASTER[3])
        for i in (5, 8):
            s.dot(*xy(i, 1), TIMBER[3])
    s.box(cx-1, cy-1, cx+1, cy+1, TIMBER[4])
    s.write("mill")


def beacon():
    s = Sprite(28, 42)
    s.shade(1, 35, 27, 41)
    s.pillar(2, 34, 25, 39)
    s.pillar(5, 32, 22, 38)
    # A stone breakwater at the foot of the light.
    s.draw.polygon(((9, 11), (18, 11), (21, 36), (6, 36)), MASON[3], INK)
    for row in range(12, 36):
        off = (row-12)//8
        s.line(16 + off, row, 17 + off, row, MASON[1])
        s.dot(10-off, row, MASON[4])
        if row % 3 == 1:
            s.line(12, row, 13, row, MASON[2])
    for base, width in ((21, 4), (29, 6)):
        s.rect(13-width, base, 14+width, base+2, ROOFS[0][2])
        s.line(13-width, base, 16, base, ROOFS[0][4])
        s.rect(16+width//3, base, 14+width, base+2, ROOFS[0][0])
    for y in (17, 24):
        s.slit(12, y, 3)
    s.gate(13, 31, 6)
    s.pillar(7, 12, 20, 16)
    s.box(5, 11, 22, 14, TIMBER[1])
    s.line(6, 12, 18, 12, COPPER[4])
    s.box(8, 8, 19, 11, DARK)
    s.line(10, 9, 17, 9, COPPER[4])
    for x, y in ((1, 36), (5, 37), (19, 36), (22, 35)):
        s.box(x, y, x+4, y+3, MASON[1])
        s.line(x+1, y, x+3, y, MASON[3])
    s.write("beacon_cold")
    glow = Image.new("RGBA", s.img.size)
    d = ImageDraw.Draw(glow)
    for r in range(12, 3, -1):
        d.ellipse((13-r, 6-r, 13+r, 6+r), (255, 156, 42, round(130*(1-r/12)**2)))
    s.img.alpha_composite(glow)
    for x, top, bottom in [(9, 6, 8), (10, 4, 8), (11, 5, 8), (12, 4, 9),
                           (13, 2, 9), (14, 3, 9), (15, 5, 8), (16, 4, 8), (17, 6, 8)]:
        s.line(x, top, x, bottom, FIRE[0])
        s.line(x, top+1, x, bottom, FIRE[1])
        if top+2 <= bottom:
            s.line(x, top+2, x, bottom, FIRE[2])
    s.dot(14, 0, FIRE[2])
    s.dot(18, 3, FIRE[1])
    s.dot(12, 1, FIRE[1])
    s.line(13, 6, 13, 9, FIRE[3])
    s.line(11, 11, 16, 11, FIRE[0])
    s.write("beacon")


def boat():
    s = Sprite(18, 20)
    s.shade(0, 16, 16, 19)
    s.line(7, 0, 7, 16, TIMBER[0])
    s.line(8, 0, 8, 15, TIMBER[3])
    s.line(4, 0, 7, 0, ROOFS[0][0])
    s.line(2, 1, 6, 1, ROOFS[0][4])
    s.dot(5, 2, ROOFS[0][1])
    s.draw.polygon(((0, 14), (1, 17), (4, 18), (13, 18), (17, 14), (14, 14),
                    (11, 15), (4, 15)), TIMBER[1], INK)
    s.line(2, 15, 14, 15, TIMBER[3])
    s.line(5, 16, 12, 16, TIMBER[2])
    s.line(1, 14, 7, 3, DARK)
    s.line(8, 4, 16, 14, DARK)
    s.draw.polygon(((4, 4), (11, 4), (14, 7), (14, 11), (12, 13), (2, 13),
                    (4, 9)), PLASTER[4], INK)
    s.line(12, 7, 12, 11, PLASTER[3])
    s.line(13, 8, 13, 11, PLASTER[2])
    s.line(4, 12, 12, 12, PLASTER[2])
    s.line(3, 4, 12, 4, DARK)
    s.line(5, 5, 10, 5, PLASTER[3])
    s.draw.polygon(((7, 7), (9, 8), (8, 10), (6, 9)), ROOFS[0][3])
    s.write("boat")


def tiny(filename, pattern):
    # Small figures favour a continuous silhouette and a single bright patch.
    table = dict(k=INK, d=DARK, o=TIMBER[1], w=TIMBER[3], a=TIMBER[4],
                 s=PLASTER[2], l=PLASTER[4], r=ROOFS[0][2], R=ROOFS[0][4],
                 b=ROOFS[1][1], B=ROOFS[1][4])
    rows = pattern.split()
    s = Sprite(len(rows[0]), len(rows))
    for y, row in enumerate(rows):
        assert len(row) == s.img.width
        for x, col in enumerate(row):
            if col != ".":
                s.dot(x, y, table[col])
    s.write(filename)


def travellers():
    tiny("cart", """
        ..ddd......d.d.
        .dllld....ddwdd
        dlllssd..ddwawk
        dllsssd..kwwwdd
        dwowowkkdawwo.k
        ddkdkkkdwwood..
        .dwkd..kdodd...
        .dkod..k..kd...
        ..kk...k...k...
    """)
    hat = """
        .kkk.
        krRRk
        krokk
        kols.
        .dk..
        kBbbk
    """
    tiny("person0", hat + """
        sBbks
        .ddd.
        .k.k.
    """)
    tiny("person1", hat + """
        .Bbs.
        .ddk.
        ..k.k
    """)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    for nation in range(4):
        keep(nation)
        town(nation)
        house(nation)
    store()
    tower()
    windmill()
    beacon()
    boat()
    travellers()
