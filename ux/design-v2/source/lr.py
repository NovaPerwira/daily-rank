"""Daily Rank (life_rank) design kit for FigCraft: theme-aware components, Poppins, vector icons.

Palette values mirror lib/core/theme/app_colors.dart (Palette.light / Palette.dark).
"""
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")

LIGHT = dict(dark=False, bg="#F7F8FA", surface="#FFFFFF", card="#FFFFFF", border="#ECEEF2", fill="#F0F2F5",
             primary="#3629B7", primaryLight="#5655B9", primaryDark="#2A1F94", primarySoft="#EDEBFA",
             onPrimary="#FFFFFF", text="#14171F", text2="#898989", muted="#979797", nav="#FFFFFF",
             navInactive="#6B7180", green="#1FB57F", gold="#E08A1E", danger="#FF4267", warning="#FFAF2A",
             shadow="#14171F0D")
DARK = dict(dark=True, bg="#0F1115", surface="#16181D", card="#1A1D23", border="#272B33", fill="#21252C",
            primary="#8A80FF", primaryLight="#ABA5FF", primaryDark="#5655B9", primarySoft="#26234A",
            onPrimary="#080B1E", text="#F2F3FC", text2="#E4E6F7B3", muted="#E4E6F799", nav="#16181D",
            navInactive="#9BA1AE", green="#3DD598", gold="#FFB347", danger="#FF6B6B", warning="#FFB347",
            shadow="#00000000")
HERO = "#3629B7"
FONT = "Poppins"
TH = dict(LIGHT)
cmds = []
_n = [0]


def set_theme(t):
    TH.clear()
    TH.update(t)


# ---------- icons (original simple 24x24 line paths) ----------
from lucide_paths import PATHS as ICONS, BBOX  # Lucide icons (ISC), see lucide_paths.py


# ---------- node builders ----------
def F(name, kids=(), **props):
    return ("frame", name, props, list(kids))


def _tracking(size):
    """Tracking menurut ukuran (Apple): teks besar dirapatkan, teks kecil sedikit dilonggarkan."""
    if size >= 30:
        return "-2.5%"
    if size >= 22:
        return "-2%"
    if size >= 17:
        return "-1%"
    if size >= 14:
        return "-0.2%"
    return "0%" if size >= 12 else "1%"


def _leading(size, text):
    """Leading berbanding terbalik dengan ukuran: rapat untuk judul, longgar untuk paragraf."""
    if size >= 26:
        return "112%"
    if size >= 17:
        return "125%"
    if len(text) > 30 and size <= 15:
        return "145%"
    return None


def T(text, size=14, style="Regular", color=None, **props):
    if len(text) > 30 and "sizingH" not in props:
        props["sizingH"] = "fill"
    props.setdefault("letterSpacing", _tracking(size))
    lh = _leading(size, text)
    if lh:
        props.setdefault("lineHeight", lh)
    return ("text", text, {"fontFamily": FONT, "fontSize": size, "fontStyle": style,
                           "fill": color or TH["text"], **props}, [])


def ico(name, size=24, color=None, sw=2, **p):
    """A Lucide icon in a size x size frame. FigCraft scales the path to its box but places it at x + bx (the path's own minimum, not scaled), so x = bx*(k-1) centres it exactly (verified by pixel measurement)."""
    k = size / 24.0
    bx, by, bw, bh = BBOX[name]
    vec = ("vector", name, {"_path": ICONS[name], "_x": bx * (k - 1), "_y": by * (k - 1), "_w": max(bw * k, 0.01), "_h": max(bh * k, 0.01),
                            "fill": "none", "stroke": color or TH["text"], "strokeWeight": max(sw * k, 1.4),
                            "strokeCap": "round", "strokeJoin": "round", **p}, [])
    return F("Icon", [vec], width=size, height=size, sizingH="fixed", sizingV="fixed", clip=False)


def emit(node, parent=None, geom=None):
    kind, label, props, kids = node
    _n[0] += 1
    ref = f"n{_n[0]}"
    p = dict(geom or {})
    props = dict(props)
    if parent is not None:
        p["parent"] = parent if isinstance(parent, int) else {"$ref": parent}
    if kind == "text":
        for k in ("x", "y"):
            if k in props:
                p[k] = props.pop(k)
        p.update(type="text", text=label, props=props)
    elif kind == "vector":
        p.update(type="vector", name=label, x=props.pop("_x"), y=props.pop("_y"), width=props.pop("_w"), height=props.pop("_h"),
                 path=props.pop("_path"), props=props)
    else:
        for k in ("width", "height", "x", "y"):
            if k in props:
                p[k] = props.pop(k)
        if "fill" not in props and "fills" not in props:
            props["fill"] = "none"
        p.update(type="frame", name=label, props=props)
    cmds.append({"command": "node.create", "as": ref, "params": p})
    for k in kids:
        emit(k, ref)
    return ref


