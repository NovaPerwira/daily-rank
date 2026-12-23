"""Small drawing library for UML activity diagrams (swimlanes) and DFDs, built on the Daily Rank FigCraft kit."""
from lr import TH, F, T, ico, chip

INK = "#1B1A2E"


def _t(text, size=10, style="Medium", color=None, **p):
    return ("text", text, {"fontFamily": "Poppins", "fontSize": size, "fontStyle": style, "fill": color or INK, **p}, [])


def label(x, y, text, color=None, size=9, style="SemiBold", w=None):
    kw = dict(x=x, y=y)
    return ("text", text, {"fontFamily": "Poppins", "fontSize": size, "fontStyle": style, "fill": color or TH["text2"], **kw}, [])


def seg(x1, y1, x2, y2, color):
    if abs(y1 - y2) < 0.5:   # horizontal
        return F("Line", [], x=min(x1, x2), y=y1 - 1, width=max(abs(x2 - x1), 2), height=2, fill=color, sizingH="fixed", sizingV="fixed")
    return F("Line", [], x=x1 - 1, y=min(y1, y2), width=2, height=max(abs(y2 - y1), 2), fill=color, sizingH="fixed", sizingV="fixed")


def head(x, y, dx, dy, color):
    """Arrowhead whose tip is at (x, y) pointing in direction (dx, dy)."""
    name = {(0, 1): "chevD", (0, -1): "chevU", (1, 0): "chevR", (-1, 0): "back"}[(dx, dy)]
    off = {(0, 1): (-8, -15), (0, -1): (-8, -1), (1, 0): (-15, -8), (-1, 0): (-1, -8)}[(dx, dy)]
    n = ico(name, 16, color, 3)
    n[2].update(x=x + off[0], y=y + off[1])
    return n


def poly(points, color=None, arrow=True, both=False):
    color = color or TH["text2"]
    out = []
    for (x1, y1), (x2, y2) in zip(points, points[1:]):
        out.append(seg(x1, y1, x2, y2, color))
    if arrow:
        (x1, y1), (x2, y2) = points[-2], points[-1]
        d = (0 if abs(x2 - x1) < 0.5 else (1 if x2 > x1 else -1), 0 if abs(y2 - y1) < 0.5 else (1 if y2 > y1 else -1))
        out.append(head(x2, y2, *d, color))
    if both:
        (x1, y1), (x2, y2) = points[1], points[0]
        d = (0 if abs(x2 - x1) < 0.5 else (1 if x2 > x1 else -1), 0 if abs(y2 - y1) < 0.5 else (1 if y2 > y1 else -1))
        out.append(head(x2, y2, *d, color))
    return out


def box(x, y, w, h, text, fill=None, stroke=None, radius=12, size=10, bold=False, sw=1.5):
    return F("Action", [_t(text, size, "SemiBold" if bold else "Medium", textAlign="center", sizingH="fill")], x=x, y=y, width=w, height=h,
             fill=fill or "#FFFFFF", stroke=stroke or TH["primary"], strokeWeight=sw, cornerRadius=radius, padding=[4, 8, 4, 8],
             layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False)


def diamond(x, y, w, h, text):
    path = f"M{w / 2} 0L{w} {h / 2}L{w / 2} {h}L0 {h / 2}Z"
    shape = ("vector", "Decision", {"_path": path, "_x": 0, "_y": 0, "_w": w, "_h": h, "fill": TH["warning"][:7] + "22", "stroke": TH["warning"][:7], "strokeWeight": 1.5,
                                     "strokeJoin": "round"}, [])
    label_box = F("Label", [_t(text, 9, "SemiBold", textAlign="center", sizingH="fill")], x=w * 0.16, y=h * 0.18, width=w * 0.68, height=h * 0.64,
                  layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False)
    return F("Decision", [shape, label_box], x=x, y=y, width=w, height=h, sizingH="fixed", sizingV="fixed", clip=False)


