"""Rebuild the 280 x 160 land masks with Python 3 and Pillow.

Run python tools/geography.py to fetch the two pinned Natural Earth archives.
For offline use, pass the directory containing those ZIPs as the only argument.
All game assets are already generated. The game never downloads maps at runtime.

Made with Natural Earth. The land and lake polygons are in the public domain.
https://www.naturalearthdata.com/about/terms-of-use/
https://www.naturalearthdata.com/downloads/50m-physical-vectors/50m-land/
https://www.naturalearthdata.com/downloads/50m-physical-vectors/50m-lakes-reservoirs/
"""

from hashlib import sha256
from io import BytesIO
from pathlib import Path
from struct import iter_unpack, unpack_from
import sys
from urllib.request import urlopen
from zipfile import ZipFile

from PIL import Image, ImageDraw

DEST = Path(__file__).resolve().parents[1] / "prototype" / "maps" / "geography"
SIZE = (280, 160)
SCALE = 8
SOURCE = "https://naturalearth.s3.amazonaws.com/50m_physical/"
ARCHIVES = {
    "land": "0b8e670cf80dce9cbebe2a193bc44ba5602758c22e1fa603980553646d7ff162",
    "lakes": "f28d42c286d96b57a17aac2cbeb432f8c65532c20063495711fbc64e24666df3",
}

# West, south, east, north in longitude and latitude. Regional windows allow
# for shorter east-west distances at higher latitudes. North is always up.
WINDOWS = {
    "world": (-182, -77, 182, 88),
    "europe": (-20, 33, 54, 73),
    "mediterranean": (-10, 27, 41, 49),
    "japan": (121.5, 29.5, 155.0, 46.5),
    "america": (-167, 5, -35, 78),
}


def rings(layer, folder):
    """Decode only 2D polygon records from the pinned ESRI shapefiles."""
    name = f"ne_50m_{layer}"
    filename = name + ".zip"
    if folder:
        archive = (folder / filename).read_bytes()
    else:
        with urlopen(SOURCE + filename, timeout=30) as response:
            archive = response.read()
    if sha256(archive).hexdigest() != ARCHIVES[layer]:
        raise ValueError(f"Unexpected version of {filename}. Check the source before regenerating.")
    with ZipFile(BytesIO(archive)) as z:
        shp = memoryview(z.read(name + ".shp"))

    offset = 100
    while offset < len(shp):
        _, words = unpack_from(">ii", shp, offset)
        offset += 8
        kind, left, bottom, right, top, parts, count = unpack_from("<i4dii", shp, offset)
        if kind != 5:
            raise ValueError("Expected a 2D polygon")
        indices = unpack_from(f"<{parts}i", shp, offset + 44) + (count,)
        start = offset + 44 + parts * 4
        for first, last in zip(indices, indices[1:]):
            points = list(iter_unpack("<dd", shp[start + 16 * first : start + 16 * last]))
            # Exterior rings wind clockwise. Counterclockwise rings are holes.
            hole = sum(x * v - y * u for (x, y), (u, v) in zip(points, points[1:])) > 0
            yield (left, bottom, right, top), points, hole
        offset += words * 2


def rasterize(name, layers):
    west, south, east, north = WINDOWS[name]
    image = Image.new("L", tuple(x * SCALE for x in SIZE))
    brush = ImageDraw.Draw(image)
    dx, dy = image.width / (east - west), image.height / (north - south)

    def project(lon, lat):
        if name == "world":
            # Gently taper the poles so Greenland and Antarctica stay readable.
            lon *= 1.0 - 0.48 * (lat / 90.0) ** 2
        return round((lon - west) * dx), round((north - lat) * dy)

    for color, data in layers:
        for (x0, y0, x1, y1), ring, hole in data:
            if x0 > east or x1 < west or y0 > north or y1 < south:
                continue
            brush.polygon([project(x, y) for x, y in ring], fill=255 - color if hole else color)
    return image.resize(SIZE, Image.Resampling.BOX).point([0] * 108 + [255] * 148)


def main():
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    layers = [(255, list(rings("land", folder))), (0, list(rings("lakes", folder)))]
    DEST.mkdir(parents=True, exist_ok=True)
    for name in WINDOWS:
        land = rasterize(name, layers)
        land.save(DEST / f"{name}.png")
        print(name, land.histogram()[255], "land cells")


if __name__ == "__main__":
    main()