def row(*kids, gap=12, **p):
    return F("Row", kids, **{**dict(layout="horizontal", gap=gap, crossAlign="center", sizingH="fill", sizingV="hug",
                                    clip=False), **p})


def col(*kids, gap=8, **p):
    return F("Col", kids, **{**dict(layout="vertical", gap=gap, sizingH="hug", sizingV="hug", clip=False), **p})


def spacer(h=1, fill=False):
    return F("Spacer", [], width=1, height=h, sizingH="fill", sizingV="fill" if fill else "fixed")


def divider():
    return F("Divider", [], width=1, height=1, fill=TH["border"], sizingH="fill", sizingV="fixed")


def circle(size, color, kids=(), **p):
    return F("Circle", kids, width=size, height=size, fill=color, cornerRadius=size // 2, layout="horizontal",
             mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False, **p)


def block(w, h, color, r=8, **p):
    return F("Shape", [], width=w, height=h, fill=color, cornerRadius=r, sizingH="fixed", sizingV="fixed", **p)


def badge_icon(name, color, size=40, r=12, ic=20):
    return F("Icon Badge", [ico(name, ic, color, 2)], width=size, height=size, fill=color[:7] + "26", cornerRadius=r,
             layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed",
             clip=False)


def card(*kids, pad=16, gap=12, r=16, **p):
    st = dict(fill=TH["card"], cornerRadius=r, padding=pad, layout="vertical", gap=gap, sizingH="fill",
              sizingV="hug", stroke=TH["border"], clip=False)
    if not TH["dark"]:
        st["effects"] = [{"type": "dropShadow", "color": "#14171F0A", "offset": [0, 1], "radius": 2},
                         {"type": "dropShadow", "color": TH["shadow"], "offset": [0, 6], "radius": 18}]
    return F("Card", kids, **{**st, **p})


def chip(text, bg=None, fg=None, size=11, **p):
    return F("Chip", [T(text, size, "SemiBold", fg or TH["primary"])], fill=bg or TH["primarySoft"], cornerRadius=999,
             layout="horizontal", padding=[3, 10, 3, 10], mainAlign="center", crossAlign="center", sizingH="hug",
             sizingV="hug", clip=False, **p)


def tone(color):
    return color[:7] + "26"


def status_chip(text, kind):
    c = {"ok": TH["green"], "warn": TH["warning"], "bad": TH["danger"], "info": TH["primary"]}[kind]
    return chip(text, tone(c), c)


def tercatat():
    return chip("Tercatat", TH["fill"], TH["text2"], 10)


def perkiraan():
    return F("Perkiraan", [T("Perkiraan", 10, "SemiBold", TH["warning"])], fill="none", stroke=TH["warning"],
             dashes=[4, 3], cornerRadius=999, layout="horizontal", padding=[2, 9, 2, 9], sizingH="hug", sizingV="hug",
             clip=False)


def btn(label, kind="primary", icon=None, **p):
    if kind == "primary":
        st, fg = dict(fill=TH["primary"]), TH["onPrimary"]
    elif kind == "tonal":
        st, fg = dict(fill=TH["primarySoft"]), TH["primary"]
    elif kind == "danger":
        st, fg = dict(fill=TH["danger"] + "1F"), TH["danger"]
    else:
        st, fg = dict(fill="none", stroke=TH["border"]), TH["text"]
    kids = ([ico(icon, 18, fg, 2)] if icon else []) + [T(label, 15, "SemiBold", fg)]
    return F("Button", kids, cornerRadius=14, padding=[15, 20, 15, 20], layout="horizontal", gap=8,
             mainAlign="center", crossAlign="center", sizingH="fill", sizingV="hug", clip=False, **st, **p)


