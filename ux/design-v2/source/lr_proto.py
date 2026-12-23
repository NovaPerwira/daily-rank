"""Prototipe klik penuh Daily Rank v3 di FigCraft: halaman 'Prototype' dengan layar v3 + layar v2 yang relevan, lengkap dengan interaksi.

Jalankan: python lr_proto.py  (FigCraft harus terbuka dengan Daily-Rank.figcraft). Menambah halaman 'Prototype' dan menyimpan file.
"""
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
import lr
from lr import LIGHT, set_theme, T, col, row, card, chip, ico, badge_icon, spacer, scr, hero_card, TH
import lr_a as A
import lr_b as B
import lr_d as H
import lr_v3 as V
from fc import FC

OUT = "C:/Users/novap/figcraft-app/DailyRank/Daily-Rank.figcraft"
CLICKABLE = {"Button", "Hero Btn", "W Btn", "Ok", "Chip", "Card", "Option"}
X, Y_GAP = 450, 140


# ---------- penandaan elemen yang bisa diklik (sebelum emit) ----------
def has_text(n, text):
    k, label, _, ch = n
    return (k == "text" and label == text) or any(has_text(c, text) for c in ch)


def deepest_clickable(n, text):
    k, label, props, ch = n
    for c in ch:
        if c[0] == "frame" and has_text(c, text):
            r = deepest_clickable(c, text)
            if r is not None:
                return r
    return n if (k == "frame" and label in CLICKABLE and has_text(n, text)) else None


def _rename(parent, target, name):
    kids = parent[3]
    for i, c in enumerate(kids):
        if c is target:
            kids[i] = (c[0], name, c[2], c[3])
            return True
        if _rename(c, target, name):
            return True
    return False


def tag(node, text, name):
    """Ganti nama frame terdalam yang bisa diklik dan memuat teks."""
    target = deepest_clickable(node, text)
    if target is None:
        raise KeyError(f"{node[1]}: tidak ada elemen klik berisi '{text}'")
    if target is node:
        raise KeyError(f"{node[1]}: elemen klik adalah layar itu sendiri untuk '{text}'")
    _rename(node, target, name)


def tag_back(node):
    def is_back(c):
        return c[0] == "frame" and c[1] == "Circle" and any(g[0] == "frame" and g[1] == "Icon" and any(v[1] == "back" for v in g[3]) for g in c[3])

    def walk(parent):
        kids = parent[3]
        for i, c in enumerate(kids):
            if is_back(c):
                kids[i] = (c[0], "Go:back", c[2], c[3])
                return True
            if walk(c):
                return True
        return False
    return walk(node)


