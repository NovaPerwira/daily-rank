"""Daily Rank screens, part C: gamification and the AI assistant / smart capture (additions to the v2 design)."""
from lr import TH, F, T, ico, row, col, spacer, divider, circle, block, badge_icon, card, chip, tone, status_chip, \
    tercatat, perkiraan, btn, field, toggle, progress, segmented, tabs_row, avatar, section, tx_row, appbar, idr, \
    scr, hero_card, HERO
from lr_a import C, center, at


def kv(a, b, bc=None):
    return row(T(a, 12, "Medium", TH["text2"], sizingH="fill"), T(b, 12, "SemiBold", bc or TH["text"]))


def pill_streak(n=12, light=False):
    fg = "#FFFFFF" if light else TH["gold"]
    bg = "#FFFFFF26" if light else TH["gold"][:7] + "26"
    return F("Streak", [ico("flame", 14, fg, 2), T(f"{n} hari", 11, "SemiBold", fg)], fill=bg, cornerRadius=999,
             layout="horizontal", gap=4, crossAlign="center", padding=[4, 10, 4, 8], sizingH="hug", sizingV="hug", clip=False)


def xp_chip(text, color=None):
    c = color or TH["gold"]
    return chip(text, c[:7] + "26", c, 10)


# ============ Beranda v2.1: streak + XP mini, misi, saran asisten ============
def beranda_gamified(x=0, y=0):
    top = row(avatar("R", TH["primary"], 42, 16),
              col(T("Halo, Rahmat", 15, "SemiBold"), T("Kamis, 28 November 2026", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
              pill_streak(12),
              circle(44, TH["card"], [ico("bell", 18)], stroke=TH["border"]), gap=10)
    nw = hero_card(
        row(T("Saldo", 12, "Medium", "#FFFFFFCC"), chip("Tercatat", "#FFFFFF26", "#FFFFFF", 10), mainAlign="spaceBetween"),
        T("Rp 13.220.000", 30, "SemiBold", "#FFFFFF"),
        row(ico("arrowUp", 14, "#3DD598", 2.5), T("Rp 1.150.000 dari bulan lalu", 11, "Medium", "#3DD598"), gap=4, sizingH="hug"),
        F("Div", [], width=1, height=1, fill="#FFFFFF33", sizingH="fill", sizingV="fixed"),
        row(circle(28, "#FFFFFF26", [ico("trophy", 14, "#FFB347")]),
            col(row(T("Pengatur", 12, "SemiBold", "#FFFFFF", sizingH="fill"), T("2.340 / 3.000 XP", 10, "Medium", "#FFFFFFCC")),
                progress(.78, "#FFB347", 6, "#FFFFFF33"), gap=5, sizingH="fill"), gap=10))
    stat = lambda icn, c, l, v: card(badge_icon(icn, c, 32, 10, 16), T(l, 11, "Medium", TH["text2"]), T(v, 13, "SemiBold"), pad=12, gap=6)
    summary = [row(T("Ringkasan November", 15, "SemiBold", sizingH="fill"), tercatat()),
               row(stat("arrowDown", TH["green"], "Pemasukan", "Rp 6,5 jt"), stat("arrowUp", TH["danger"], "Pengeluaran", "Rp 3,3 jt"),
                   stat("piggy", TH["primary"], "Menabung", "49,5%"), gap=10, crossAlign="min")]

    def quest(t, sub, xp, done):
        return row(circle(26, TH["green"] if done else "none", [ico("check", 13, "#FFFFFF", 3)] if done else [], **({} if done else {"stroke": TH["border"]})),
                   col(T(t, 12, "SemiBold", TH["text2"] if done else TH["text"]), T(sub, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                   xp_chip(xp, TH["green"] if done else TH["gold"]))
    missions = card(row(T("Misi hari ini", 14, "SemiBold", sizingH="fill"), T("3 / 5", 12, "SemiBold", TH["primary"]), T("Lihat semua", 11, "Medium", TH["primary"])),
                    progress(.6, TH["green"]),
                    quest("Catat 3 transaksi", "3 dari 3", "+30 XP", True), quest("Cek saldo rekening", "Selesai", "+10 XP", True),
                    quest("Tinjau 3 transaksi di antrean", "0 dari 3", "+20 XP", False), pad=14, gap=10)
    ai = card(row(circle(34, TH["primarySoft"], [ico("sparkle", 18, TH["primary"])]),
                  col(T("Saran Asisten", 11, "SemiBold", TH["primary"]), T("Pengeluaran makanan naik 18% dibanding Oktober.", 13, "SemiBold"), gap=2, sizingH="fill")),
              T("Berdasarkan transaksi Tercatat 1 Okt - 28 Nov. Ini bukan nasihat investasi.", 10, "Regular", TH["muted"]),
              row(btn("Lihat rinciannya", "tonal"), btn("Tanya Asisten", "outline"), gap=10), pad=14, gap=10)
    review = card(row(badge_icon("receipt", TH["warning"], 40), col(T("3 transaksi perlu ditinjau", 13, "SemiBold"), T("Dari notifikasi dan impor", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                      chip("Tinjau", TH["primary"], TH["onPrimary"], 11)), pad=14)
    recent = [section("Transaksi terakhir", "Lihat semua"),
              card(tx_row("coffee", "#F59E0B", "Makan siang", "Makanan · GoPay", "Rp 35.000"), divider(),
                   tx_row("arrowDown", TH["green"], "Gaji November", "BCA", "Rp 6.000.000", "in"), gap=10, pad=14)]
    return scr("S-10 Beranda (gamifikasi dan AI)", x, y, [top, nw] + summary + [missions, ai, review] + recent, "Beranda", h=1560)


# ============ Misi ============
def misi(x=0, y=0):
    def q(icn, t, sub, xp, state):
        done, claim = state == "done", state == "claim"
        right = chip("Ambil XP", TH["primary"], TH["onPrimary"], 10) if claim else xp_chip(xp, TH["green"] if done else TH["gold"])
        return card(row(badge_icon(icn, TH["green"] if done else TH["primary"], 40), col(T(t, 13, "SemiBold", TH["text2"] if done else TH["text"]), T(sub, 11, "Regular", TH["text2"]), gap=1, sizingH="fill"), right), pad=12)
    body = [row(T("Misi", 22, "SemiBold", sizingH="fill"), pill_streak(12)),
            card(row(col(T("Hari ini", 11, "Medium", TH["text2"]), T("3 dari 5 misi", 18, "SemiBold"), gap=0, sizingH="fill"), xp_chip("+60 XP", TH["gold"])),
                 progress(.6, TH["green"]), T("Persona Strategist: 3 misi standar, bonus di misi ke-5.", 10, "Regular", TH["muted"]), pad=14, gap=10),
            segmented(["Harian", "Mingguan", "Tantangan"], 0),
            q("receipt", "Catat 3 transaksi", "Selesai · 3 dari 3", "+30 XP", "done"),
            q("check", "Cek saldo rekening", "Selesai", "+10 XP", "done"),
            q("sync", "Tinjau 3 transaksi di antrean", "Siap diambil", "+20 XP", "claim"),
            q("book", "Baca materi dana darurat", "5 menit", "+25 XP", "todo"),
            q("shield", "Tidak belanja impulsif hari ini", "Berlaku sampai 23:59", "+30 XP", "todo"),
            card(row(ico("info", 16, TH["primary"]), T("XP hanya dari kebiasaan sehat: mencatat, meninjau, menabung, belajar. Besar uang tidak berpengaruh.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"),
                 fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12)]
    return scr("G-01 Misi harian", x, y, body, "Progres", h=980)


# ============ Papan peringkat ============
def papan(x=0, y=0):
    def pod(rank, name, xp, c, h, ini, big=False):
        return F(f"Pod {rank}", [avatar(ini, c, 54 if big else 44, 18 if big else 16), T(name, 12, "SemiBold"), T(xp, 10, "Medium", TH["text2"]),
                                 F("Block", [T(str(rank), 24, "ExtraBold", "#FFFFFF")], width=90, height=h, fill=c, cornerRadius=12, layout="horizontal", mainAlign="center",
                                   padding=[8, 0, 0, 0], sizingH="fill", sizingV="fixed")],
                 layout="vertical", gap=4, crossAlign="center", sizingH="fill", sizingV="hug")
    others = [(4, "Anonim 2C", "1.180", "#14B8A6", "A"), (5, "Anonim 9B", "1.095", "#EC4899", "A"), (6, "Nadia", "1.010", "#3B82F6", "N"), (7, "Anonim 4D", "940", "#8B5CF6", "A")]
    rows_ = [row(T(str(r), 13, "Bold", TH["text2"]), avatar(i, c, 34, 13), T(n, 13, "SemiBold", sizingH="fill"), T(f"{xp} XP", 12, "Bold"), gap=12) for r, n, xp, c, i in others]
    body = [row(T("Papan peringkat", 22, "SemiBold", sizingH="fill"), circle(44, TH["card"], [ico("eye", 18)], stroke=TH["border"])),
            T("Peringkat dari konsistensi, bukan kekayaan. Nominal uang tidak pernah ditampilkan.", 11, "Regular", TH["text2"]),
            segmented(["Mingguan", "Bulanan"], 0),
            F("Podium", [pod(2, "Anonim 7F", "1.510 XP", "#B8BFD0", 64, "A"), pod(1, "Dimas", "1.820 XP", TH["gold"][:7], 96, "D", True), pod(3, "Kamu", "1.240 XP", "#E58A4B", 48, "R")],
              layout="horizontal", gap=10, crossAlign="max", sizingH="fill", sizingV="hug"),
            hero_card(row(circle(40, "#FFFFFF26", [ico("trophy", 20, "#FFB347")]), col(T("Peringkatmu #3 dari 128", 14, "SemiBold", "#FFFFFF"), T("60 XP lagi untuk naik ke #2", 11, "Regular", "#FFFFFFCC"), gap=0, sizingH="fill")), pad=14),
            card(*rows_, gap=12, pad=14),
            card(row(col(T("Tampil di papan peringkat", 13, "SemiBold"), T("Opt-in. Nama kamu disamarkan sebagai Anonim.", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), toggle(True)), pad=14)]
    return scr("G-02 Papan peringkat", x, y, body, "Progres", h=1000)


# ============ Pencapaian ============
def pencapaian(x=0, y=0):
    items = [("Catat 7 hari", "flame", TH["gold"][:7], 1), ("Hemat bulan ini", "piggy", TH["green"], 1), ("Dana darurat 3 bln", "shield", TH["primary"], 1), ("Tinjauan perdana", "calendar", "#14B8A6", 1),
             ("Streak 30 hari", "flame", "#F97316", 0), ("Bebas utang", "card", "#EC4899", 0), ("Top 3 minggu", "trophy", "#3B82F6", 0), ("Belajar 10 materi", "book", "#8B5CF6", 0)]

    def badge(n, icn, c, on):
        return F("Badge", [circle(52, c if on else TH["fill"], [ico(icn, 24, "#FFFFFF" if on else TH["muted"])]), T(n, 11, "SemiBold", TH["text"] if on else TH["text2"], textAlign="center", sizingH="fill"),
                           chip("Diraih" if on else "Terkunci", TH["green"][:7] + "26" if on else TH["fill"], TH["green"] if on else TH["muted"], 9)],
                 fill=TH["card"], stroke=TH["border"], cornerRadius=18, padding=14, layout="vertical", gap=8, crossAlign="center", sizingH="fill", sizingV="hug")
    body = [appbar("Pencapaian"),
            card(row(T("4 dari 12 diraih", 15, "SemiBold", sizingH="fill"), T("33%", 13, "Bold", TH["primary"])), progress(.33), T("Pencapaian baru memberi XP sekali saja.", 10, "Regular", TH["muted"]), pad=14, gap=10),
            tabs_row(["Semua", "Kebiasaan", "Menabung", "Belajar"], 0)] + [row(badge(*items[i]), badge(*items[i + 1]), gap=12, crossAlign="min") for i in range(0, 8, 2)]
    return scr("G-03 Pencapaian", x, y, body, pad=(54, 20, 24, 20), gap=12, h=1000)


# ============ Boss tagihan ============
def boss(x=0, y=0):
    boss_card = hero_card(
        row(chip("BOSS NOVEMBER", "#FFFFFF26", "#FFFFFF", 10), chip("5 hari lagi", "#FFB34755", "#FFFFFF", 10), mainAlign="spaceBetween"),
        row(circle(64, "#FFFFFF26", [ico("sword", 30, "#FFFFFF")]), col(T("Tagihan Bulanan", 20, "SemiBold", "#FFFFFF"), T("Bayar semua tagihan sebelum jatuh tempo", 11, "Regular", "#FFFFFFCC"), gap=2, sizingH="fill"), gap=14),
        col(row(T("HP tagihan", 11, "Medium", "#FFFFFFCC", sizingH="fill"), T("Rp 1,36 jt dari Rp 3,0 jt", 11, "SemiBold", "#FFFFFF")), progress(.45, "#FF6B6B", 10, "#FFFFFF33"), gap=6, sizingH="fill"), gap=14, pad=18)

    def bill(icn, t, due, amt, paid):
        return row(badge_icon(icn, TH["green"] if paid else TH["warning"], 38, 12, 18), col(T(t, 13, "SemiBold", TH["text2"] if paid else TH["text"]), T(due, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                   col(T(amt, 12, "SemiBold"), status_chip("Terbayar" if paid else "Menunggu", "ok" if paid else "warn"), gap=3, crossAlign="max"))
    body = [appbar("Boss tagihan"), boss_card,
            card(T("Serangan (tagihan)", 14, "SemiBold"), bill("home", "Kos", "Dibayar 1 Nov", "Rp 1.400.000", True), divider(), bill("bulb", "Listrik", "Jatuh tempo 5 Des", "Rp 200.000", False), divider(),
                 bill("globe", "Internet", "Jatuh tempo 10 Des", "Rp 350.000", False), divider(), bill("card", "Kartu kredit", "Jatuh tempo 5 Des", "Rp 120.000", False), pad=14, gap=12),
            card(row(circle(40, TH["gold"][:7] + "26", [ico("chest", 22, TH["gold"])]), col(T("Hadiah mengalahkan boss", 13, "SemiBold"), T("+150 XP dan lencana Pembayar Disiplin", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")), pad=14),
            card(row(ico("info", 16, TH["primary"]), T("Boss memakai tagihan nyata dari catatanmu. Tidak ada hadiah acak.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12)]
    return scr("G-04 Boss tagihan", x, y, body, pad=(54, 20, 24, 20), gap=12, h=900)


# ============ Karakter ============
def karakter(x=0, y=0):
    def bar(l, v, c):
        return col(row(T(l, 12, "Medium", sizingH="fill"), T(f"{v}%", 12, "SemiBold", c)), progress(v / 100, c), gap=6, sizingH="fill")
    items = [("Tema Fajar", True), ("Bingkai Emas", True), ("Avatar Naga", False), ("Tema Malam", False)]
    body = [appbar("Karakterku"),
            hero_card(center(circle(84, "#FFFFFF26", [ico("target", 40, "#FFFFFF")])), center(T("Strategist", 24, "SemiBold", "#FFFFFF")),
                      center(T("Moderat · Si Perencana Seimbang", 12, "Regular", "#FFFFFFCC")), center(chip("Pengatur · Level 7", "#FFFFFF26", "#FFFFFF", 11)), gap=8, pad=20),
            card(T("Statistik", 14, "SemiBold"), bar("Kapasitas", 58, TH["green"]), bar("Keberanian", 50, TH["gold"][:7]), bar("Literasi", 100, TH["primary"]),
                 T("Profil edukatif, bukan rekomendasi produk atau asesmen resmi OJK.", 10, "Regular", TH["muted"]), pad=14, gap=12),
            card(row(T("Kosmetik", 14, "SemiBold", sizingH="fill"), T("Tanpa efek ke XP", 10, "Medium", TH["text2"])),
                 row(*[col(circle(46, TH["primarySoft"] if on else TH["fill"], [ico("star" if on else "lock", 20, TH["primary"] if on else TH["muted"])]), T(n, 9, "Medium", TH["text2"]), gap=4, crossAlign="center", sizingH="fill") for n, on in items], gap=6, crossAlign="min"), pad=14, gap=12),
            btn("Nilai ulang karakter", "tonal"),
            T("Penilaian ulang tiap 6 bulan atau kapan saja. Profil tidak berubah diam-diam.", 10, "Regular", TH["muted"], **C())]
    return scr("G-05 Karakter", x, y, body, pad=(54, 20, 24, 20), gap=12, h=900)


# ============ Streak ============
def streak(x=0, y=0):
    days = []
    done = set(range(1, 8)) | set(range(9, 29))
    for w in range(5):
        cells = []
        for d in range(1, 8):
            n = w * 7 + d
            if n > 30:
                cells.append(F("Empty", [], width=1, height=34, sizingH="fill", sizingV="fixed"))
                continue
            on = n in done
            extra = {"stroke": TH["gold"]} if n == 8 else {}
            cells.append(F(f"D{n}", [T(str(n), 11, "SemiBold", "#FFFFFF" if on else TH["text2"])], width=34, height=34, fill=TH["green"] if on else (TH["gold"][:7] + "33" if n == 8 else TH["fill"]),
                           cornerRadius=17, layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fill", sizingV="fixed", **extra))
        days.append(row(*cells, gap=6))
    body = [appbar("Streak"),
            hero_card(row(circle(56, "#FFFFFF26", [ico("flame", 28, "#FFB347")]), col(T("12 hari berturut-turut", 18, "SemiBold", "#FFFFFF"), T("Terpanjang: 21 hari", 11, "Regular", "#FFFFFFCC"), gap=2, sizingH="fill"), gap=14), pad=18),
            card(row(T("November", 14, "SemiBold", sizingH="fill"), chip("Tercatat", TH["fill"], TH["text2"], 10)), row(*[T(d, 10, "Medium", TH["text2"], textAlign="center", sizingH="fill") for d in "SSRKJSM"], gap=6), *days, gap=8, pad=14),
            card(row(circle(40, TH["primarySoft"], [ico("snow", 20, TH["primary"])]), col(T("Pembeku streak: 2", 13, "SemiBold"), T("Menyelamatkan 1 hari yang terlewat, otomatis dipakai.", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")), pad=14),
            card(T("Tonggak", 13, "SemiBold"), row(*[col(circle(36, TH["gold"][:7] if on else TH["fill"], [ico("medal", 18, "#FFFFFF" if on else TH["muted"])]), T(n, 10, "Medium", TH["text2"]), gap=4, crossAlign="center", sizingH="fill") for n, on in [("7 hari", 1), ("14 hari", 0), ("30 hari", 0), ("100 hari", 0)]], gap=6), pad=14, gap=12)]
    return scr("G-06 Streak", x, y, body, pad=(54, 20, 24, 20), gap=12, h=980)


# ============ Toast XP (setelah menyimpan) dan Naik rank ============
def toast_xp(x=0, y=0):
    toast = F("XP Toast", [circle(28, TH["gold"][:7], [ico("lightning", 14, "#FFFFFF")]), col(T("+10 XP", 12, "SemiBold", "#FFFFFF"), T("Catatan pertama hari ini", 10, "Regular", "#FFFFFFCC"), gap=0, sizingH="fill"), ico("close", 14, "#FFFFFFCC")],
              layout="horizontal", gap=10, crossAlign="center", padding=[10, 14, 10, 10], fill="#1B1A2E", cornerRadius=16, sizingH="fill", sizingV="hug",
              effects=[{"type": "dropShadow", "color": "#00000040", "offset": [0, 8], "radius": 20}])
    snack = F("Snackbar", [T("Pengeluaran Rp 35.000 disimpan", 12, "Medium", "#FFFFFF", sizingH="fill"), T("Urungkan", 12, "SemiBold", "#B8AAFF")], layout="horizontal", gap=10, crossAlign="center", padding=[14, 16, 14, 16],
              fill="#1B1A2E", cornerRadius=14, sizingH="fill", sizingV="hug")
    body = [toast, T("Transaksi", 22, "SemiBold"),
            card(tx_row("coffee", "#F59E0B", "Makan siang", "Makanan · GoPay", "Rp 35.000"), divider(), tx_row("car", TH["primary"], "Ojek ke kantor", "Transport · GoPay", "Rp 25.000"), pad=12, gap=10),
            card(row(ico("info", 16, TH["primary"]), T("XP muncul sebagai toast kecil yang bisa ditutup. Tidak ada layar perayaan saat mencatat uang.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12),
            spacer(fill=True), snack]
    return scr("G-07 Toast XP", x, y, body, "Transaksi", pad=(54, 20, 100, 20), gap=14)


def naik_rank(x=0, y=0):
    sheet = F("Sheet", [F("Handle", [], width=40, height=4, fill=TH["border"], cornerRadius=2, sizingH="fixed", sizingV="fixed"),
                        circle(80, TH["gold"][:7], [ico("crown", 38, "#FFFFFF")], effects=[{"type": "dropShadow", "color": TH["gold"][:7] + "66", "offset": [0, 8], "radius": 20}]),
                        T("Naik rank: Penabung", 22, "SemiBold", **C()), T("Kamu konsisten mencatat dan menabung 3 minggu berturut-turut. Terus pertahankan.", 13, "Regular", TH["text2"], **C()),
                        row(xp_chip("+50 XP bonus"), chip("Lencana baru", TH["primarySoft"], TH["primary"], 10), gap=8, mainAlign="center"),
                        btn("Lanjut"), T("Bagikan kartu rank (tanpa nominal)", 12, "SemiBold", TH["primary"], **C())],
              layout="vertical", gap=14, crossAlign="center", padding=[14, 24, 28, 24], fill=TH["card"], cornerRadius=28, sizingH="fill", sizingV="hug")
    body = [T("Progres", 22, "SemiBold"), card(T("Rank sekarang", 12, "Medium", TH["text2"]), T("Pengatur", 18, "SemiBold"), progress(1, TH["gold"][:7]), pad=14, gap=8), spacer(fill=True), sheet]
    return scr("G-08 Naik rank (sheet)", x, y, body, "Progres", pad=(54, 20, 0, 20), gap=14)


# ============ Asisten AI ============
def asisten(x=0, y=0):
    def user(t):
        return F("User", [F("Bubble", [T(t, 13, "Medium", TH["onPrimary"], sizingH="fill")], fill=TH["primary"], cornerRadius=18, padding=[10, 14, 10, 14], layout="horizontal", sizingH="fill", sizingV="hug")],
                 layout="horizontal", mainAlign="max", padding=[0, 0, 0, 56], sizingH="fill", sizingV="hug")
    answer = F("Answer", [row(circle(26, TH["primarySoft"], [ico("sparkle", 14, TH["primary"])]), T("Asisten", 11, "SemiBold", TH["primary"], sizingH="fill"), tercatat()),
                          T("Makanan Rp 1,2 jt di November, naik dari Rp 1,02 jt di Oktober (+18%). Terbesar: kopi dan makan siang.", 13, "Regular"),
                          F("Basis", [ico("info", 12, TH["muted"]), T("Dasar jawaban: Tercatat, 1 Okt - 28 Nov, kategori Makanan, 64 transaksi", 10, "Regular", TH["muted"], sizingH="fill")],
                            layout="horizontal", gap=6, crossAlign="min", sizingH="fill", sizingV="hug"),
                          F("Estimate", [row(T("Perkiraan akhir bulan", 11, "SemiBold", sizingH="fill"), perkiraan()), T("± Rp 1,5 jt jika pola berlanjut", 12, "SemiBold", TH["warning"])],
                            layout="vertical", gap=4, padding=12, stroke=TH["warning"], dashes=[5, 4], cornerRadius=12, sizingH="fill", sizingV="hug")],
               layout="vertical", gap=10, padding=14, fill=TH["card"], stroke=TH["border"], cornerRadius=18, sizingH="fill", sizingV="hug")
    proposal = card(row(badge_icon("tag", TH["primary"], 34, 10, 16), col(T("Usulan: ubah kategori", 12, "SemiBold"), T("Kopi Kenangan: Lainnya → Makanan (3 transaksi)", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")),
                    row(btn("Tolak", "outline"), btn("Terapkan"), gap=10), T("Tidak ada yang berubah sampai kamu menekan Terapkan.", 10, "Regular", TH["muted"]), pad=12, gap=10)
    input_ = F("Input Bar", [ico("mic", 18, TH["muted"]), T("Tanya soal uangmu…", 13, "Regular", TH["muted"], sizingH="fill"), circle(36, TH["primary"], [ico("send", 16, TH["onPrimary"])])],
               layout="horizontal", gap=10, crossAlign="center", padding=[8, 8, 8, 14], fill=TH["fill"], cornerRadius=24, sizingH="fill", sizingV="hug")
    body = [row(circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]), col(T("Asisten", 17, "SemiBold"), T("Sisa 8 dari 10 pertanyaan hari ini", 10, "Regular", TH["text2"]), gap=0, sizingH="fill", crossAlign="center"),
                circle(44, TH["card"], [ico("gear", 18)], stroke=TH["border"])),
            row(*[chip(t, TH["primary"] if i == 1 else TH["fill"], TH["onPrimary"] if i == 1 else TH["text2"], 11) for i, t in enumerate(["Minggu ini", "Bulan ini", "3 bulan"])], gap=8),
            user("Kenapa pengeluaran makanan bulan ini besar?"), answer, proposal,
            F("Chips", [chip("Rincian per hari", TH["primarySoft"], TH["primary"], 11), chip("Bandingkan Oktober", TH["primarySoft"], TH["primary"], 11)], layout="horizontal", gap=8, sizingH="fill", sizingV="hug"),
            spacer(fill=True), input_]
    return scr("A-01 Asisten AI", x, y, body, pad=(54, 20, 20, 20), gap=12, h=1000)


def asisten_state(kind, x=0, y=0):
    if kind == "quota":
        icn, ttl, desc, cta = "clock", "Jatah hari ini habis", "Kamu sudah memakai 10 dari 10 pertanyaan. Jatah kembali pukul 00:00 WIB.", "Lihat Pendamping (jatah lebih besar)"
    else:
        icn, ttl, desc, cta = "info", "Datanya belum cukup", "Saya perlu minimal 3 bulan pengeluaran untuk menjawab ini dengan baik. Kamu bisa mengisi perkiraan sendiri.", "Isi perkiraan manual"
    body = [row(circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]), T("Asisten", 17, "SemiBold", textAlign="center", sizingH="fill"), spacer()),
            F("Empty", [circle(84, TH["primarySoft"], [ico(icn, 36, TH["primary"])]), T(ttl, 20, "SemiBold", **C()), T(desc, 13, "Regular", TH["text2"], **C()), btn(cta, "tonal"),
                        T("Asisten tidak pernah menjanjikan hasil dan tidak mengubah catatan tanpa persetujuanmu.", 10, "Regular", TH["muted"], **C())],
              layout="vertical", gap=14, crossAlign="center", mainAlign="center", sizingH="fill", sizingV="fill")]
    return scr("A-02 Asisten (" + ("kuota habis" if kind == "quota" else "data kurang") + ")", x, y, body, pad=(54, 24, 28, 24))


# ============ Scan struk ============
def scan(x=0, y=0):
    corner = lambda px, py: F("Corner", [], absolute=True, x=px, y=py, width=28, height=28, stroke="#FFFFFF", strokeWeight=3, cornerRadius=6, fill="none", sizingH="fixed", sizingV="fixed")
    view = F("Viewfinder", [corner(24, 24), corner(238, 24), corner(24, 360), corner(238, 360),
                            F("Receipt", [T("INDOMARET", 12, "SemiBold", "#222222"), T("Teh Botol  2x   Rp 12.000", 10, "Regular", "#555555"), T("Roti Tawar       Rp 16.500", 10, "Regular", "#555555"), T("Total           Rp 28.500", 10, "SemiBold", "#222222")],
                              absolute=True, x=62, y=120, width=186, height=140, fill="#F4F1E8", cornerRadius=6, padding=14, layout="vertical", gap=6, sizingH="fixed", sizingV="fixed")],
             width=290, height=412, fill="#2A2D36", cornerRadius=22, layout="none", sizingH="fixed", sizingV="fixed", clip=False)
    body = [row(circle(40, "#FFFFFF26", [ico("close", 18, "#FFFFFF")]), T("Scan struk", 16, "SemiBold", "#FFFFFF", textAlign="center", sizingH="fill"), circle(40, "#FFFFFF26", [ico("bolt", 18, "#FFFFFF")])),
            F("V", [view], layout="horizontal", mainAlign="center", sizingH="fill", sizingV="hug"),
            T("Posisikan struk di dalam bingkai. Pemrosesan dilakukan di perangkat.", 12, "Regular", "#FFFFFFCC", **C()),
            spacer(fill=True), center(circle(68, "#FFFFFF", [circle(54, "none", [], stroke="#1B1A2E")]))]
    return scr("A-03 Scan struk", x, y, body, pad=(56, 20, 36, 20), gap=14, bg="#14161C", sc="#FFFFFF")


def scan_hasil(x=0, y=0):
    it = lambda n, a: row(T(n, 13, "Medium", sizingH="fill"), T(a, 13, "SemiBold"), ico("edit", 14, TH["muted"]), gap=10)
    body = [appbar("Periksa hasil scan"),
            card(row(badge_icon("receipt", TH["primary"], 40), col(T("Indomaret", 14, "SemiBold"), T("28 Nov 2026 · 12:41", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), chip("Dibaca otomatis", TH["primarySoft"], TH["primary"], 10)), pad=14),
            card(T("Item", 13, "SemiBold"), it("Teh Botol 2x", "Rp 12.000"), it("Roti Tawar", "Rp 16.500"), divider(), row(T("Total", 13, "SemiBold", sizingH="fill"), T("Rp 28.500", 15, "Bold", TH["primary"])), pad=14, gap=12),
            card(row(ico("sparkle", 16, TH["primary"]), T("Saran kategori: Belanja", 12, "SemiBold", sizingH="fill"), perkiraan()), row(*[chip(t, TH["primary"] if i == 0 else TH["fill"], TH["onPrimary"] if i == 0 else TH["text2"], 11) for i, t in enumerate(["Belanja", "Makanan", "Lainnya"])], gap=8), T("Kamu bisa mengubahnya. Pilihanmu diingat untuk toko ini.", 10, "Regular", TH["muted"]), pad=14, gap=10),
            field("Akun", "GoPay", True, icon="wallet"),
            spacer(fill=True), btn("Simpan transaksi"), btn("Foto ulang", "tonal")]
    return scr("A-04 Hasil scan", x, y, body, pad=(54, 20, 24, 20), gap=12)


# ============ Catat lewat teks ============
def catat_teks(x=0, y=0):
    parsed = card(row(ico("sparkle", 16, TH["primary"]), T("Saya baca begini", 12, "SemiBold", TH["primary"], sizingH="fill"), perkiraan()),
                  kv("Jumlah", "Rp 25.000"), kv("Kategori", "Makanan"), kv("Akun", "GoPay"), kv("Tanggal", "Hari ini"),
                  T("Perkiraan dari teksmu. Periksa sebelum menyimpan.", 10, "Regular", TH["muted"]), pad=14, gap=10)
    body = [appbar("Catat lewat teks"),
            F("Input", [T("makan siang warteg 25rb", 16, "Medium", sizingH="fill"), ico("mic", 20, TH["primary"])], layout="horizontal", gap=10, crossAlign="center", padding=16, fill=TH["card"], stroke=TH["primary"], cornerRadius=16, sizingH="fill", sizingV="hug"),
            row(*[chip(t, TH["fill"], TH["text2"], 11) for t in ["kopi 20rb", "bensin 50rb", "bayar kos 1,4jt"]], gap=8),
            parsed, spacer(fill=True), btn("Simpan"), btn("Ubah manual", "tonal")]
    return scr("A-05 Catat lewat teks", x, y, body, pad=(54, 20, 24, 20), gap=14)
