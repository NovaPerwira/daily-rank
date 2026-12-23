"""Build the Daily Rank design in the running FigCraft app (light + dark)."""
import os
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
import lr
from lr import LIGHT, DARK, set_theme, T, emit
import lr_a as A
import lr_b as B
import lr_c as G
import lr_d as H
import lr_diagram as D
from fc import FC

OUT = "C:/Users/novap/figcraft-app/liferank"
X, GAP = 450, 140

FLOWS = [
    ("A1 · Masuk: welcome, assessment, login", [lambda: A.welcome(0), lambda: A.welcome(1), lambda: A.welcome(2), A.assess_q, A.assess_result, A.login]),
    ("A2 · Daftar dan setup", [A.register, lambda: A.setup(1), lambda: A.setup(2), lambda: A.setup(3), lambda: A.setup(4), A.beranda_empty]),
    ("B1 · Inti: Beranda dan transaksi", [G.beranda_gamified, A.transaksi, A.catat, A.transfer, A.detail, B.rekening]),
    ("B2 · Rekening, tinjauan, impor", [B.rekonsiliasi, B.antrean, B.impor, B.autocapture, B.sumber]),
    ("C · Tujuan dan kebebasan finansial", [B.tujuan, B.anggaran, B.utang, B.kebebasan, B.kekayaan, B.mingguan]),
    ("D · Progres dan profil", [B.progres, B.profil, B.fitur]),
    ("E · Gamifikasi (kebiasaan sehat, bukan kekayaan)", [G.misi, G.papan, G.pencapaian, G.boss, G.karakter, G.streak]),
    ("F · Toast, rank, asisten AI dan pencatatan cerdas", [G.toast_xp, G.naik_rank, G.asisten, lambda: G.asisten_state("quota"), lambda: G.asisten_state("thin"), G.scan,
                                                           G.scan_hasil, G.catat_teks]),
    ("H · Sumber otomatis: notifikasi (bisa dimatikan), impor, Web3 wallet", [H.sumber_hub, H.notif_aktif, H.notif_nonaktif, H.riwayat_impor, H.web3_aktif, H.web3_belum, H.transaksi_sumber]),
]


def build(themes=(("light", LIGHT), ("dark", DARK)), only=None):
    fc = FC()
    fc.run("file.new")
    ids = []
    y0 = 0
    for tname, th in themes:
        set_theme(th)
        os.makedirs(f"{OUT}/{tname}", exist_ok=True)
        for label, fns in FLOWS:
            nodes = []
            for fn in fns:
                try:
                    nodes.append(fn())
                except Exception as e:  # noqa: BLE001
                    print("BUILD-ERR", fn, e)
            if only and not any(only in n[1] for n in nodes):
                continue
            rowh = max(n[2]["height"] for n in nodes)
            start = len(lr.cmds)
            lr.emit(T(f"{tname.upper()} · {label}", 20, "SemiBold", "#FFFFFF", sizingH="hug"), geom={"x": 0, "y": y0 - 48})
            try:
                fc.batch(lr.cmds[start:])
            except Exception as e:  # noqa: BLE001
                print("LABEL-ERR", e)
            for c, n in enumerate(nodes):
                n[2].update(x=c * X, y=y0)
                start = len(lr.cmds)
                lr.emit(n)
                try:
                    res = fc.batch(lr.cmds[start:])
                    ids.append((tname, n[1], res[0]["id"], n[2]["height"]))
                    print("ok", tname, n[1], len(res), flush=True)
                except Exception as e:  # noqa: BLE001
                    print("FAIL", tname, n[1], str(e)[:300], flush=True)
            y0 += rowh + GAP
        for fn in (D.feature_map, D.data_flow):
            node = fn()
            node[2].update(x=0, y=y0)
            start = len(lr.cmds)
            lr.emit(node)
            try:
                res = fc.batch(lr.cmds[start:])
                ids.append((tname, node[1], res[0]["id"], node[2]["height"]))
                print("ok", tname, node[1], len(res), flush=True)
            except Exception as e:  # noqa: BLE001
                print("FAIL", tname, node[1], str(e)[:300], flush=True)
            y0 += node[2]["height"] + GAP
        y0 += 200
    fc.run("view.zoomFit")
    fc.run("file.saveAs", path="C:/Users/novap/figcraft-app/daily-rank-liferank.figcraft")
    for tname, name, nid, h in ids:
        safe = name.replace(" ", "_").replace("(", "").replace(")", "")
        fc.call("ui.render", {"ids": [nid], "scale": 1, "path": f"{OUT}/{tname}/{safe}.png"})
    return ids


if __name__ == "__main__":
    only = sys.argv[1] if len(sys.argv) > 1 else None
    themes = (("light", LIGHT),) if "--light" in sys.argv else (("light", LIGHT), ("dark", DARK))
    build(themes, only if only and not only.startswith("--") else None)