# ---------- layar indeks (baru) ----------
def peta():
    def go(icn, title, sub):
        return card(row(badge_icon(icn, TH["primary"], 40), col(T(title, 14, "SemiBold"), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                        ico("chevR", 18, TH["muted"])), pad=14)
    body = [spacer(6),
            hero_card(row(chip("Prototipe v3", "#FFFFFF26", "#FFFFFF", 10), chip("klik tiap layar", "#FFFFFF26", "#FFFFFF", 10), gap=8, sizingH="hug"),
                      T("Daily Rank · Tutup Hari", 24, "SemiBold", "#FFFFFF", sizingH="fill"),
                      T("Pilih skenario. Di dalam layar, ketuk tombol, kartu, atau menu bawah untuk berpindah. Panah kembali berfungsi.", 12, "Regular", "#FFFFFFCC", sizingH="fill")),
            T("Skenario", 15, "SemiBold"),
            go("user", "1 · Pengguna baru", "Onboarding hambatan sampai Beranda"),
            go("check", "2 · Hari biasa", "Beranda, Tutup Hari, Cek saldo, Hari tertutup"),
            go("flame", "3 · Kembali setelah 9 hari", "Sambutan dan pemulihan tanpa rasa bersalah"),
            go("snow", "4 · Mode tenang", "Tanpa streak, XP, dan peringkat"),
            go("send", "5 · Widget dan menu Bagikan", "Tutup Hari dari layar utama dan dari galeri"),
            go("bolt", "6 · Notifikasi otomatis bisa dinonaktifkan", "Profil, Sumber otomatis, saklar on/off"),
            go("bell", "7 · Pengingat dan pemicu", "Jam, gajian, tagihan, widget"),
            go("receipt", "8 · Antrean tinjauan (v2)", "Item dari notifikasi dan impor"),
            spacer(4, True),
            T("Semua angka adalah contoh. Prototipe ini bukan aplikasi yang berjalan.", 10, "Regular", TH["muted"], textAlign="center", sizingH="fill")]
    return scr("P-00 Peta prototipe", 0, 0, body, pad=(54, 20, 20, 20))


SCEN = {"1 · Pengguna baru": "ob_hambatan", "2 · Hari biasa": "beranda", "3 · Kembali setelah 9 hari": "kembali", "4 · Mode tenang": "beranda_tenang",
        "5 · Widget dan menu Bagikan": "widget_bagikan", "6 · Notifikasi otomatis bisa dinonaktifkan": "profil", "7 · Pengingat dan pemicu": "pengingat",
        "8 · Antrean tinjauan (v2)": "antrean"}

SCREENS = [("peta", peta), ("ob_hambatan", V.ob_hambatan), ("ob_jalur", V.ob_jalur), ("beranda", V.beranda), ("beranda_tenang", V.beranda_tenang),
           ("tutup_hari", V.tutup_hari), ("hari_tertutup", V.hari_tertutup), ("cek_saldo", V.cek_saldo), ("kembali", V.kembali), ("tahap", V.tahap),
           ("progres", V.progres), ("pengingat", V.pengingat), ("widget_bagikan", V.widget_bagikan),
           ("transaksi", A.transaksi), ("catat", A.catat), ("tujuan", B.tujuan), ("profil", B.profil), ("fitur", B.fitur), ("antrean", B.antrean),
           ("sumber_hub", H.sumber_hub), ("notif_aktif", H.notif_aktif), ("notif_nonaktif", H.notif_nonaktif)]

NAV = {"Nav Beranda": "beranda", "Nav Transaksi": "transaksi", "Nav Tujuan": "tahap", "Nav Progres": "progres", "Nav Profil": "profil", "Center Add": "catat"}

# layar -> [(teks atau 'Go:back', tujuan)]
WIRES = {
    "peta": list(SCEN.items()),
    "ob_hambatan": [("Go:back", "peta"), ("Lanjut", "ob_jalur")],
    "ob_jalur": [("Go:back", "ob_hambatan"), ("Mulai", "beranda"), ("Isi riwayat 1 bulan dari impor", "sumber_hub")],
    "beranda": [("Tutup Hari  ·  10 detik", "tutup_hari"), ("Cek saldo 10 detik", "cek_saldo"), ("Tahap Kebebasan", "tahap"), ("Minggu ini", "progres")],
    "beranda_tenang": [("Tutup Hari", "tutup_hari"), ("Matikan mode tenang", "beranda")],
    "tutup_hari": [("Go:back", "beranda"), ("Betul semua (1 tersisa)", "hari_tertutup"), ("Tidak ada transaksi lain", "hari_tertutup"), ("Betul", "hari_tertutup")],
    "hari_tertutup": [("Selesai", "beranda")],
    "cek_saldo": [("Go:back", "beranda"), ("Tandai sebagai Tunai", "hari_tertutup"), ("Tidak terperinci (satu baris)", "hari_tertutup"), ("Cari transaksinya", "transaksi")],
    "kembali": [("Tutup 1 hari sekarang", "tutup_hari"), ("Mulai dari awal minggu", "beranda")],
    "tahap": [("Go:back", "beranda"), ("Atur tujuan dana darurat", "tujuan")],
    "pengingat": [("Go:back", "profil")],
    "widget_bagikan": [("Tutup Hari", "tutup_hari"), ("Cek saldo", "cek_saldo"), ("Masukkan ke antrean Tutup Hari", "tutup_hari")],
    "catat": [("Go:back", "beranda"), ("Simpan", "transaksi")],
    "profil": [("Pencatatan otomatis", "sumber_hub"), ("Fitur lanjutan", "fitur")],
    "fitur": [("Go:back", "profil")],
    "sumber_hub": [("Notifikasi bank dan e-wallet", "notif_aktif")],
    "notif_aktif": [("Go:back", "sumber_hub"), ("Tangkap dari notifikasi", "notif_nonaktif")],
    "notif_nonaktif": [("Go:back", "sumber_hub"), ("Tangkap dari notifikasi", "notif_aktif")],
}
HAS_NAV = {"beranda", "beranda_tenang", "tahap", "progres", "transaksi", "tujuan", "profil", "antrean", "sumber_hub"}
START_FLOWS = [("Pengguna baru", "ob_hambatan"), ("Hari biasa", "beranda"), ("Kembali setelah 9 hari", "kembali"), ("Mode tenang", "beranda_tenang"),
               ("Widget dan Bagikan", "widget_bagikan"), ("Notifikasi on/off", "profil"), ("Peta prototipe", "peta")]


def build():
    fc = FC()
    set_theme(LIGHT)
    pid = fc.run("page.add", name="Prototype")["id"]
    fc.run("page.setBackground", color="#E6E5EF")
    nodes = {}
    for key, fn in SCREENS:
        n = fn()
        if any(t == "Go:back" for t, _ in WIRES.get(key, [])) and not tag_back(n):
            print("WARN tidak ada tombol kembali di", key)
        nodes[key] = n
        for text, _ in WIRES.get(key, []):
            if text != "Go:back":
                try:
                    tag(n, text, "Go:" + text)
                except KeyError as e:
                    print("WARN", e)
    ids, per_row = {}, 6
    for i, (key, _) in enumerate(SCREENS):
        n = nodes[key]
        r, c = divmod(i, per_row)
        n[2].update(x=c * X, y=r * (1280 + Y_GAP))
        s = len(lr.cmds)
        lr.emit(n)
        res = fc.batch(lr.cmds[s:])
        ids[key] = res[0]["id"]
        print("ok", key, ids[key], flush=True)
    made, skipped = 0, []
    trans = {"type": "push", "direction": "left"}
    for key in list(WIRES) + [k for k in sorted(HAS_NAV) if k not in WIRES]:
        wires = WIRES.get(key, [])
        pairs = list(wires) + ([(nav, NAV[nav]) for nav in NAV] if key in HAS_NAV else [])
        for sel, dest in pairs:
            name = sel if (sel.startswith("Nav ") or sel in ("Center Add", "Go:back")) else "Go:" + sel
            found = fc.run("node.find", root=ids[key], name=name)["ids"]
            if not found:
                skipped.append((key, sel))
                continue
            fc.run("proto.interaction.add", id=found[0], trigger={"type": "onClick"}, action={"type": "navigate", "dest": ids[dest]}, transition=trans, durationMs=250)
            made += 1
    for name, key in START_FLOWS:
        fc.run("proto.flow.add", start=ids[key], name=name)
    print("interaksi:", made, "dilewati:", skipped)
    fc.run("page.select", id=pid)
    fc.run("view.zoomFit")
    print(fc.run("file.saveAs", path=OUT))
    return ids


if __name__ == "__main__":
    build()
