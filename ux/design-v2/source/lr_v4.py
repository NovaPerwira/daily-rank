"""Daily Rank desain v4: gamifikasi yang TERASA (level, api streak, misi, peti, jalur, liga, teman) dan ALASAN MASUK (onboarding bernilai).

Menggantikan V3-03 Beranda dan V3-06 Hari tertutup dengan versi yang lebih kaya (nama frame tetap, agar prototipe tidak berubah),
dan menambah layar baru R-01..R-06 (alasan masuk) serta Q-01..Q-05 (gamifikasi). Semua angka adalah contoh.
Prinsip ekonomi: XP hanya dari kebiasaan (bukan besar uang), hadiah peti terlihat di muka (tidak acak), streak mingguan yang pemaaf.
"""
import sys
import math
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
from lr import (TH, F, T, ico, row, col, spacer, divider, circle, block, badge_icon, card, chip, tone, tercatat, perkiraan, btn,
                toggle, progress, avatar, appbar, scr, hero_card, HERO, subnav, page_header)
import lr_v3 as V


# ---------- elemen bersama ----------
def ring(size, pct, color, track, sw=6, center=None):
    """Cincin progres (busur dari atas, searah jarum jam) dengan isi di tengah. Dibuat dari path polyline."""
    r, c = (size - sw) / 2.0, size / 2.0

    def pts(p):
        n = max(2, int(80 * p))
        return [(c + r * math.cos(-math.pi / 2 + 2 * math.pi * p * i / n), c + r * math.sin(-math.pi / 2 + 2 * math.pi * p * i / n)) for i in range(n + 1)]

    def vec(name, p, col_):
        xs, ys = [x for x, _ in p], [y for _, y in p]
        d = "M" + " L".join(f"{float(x):.2f} {float(y):.2f}" for x, y in p)
        return ("vector", name, {"_path": d, "_x": 0, "_y": 0, "_w": float(max(max(xs) - min(xs), 0.01)), "_h": float(max(max(ys) - min(ys), 0.01)),
                                 "fill": "none", "stroke": col_, "strokeWeight": sw, "strokeCap": "round", "strokeJoin": "round"}, [])
    kids = [vec("Track", pts(0.999), track), vec("Arc", pts(max(min(pct, 0.999), 0.02)), color)]
    if center is not None:
        kids.append((center[0], center[1], {**center[2], "absolute": True, "x": sw + 4, "y": sw + 4}, center[3]))
    return F("Ring", kids, width=size, height=size, sizingH="fixed", sizingV="fixed", clip=False)


def xp_chip(txt, color=None):
    c = color or TH["gold"]
    return F("XP", [ico("lightning", 12, c, 2.5), T(txt, 11, "SemiBold", c)], fill=tone(c), cornerRadius=999, layout="horizontal", gap=4, padding=[4, 9, 4, 9],
             crossAlign="center", sizingH="hug", sizingV="hug", clip=False)


def streak_pill(txt):
    return F("Streak Pill", [ico("flame", 14, TH["gold"], 2), T(txt, 12, "SemiBold", TH["gold"])], fill=tone(TH["gold"]), cornerRadius=999, layout="horizontal", gap=5,
             padding=[6, 10, 6, 10], crossAlign="center", sizingH="hug", sizingV="hug", clip=False)


def lvl_avatar(level_pct, size=48, initial="R"):
    return ring(size, level_pct, TH["gold"], TH["border"], 4, avatar(initial, TH["primary"], size - 16, 14))


def quest_row(title, sub, xp, state):
    done = state == "done"
    mark = circle(26, TH["green"], [ico("check", 13, "#FFFFFF", 3)]) if done else circle(26, "none", [], stroke=TH["border"], strokeWeight=2)
    return row(mark, col(T(title, 13, "SemiBold", TH["text2"] if done else TH["text"]), T(sub, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), xp_chip(xp, TH["green"] if done else TH["gold"]), gap=12)


def note(txt):
    return row(ico("info", 14, TH["muted"]), T(txt, 10, "Regular", TH["muted"], sizingH="fill"), crossAlign="min", gap=8)


def back_row(pct, label):
    return row(circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]), progress(pct, TH["primary"], 6), T(label, 12, "SemiBold", TH["text2"]), gap=12)


