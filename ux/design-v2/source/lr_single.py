"""Build ONE FigCraft file for Daily Rank: pages Blueprint, Desain Terang, Desain Gelap, Diagram."""
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
import lr
from lr import LIGHT, DARK, set_theme, T
import lr_build as B
import lr_diagram as D
import lr_md
import lr_uml_diagrams as UA
import lr_uml_dfd as UD
import lr_uml_dfd3 as UD3
import lr_v3 as V3
import lr_v4 as V4
import lr_v5 as V5
import lr_v6 as V6
from fc import FC

REPO = "C:/Users/novap/Downloads/Flutter/daily-rank"
OUT = "C:/Users/novap/figcraft-app/DailyRank/Daily-Rank.figcraft"
DOCS = [("Blueprint · Indeks", "blueprint/README.md"), ("01 · Fondasi produk", "blueprint/01-fondasi.md"), ("02 · Target market", "blueprint/02-target-market.md"),
        ("03 · Model bisnis", "blueprint/03-model-bisnis.md"), ("04 · Go-to-market dan fase rilis", "blueprint/04-go-to-market.md"),
        ("05 · Risiko, privasi, kepatuhan", "blueprint/05-risiko-kepatuhan.md"), ("06 · Peta fitur dan alur logika", "blueprint/06-peta-fitur-dan-alur.md"),
        ("07 · Diagram Activity dan DFD", "blueprint/07-diagram-activity-dfd.md"), ("08 · Kritik dan rekomendasi fitur", "blueprint/08-kritik-dan-rekomendasi-fitur.md"),
        ("09 · Blueprint v3 Tutup Hari dan DFD", "blueprint/09-blueprint-v3-tutup-hari-dan-dfd.md"),
        ("10 · Alasan masuk dan sistem gamifikasi", "blueprint/10-alasan-masuk-dan-gamifikasi.md"),
        ("Arsitektur · Skala dan keandalan", "architecture/scale-and-reliability.md")]
X, GAP = B.X, B.GAP


def new_page(fc, name, bg):
    pid = fc.run("page.add", name=name)["id"]
    fc.run("page.setBackground", color=bg)
    return pid


def screens(fc, theme, th, label_color):
    set_theme(th)
    y0 = 0
    for label, fns in B.FLOWS:
        nodes = []
        for fn in V5.remap(fns):
            try:
                nodes.append(fn())
            except Exception as e:  # noqa: BLE001
                print("BUILD-ERR", fn, e)
        rowh = max(n[2]["height"] for n in nodes)
        start = len(lr.cmds)
        lr.emit(T(label, 20, "SemiBold", label_color, sizingH="hug"), geom={"x": 0, "y": y0 - 48})
        fc.batch(lr.cmds[start:])
        for c, n in enumerate(nodes):
            n[2].update(x=c * X, y=y0)
            start = len(lr.cmds)
            lr.emit(n)
            try:
                fc.batch(lr.cmds[start:])
                print("ok", theme, n[1], flush=True)
            except Exception as e:  # noqa: BLE001
                print("FAIL", theme, n[1], str(e)[:200], flush=True)
        y0 += rowh + GAP
    for label, fns in (("I · Desain v3/v4: Tutup Hari, gamifikasi yang terasa, Tahap Kebebasan", V5.remap(V4.V3_FIXED)), ("J · Alasan masuk (R), gamifikasi (Q) dan hub Capaian", list(V4.NEW_SCREENS) + [V5.capaian]), ("K · Sebar dari mulut ke mulut (W): kartu, ajak teman, Cerita Uangku, komunitas", V6.SCREENS)):
        nodes = [fn() for fn in fns]
        rowh = max(n[2]["height"] for n in nodes)
        start = len(lr.cmds)
        lr.emit(T(label, 20, "SemiBold", label_color, sizingH="hug"), geom={"x": 0, "y": y0 - 48})
        fc.batch(lr.cmds[start:])
        for c, n in enumerate(nodes):
            n[2].update(x=c * X, y=y0)
            start = len(lr.cmds)
            lr.emit(n)
            fc.batch(lr.cmds[start:])
            print("ok", theme, n[1], flush=True)
        y0 += rowh + GAP


def diagrams(fc):
    set_theme(LIGHT)
    y0 = 0
    for fn in (D.feature_map, D.data_flow, V5.nav_map):
        node = fn()
        node[2].update(x=0, y=y0)
        start = len(lr.cmds)
        lr.emit(node)
        fc.batch(lr.cmds[start:])
        print("ok diagram", node[1], flush=True)
        y0 += node[2]["height"] + 120


def uml(fc):
    """Activity diagrams (4 per row) then DFDs (level 0 and 1, then the two level-2 decompositions)."""
    set_theme(LIGHT)
    rows = [UA.ACTIVITIES[:4], UA.ACTIVITIES[4:], UD.DFDS[:2], UD.DFDS[2:]]
    y0 = 0
    for fns in rows:
        nodes = [fn() for fn in fns]
        x = 0
        for node in nodes:
            node[2].update(x=x, y=y0)
            start = len(lr.cmds)
            lr.emit(node)
            fc.batch(lr.cmds[start:])
            print("ok uml", node[1], flush=True)
            x += node[2]["width"] + 120
        y0 += max(n[2]["height"] for n in nodes) + 140
    # DFD v3 (fokus Tutup Hari): Level 1 sendiri, lalu dua Level 2 sebaris
    for fns in (UD3.DFDS_V3[:1], UD3.DFDS_V3[1:]):
        x = 0
        nodes = [fn() for fn in fns]
        for node in nodes:
            node[2].update(x=x, y=y0)
            start = len(lr.cmds)
            lr.emit(node)
            fc.batch(lr.cmds[start:])
            print("ok uml", node[1], flush=True)
            x += node[2]["width"] + 120
        y0 += max(n[2]["height"] for n in nodes) + 140


def blueprint(fc):
    x = 0
    for name, rel in DOCS:
        md = open(f"{REPO}/{rel}", encoding="utf8").read()
        fid, n = lr_md.render_doc(fc, md, x, 0, name)
        print("ok doc", name, n, "blocks", flush=True)
        x += lr_md.DOC_W + 80


def build():
    fc = FC()
    fc.run("file.new")
    fc.run("page.rename", name="Blueprint")
    fc.run("page.setBackground", color="#26263A")
    blueprint(fc)
    p_light = new_page(fc, "Desain · Terang", "#E6E5EF")
    screens(fc, "light", LIGHT, "#14171F")
    new_page(fc, "Desain · Gelap", "#08090C")
    screens(fc, "dark", DARK, "#FFFFFF")
    new_page(fc, "Diagram", "#E6E5EF")
    diagrams(fc)
    new_page(fc, "Diagram UML", "#E6E5EF")
    uml(fc)
    fc.run("page.select", id=1)
    fc.run("view.zoomFit")
    fc.run("file.saveAs", path=OUT)
    print("saved", OUT)


if __name__ == "__main__":
    build()