def field(label, ph, value=False, icon=None, trailing=None, hint=None):
    inner = ([ico(icon, 18, TH["muted"])] if icon else []) + [T(ph, 14, "Regular", TH["text"] if value else TH["muted"],
                                                              sizingH="fill")] + ([trailing] if trailing else [])
    kids = [T(label, 12, "Medium", TH["text2"]),
            F("Input", inner, fill=TH["fill"], cornerRadius=12, padding=[13, 14, 13, 14], layout="horizontal", gap=10,
              crossAlign="center", sizingH="fill", sizingV="hug", clip=False)]
    if hint:
        kids.append(T(hint, 11, "Regular", TH["muted"]))
    return col(*kids, gap=6, sizingH="fill")


def toggle(on):
    c = TH["primary"] if on else TH["border"]
    return F("Switch", [circle(20, "#FFFFFF" if on or not TH["dark"] else TH["muted"])], width=44, height=26, fill=c,
             cornerRadius=13, padding=3, layout="horizontal", mainAlign="max" if on else "min", crossAlign="center",
             sizingH="fixed", sizingV="fixed", clip=False)


def progress(pct, color=None, h=8, track=None):
    color = color or TH["primary"]
    return F("Progress", [F("Fill", [], width=max(4, int(300 * pct)), height=h, fill=color, cornerRadius=h // 2,
                            sizingH="fixed", sizingV="fixed")], width=300, height=h,
             fill=track or TH["fill"], cornerRadius=h // 2, layout="horizontal", sizingH="fill", sizingV="fixed",
             clip=True)


def segmented(labels, active):
    return F("Segments", [F(f"Seg {t}", [T(t, 13, "SemiBold", TH["onPrimary"] if i == active else TH["text2"])],
                            fill=TH["primary"] if i == active else "none", cornerRadius=10, layout="horizontal",
                            mainAlign="center", padding=[9, 0, 9, 0], sizingH="fill", sizingV="hug", clip=False)
                        for i, t in enumerate(labels)],
             fill=TH["fill"], cornerRadius=12, padding=3, layout="horizontal", sizingH="fill", sizingV="hug", clip=False)


def tabs_row(labels, active):
    return row(*[chip(t, TH["primary"] if i == active else TH["fill"], TH["onPrimary"] if i == active else TH["text2"], 12)
                 for i, t in enumerate(labels)], gap=8)


def avatar(initial, color=None, size=40, fs=15):
    return circle(size, color or TH["primary"], [T(initial, fs, "SemiBold", "#FFFFFF")])


def section(title, action=None):
    return row(T(title, 15, "SemiBold"), T(action or "", 12, "Medium", TH["primary"]), mainAlign="spaceBetween")


def tx_row(icon, color, title, sub, amount, kind="out", badge=None):
    amt_c = {"out": TH["text"], "in": TH["green"], "neutral": TH["text2"]}[kind]
    sign = {"out": "−", "in": "+", "neutral": ""}[kind]
    right = col(T(f"{sign}{amount}", 13, "SemiBold", amt_c), *([badge] if badge else []), gap=3, crossAlign="max")
    return row(badge_icon(icon, color, 40, 12, 20),
               col(T(title, 13, "SemiBold"), T(sub, 11, "Regular", TH["text2"]), gap=1, sizingH="fill"), right,
               gap=12)


def appbar(title, right=None, back=True):
    left = circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]) if back else spacer(1)
    return row(left, T(title, 17, "SemiBold", textAlign="center", sizingH="fill"),
               right or F("Sp", [], width=44, height=44, sizingH="fixed", sizingV="fixed"), gap=8)


def idr(n, sign=False):
    s = f"{abs(int(n)):,}".replace(",", ".")
    pre = "−" if n < 0 else ("+" if sign else "")
    return f"{pre}Rp {s}"


# ---------- shell ----------
def statusbar(color=None):
    c = color or TH["text"]
    return F("Status Bar", [T("9:41", 13, "SemiBold", c), row(ico("bolt", 12, c, 2), T("100%", 11, "SemiBold", c), gap=4,
                                                               sizingH="hug")],
             absolute=True, x=0, y=0, width=390, height=44, layout="horizontal", padding=[14, 26, 0, 26],
             mainAlign="spaceBetween", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False)


