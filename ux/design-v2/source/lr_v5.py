"""Daily Rank v5: arsitektur navigasi yang jelas.

4 tab + aksi Catat di tengah:
  Hari ini : Tutup Hari (rumah kebiasaan harian)
  Catatan  : Transaksi | Perlu ditinjau | Rekening
  Jalur    : Peta | Tujuan | Anggaran | Utang | Kekayaan
  Capaian  : level, misi, peti, liga, teman, lencana, streak, karakter (hub baru)
  Profil   : lewat avatar di kanan atas (akun, sumber otomatis, pengingat, fitur lanjutan, mode gelap)
Setiap halaman tab punya header seragam (judul besar + satu kalimat tujuan + sub-navigasi). Halaman dalam memakai appbar dengan tombol kembali,
dan tetap menampilkan tab induknya. Alur layar penuh (Tutup Hari, Cek saldo, perayaan, onboarding) tanpa bilah tab.
"""
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
import lr
from lr import (TH, F, T, ico, row, col, circle, badge_icon, card, chip, tone, progress, appbar, scr, hero_card, subnav, page_header, me_avatar)
import lr_a as A
import lr_b as B
import lr_c as G
import lr_v3 as V
import lr_v4 as V4

CATATAN = ["Transaksi", "Perlu ditinjau", "Rekening"]
JALUR = ["Peta", "Tujuan", "Anggaran", "Utang", "Kekayaan"]


def retab(node, active, new_first=None, drop=0, name=None):
    """Bungkus ulang sebuah layar: ganti `drop` elemen awal dengan `new_first`, dan pasang bilah tab dengan tab aktif `active` (None = tidak ada yang aktif)."""
    k, nm, props, kids = node
    content = kids[0]
    ck = (list(new_first) if new_first is not None else []) + list(content[3])[drop:]
    pad = list(content[2]["padding"])
    if any(c[1] == "Bottom Nav" for c in kids):
        pad[2] -= 84
    pad[2] += 84
    new_content = (content[0], content[1], {**content[2], "padding": pad}, ck)
    rest = [c for c in kids[1:] if c[1] != "Bottom Nav"]
    nav = lr.navbar(active, y=props["height"] - 84)
    status = [c for c in rest if c[1] == "Status Bar"]
    mid = [c for c in rest if c[1] != "Status Bar"]
    return (k, name or nm, props, [new_content] + mid + [nav] + status)


def circ(icn):
    return circle(44, TH["card"], [ico(icn, 18)], stroke=TH["border"])


# ---------- Catatan ----------
def catatan_transaksi():
    return retab(A.transaksi(), "Transaksi", [page_header("Catatan", "Semua uang masuk dan keluar", circ("search")), subnav("catatan", CATATAN, 0)], drop=1)


def catatan_antrean():
    return retab(B.antrean(), "Transaksi", [page_header("Catatan", "3 item dari notifikasi dan impor menunggu kamu", None), subnav("catatan", CATATAN, 1)], drop=1)


def catatan_rekening():
    return retab(B.rekening(), "Transaksi", [page_header("Catatan", "Saldo dan kecocokan tiap rekening", circ("plus")), subnav("catatan", CATATAN, 2)], drop=1)


# ---------- Jalur ----------
def jalur_head(idx, sub):
    return [page_header("Jalur", sub, None), subnav("jalur", JALUR, idx)]


def jalur_tujuan():
    return retab(B.tujuan(), "Tujuan", jalur_head(1, "Tabung untuk yang kamu mau"), drop=2)


def jalur_anggaran():
    return retab(B.anggaran(), "Tujuan", jalur_head(2, "Batas pengeluaran bulan ini"), drop=2)


def jalur_utang():
    return retab(B.utang(), "Tujuan", jalur_head(3, "Utang dan cicilanmu"), drop=2)


def jalur_kekayaan():
    return retab(B.kekayaan(), "Tujuan", jalur_head(4, "Aset dikurangi utang"), drop=1)


def jalur_kebebasan():
    return retab(B.kebebasan(), "Tujuan", [appbar("Kebebasan finansial")], drop=2)


