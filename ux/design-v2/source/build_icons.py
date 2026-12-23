"""Convert downloaded Lucide SVGs (ISC) into one {our_name: path-data} module. Reads the folder given as argv[1]."""
import sys, os, xml.etree.ElementTree as ET
src = sys.argv[1]
MAP = dict(home="house", list="list", target="target", chart="chart-column", user="user", plus="plus", arrowUp="arrow-up",
  arrowDown="arrow-down", swap="arrow-left-right", wallet="wallet", bell="bell", search="search", check="check",
  chevR="chevron-right", chevD="chevron-down", back="chevron-left", close="x", camera="camera", upload="upload",
  download="download", flame="flame", star="star", trophy="trophy", lock="lock", gear="settings", calendar="calendar",
  receipt="receipt", bank="landmark", card="credit-card", piggy="piggy-bank", book="book-open", shield="shield-check",
  eye="eye", link="link", trash="trash-2", edit="pencil", info="info", tag="tag", clock="clock", bolt="zap", globe="globe",
  file="file-text", mail="mail", sync="refresh-cw", bag="shopping-bag", coffee="coffee", car="car", bulb="lightbulb",
  sparkle="sparkles", send="send", mic="mic", scan="scan-line", chest="gift", sword="swords", snow="snowflake",
  medal="medal", crown="crown", lightning="zap", chevU="chevron-up")
import re
NUM = re.compile(r"[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?")
def absolute_start(d):
    """A standalone path's first moveto is absolute, but once paths are joined a lowercase m would be relative to the previous
    end point. Make the first pair absolute and keep any implicit pairs after it relative (as 'l'), which is what SVG means."""
    if d[:1] != "m":
        return d
    nums = list(NUM.finditer(d))
    if len(nums) < 2:
        return d
    a, b = nums[0], nums[1]
    head = f"M{a.group()} {b.group()}"
    rest = d[b.end():]
    if rest.strip() and not rest.lstrip()[:1].isalpha():
        rest = "l" + rest
    return head + rest

f = lambda v: float(v)
def conv(el):
    t = el.tag.split('}')[-1]; a = el.attrib
    if t == "path":
        d = a["d"].strip()
        return absolute_start(d)
    if t == "circle":
        cx, cy, r = f(a["cx"]), f(a["cy"]), f(a["r"])
        return f"M{cx-r} {cy}A{r} {r} 0 1 0 {cx+r} {cy}A{r} {r} 0 1 0 {cx-r} {cy}Z"
    if t == "ellipse":
        cx, cy, rx, ry = f(a["cx"]), f(a["cy"]), f(a["rx"]), f(a["ry"])
        return f"M{cx-rx} {cy}A{rx} {ry} 0 1 0 {cx+rx} {cy}A{rx} {ry} 0 1 0 {cx-rx} {cy}Z"
    if t == "rect":
        x, y, w, h = f(a.get("x", 0)), f(a.get("y", 0)), f(a["width"]), f(a["height"])
        rx = f(a.get("rx", a.get("ry", 0))); ry = f(a.get("ry", a.get("rx", 0)))
        if not rx and not ry: return f"M{x} {y}H{x+w}V{y+h}H{x}Z"
        return (f"M{x+rx} {y}H{x+w-rx}A{rx} {ry} 0 0 1 {x+w} {y+ry}V{y+h-ry}A{rx} {ry} 0 0 1 {x+w-rx} {y+h}"
                f"H{x+rx}A{rx} {ry} 0 0 1 {x} {y+h-ry}V{y+ry}A{rx} {ry} 0 0 1 {x+rx} {y}Z")
    if t == "line": return f"M{a['x1']} {a['y1']}L{a['x2']} {a['y2']}"
    if t in ("polyline", "polygon"):
        pts = a["points"].replace(",", " ").split()
        d = "M" + " ".join(pts[:2]) + "".join(f"L{pts[i]} {pts[i+1]}" for i in range(2, len(pts), 2))
        return d + ("Z" if t == "polygon" else "")
    return None
out = {}
for ours, lu in MAP.items():
    root = ET.parse(os.path.join(src, lu + ".svg")).getroot()
    ds = [d for d in (conv(e) for e in root.iter()) if d]
    out[ours] = "".join(ds)
from svgpathtools import parse_path
bbox = {}
for k, d in out.items():
    x0, x1, y0, y1 = parse_path(d).bbox()
    bbox[k] = (float(round(float(x0), 3)), float(round(float(y0), 3)), float(round(float(x1 - x0), 3)), float(round(float(y1 - y0), 3)))
with open("lucide_paths.py", "w", encoding="utf8") as fh:
    fh.write('"""Icon path data converted from Lucide (https://lucide.dev, ISC License, Copyright (c) Lucide Icons and Contributors)."""\n')
    fh.write("PATHS = {\n" + "".join(f"    {k!r}: {v!r},\n" for k, v in out.items()) + "}\n")
print(len(out), "icons")
with open("lucide_paths.py", "a", encoding="utf8") as fh:
    fh.write("# (x, y, width, height) of each path inside the 24x24 viewBox, so icons keep their proportions\n")
    fh.write("BBOX = {\n" + "".join(f"    {k!r}: {v!r},\n" for k, v in bbox.items()) + "}\n")