def dot(x, y, kind):
    if kind == "start":
        return F("Start", [], x=x - 13, y=y - 13, width=26, height=26, fill=INK, cornerRadius=13, sizingH="fixed", sizingV="fixed")
    inner = F("In", [], x=5, y=5, width=16, height=16, fill=INK, cornerRadius=8, sizingH="fixed", sizingV="fixed")
    return F("End", [inner], x=x - 13, y=y - 13, width=26, height=26, fill="#FFFFFF", stroke=INK, strokeWeight=2, cornerRadius=13, sizingH="fixed", sizingV="fixed", clip=False)


LANE_COLORS = ["#EDEBFA", "#E8F7F1", "#FFF3DD", "#FCE7EF"]


def activity(title, subtitle, lanes, nodes, edges, lane_w=310, row_h=98, top=165, left=24):
    """nodes: id -> (lane, row, kind, text[, dx]); kinds: start, end, action, decision.
    edges: (from, to[, label[, mode]]); mode: None (auto) | 'L' (leave a decision sideways, then drop) | 'side' (straight sideways)."""
    pos = {}
    maxrow = 0
    for nid, spec in nodes.items():
        lane, row, kind, text = spec[:4]
        dx = spec[4] if len(spec) > 4 else 0
        cx, cy = left + lane * lane_w + lane_w / 2 + dx, top + row * row_h
        w, h = {"action": (190, 56), "decision": (176, 84), "start": (26, 26), "end": (26, 26)}[kind]
        pos[nid] = (cx, cy, w, h, kind, text)
        maxrow = max(maxrow, row)
    W = left * 2 + len(lanes) * lane_w
    H = top + (maxrow + 1) * row_h + 30
    kids = [label(left, 26, title, INK, 20, "SemiBold"), label(left, 58, subtitle, TH["text2"], 11, "Medium")]
    for i, name in enumerate(lanes):
        x = left + i * lane_w
        kids.append(F("Lane", [], x=x, y=96, width=lane_w, height=H - 96 - 10, fill=LANE_COLORS[i % 4] + "66", stroke=LANE_COLORS[i % 4], cornerRadius=14, sizingH="fixed", sizingV="fixed"))
        kids.append(F("LaneHead", [_t(name, 11, "SemiBold", textAlign="center", sizingH="fill")], x=x, y=96, width=lane_w, height=28, fill=LANE_COLORS[i % 4], cornerRadius=14,
                      layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed"))
    ecolor = "#55536B"
    for e in edges:
        a, b = pos[e[0]], pos[e[1]]
        lab = e[2] if len(e) > 2 else None
        mode = e[3] if len(e) > 3 else None
        ax, ay, aw, ah = a[:4]
        bx, by, bw, bh = b[:4]
        if mode == "L":   # sideways out of a, then down into b
            sx = ax + aw / 2 if bx > ax else ax - aw / 2
            pts = [(sx, ay), (bx, ay), (bx, by - bh / 2)] if by > ay else [(sx, ay), (bx, ay), (bx, by + bh / 2)]
            lp = (sx + (4 if bx > ax else -34), ay - 15)
        elif mode == "side" or abs(ay - by) < 1:
            sx, ex = (ax + aw / 2, bx - bw / 2) if bx > ax else (ax - aw / 2, bx + bw / 2)
            pts = [(sx, ay), (ex, by)]
            lp = (min(sx, ex) + 4, ay - 15)
        elif abs(ax - bx) < 1:
            pts = [(ax, ay + ah / 2), (bx, by - bh / 2)] if by > ay else [(ax, ay - ah / 2), (bx, by + bh / 2)]
            lp = (ax + 5, ay + ah / 2 + 2)
        elif by > ay:
            ym = (ay + ah / 2 + by - bh / 2) / 2
            pts = [(ax, ay + ah / 2), (ax, ym), (bx, ym), (bx, by - bh / 2)]
            lp = (ax + 5, ay + ah / 2 + 1)
        else:   # back edge: around the right side
            xo = max(ax + aw / 2, bx + bw / 2) + 34
            pts = [(ax + aw / 2, ay), (xo, ay), (xo, by), (bx + bw / 2, by)]
            lp = (ax + aw / 2 + 4, ay - 15)
        kids += poly(pts, ecolor)
        note = None
        if lab and ":" in lab and b[4] == "end":      # "Tidak: hasilnya" -> short label on the line, outcome beside the end dot
            lab, note = [p.strip() for p in lab.split(":", 1)]
        if lab:
            kids.append(label(lp[0], lp[1], lab, "#B45309" if lab.lower().startswith(("tidak", "tdk")) else TH["green"] if lab.lower().startswith("ya") else TH["text2"]))
        if note:
            lane_right = left + (int((bx - left) // lane_w) + 1) * lane_w
            nx = min(bx - 22, lane_right - 8 - 5.3 * len(note))
            kids.append(label(nx, by + 18, note, "#B45309", 9, "Medium"))
    for nid, (cx, cy, w, h, kind, text) in pos.items():
        if kind in ("start", "end"):
            kids.append(dot(cx, cy, kind))
        elif kind == "decision":
            kids.append(diamond(cx - w / 2, cy - h / 2, w, h, text))
        else:
            kids.append(box(cx - w / 2, cy - h / 2, w, h, text))
    return F(title, kids, x=0, y=0, width=W, height=H, fill="#FFFFFF", cornerRadius=24, layout="none", sizingH="fixed", sizingV="fixed", clip=False)


# ---------------- DFD ----------------
def entity(x, y, w, h, text):
    return F("Entity", [_t(text, 11, "SemiBold", textAlign="center", sizingH="fill")], x=x, y=y, width=w, height=h, fill="#FFF3DD", stroke="#B45309", strokeWeight=2, cornerRadius=4,
             padding=[4, 8, 4, 8], layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False)


def process(x, y, w, h, num, text, r=None):
    return F("Process", [_t(num, 11, "Bold", TH["primary"], textAlign="center", sizingH="fill"), _t(text, 10, "SemiBold", textAlign="center", sizingH="fill")], x=x, y=y, width=w, height=h,
             fill="#EDEBFA", stroke=TH["primary"], strokeWeight=2, cornerRadius=r if r is not None else (min(w, h) // 2 if w < 150 else 26), padding=[6, 10, 6, 10], layout="vertical", gap=2,
             mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False)


def store(x, y, w, h, sid, text):
    return F("Store", [F("Id", [_t(sid, 10, "Bold", TH["green"], textAlign="center", sizingH="fill")], width=34, height=h, layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed",
                         sizingV="fixed", stroke=TH["green"], strokeWeight=1.5),
                      _t(text, 10, "Medium", sizingH="fill")], x=x, y=y, width=w, height=h, fill="#E8F7F1", layout="horizontal", gap=8, crossAlign="center", padding=[0, 10, 0, 0],
             sizingH="fixed", sizingV="fixed", clip=False, stroke=TH["green"], strokeWeight=1.5)


def flow(points, text=None, at=None, both=False, color=None):
    out = poly(points, color or "#55536B", arrow=True, both=both)
    if text:
        if at is None:
            (x1, y1), (x2, y2) = max(zip(points, points[1:]), key=lambda s: abs(s[1][0] - s[0][0]) + abs(s[1][1] - s[0][1]))
            at = ((x1 + x2) / 2 - 6 * len(text) / 2.2, (y1 + y2) / 2 - 16) if abs(y1 - y2) < 1 else ((x1 + x2) / 2 + 6, (y1 + y2) / 2 - 6)
        out.append(F("FlowLabel", [_t(text, 9, "Medium", "#3F3D56")], x=at[0] - 3, y=at[1] - 2, fill="#FFFFFFF2", cornerRadius=4, padding=[1, 3, 1, 3],
                     layout="horizontal", sizingH="hug", sizingV="hug", clip=False))
    return out


def dfd(title, subtitle, W, H, kids):
    head_ = [label(24, 22, title, INK, 20, "SemiBold"), label(24, 54, subtitle, TH["text2"], 11, "Medium")]
    return F(title, head_ + list(kids), x=0, y=0, width=W, height=H, fill="#FFFFFF", cornerRadius=24, layout="none", sizingH="fixed", sizingV="fixed", clip=False)