def week_mini():
    return card(row(T("Minggu ini", 13, "SemiBold", sizingH="fill"), streak_pill("5 dari 7")), V.week_dots(["done", "done", "freeze", "done", "done", "todo", "todo"], 26), pad=14, gap=10)


# ---------- Beranda (menggantikan V3-03) ----------
def beranda():
    top = row(F("Me", [lvl_avatar(.84)], layout="horizontal", sizingH="hug", sizingV="hug", clip=False), col(T("Halo, Rahmat", 15, "SemiBold"), T("Level 7 · Terjaga", 11, "Medium", TH["gold"]), gap=0, sizingH="fill"),
              streak_pill("42 hari"), circle(44, TH["card"], [ico("bell", 18)], stroke=TH["border"]), gap=10)
    hero = hero_card(row(T("Hari ini", 12, "Medium", "#FFFFFFCC"), chip("4 item menunggu", "#FFFFFF26", "#FFFFFF", 10), mainAlign="spaceBetween"),
                     row(col(T("Tutup harimu", 26, "SemiBold", "#FFFFFF"), T("10 detik · +25 XP · buka Peti Harian", 12, "Regular", "#FFFFFFCC"), gap=2, sizingH="fill"),
                         circle(56, "#FFFFFF26", [ico("flame", 30, "#FFB347", 2)])),
                     F("Hero Btn", [T("Tutup Hari", 15, "SemiBold", HERO)], fill="#FFFFFF", cornerRadius=14, padding=[14, 20, 14, 20], layout="horizontal",
                       mainAlign="center", sizingH="fill", sizingV="hug", clip=False),
                     row(T("Level 8", 11, "SemiBold", "#FFFFFFCC", sizingH="fill"), T("252 / 300 XP", 11, "SemiBold", "#FFB347")),
                     progress(.84, "#FFB347", 8, "#FFFFFF33"), gap=12)
    quests = card(row(T("Misi hari ini", 14, "SemiBold", sizingH="fill"), T("2 / 3", 12, "SemiBold", TH["primary"]), ico("chest", 20, TH["gold"], 2)),
                  quest_row("Tutup hari ini", "Konfirmasi 4 item", "+10 XP", "todo"), quest_row("Cek saldo 10 detik", "Selesai", "+5 XP", "done"),
                  quest_row("Tinjau antrean sebelum 24 jam", "Selesai", "+5 XP", "done"),
                  row(ico("chest", 16, TH["gold"], 2), T("Selesaikan 3 misi: Peti Harian terbuka (+50 XP, 1 pembeku streak)", 11, "Regular", TH["text2"], sizingH="fill"), gap=8, crossAlign="min"),
                  pad=14, gap=12)
    chest = card(row(badge_icon("chest", TH["gold"], 44, 14, 24), col(T("Peti Mingguan", 14, "SemiBold"), T("Tutup 5 dari 7 hari. Isinya sudah terlihat.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                     T("4 / 5", 13, "SemiBold", TH["gold"])),
                 progress(.8, TH["gold"], 8), row(chip("+120 XP", tone(TH["gold"]), TH["gold"], 10), chip("2 pembeku", TH["primarySoft"], TH["primary"], 10), chip("Tema Fajar", TH["fill"], TH["text2"], 10), gap=6),
                 pad=14, gap=10)
    league = card(row(badge_icon("trophy", TH["gold"], 40), col(T("Liga Perunggu", 14, "SemiBold"), T("Peringkat 7 dari 30 · naik 2 tempat", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                      chip("2 hari lagi", TH["fill"], TH["text2"], 10)),
                  row(avatar("D", "#3B82F6", 28, 11), avatar("N", "#EC4899", 28, 11), avatar("R", TH["primary"], 28, 11), avatar("A", "#14B8A6", 28, 11),
                      T("5 teratas naik ke Liga Perak", 11, "Medium", TH["green"], sizingH="fill"), gap=6), pad=14, gap=10)
    week = card(row(T("Minggu ini", 14, "SemiBold", sizingH="fill"), T("4 dari 7 hari", 12, "SemiBold", TH["primary"])), V.week_dots(["done", "done", "freeze", "done", "today", "todo", "todo"]),
                T("Pembeku streak: 2 tersisa. Hari yang lewat tidak menghapus total hari tertutupmu.", 11, "Regular", TH["text2"], sizingH="fill"), gap=12, pad=14)
    stage = card(row(T("Jalur Kebebasan", 14, "SemiBold", sizingH="fill"), tercatat()),
                 row(circle(34, TH["primarySoft"], [T("3", 14, "SemiBold", TH["primary"])]), col(T("Aman", 14, "SemiBold"), T("Dana darurat 0,8 dari 3 bulan · +200 XP", 11, "Regular", TH["text2"], sizingH="fill"), gap=0, sizingH="fill"),
                     ico("chevR", 16, TH["muted"])), progress(.27, TH["green"]), pad=14, gap=10)
    return scr("V3-03 Beranda · Tutup Hari", 0, 0, [top, hero, quests, chest, league, week, stage], "Beranda", h=1700)


# ---------- Hari tertutup: perayaan (menggantikan V3-06) ----------
def hari_tertutup():
    flame = col(circle(120, tone(TH["gold"]), [circle(88, tone(TH["gold"]), [ico("flame", 56, TH["gold"], 2.2)])]), gap=0, crossAlign="center", sizingH="fill")
    done_row = lambda t, xp: row(circle(26, TH["green"], [ico("check", 13, "#FFFFFF", 3)]), T(t, 12, "Medium", sizingH="fill"), xp_chip(xp, TH["green"]), gap=10)
    body = [spacer(14), flame,
            T("42 hari tertutup", 28, "SemiBold", textAlign="center", sizingH="fill"),
            T("Kamu menutup hari ini. Total ini tidak pernah berkurang.", 12, "Regular", TH["text2"], textAlign="center", sizingH="fill"),
            card(row(T("+25 XP", 24, "SemiBold", TH["gold"], sizingH="fill"), chip("Combo 3 hari ×1,2", tone(TH["green"]), TH["green"], 10)),
                 row(chip("Tutup hari +10", TH["fill"], TH["text2"], 10), chip("Cek saldo +5", TH["fill"], TH["text2"], 10), chip("Cepat +5", TH["fill"], TH["text2"], 10), gap=6),
                 T("Combo 3 hari berturut-turut menambah +5 XP.", 11, "Regular", TH["text2"], sizingH="fill"),
                 row(T("Level 8", 11, "SemiBold", TH["text2"], sizingH="fill"), T("277 / 300 XP", 11, "SemiBold", TH["gold"])), progress(.923, TH["gold"], 8),
                 gap=10, pad=14),
            card(row(T("Misi hari ini", 13, "SemiBold", sizingH="fill"), T("3 / 3", 12, "SemiBold", TH["green"])),
                 done_row("Tutup hari", "+10 XP"), done_row("Cek saldo 10 detik", "+5 XP"), done_row("Tinjau antrean sebelum 24 jam", "+5 XP"), gap=10, pad=14),
            card(row(badge_icon("chest", TH["gold"], 44, 14, 24), col(T("Peti Harian terbuka", 14, "SemiBold"), T("Isinya: +50 XP · 1 pembeku streak", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill")),
                 gap=10, pad=14, fill=tone(TH["gold"]), stroke=tone(TH["gold"])),
            week_mini(),
            spacer(4, True), btn("Buka Peti Harian", icon="chest"), btn("Bagikan kartu", "outline", icon="send"), T("Lihat ringkasan minggu ini", 12, "SemiBold", TH["primary"], textAlign="center", sizingH="fill")]
    return scr("V3-06 Hari tertutup", 0, 0, body, pad=(54, 20, 20, 20), h=1180)


# ---------- Gamifikasi baru ----------
def peti():
    def reward(icn, color, title, sub, tag):
        return card(row(badge_icon(icn, color, 48, 14, 24), col(T(title, 14, "SemiBold"), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), chip(tag, tone(color), color, 10)), pad=12)
    body = [spacer(14),
            col(circle(140, tone(TH["gold"]), [circle(100, tone(TH["gold"]), [ico("chest", 64, TH["gold"], 2)])]), gap=0, crossAlign="center", sizingH="fill"),
            T("Peti Harian", 26, "SemiBold", textAlign="center", sizingH="fill"), T("Isi peti ditampilkan sebelum dibuka. Tidak ada hadiah acak.", 12, "Regular", TH["text2"], textAlign="center", sizingH="fill"),
            reward("lightning", TH["gold"], "+50 XP", "Bonus 3 misi hari ini", "Pasti"), reward("snow", TH["primary"], "1 Pembeku streak", "Menyelamatkan 1 hari yang terlewat", "Pasti"),
            reward("sparkle", TH["green"], "Bingkai Fajar", "Kosmetik, tidak berpengaruh ke XP", "Koleksi"),
            note("Hadiah hanya dari kebiasaan sehat, bukan dari besar uang atau risiko."),
            spacer(4, True), btn("Ambil semua", icon="check")]
    return scr("Q-01 Peti harian", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def jalur():
    W, H = 350, 700
    pos = [(70, 600), (255, 510), (95, 400), (250, 290), (110, 180), (215, 70)]
    names = [("Tahu", "eye", "done", "Gambaran uangmu lengkap"), ("Stabil", "piggy", "done", "Dana darurat 1 bulan"), ("Aman", "shield", "cur", "Dana darurat 3 bulan"),
             ("Bertumbuh", "chart", "lock", "Menabung 20% selama 3 bulan"), ("Mandiri", "wallet", "lock", "Penghasilan pasif"), ("Bebas", "crown", "lock", "Rasio kebebasan 100%")]

    def seg(a, b, on):
        (x1, y1), (x2, y2) = a, b
        ymin = min(y1, y2)
        d = f"M {x1:.1f} {y1:.1f} C {x1:.1f} {(y1 + y2) / 2:.1f}, {x2:.1f} {(y1 + y2) / 2:.1f}, {x2:.1f} {y2:.1f}"
        return ("vector", "Path", {"_path": d, "_x": 0, "_y": 0, "_w": float(max(abs(x2 - x1), 1)), "_h": float(max(abs(y2 - y1), 1)), "fill": "none",
                                   "stroke": TH["primary"] if on else TH["border"], "strokeWeight": 6, "strokeCap": "round"}, [])
    kids = [seg(pos[i], pos[i + 1], i < 2) for i in range(5)]
    for (x, y), (nm, icn, st, sub) in zip(pos, names):
        s = 76 if st == "cur" else 60
        fillc = TH["green"] if st == "done" else (TH["primary"] if st == "cur" else TH["fill"])
        ic = "#FFFFFF" if st != "lock" else TH["muted"]
        node = circle(s, fillc, [ico("check" if st == "done" else icn, 28 if st == "cur" else 24, ic, 2.4)], stroke=(tone(TH["primary"]) if st == "cur" else "none"), strokeWeight=8 if st == "cur" else 0)
        node = (node[0], node[1], {**node[2], "absolute": True, "x": x - s / 2, "y": y - s / 2}, node[3])
        right = x < W / 2
        lab = col(T(nm, 13, "SemiBold", TH["text"] if st != "lock" else TH["text2"], sizingH="hug"), T(sub, 10, "Regular", TH["text2"], sizingH="hug"), gap=0, sizingH="hug")
        lab = (lab[0], lab[1], {**lab[2], "absolute": True, "x": (x + s / 2 + 10) if right else (x - s / 2 - 10 - 130), "y": y - 16, "width": 130, "sizingH": "fixed",
                                "crossAlign": "min" if right else "max"}, lab[3])
        kids += [node, lab]
    for (x, y), icn in (((165, 555), "star"), ((175, 345), "chest"), ((180, 125), "star")):
        n = circle(34, tone(TH["gold"]), [ico(icn, 16, TH["gold"], 2.2)])
        kids.append((n[0], n[1], {**n[2], "absolute": True, "x": x - 17, "y": y - 17}, n[3]))
    mapf = F("Map", kids, width=W, height=H, sizingH="fixed", sizingV="fixed", clip=False)
    body = [page_header("Jalur", "Dari angka nyata menuju bebas finansial"), subnav("jalur", ["Peta", "Tujuan", "Anggaran", "Utang", "Kekayaan"], 0),
            row(T("Tahap 3 dari 6 · Aman", 13, "SemiBold", sizingH="fill"), tercatat()),
            mapf,
            card(row(badge_icon("target", TH["primary"], 40), col(T("Quest aktif · Tahap 3", 11, "SemiBold", TH["primary"]), T("Dana darurat 3 bulan: 0,8 / 3", 13, "SemiBold"), gap=1, sizingH="fill"), xp_chip("+200 XP")),
                 progress(.27, TH["green"]), btn("Setor ke dana darurat", "tonal", icon="piggy"), pad=14, gap=10),
            card(row(ico("chart", 18, TH["primary"]), col(T("Rincian kebebasan finansial", 13, "SemiBold"), T("Asumsi dan rentang perkiraan", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), ico("chevR", 16, TH["muted"])), pad=14),
            note("Tahap 5 dan 6 berupa rentang perkiraan, bukan tanggal. Ini edukasi, bukan saran investasi.")]
    return scr("Q-02 Jalur Kebebasan", 0, 0, body, "Tujuan", h=1500)


def liga():
    def rowu(n, ini, name, xp, color, zone=None, me=False):
        zc = {"up": TH["green"], "down": TH["danger"]}.get(zone)
        return F("Row", [T(str(n), 13, "SemiBold", zc or TH["text2"], sizingH="hug"), avatar(ini, color, 34, 13), T(name + (" (kamu)" if me else ""), 13, "SemiBold" if me else "Medium", sizingH="fill"),
                         T(xp, 12, "SemiBold", TH["gold"] if me else TH["text2"])], fill=TH["primarySoft"] if me else "none", cornerRadius=12, padding=[8, 10, 8, 10], layout="horizontal", gap=10,
                 crossAlign="center", sizingH="fill", sizingV="hug", clip=False)
    body = [appbar("Liga Perunggu"),
            hero_card(row(chip("Minggu ke-3", "#FFFFFF26", "#FFFFFF", 10), chip("berakhir 2 hari", "#FFFFFF26", "#FFFFFF", 10), gap=8, sizingH="hug"),
                      row(circle(56, "#FFFFFF26", [ico("trophy", 30, "#FFB347", 2)]), col(T("Peringkat 7", 24, "SemiBold", "#FFFFFF"), T("dari 30 · +2 tempat dari kemarin", 11, "Regular", "#FFFFFFCC"), gap=0, sizingH="fill"), gap=14),
                      T("5 teratas naik ke Liga Perak. XP minggu ini: 540.", 12, "Regular", "#FFFFFFCC", sizingH="fill")),
            row(T("Naik ke Liga Perak", 12, "SemiBold", TH["green"], sizingH="fill"), ico("arrowUp", 14, TH["green"], 2.5)),
            card(rowu(1, "N", "Nadia", "880 XP", "#EC4899", "up"), rowu(2, "D", "Dimas", "790 XP", "#3B82F6", "up"), rowu(3, "A", "Anonim 9B", "720 XP", "#14B8A6", "up"),
                 rowu(4, "S", "Siti", "640 XP", "#F59E0B", "up"), rowu(5, "B", "Budi", "590 XP", "#8B5CF6", "up"), rowu(6, "A", "Anonim 2C", "560 XP", "#64748B"),
                 rowu(7, "R", "Rahmat", "540 XP", TH["primary"], None, True), rowu(8, "L", "Lina", "510 XP", "#EF4444"), gap=2, pad=8),
            row(T("Zona turun", 12, "SemiBold", TH["danger"], sizingH="fill"), ico("arrowDown", 14, TH["danger"], 2.5)),
            card(rowu(26, "T", "Tono", "90 XP", "#64748B", "down"), rowu(27, "Y", "Yuni", "70 XP", "#64748B", "down"), gap=2, pad=8),
            card(row(col(T("Ikut liga", 13, "SemiBold"), T("Opt-in. Nama kamu disamarkan untuk orang asing. Mati kapan saja.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(True)), pad=14)]
    return scr("Q-03 Liga mingguan", 0, 0, body, "Progres", h=1200)


def naik_level():
    inner = col(T("8", 56, "SemiBold", TH["gold"], sizingH="hug"), gap=0, crossAlign="center", mainAlign="center", sizingH="fixed", sizingV="fixed", width=150, height=150)
    body = [spacer(20), col(ring(170, .999, TH["gold"], TH["border"], 8, inner), gap=0, crossAlign="center", sizingH="fill"),
            T("Naik ke Level 8", 28, "SemiBold", textAlign="center", sizingH="fill"), T("Terjaga menuju Konsisten · 42 hari tertutup", 12, "Regular", TH["text2"], textAlign="center", sizingH="fill"),
            card(T("Yang kamu buka", 13, "SemiBold"),
                 row(badge_icon("snow", TH["primary"], 40), col(T("Slot pembeku streak +1", 13, "SemiBold"), T("Sekarang bisa menyimpan 3 pembeku", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")),
                 row(badge_icon("sparkle", TH["green"], 40), col(T("Tema Fajar", 13, "SemiBold"), T("Kosmetik untuk Beranda", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")),
                 row(badge_icon("medal", TH["gold"], 40), col(T("Lencana Konsisten 40", 13, "SemiBold"), T("40 hari tertutup", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")), gap=12, pad=14),
            note("Level naik karena kebiasaan, bukan karena jumlah uang."),
            spacer(4, True), btn("Lanjut", icon="check"), btn("Bagikan pencapaian", "outline", icon="send")]
    return scr("Q-04 Naik level", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def teman():
    body = [appbar("Teman Streak"),
            hero_card(row(avatar("R", "#6C63FF", 52, 20), ico("flame", 40, "#FFB347", 2), avatar("D", "#3B82F6", 52, 20), mainAlign="center", gap=16, crossAlign="center"),
                      T("12 hari bersama", 26, "SemiBold", "#FFFFFF", textAlign="center", sizingH="fill"),
                      T("Kamu dan Dimas saling menjaga streak. Hanya status hari tertutup yang terlihat, tidak ada nominal.", 12, "Regular", "#FFFFFFCC", textAlign="center", sizingH="fill")),
            card(T("Hari ini", 13, "SemiBold"),
                 row(avatar("R", TH["primary"], 36, 14), T("Kamu", 13, "SemiBold", sizingH="fill"), chip("Belum tutup", tone(TH["warning"]), TH["warning"], 10)),
                 row(avatar("D", "#3B82F6", 36, 14), T("Dimas", 13, "SemiBold", sizingH="fill"), chip("Sudah tutup", tone(TH["green"]), TH["green"], 10)), gap=10, pad=14),
            btn("Tutup hari sekarang", icon="check"), btn("Colek Dimas", "outline", icon="bell"), btn("Ajak teman lain", "tonal", icon="user"),
            card(row(badge_icon("target", TH["primary"], 40), col(T("Tantangan bersama", 13, "SemiBold"), T("Tutup 10 hari berdua minggu ini · 7 / 10", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), xp_chip("+100 XP")), progress(.7, TH["primary"]), pad=14, gap=10),
            note("Opt-in. Tidak ada peringkat antar teman dan tidak ada nominal yang dibagikan.")]
    return scr("Q-05 Teman streak", 0, 0, body, "Progres", h=1000)


# ---------- Alasan masuk ----------
def r_welcome():
    reason = lambda icn, t, s: row(badge_icon(icn, TH["primary"], 44, 14, 22), col(T(t, 14, "SemiBold"), T(s, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), gap=14)
    body = [spacer(10),
            hero_card(row(chip("Daily Rank", "#FFFFFF26", "#FFFFFF", 10), gap=8, sizingH="hug"),
                      T("Berhenti mencatat? Kamu tidak sendirian.", 26, "SemiBold", "#FFFFFF", sizingH="fill"),
                      T("Kebanyakan orang berhenti karena lupa atau malas, bukan karena tidak peduli. Daily Rank dibuat untuk itu.", 12, "Regular", "#FFFFFFCC", sizingH="fill"), gap=12, pad=22),
            reason("clock", "10 detik sehari", "Cukup periksa lalu tekan Betul. Tidak perlu mengetik tiap pengeluaran."),
            reason("bolt", "Tertangkap otomatis", "Notifikasi bank dan e-wallet jadi item siap dikonfirmasi (Android). Bisa dimatikan."),
            reason("flame", "Kebiasaan yang terasa", "Level, streak yang pemaaf, peti dan liga. Hadiahnya untuk kebiasaan, bukan besar uang."),
            reason("target", "Menuju bebas finansial", "Tahap 1 sampai 6 dari angka nyata. Kamu selalu tahu langkah berikutnya."),
            spacer(4, True), btn("Mulai, gratis"), T("Saya sudah punya akun", 12, "SemiBold", TH["primary"], textAlign="center", sizingH="fill")]
    return scr("R-01 Alasan: kenapa Daily Rank", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def r_tujuan():
    def goal(icn, t, sub, on):
        return F("Option", [badge_icon(icn, TH["primary"] if on else TH["text2"], 40, 12, 20), col(T(t, 13, "SemiBold"), T(sub, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                            V.ring(on)], fill=TH["primarySoft"] if on else TH["card"], stroke=TH["primary"] if on else TH["border"], cornerRadius=16, padding=14, layout="horizontal", gap=12,
                 crossAlign="center", sizingH="fill", sizingV="hug", clip=False)
    body = [back_row(1 / 6, "1/6"), spacer(4),
            T("Apa yang ingin kamu capai?", 24, "SemiBold", sizingH="fill"), T("Pilih satu atau lebih. Ini menentukan quest dan jalurmu.", 13, "Regular", TH["text2"], sizingH="fill"),
            goal("shield", "Dana darurat", "Tenang jika ada kejadian mendadak", True), goal("card", "Bebas dari utang", "Kurangi cicilan dan bunga", False), goal("globe", "Liburan impian", "Menabung untuk satu tujuan", True),
            goal("home", "Rumah atau kendaraan", "Uang muka dan cicilan terencana", False), goal("crown", "Bebas finansial", "Penghasilan pasif menutup kebutuhan", True),
            spacer(4, True), btn("Lanjut"), T("Bisa diubah kapan saja", 11, "Regular", TH["muted"], textAlign="center", sizingH="fill")]
    return scr("R-02 Alasan: tujuan", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def r_rencana():
    def step(day, t, sub, reward):
        return row(circle(34, TH["primarySoft"], [T(day, 10, "SemiBold", TH["primary"])]), col(T(t, 13, "SemiBold"), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), reward, gap=12, crossAlign="min")
    body = [back_row(4 / 6, "4/6"), spacer(4),
            row(T("Rencana 90 harimu", 24, "SemiBold", sizingH="fill"), perkiraan()),
            T("Disusun dari tujuanmu dan 10 detik sehari. Angkanya perkiraan, bisa berubah.", 13, "Regular", TH["text2"], sizingH="fill"),
            card(step("H1", "Tutup hari pertama", "Dapat Peti Pemula", xp_chip("+25 XP")), divider(), step("H7", "Streak pertama", "Lencana Pembuka", xp_chip("+60 XP")), divider(),
                 step("H21", "Tahap 1 · Tahu", "Gambaran uangmu lengkap", chip("Tahap", TH["primarySoft"], TH["primary"], 10)), divider(),
                 step("H60", "Dana darurat 1 bulan", "Jika menyisihkan Rp 800 rb per bulan", xp_chip("+200 XP")), divider(),
                 step("H90", "Tahap 2 · Stabil", "Level 12 perkiraan", chip("Tahap", TH["primarySoft"], TH["primary"], 10)), gap=12, pad=14),
            note("Perkiraan dari asumsi yang bisa kamu ubah. Bukan janji hasil dan bukan saran investasi."),
            spacer(4, True), btn("Ini rencanaku", icon="check"), btn("Atur ulang", "outline")]
    return scr("R-03 Alasan: rencana 90 hari", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def r_aha():
    bars = row(*[col(block(26, int(80 * p), TH["primary"] if i == 1 else TH["primarySoft"], 6), T(l, 9, "Medium", TH["text2"]), gap=4, crossAlign="center", sizingH="fill", mainAlign="max")
                 for i, (p, l) in enumerate([(.5, "Mkn"), (1.0, "Kopi"), (.6, "Trans"), (.4, "Blj"), (.3, "Lain")])], gap=8, crossAlign="max", sizingH="fill")
    body = [back_row(5 / 6, "5/6"), spacer(4),
            T("Lihat dulu sebelum daftar", 24, "SemiBold", sizingH="fill"), T("Ini contoh dengan data fiktif. Dengan mutasi 1 bulanmu, insight serupa muncul hari ini juga.", 13, "Regular", TH["text2"], sizingH="fill"),
            card(row(chip("Contoh", TH["fill"], TH["text2"], 10), T("Insight bulan ini", 12, "SemiBold", TH["primary"], sizingH="fill")),
                 T("Kopi dan jajan Rp 1,2 jt, lebih besar dari tagihan listrik.", 16, "SemiBold", sizingH="fill"), bars,
                 row(circle(34, TH["primarySoft"], [ico("sparkle", 18, TH["primary"])]), T("Kurangi 3 kali seminggu: hemat sekitar Rp 400 rb per bulan.", 12, "Medium", sizingH="fill"), gap=10), gap=12, pad=16),
            note("Contoh ilustrasi, bukan data pengguna. Bukan nasihat investasi."),
            spacer(4, True), btn("Impor mutasi 1 bulan saya", icon="upload"), btn("Lewati, mulai dari nol", "outline")]
    return scr("R-04 Alasan: lihat nilainya dulu", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def r_komitmen():
    body = [back_row(1.0, "6/6"), spacer(4),
            T("Buat dirimu mudah ingat", 24, "SemiBold", sizingH="fill"), T("Orang yang punya pemicu jadwal dan teman lebih mudah konsisten. Pilih yang cocok.", 13, "Regular", TH["text2"], sizingH="fill"),
            card(T("Jam Tutup Hari", 13, "SemiBold"), row(chip("19:00", TH["fill"], TH["text2"], 12), chip("20:30", TH["primary"], TH["onPrimary"], 12), chip("22:00", TH["fill"], TH["text2"], 12), gap=8), pad=14, gap=10),
            card(row(badge_icon("bolt", TH["primary"], 40), col(T("Tangkap dari notifikasi", 13, "SemiBold"), T("Android. Item siap dikonfirmasi.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(True)),
                 row(badge_icon("wallet", TH["green"], 40), col(T("Pengingat gajian", 13, "SemiBold"), T("Sisihkan dulu ke tujuan.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(True)), gap=12, pad=14),
            card(row(badge_icon("user", TH["gold"], 40), col(T("Ajak teman streak", 13, "SemiBold"), T("Saling menjaga, tanpa nominal.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), chip("Opsional", TH["fill"], TH["text2"], 10)), pad=14),
            row(badge_icon("chest", TH["gold"], 40), col(T("Peti Pemula menunggu", 13, "SemiBold"), T("Tutup hari pertamamu untuk membukanya.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), xp_chip("+25 XP"), gap=12),
            spacer(4, True), btn("Mulai hari pertama", icon="flame")]
    return scr("R-05 Alasan: komitmen", 0, 0, body, pad=(54, 20, 20, 20), h=900)


def r_cara():
    def stage(n, icn, color, t, s):
        return row(circle(36, tone(color), [ico(icn, 18, color, 2)]), col(T(f"{n}. {t}", 13, "SemiBold"), T(s, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), gap=12, crossAlign="min")
    body = [appbar("Cara kerjanya"),
            T("Satu lingkaran kecil, tiap hari", 22, "SemiBold", sizingH="fill"),
            card(stage(1, "bolt", TH["primary"], "Tangkap", "Notifikasi dan struk jadi item siap diperiksa."), divider(), stage(2, "check", TH["green"], "Tutup hari", "Periksa lalu tekan Betul. 10 detik."), divider(),
                 stage(3, "lightning", TH["gold"], "XP dan streak", "Hari tertutup memberi XP. Streak mingguan, pemaaf."), divider(), stage(4, "chest", TH["gold"], "Peti dan level", "Hadiah terlihat di muka, tidak acak."), divider(),
                 stage(5, "target", TH["primary"], "Jalur Kebebasan", "Tahap dari angka nyata. Ada langkah berikutnya."), gap=12, pad=14),
            card(T("Aturan jujur", 13, "SemiBold"), T("XP tidak pernah datang dari besar uang atau risiko. Kamu boleh mematikan peringkat, mode tenang tersedia, dan streak tidak menghapus total.", 12, "Regular", TH["text2"], sizingH="fill"),
                 fill=TH["primarySoft"], stroke=TH["primarySoft"], gap=8, pad=14),
            spacer(4, True), btn("Mengerti")]
    return scr("R-06 Alasan: cara kerjanya", 0, 0, body, pad=(54, 20, 20, 20), h=900)


NEW_SCREENS = [r_welcome, r_tujuan, r_rencana, r_aha, r_komitmen, r_cara, peti, jalur, liga, naik_level, teman]
# urutan layar v3 dengan dua layar yang diganti oleh versi v4 (nama frame sama)
V3_FIXED = [beranda if fn.__name__ == "beranda" else hari_tertutup if fn.__name__ == "hari_tertutup" else fn for fn in V.SCREENS]
