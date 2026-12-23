"""Daily Rank desain v3 'Tutup Hari' (menerapkan blueprint/08 dan 09). Memakai kit lr.py; layar 390 x 844 kecuali dinyatakan lain."""
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
from lr import (TH, F, T, ico, row, col, spacer, divider, circle, block, badge_icon, card, chip, tone, tercatat, perkiraan, btn,
                toggle, progress, segmented, avatar, appbar, scr, hero_card, HERO)

DAYS = ["S", "S", "R", "K", "J", "S", "M"]


def week_dots(states, size=30):
    """states: 'done' | 'freeze' | 'today' | 'todo' per hari."""
    cells = []
    for lab, st in zip(DAYS, states):
        if st == "done":
            dot = circle(size, TH["green"], [ico("check", 14, "#FFFFFF", 3)])
        elif st == "freeze":
            dot = circle(size, TH["primarySoft"], [ico("snow", 14, TH["primary"], 2)])
        elif st == "today":
            dot = circle(size, "none", [circle(10, TH["primary"], [])], stroke=TH["primary"], strokeWeight=2)
        else:
            dot = circle(size, "none", [], stroke=TH["border"], strokeWeight=2)
        cells.append(col(dot, T(lab, 10, "Medium", TH["text2"]), gap=4, crossAlign="center", sizingH="fill"))
    return row(*cells, gap=4, mainAlign="spaceBetween")


def week_dots_w(states):
    cells = []
    for lab, st in zip(DAYS, states):
        if st == "done":
            dot = circle(26, "#3DD598", [ico("check", 12, "#FFFFFF", 3)])
        elif st == "freeze":
            dot = circle(26, "#FFFFFF33", [ico("snow", 12, "#FFFFFF", 2)])
        elif st == "today":
            dot = circle(26, "none", [circle(8, "#FFFFFF", [])], stroke="#FFFFFF", strokeWeight=2)
        else:
            dot = circle(26, "none", [], stroke="#FFFFFF55", strokeWeight=2)
        cells.append(col(dot, T(lab, 9, "Medium", "#FFFFFFB3"), gap=3, crossAlign="center", sizingH="fill"))
    return row(*cells, gap=4)


def week_pill(txt="4 dari 7"):
    return F("Week Pill", [ico("flame", 14, TH["gold"], 2), T(txt, 11, "SemiBold", TH["gold"])], fill=tone(TH["gold"]), cornerRadius=999,
             layout="horizontal", gap=5, padding=[6, 10, 6, 10], crossAlign="center", sizingH="hug", sizingV="hug", clip=False)


def disclaimer(txt):
    return row(ico("info", 14, TH["muted"]), T(txt, 10, "Regular", TH["muted"], sizingH="fill"), crossAlign="min", gap=8)


def ring(sel):
    if sel:
        return circle(22, TH["primary"], [ico("check", 12, "#FFFFFF", 3)])
    return circle(22, "none", [], stroke=TH["border"], strokeWeight=2)


# ---------------- Onboarding ----------------
GROUP_HOOK = None  # prototipe: fungsi(options_builder) -> [node] yang membungkus 5 pilihan sebagai radio interaktif


def hambatan_options(sel=0):
    def opt(icn, title, sub, on=False):
        return F("Option", [badge_icon(icn, TH["primary"] if on else TH["text2"], 40, 12, 20),
                            col(T(title, 14, "SemiBold"), T(sub, 11, "Regular", TH["text2"]), gap=1, sizingH="fill"), ring(on)],
                 fill=TH["primarySoft"] if on else TH["card"], stroke=TH["primary"] if on else TH["border"], cornerRadius=16, padding=14,
                 layout="horizontal", gap=12, crossAlign="center", sizingH="fill", sizingV="hug", clip=False)
    rows = [("clock", "Sering lupa", "Ingat-ingat sore hari, sudah terlalu banyak"), ("lightning", "Malas, terlalu ribet", "Mengetik tiap pengeluaran melelahkan"),
            ("eye", "Takut lihat angkanya", "Lebih nyaman tidak tahu"), ("bulb", "Tidak tahu manfaatnya", "Dicatat pun, lalu apa?"),
            ("list", "Terlalu banyak sekaligus", "Mulai, lalu kewalahan")]
    return [opt(i, t, sub, k == sel) for k, (i, t, sub) in enumerate(rows)]