# ---------- Capaian (hub baru) ----------
def capaian():
    def tile(icn, color, title, status):
        return card(badge_icon(icn, color, 40, 12, 20), T(title, 13, "SemiBold"), T(status, 11, "Regular", TH["text2"], sizingH="fill"), pad=14, gap=8, sizingH="fill")
    hero = hero_card(row(chip("Level 7", "#FFFFFF26", "#FFFFFF", 10), chip("Terjaga", "#FFFFFF26", "#FFFFFF", 10), gap=8, sizingH="hug"),
                     row(V4.ring(72, .84, "#FFB347", "#FFFFFF33", 6, circle(52, "#FFFFFF26", [T("7", 24, "SemiBold", "#FFFFFF")])),
                         col(T("252 / 300 XP", 18, "SemiBold", "#FFFFFF"), T("48 XP lagi ke Level 8", 12, "Regular", "#FFFFFFCC"), gap=2, sizingH="fill"), gap=16, crossAlign="center"),
                     progress(.84, "#FFB347", 8, "#FFFFFF33"), gap=12)
    today = card(row(badge_icon("chest", TH["gold"], 44, 14, 24), col(T("Peti Harian", 14, "SemiBold"), T("Selesaikan 3 misi untuk membukanya · 2 / 3", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                     chip("Buka", TH["primary"], TH["onPrimary"], 11)), pad=14)
    grid = [row(tile("target", TH["primary"], "Misi", "2 dari 3 hari ini"), tile("trophy", TH["gold"], "Liga", "Peringkat 7 dari 30"), gap=12, crossAlign="min"),
            row(tile("user", "#14B8A6", "Teman streak", "12 hari bersama"), tile("medal", TH["gold"], "Lencana", "4 dari 12 diraih"), gap=12, crossAlign="min"),
            row(tile("flame", TH["gold"], "Streak", "42 hari tertutup"), tile("sparkle", TH["green"], "Karakter", "Kosmetik dan tema"), gap=12, crossAlign="min")]
    how = card(row(ico("info", 18, TH["primary"]), col(T("Cara kerjanya", 13, "SemiBold"), T("XP hanya dari kebiasaan, bukan dari besar uang.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                   ico("chevR", 16, TH["muted"])), pad=14, fill=TH["primarySoft"], stroke=TH["primarySoft"])
    def link(icn, color, title, sub):
        return row(badge_icon(icn, color, 40, 12, 20), col(T(title, 13, "SemiBold"), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=0, sizingH="fill"), ico("chevR", 16, TH["muted"]), gap=12)
    bersama = card(T("Bersama", 14, "SemiBold"), link("user", TH["primary"], "Ajak teman", "Kalian sama-sama dapat hadiah"), link("sparkle", TH["gold"], "Cerita Uangku", "Ringkasan November tanpa nominal"),
                   link("globe", "#14B8A6", "Komunitas", "Grup kecil, template, tanya jawab"), pad=14, gap=12)
    body = [page_header("Capaian", "Level, misi, dan hadiah dari kebiasaanmu", me_avatar()), hero, today] + grid + [bersama, how]
    return scr("Q-00 Capaian", 0, 0, body, "Progres", h=1300)


# ---------- Halaman dalam Capaian: appbar + tab induk tetap terlihat ----------
def capaian_misi():
    return retab(G.misi(), "Progres", [appbar("Misi harian")], drop=1)


def capaian_papan():
    return retab(G.papan(), "Progres", [appbar("Papan peringkat")], drop=1)


def capaian_pencapaian():
    return retab(G.pencapaian(), "Progres", [appbar("Lencana")], drop=1)


def capaian_boss():
    return retab(G.boss(), "Progres", [appbar("Tagihan bulan ini")], drop=1)


def capaian_karakter():
    return retab(G.karakter(), "Progres", [appbar("Karakter")], drop=1)


def capaian_streak():
    return retab(G.streak(), "Progres", [appbar("Streak")], drop=1)


def ringkasan_minggu():
    return retab(V.progres(), "Progres", [appbar("Ringkasan minggu")], drop=1)


def profil():
    return retab(B.profil(), None, [appbar("Profil")], drop=1)


REPLACE = {A.transaksi: catatan_transaksi, B.antrean: catatan_antrean, B.rekening: catatan_rekening, B.tujuan: jalur_tujuan, B.anggaran: jalur_anggaran, B.utang: jalur_utang,
           B.kekayaan: jalur_kekayaan, B.kebebasan: jalur_kebebasan, G.misi: capaian_misi, G.papan: capaian_papan, G.pencapaian: capaian_pencapaian, G.boss: capaian_boss,
           G.karakter: capaian_karakter, G.streak: capaian_streak, B.profil: profil, V.progres: ringkasan_minggu}


def remap(fns):
    """Ganti pembuat layar lama dengan versi v5 (nama frame sama) dan buang layar yang digantikan hub Capaian."""
    return [REPLACE.get(fn, fn) for fn in fns if fn is not B.progres]


# ---------- Diagram arsitektur navigasi ----------
def nav_map():
    def page(t, sub=None):
        return F("Page", [T(t, 12, "SemiBold", sizingH="fill")] + ([T(sub, 10, "Regular", TH["text2"], sizingH="fill")] if sub else []), fill=TH["card"], stroke=TH["border"],
                 cornerRadius=10, padding=[8, 10, 8, 10], layout="vertical", gap=1, sizingH="fill", sizingV="hug", clip=False)

    def column(title, sub, color, pages, w=270):
        head = F("Head", [T(title, 15, "SemiBold", "#FFFFFF", sizingH="fill"), T(sub, 11, "Regular", "#FFFFFFCC", sizingH="fill")], fill=color, cornerRadius=14,
                 padding=[12, 14, 12, 14], layout="vertical", gap=2, sizingH="fill", sizingV="hug", clip=False)
        return F(f"Col {title}", [head] + [page(*p) for p in pages], layout="vertical", gap=8, width=w, sizingH="fixed", sizingV="hug", clip=False)
    cols = [column("Hari ini", "Rumah kebiasaan harian", TH["primary"], [("Beranda: Tutup Hari", "XP, misi, peti, minggu ini"), ("Tutup Hari", "layar penuh"), ("Cek saldo 10 detik", "layar penuh"),
                                                                           ("Hari tertutup", "perayaan, layar penuh"), ("Selamat datang kembali", "setelah hilang")]),
            column("Catatan", "Semua uang masuk dan keluar", "#14B8A6", [("Transaksi", "daftar dan filter"), ("Perlu ditinjau", "antrean notifikasi dan impor"), ("Rekening", "saldo dan kecocokan"),
                                                                          ("Detail transaksi", "halaman dalam"), ("Catat, Transfer, Scan, Impor", "dari tombol Catat")]),
            column("Jalur", "Menuju bebas finansial", TH["green"], [("Peta", "tahap 1 sampai 6, quest"), ("Tujuan", "dana darurat, liburan"), ("Anggaran", "batas bulanan"), ("Utang", "cicilan"),
                                                                    ("Kekayaan", "aset dikurangi utang"), ("Tahap dan Kebebasan finansial", "rincian")]),
            column("Capaian", "Level, misi, hadiah", TH["gold"], [("Hub Capaian", "level, misi, liga, teman, lencana"), ("Misi harian", None), ("Liga mingguan", "opt-in"), ("Teman streak", "opt-in"),
                                                                    ("Lencana, Streak, Karakter", None), ("Peti dan Naik level", "layar penuh")]),
            column("Profil", "Lewat avatar kanan atas", "#64748B", [("Akun dan karakter", None), ("Sumber otomatis", "notifikasi, impor, wallet"), ("Pengingat dan pemicu", None),
                                                                      ("Fitur lanjutan", "modul opsional"), ("Mode gelap, privasi, ekspor", None)])]
    bar = F("Legend", [T("Bilah bawah: Hari ini · Catatan · [ + Catat ] · Jalur · Capaian", 13, "SemiBold", sizingH="fill"),
                       T("Profil dibuka dari avatar. Halaman dalam memakai tombol kembali dan tetap menampilkan tab induknya; alur layar penuh tidak menampilkan bilah tab.", 12, "Regular", TH["text2"], sizingH="fill")],
            fill=TH["card"], stroke=TH["border"], cornerRadius=14, padding=16, layout="vertical", gap=4, sizingH="fill", sizingV="hug", clip=False)
    body = F("Cols", cols, layout="horizontal", gap=16, crossAlign="min", sizingH="hug", sizingV="hug", clip=False)
    return F("Arsitektur navigasi v5", [T("Arsitektur navigasi v5", 22, "SemiBold", sizingH="hug"), T("Empat tab dan satu aksi. Setiap halaman punya satu tab induk.", 13, "Regular", TH["text2"], sizingH="hug"), bar, body],
             fill=TH["bg"], padding=32, layout="vertical", gap=16, width=1500, height=900, sizingH="fixed", sizingV="fixed", clip=False, cornerRadius=24)