def navbar(active, y=760):
    """Bilah bawah berbahan kaca. 4 tab + aksi Catat di tengah. Tab aktif: ikon dalam pil + label tebal; yang lain kontras cukup (>= 4,5:1)."""
    items = [("Beranda", "home", "Hari ini"), ("Transaksi", "list", "Catatan"), None, ("Tujuan", "target", "Jalur"), ("Progres", "trophy", "Capaian")]
    kids = []
    for it in items:
        if it is None:
            fab = circle(48, TH["primary"], [ico("plus", 24, TH["onPrimary"], 2.5)],
                         effects=[{"type": "dropShadow", "color": TH["primary"] + "55", "offset": [0, 6], "radius": 14}])
            kids.append(F("Center Add", [fab, T("Catat", 11, "SemiBold", TH["primary"])], layout="vertical", gap=2, mainAlign="center", crossAlign="center",
                          sizingH="fill", sizingV="hug", clip=False))
            continue
        key, ic, label = it
        on = key == active
        c = TH["primary"] if on else TH["navInactive"]
        pill = F("Pill", [ico(ic, 22, c, 2.2 if on else 2)], fill=TH["primarySoft"] if on else "none", cornerRadius=999, width=56, height=30, layout="horizontal",
                 mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False)
        kids.append(F(f"Nav {key}", [pill, T(label, 11, "SemiBold" if on else "Medium", c)], layout="vertical", gap=2, crossAlign="center", sizingH="fill", sizingV="hug", clip=False))
    glass = TH["nav"][:7] + ("A6" if TH["dark"] else "B8")
    return F("Bottom Nav", kids, layout="horizontal", mainAlign="spaceEvenly", crossAlign="center",
             padding=[8, 8, 22, 8], fill=glass, width=390, height=84, sizingH="fixed", sizingV="fixed", absolute=True, x=0, y=y,
             stroke=TH["border"], clip=False, effects=[{"type": "backgroundBlur", "radius": 28}])


def subnav(group, labels, active):
    """Sub-navigasi satu tab (segmen). Segmen aktif terisi; yang lain berpindah ke halaman saudaranya."""
    segs = [F(f"Seg {t}", [T(t, 12, "SemiBold" if i == active else "Medium", TH["onPrimary"] if i == active else TH["text2"])], fill=TH["primary"] if i == active else "none",
              cornerRadius=10, layout="horizontal", mainAlign="center", padding=[8, 2, 8, 2], sizingH="fill", sizingV="hug", clip=False) for i, t in enumerate(labels)]
    return F(f"Subnav:{group}", segs, fill=TH["fill"], cornerRadius=12, padding=3, layout="horizontal", sizingH="fill", sizingV="hug", clip=False)


def me_avatar(size=40):
    """Avatar pengguna di kanan atas halaman tab; membuka Profil."""
    return F("Me", [avatar("R", TH["primary"], size, 15)], layout="horizontal", sizingH="hug", sizingV="hug", clip=False)


def page_header(title, sub=None, right=None):
    """Header halaman tab: judul besar + satu kalimat tujuan halaman + aksi di kanan."""
    left = col(T(title, 26, "SemiBold", sizingH="fill"), *([T(sub, 12, "Regular", TH["text2"], sizingH="fill")] if sub else []), gap=2, sizingH="fill")
    return row(left, *([right] if right is not None else []), gap=12, crossAlign="center")


def scr(name, x, y, body, active=None, h=844, pad=(54, 20, 16, 20), gap=14, hero=False, bg=None, sc=None):
    base = bg or TH["bg"]
    pad = list(pad)
    if active:
        pad[2] += 84  # ruang untuk bilah kaca; konten tetap terlihat di bawahnya saat di-scroll
    kids = [F("Content", body, layout="vertical", gap=gap, padding=pad, sizingH="fill", sizingV="fill", clip=True)]
    kids.append(F("Scroll Edge", [], absolute=True, x=0, y=0, width=390, height=54, sizingH="fixed", sizingV="fixed",
                  fills=[{"type": "gradient", "kind": "linear", "stops": [{"position": 0.0, "color": base}, {"position": 0.8, "color": base}, {"position": 1.0, "color": base[:7] + "00"}],
                          "from": [0.5, 0.0], "to": [0.5, 1.0]}]))
    if active:
        kids.append(navbar(active, y=h - 84))
    kids.append(statusbar(sc or ("#FFFFFF" if hero else None)))
    return F(name, kids, x=x, y=y, width=390, height=h, fill=base, layout="vertical", clip=True, sizingH="fixed",
             sizingV="fixed", stroke=TH["border"], cornerRadius=0)


def hero_card(*kids, gap=10, pad=18, **p):
    return F("Hero Card", kids, fill=HERO, cornerRadius=20, padding=pad, layout="vertical", gap=gap, sizingH="fill",
             sizingV="hug", clip=False,
             effects=[{"type": "dropShadow", "color": HERO + "40", "offset": [0, 10], "radius": 24}], **p)