def ob_hambatan():
    opts = hambatan_options(0) if GROUP_HOOK is None else GROUP_HOOK(hambatan_options)
    body = [row(circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]), progress(2 / 6, TH["primary"], 6), T("2/6", 12, "SemiBold", TH["text2"]), gap=12),
            spacer(6),
            T("Kenapa selama ini susah mencatat?", 24, "SemiBold", sizingH="fill"),
            T("Jujur saja. Jawabanmu menentukan cara kami membantu. Pilih yang paling sering.", 13, "Regular", TH["text2"], sizingH="fill"),
            *opts,
            spacer(4, True),
            btn("Lanjut"), T("Tidak ada jawaban salah. Bisa diubah kapan saja di Profil.", 11, "Regular", TH["muted"], textAlign="center", sizingH="fill")]
    return scr("V3-01 Onboarding · Hambatan", 0, 0, body, pad=(54, 20, 20, 20))


def ob_jalur():
    step = lambda n, t, s: row(circle(28, TH["primarySoft"], [T(n, 12, "SemiBold", TH["primary"])]),
                               col(T(t, 13, "SemiBold"), T(s, 11, "Regular", TH["text2"]), gap=1, sizingH="fill"), gap=12, crossAlign="min")
    body = [row(circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]), progress(.5, TH["primary"], 6), T("3/6", 12, "SemiBold", TH["text2"]), gap=12),
            hero_card(row(chip("Jalur kamu", "#FFFFFF26", "#FFFFFF", 10), chip("Penjaga", "#FFFFFF26", "#FFFFFF", 10), gap=8, sizingH="hug"),
                       T("Tutup Hari dalam 10 detik", 24, "SemiBold", "#FFFFFF", sizingH="fill"),
                       T("Kamu sering lupa dan ingin yang ringan. Kami bantu dengan pengingat tepat waktu dan konfirmasi satu ketuk.", 12, "Regular", "#FFFFFFCC", sizingH="fill")),
            T("Rencana awalmu", 15, "SemiBold"),
            card(step("1", "Pengingat jam 20:30", "Sesuai jam yang kamu pilih. Mati kapan saja."), divider(),
                 step("2", "Tangkap dari notifikasi (Android)", "Opsional. Teks asli tidak disimpan."), divider(),
                 step("3", "Tutup hari: Betul / Ubah", "Rata-rata 10 detik per hari."), gap=12),
            card(row(ico("shield", 18, TH["primary"]), T("Nada tenang aktif. Peringkat dan kompetisi mati secara bawaan; bisa dinyalakan nanti.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"),
                 fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12),
            spacer(4, True), btn("Mulai", icon="check"), btn("Isi riwayat 1 bulan dari impor", "outline", icon="upload")]
    return scr("V3-02 Onboarding · Jalur masuk", 0, 0, body, pad=(54, 20, 20, 20))


# ---------------- Beranda ----------------
def beranda():
    top = row(avatar("R", TH["primary"], 42, 16), col(T("Halo, Rahmat", 15, "SemiBold"), T("Kamis, 28 November", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
              week_pill(), circle(44, TH["card"], [ico("bell", 18)], stroke=TH["border"]), gap=10)
    hero = hero_card(row(T("Hari ini", 12, "Medium", "#FFFFFFCC"), chip("4 item menunggu", "#FFFFFF26", "#FFFFFF", 10), mainAlign="spaceBetween"),
                     T("Tutup harimu", 26, "SemiBold", "#FFFFFF"),
                     T("3 dari notifikasi, 1 dari menu Bagikan. Cukup periksa lalu tekan Betul.", 12, "Regular", "#FFFFFFCC", sizingH="fill"),
                     F("Hero Btn", [T("Tutup Hari  ·  10 detik", 15, "SemiBold", HERO)], fill="#FFFFFF", cornerRadius=14, padding=[14, 20, 14, 20], layout="horizontal",
                       mainAlign="center", sizingH="fill", sizingV="hug", clip=False),
                     T("Tidak ada transaksi hari ini", 12, "SemiBold", "#FFFFFF", textAlign="center", sizingH="fill"), gap=12)
    week = card(row(T("Minggu ini", 14, "SemiBold", sizingH="fill"), T("4 dari 7 hari", 12, "SemiBold", TH["primary"])),
                week_dots(["done", "done", "freeze", "done", "today", "todo", "todo"]),
                T("Tujuan minggu ini 5 hari. Kamu butuh 1 hari lagi. Pembeku streak: 2 tersisa bulan ini.", 11, "Regular", TH["text2"], sizingH="fill"), gap=12, pad=14)
    cek = card(row(badge_icon("wallet", TH["green"], 40), col(T("Cek saldo 10 detik", 13, "SemiBold"), T("Ketik saldo GoPay sekarang. Kami cari selisihnya.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                   chip("Cek", TH["primarySoft"], TH["primary"], 11)), pad=14)
    tahap = card(row(T("Tahap Kebebasan", 14, "SemiBold", sizingH="fill"), tercatat()),
                 row(circle(34, TH["primarySoft"], [T("2", 14, "SemiBold", TH["primary"])]), col(T("Stabil", 14, "SemiBold"), T("Menuju Tahap 3 · Aman", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                     T("0,8 / 3 bln", 12, "SemiBold", TH["primary"])),
                 progress(.27, TH["green"]), T("Dana darurat: 0,8 dari 3 bulan pengeluaran esensial.", 11, "Regular", TH["text2"], sizingH="fill"), pad=14, gap=10)
    insight = card(row(circle(34, TH["primarySoft"], [ico("sparkle", 18, TH["primary"])]),
                       col(T("Insight 3 hari", 11, "SemiBold", TH["primary"]), T("Makanan 38% dari pengeluaranmu minggu ini.", 13, "SemiBold", sizingH="fill"), gap=2, sizingH="fill")),
                   disclaimer("Dari transaksi Tercatat 26 sampai 28 Nov. Bukan nasihat investasi."), pad=14, gap=10)
    return scr("V3-03 Beranda · Tutup Hari", 0, 0, [top, hero, week, cek, tahap, insight], "Beranda", h=1180)


def beranda_tenang():
    top = row(avatar("R", TH["primary"], 42, 16), col(T("Halo, Rahmat", 15, "SemiBold"), T("Kamis, 28 November", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
              circle(44, TH["card"], [ico("bell", 18)], stroke=TH["border"]), gap=10)
    main = card(T("Hari ini", 12, "Medium", TH["text2"]), T("Ada 4 hal untuk diperiksa", 20, "SemiBold", sizingH="fill"),
                T("Tidak ada target, streak, atau peringkat. Hanya yang tercatat.", 12, "Regular", TH["text2"], sizingH="fill"), btn("Tutup Hari", icon="check"),
                T("Tidak ada transaksi hari ini", 12, "SemiBold", TH["primary"], textAlign="center", sizingH="fill"), gap=12, pad=18)
    snap = card(row(T("Ringkasan November", 14, "SemiBold", sizingH="fill"), tercatat()),
                row(col(T("Pemasukan", 11, "Medium", TH["text2"]), T("Rp 6,5 jt", 14, "SemiBold"), gap=2, sizingH="fill"),
                    col(T("Pengeluaran", 11, "Medium", TH["text2"]), T("Rp 3,3 jt", 14, "SemiBold"), gap=2, sizingH="fill"),
                    col(T("Menabung", 11, "Medium", TH["text2"]), T("49,5%", 14, "SemiBold", TH["green"]), gap=2, sizingH="fill")), gap=12, pad=14)
    note = card(row(ico("snow", 18, TH["primary"]), col(T("Mode tenang aktif", 13, "SemiBold"), T("Streak, XP, dan peringkat disembunyikan. Hari yang kamu tutup tetap dihitung.", 11, "Regular", TH["text2"], sizingH="fill"), gap=2, sizingH="fill"), crossAlign="min"),
                fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=14)
    return scr("V3-04 Beranda · Mode tenang", 0, 0, [top, main, snap, note, btn("Matikan mode tenang", "outline")], "Beranda", h=844)


# ---------------- Tutup Hari ----------------
def tutup_hari():
    def item(icn, color, title, sub, amt, src, done=False):
        right = (circle(34, TH["green"], [ico("check", 16, "#FFFFFF", 3)]) if done else
                 F("Ok", [T("Betul", 12, "SemiBold", TH["onPrimary"])], fill=TH["primary"], cornerRadius=999, padding=[8, 14, 8, 14],
                   layout="horizontal", sizingH="hug", sizingV="hug", clip=False))
        return card(row(badge_icon(icn, color, 40, 12, 20), col(T(title, 13, "SemiBold"), T(sub, 11, "Regular", TH["text2"]), gap=1, sizingH="fill"), T(amt, 13, "SemiBold")),
                    row(chip(src, TH["fill"], TH["text2"], 10), T("Ubah", 12, "SemiBold", TH["primary"]), right, gap=10, mainAlign="spaceBetween"), pad=12, gap=10)
    body = [appbar("Tutup Hari"),
            row(T("Kamis, 28 November", 12, "Medium", TH["text2"], sizingH="fill"), T("3 dari 4 selesai", 12, "SemiBold", TH["primary"])),
            progress(.75, TH["green"]),
            item("coffee", "#F59E0B", "Kopi Kenangan", "Makanan · GoPay", "−Rp 28.000", "Notifikasi", True),
            item("car", "#3B82F6", "Gojek", "Transportasi · GoPay", "−Rp 17.500", "Notifikasi", True),
            item("receipt", "#8B5CF6", "Alfamart", "Belanja · Tunai", "−Rp 64.200", "Dibagikan", True),
            item("bag", "#EC4899", "Tokopedia", "Belanja · BCA", "−Rp 189.000", "Notifikasi"),
            spacer(4, True),
            btn("Betul semua (1 tersisa)", icon="check"), btn("Tidak ada transaksi lain", "outline"),
            disclaimer("Teks notifikasi asli tidak disimpan. Item hanya masuk antrean sampai kamu menekan Betul.")]
    return scr("V3-05 Tutup Hari", 0, 0, body, pad=(54, 20, 20, 20))


def hari_tertutup():
    body = [spacer(30),
            col(circle(96, tone(TH["green"]), [circle(68, TH["green"], [ico("check", 36, "#FFFFFF", 3.5)])]), gap=0, crossAlign="center", sizingH="fill"),
            T("Hari ini tertutup", 26, "SemiBold", textAlign="center", sizingH="fill"),
            T("Kamis, 28 November · 4 transaksi dikonfirmasi", 12, "Regular", TH["text2"], textAlign="center", sizingH="fill"),
            card(row(T("Minggu ini", 14, "SemiBold", sizingH="fill"), week_pill("5 dari 7")),
                 week_dots(["done", "done", "freeze", "done", "done", "todo", "todo"]),
                 row(T("Total hari tertutup", 12, "Medium", TH["text2"], sizingH="fill"), T("42", 16, "SemiBold", TH["primary"])), gap=12, pad=14),
            card(row(circle(34, TH["primarySoft"], [ico("sparkle", 18, TH["primary"])]),
                     col(T("Insight hari ini", 11, "SemiBold", TH["primary"]), T("Kamu belanja Rp 64.200 lebih sedikit dari kemarin.", 13, "SemiBold", sizingH="fill"), gap=2, sizingH="fill")),
                 disclaimer("Dari transaksi Tercatat. Bukan nasihat investasi."), pad=14, gap=10),
            row(chip("+10 XP", tone(TH["gold"]), TH["gold"], 11), T("untuk hari yang kamu tutup", 11, "Regular", TH["text2"]), gap=8, mainAlign="center"),
            spacer(4, True), btn("Selesai"), T("Lihat ringkasan minggu ini", 12, "SemiBold", TH["primary"], textAlign="center", sizingH="fill")]
    return scr("V3-06 Hari tertutup", 0, 0, body, pad=(54, 20, 20, 20))


# ---------------- Cek saldo ----------------
def cek_saldo():
    body = [appbar("Cek saldo"),
            segmented(["GoPay", "BCA", "Tunai"], 0),
            card(T("Saldo GoPay sekarang", 12, "Medium", TH["text2"]), row(T("Rp", 16, "SemiBold", TH["text2"]), T("412.000", 34, "SemiBold", sizingH="fill")),
                 T("Lihat di aplikasi GoPay lalu ketik di sini. 10 detik.", 11, "Regular", TH["muted"], sizingH="fill"), gap=8, pad=16),
            card(row(T("Hasil pencocokan", 14, "SemiBold", sizingH="fill"), perkiraan()),
                 row(T("Saldo sebelumnya (21 Nov)", 12, "Regular", TH["text2"], sizingH="fill"), T("Rp 1.000.000", 12, "SemiBold")),
                 row(T("Transaksi tercatat", 12, "Regular", TH["text2"], sizingH="fill"), T("−Rp 503.000", 12, "SemiBold")),
                 divider(),
                 row(T("Belum terjelaskan", 13, "SemiBold", sizingH="fill"), T("−Rp 85.000", 14, "SemiBold", TH["warning"])),
                 T("Mungkin pengeluaran tunai atau biaya yang belum tertangkap. Tidak apa-apa.", 11, "Regular", TH["text2"], sizingH="fill"), gap=10, pad=14),
            T("Bagaimana menandainya?", 14, "SemiBold"),
            btn("Tandai sebagai Tunai", "tonal", icon="wallet"), btn("Tidak terperinci (satu baris)", "outline", icon="list"), btn("Cari transaksinya", "outline", icon="search"),
            spacer(4, True), disclaimer("Setelah ditandai, hari ini ikut tertutup. Kekayaan bersihmu tetap benar.")]
    return scr("V3-07 Cek saldo 10 detik", 0, 0, body, pad=(54, 20, 20, 20))


# ---------------- Pemulihan ----------------
def kembali():
    hero = hero_card(ico("flame", 30, "#FFB347", 2), T("Selamat datang kembali", 26, "SemiBold", "#FFFFFF", sizingH="fill"),
                     T("9 hari tidak ada catatan. Tidak apa-apa; hidup memang sibuk.", 13, "Regular", "#FFFFFFCC", sizingH="fill"), gap=10, pad=22)
    body = [spacer(10), hero,
            card(row(col(T("Yang tidak hilang", 11, "Medium", TH["text2"]), T("42 hari tertutup", 20, "SemiBold", TH["primary"]), gap=0, sizingH="fill"), ico("shield", 28, TH["primary"], 2)),
                 T("Total ini tidak pernah berkurang. Rank Terjaga dan semua pencapaianmu aman.", 12, "Regular", TH["text2"], sizingH="fill"), gap=8, pad=16),
            card(T("Pulihkan dengan satu hari", 14, "SemiBold"), T("Tutup hari ini saja untuk memulihkan streak mingguanmu. Tidak perlu mengejar 9 hari yang lewat.", 12, "Regular", TH["text2"], sizingH="fill"),
                 week_dots(["freeze", "freeze", "freeze", "todo", "todo", "todo", "today"]), gap=12, pad=16),
            spacer(4, True), btn("Tutup 1 hari sekarang", icon="check"), btn("Mulai dari awal minggu", "outline"),
            disclaimer("Kami tidak mengirim pengingat rasa bersalah. Bisa mengatur pengingat di Profil.")]
    return scr("V3-08 Selamat datang kembali", 0, 0, body, pad=(54, 20, 20, 20))


# ---------------- Tahap Kebebasan ----------------
def tahap():
    def st(n, name, sub, state):
        done, cur = state == "done", state == "cur"
        if done:
            dot = circle(34, TH["green"], [ico("check", 16, "#FFFFFF", 3)])
        elif cur:
            dot = circle(34, TH["primary"], [T(str(n), 14, "SemiBold", "#FFFFFF")])
        else:
            dot = circle(34, "none", [T(str(n), 14, "SemiBold", TH["muted"])], stroke=TH["border"], strokeWeight=2)
        kids = [dot, col(T(name, 14, "SemiBold", TH["text"] if (done or cur) else TH["text2"]), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill")]
        if cur:
            kids.append(chip("Sekarang", TH["primary"], TH["onPrimary"], 10))
        return F("Stage", kids, fill=TH["primarySoft"] if cur else "none", cornerRadius=14, padding=[10, 10, 10, 10], layout="horizontal", gap=12,
                 crossAlign="center", sizingH="fill", sizingV="hug", clip=False)
    req = lambda t, v, ok: row(ring(ok), T(t, 12, "Regular", sizingH="fill"), T(v, 12, "SemiBold", TH["green"] if ok else TH["text2"]), gap=10)
    body = [appbar("Tahap Kebebasan"),
            row(T("Berdasarkan angka Tercatat, bukan XP.", 12, "Regular", TH["text2"], sizingH="fill"), tercatat()),
            card(st(1, "Tahu", "Gambaran uangmu lengkap", "done"), st(2, "Stabil", "Tidak minus, dana darurat 1 bulan", "done"), st(3, "Aman", "Dana darurat 3 bulan, utang tidak naik", "cur"),
                 st(4, "Bertumbuh", "Menabung 20% selama 3 bulan", "todo"), st(5, "Mandiri", "Penghasilan pasif menutup sebagian biaya", "todo"), st(6, "Bebas", "Rasio kebebasan finansial 100%", "todo"), gap=4, pad=10),
            card(T("Menuju Tahap 3 · Aman", 14, "SemiBold"), req("Dana darurat 3 bulan", "0,8 / 3", False), req("Utang konsumtif tidak bertambah", "Terpenuhi", True),
                 progress(.27, TH["green"]), btn("Atur tujuan dana darurat", "tonal", icon="target"), gap=10, pad=14),
            disclaimer("Tahap 5 dan 6 berupa rentang perkiraan, bukan tanggal. Ini edukasi, bukan saran investasi.")]
    return scr("V3-09 Tahap Kebebasan Finansial", 0, 0, body, "Tujuan", h=1000)


# ---------------- Progres / rank kebiasaan ----------------
def progres():
    bars = row(*[col(block(22, int(70 * p), TH["primary"] if i == 7 else TH["primarySoft"], 6), T(l, 9, "Medium", TH["text2"]), gap=4, crossAlign="center", sizingH="fill", mainAlign="max")
                 for i, (p, l) in enumerate([(.4, "M1"), (.6, "M2"), (.9, "M3"), (.7, "M4"), (.5, "M5"), (1.0, "M6"), (.8, "M7"), (.6, "Ini")])],
               gap=6, crossAlign="max", mainAlign="spaceBetween", sizingH="fill")
    body = [row(T("Progres", 22, "SemiBold", sizingH="fill"), week_pill("4 dari 7")),
            hero_card(row(T("Rank Kebiasaan", 12, "Medium", "#FFFFFFCC"), chip("bukan kekayaan", "#FFFFFF26", "#FFFFFF", 10), mainAlign="spaceBetween"),
                      row(circle(56, "#FFFFFF26", [ico("medal", 28, "#FFB347", 2)]), col(T("Terjaga", 24, "SemiBold", "#FFFFFF"), T("Menuju Konsisten", 11, "Regular", "#FFFFFFCC"), gap=0, sizingH="fill"), gap=14),
                      progress(.62, "#FFB347", 6, "#FFFFFF33"), T("42 hari tertutup · 18 hari lagi ke Konsisten", 11, "Medium", "#FFFFFFCC", sizingH="fill")),
            card(row(T("8 minggu terakhir", 14, "SemiBold", sizingH="fill"), T("hari tertutup", 11, "Regular", TH["text2"])), bars, T("Minggu yang bolong tidak mengurangi total.", 11, "Regular", TH["text2"], sizingH="fill"), gap=12, pad=14),
            row(card(ico("flame", 18, TH["gold"]), T("Streak mingguan", 11, "Medium", TH["text2"]), T("6 minggu", 15, "SemiBold"), pad=12, gap=6),
                card(ico("snow", 18, TH["primary"]), T("Pembeku", 11, "Medium", TH["text2"]), T("2 tersisa", 15, "SemiBold"), pad=12, gap=6), gap=10, crossAlign="min"),
            card(row(badge_icon("trophy", TH["gold"], 40), col(T("Liga kecil", 13, "SemiBold"), T("±30 orang dengan tahap mirip. Mati bawaan untukmu.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(False)), pad=14)]
    return scr("V3-10 Progres · Rank Kebiasaan", 0, 0, body, "Progres", h=900)


# ---------------- Pengingat dan pemicu ----------------
def pengingat():
    def item(icn, title, sub, on, detail=None):
        kids = [row(badge_icon(icn, TH["primary"], 40), col(T(title, 13, "SemiBold"), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(on))]
        if detail:
            kids.append(T(detail, 11, "SemiBold", TH["primary"]))
        return card(*kids, pad=14, gap=8)
    body = [appbar("Pengingat dan pemicu"),
            T("Momen yang paling mudah diingat. Semuanya bisa dimatikan.", 12, "Regular", TH["text2"], sizingH="fill"),
            item("clock", "Tutup Hari", "Pengingat harian", True, "Jam 20:30 · nada tenang"),
            item("wallet", "Hari gajian", "Tawarkan menyisihkan dulu ke tujuan", True, "Tanggal 25 · 20% ke Dana darurat"),
            item("calendar", "Tagihan jatuh tempo", "Dari catatan berulang", True),
            item("send", "Menu Bagikan", "Bagikan struk atau bukti transfer ke Daily Rank", True),
            item("home", "Widget layar utama", "Tutup Hari tanpa membuka aplikasi", False),
            segmented(["Tenang", "Ringkas", "Semangat"], 0),
            disclaimer("Tanpa pengingat rasa bersalah. Pengingat berhenti sendiri setelah 3 kali diabaikan.")]
    return scr("V3-11 Pengingat dan pemicu", 0, 0, body, pad=(54, 20, 20, 20), h=900)


# ---------------- Widget dan Bagikan ----------------
def widget_bagikan():
    wp = "#1F2A44" if not TH["dark"] else "#0B1020"
    btn_w = lambda t: F("W Btn", [T(t, 11, "SemiBold", HERO)], fill="#FFFFFF", cornerRadius=10, padding=[7, 12, 7, 12], layout="horizontal", mainAlign="center", sizingH="fill", sizingV="hug", clip=False)
    widget_s = F("Widget Small", [row(T("Daily Rank", 10, "SemiBold", "#FFFFFFCC"), ico("flame", 12, "#FFB347", 2), mainAlign="spaceBetween"),
                                  T("4 item", 22, "SemiBold", "#FFFFFF"), T("menunggu hari ini", 10, "Regular", "#FFFFFFCC"), btn_w("Tutup Hari")],
                 fill=HERO, cornerRadius=22, padding=14, layout="vertical", gap=6, width=150, height=150, sizingH="fixed", sizingV="fixed", clip=False)
    widget_m = F("Widget Medium", [row(T("Minggu ini", 11, "SemiBold", "#FFFFFFCC"), T("4 dari 7", 11, "SemiBold", "#FFB347"), mainAlign="spaceBetween"),
                                   week_dots_w(["done", "done", "freeze", "done", "today", "todo", "todo"]),
                                   row(T("Saldo GoPay?", 11, "Medium", "#FFFFFFCC", sizingH="fill"), F("W Btn", [T("Cek saldo", 11, "SemiBold", HERO)], fill="#FFFFFF", cornerRadius=10, padding=[6, 12, 6, 12], layout="horizontal", sizingH="hug", sizingV="hug", clip=False))],
                 fill=HERO, cornerRadius=22, padding=14, layout="vertical", gap=10, width=350, height=130, sizingH="fixed", sizingV="fixed", clip=False)
    sheet = F("Share Sheet", [F("Grab", [], width=40, height=4, fill=TH["border"], cornerRadius=2, sizingH="fixed", sizingV="fixed"),
                              row(circle(40, HERO, [ico("sparkle", 20, "#FFFFFF")]), col(T("Bagikan ke Daily Rank", 14, "SemiBold"), T("Dari Galeri · struk_alfamart.jpg", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"), gap=12),
                              card(row(badge_icon("receipt", "#8B5CF6", 40), col(T("Alfamart", 13, "SemiBold"), T("Belanja · 28 Nov 14:12", 11, "Regular", TH["text2"]), gap=1, sizingH="fill"), T("−Rp 64.200", 13, "SemiBold")),
                                   row(chip("Dibaca di perangkat", TH["fill"], TH["text2"], 10), perkiraan(), gap=8, sizingH="hug"), pad=12, gap=10),
                              btn("Masukkan ke antrean Tutup Hari", icon="check"),
                              T("Foto tidak diunggah. Item baru dicatat setelah kamu menekan Betul.", 10, "Regular", TH["muted"], textAlign="center", sizingH="fill")],
               fill=TH["surface"], cornerRadius=24, padding=[12, 20, 22, 20], layout="vertical", gap=14, crossAlign="center", sizingH="fill", sizingV="hug", clip=False)
    body = [spacer(10), T("Layar utama", 12, "SemiBold", "#FFFFFFB3", sizingH="hug"),
            row(widget_s, col(circle(60, "#FFFFFF26", [ico("camera", 26, "#FFFFFF")]), T("Galeri", 10, "Medium", "#FFFFFFCC"), gap=6, crossAlign="center", sizingH="fill"), gap=12),
            widget_m, spacer(10, True), sheet]
    return scr("V3-12 Widget dan menu Bagikan", 0, 0, body, pad=(54, 20, 0, 20), bg=wp, sc="#FFFFFF")


SCREENS = [ob_hambatan, ob_jalur, beranda, beranda_tenang, tutup_hari, hari_tertutup, cek_saldo, kembali, tahap, progres, pengingat, widget_bagikan]
