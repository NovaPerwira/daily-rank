"""Daily Rank screens, part B: accounts, capture, goals, freedom, progress, profile (S-16..S-50)."""
from lr import TH, F, T, ico, row, col, spacer, divider, circle, block, badge_icon, card, chip, tone, status_chip, \
    tercatat, perkiraan, btn, field, toggle, progress, segmented, tabs_row, avatar, section, tx_row, appbar, idr, \
    scr, hero_card, HERO
from lr_a import C, center, at


def kv(a, b, bc=None):
    return row(T(a, 12, "Medium", TH["text2"], sizingH="fill"), T(b, 12, "SemiBold", bc or TH["text"]))


def acct_row(icon, color, name, sub, bal, chip_=None, neg=False):
    return row(badge_icon(icon, color, 40), col(T(name, 13, "SemiBold"), T(sub, 10, "Regular", TH["text2"]), gap=1, sizingH="fill"),
               col(T(bal, 13, "SemiBold", TH["danger"] if neg else TH["text"]), *([chip_] if chip_ else []), gap=3, crossAlign="max"))


# ============ S-16 Rekening ============
def rekening(x=0, y=0):
    ok, bad, unk = status_chip("Cocok", "ok"), status_chip("Selisih", "bad"), chip("Belum dicek", TH["fill"], TH["text2"], 10)
    body = [row(T("Rekening", 22, "SemiBold"), circle(40, TH["primary"], [ico("plus", 20, TH["onPrimary"], 2.5)]), mainAlign="spaceBetween"),
            card(T("Total aset", 11, "Medium", TH["text2"]), T("Rp 14.420.000", 22, "SemiBold"), row(T("Utang", 11, "Medium", TH["text2"], sizingH="hug"), T("Rp 1.200.000", 11, "SemiBold", TH["danger"], sizingH="hug"), gap=6), gap=4),
            T("Aset", 12, "SemiBold", TH["text2"]),
            card(acct_row("bank", TH["primary"], "BCA Tabungan", "Bank", "Rp 8.450.000", ok), divider(),
                 acct_row("wallet", TH["green"], "GoPay", "E-wallet", "Rp 650.000", unk), divider(),
                 acct_row("coffee", TH["warning"], "Kas", "Tunai", "Rp 320.000", bad), divider(),
                 acct_row("piggy", "#14B8A6", "Dana Darurat (Jago)", "Tabungan", "Rp 5.000.000", ok), gap=12, pad=14),
            T("Utang", 12, "SemiBold", TH["text2"]),
            card(acct_row("card", TH["danger"], "Kartu Kredit", "Utang · saldo awal belum diisi", "Belum diisi", chip("Isi saldo awal", TH["primarySoft"], TH["primary"], 10)), pad=14),
            card(row(ico("upload", 18, TH["primary"]), col(T("Rekening dari perangkat ini akan disimpan di akunmu", 12, "SemiBold"), T("Lihat pratinjau sebelum diunggah. Aman diulang.", 10, "Regular", TH["text2"]), gap=0, sizingH="fill")),
                 fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=14)]
    return scr("S-16 Rekening", x, y, body, "Profil", h=900)


# ============ S-17 Rekonsiliasi ============
def rekonsiliasi(x=0, y=0):
    body = [appbar("Cocokkan saldo"),
            card(row(badge_icon("bank", TH["primary"], 40), col(T("BCA Tabungan", 14, "SemiBold"), T("Saldo tercatat Rp 8.450.000", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")), pad=14),
            field("Saldo di mutasi bank", "Rp 8.520.000", True), field("Per tanggal", "28 November 2026", True, icon="calendar"),
            card(T("Hasil perbandingan", 13, "SemiBold"), kv("Dihitung aplikasi", "Rp 8.450.000"), kv("Mutasi bank", "Rp 8.520.000"), divider(),
                 row(T("Selisih", 12, "SemiBold", sizingH="fill"), T("+Rp 70.000", 14, "SemiBold", TH["danger"])), pad=14, gap=10),
            card(row(ico("info", 16, TH["warning"]), T("Penyesuaian diberi label dan tidak dihitung sebagai pemasukan atau pengeluaran.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), pad=12),
            spacer(fill=True), btn("Buat penyesuaian +Rp 70.000"), btn("Cari transaksi yang hilang", "tonal")]
    return scr("S-17 Rekonsiliasi", x, y, body, pad=(54, 20, 24, 20), gap=12)


# ============ S-18 Antrean tinjauan ============
def antrean(x=0, y=0):
    def item(icon, title, sub, amount, reason, rk, src):
        return card(row(badge_icon(icon, TH["primary"], 36, 10, 18), col(T(title, 13, "SemiBold"), T(sub, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), T(amount, 13, "SemiBold")),
                    row(status_chip(reason, rk), chip(src, TH["fill"], TH["text2"], 10), gap=6),
                    row(btn("Ubah", "outline"), btn("Terima"), gap=8), gap=10, pad=14)
    body = [row(T("Perlu ditinjau", 22, "SemiBold"), chip("3", TH["warning"], "#14171F", 11), mainAlign="spaceBetween"),
            T("Impor, notifikasi, dan saran AI masuk ke sini dulu. Tidak ada yang diterima otomatis.", 11, "Regular", TH["text2"]),
            item("receipt", "Kopi Kenangan", "28 Nov · GoPay", "−Rp 32.000", "Mungkin duplikat", "warn", "Notifikasi"),
            item("swap", "Transfer ke BRI", "27 Nov · BCA", "−Rp 500.000", "Transfer? tujuan belum jelas", "info", "Impor"),
            item("file", "Baris 14 mutasi.csv", "26 Nov", "Rp ?", "Format tidak dikenali", "bad", "Impor"),
            btn("Terima semua yang yakin (0)", "outline")]
    return scr("S-18 Antrean tinjauan", x, y, body, "Transaksi", h=900)


# ============ S-19 Impor ============
def impor(x=0, y=0):
    steps = row(*[col(circle(26, TH["primary"] if k <= 1 else TH["fill"], [T(str(k + 1), 11, "SemiBold", TH["onPrimary"] if k <= 1 else TH["text2"])]), T(t, 9, "Medium", TH["text2"]), gap=4, crossAlign="center", sizingH="fill")
                  for k, t in enumerate(["Sumber", "Pratinjau", "Pertanyaan", "Konfirmasi"])], gap=4)
    body = [appbar("Impor transaksi"), steps,
            card(row(badge_icon("file", TH["green"], 40), col(T("mutasi-bca-nov.csv", 13, "SemiBold"), T("Format dikenali: BCA CSV", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), status_chip("Didukung", "ok")), pad=14),
            card(T("Pratinjau", 13, "SemiBold"), row(col(T("48", 22, "SemiBold", TH["green"]), T("Baru", 10, "Medium", TH["text2"]), gap=0), col(T("6", 22, "SemiBold", TH["warning"]), T("Perlu ditinjau", 10, "Medium", TH["text2"]), gap=0),
                                                       col(T("2", 22, "SemiBold", TH["danger"]), T("Error", 10, "Medium", TH["text2"]), gap=0), gap=28, sizingH="hug"), divider(),
                 row(ico("info", 14, TH["danger"]), T("Baris 14 dan 31: tanggal tidak terbaca", 11, "Regular", TH["text2"], sizingH="fill")), pad=14, gap=12),
            card(T("Format yang didukung", 12, "SemiBold"), row(*[chip(t, TH["fill"], TH["text2"], 10) for t in ["CSV", "XLSX", "PDF teks", "Tempel"]], gap=6),
                 T("Format lain ditandai Belum didukung, bukan ditebak.", 10, "Regular", TH["muted"]), pad=14, gap=8),
            card(row(ico("sync", 16, TH["primary"]), T("Impor ulang file yang sama tidak membuat data baru: 0 baru, 48 sudah ada.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12),
            spacer(fill=True), btn("Lanjut ke pertanyaan")]
    return scr("S-19 Impor", x, y, body, pad=(54, 20, 24, 20), gap=12)


# ============ S-20 Pencatatan otomatis ============
def autocapture(x=0, y=0):
    body = [appbar("Pencatatan otomatis"),
            card(row(badge_icon("bell", TH["primary"], 40), col(T("Tangkap dari notifikasi", 13, "SemiBold"), T("Android saja · hanya data ternormalisasi", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), toggle(True)), pad=14),
            card(row(ico("shield", 16, TH["green"]), T("Teks notifikasi mentah tidak disimpan. Hasil masuk ke antrean tinjauan.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), pad=12),
            T("Sumber ke rekening", 12, "SemiBold", TH["text2"]),
            card(row(badge_icon("bank", TH["primary"], 36, 10, 18), col(T("m-BCA", 13, "SemiBold"), T("→ BCA Tabungan", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), status_chip("Dipetakan", "ok")), divider(),
                 row(badge_icon("wallet", TH["warning"], 36, 10, 18), col(T("GoPay", 13, "SemiBold"), T("Belum dipetakan", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), chip("Petakan", TH["primarySoft"], TH["primary"], 10)), pad=14, gap=12),
            card(row(col(T("Akses notifikasi", 13, "SemiBold"), T("Diizinkan di pengaturan Android", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), status_chip("Aktif", "ok")), pad=14),
            T("Di iOS dan web fitur ini disembunyikan. Tersedia di Android.", 10, "Regular", TH["muted"], **C())]
    return scr("S-20 Pencatatan otomatis", x, y, body, pad=(54, 20, 24, 20), gap=12)


# ============ S-30 Sumber penghasilan ============
def sumber(x=0, y=0):
    def src(icon, c, name, kind, total, share):
        return card(row(badge_icon(icon, c, 40), col(T(name, 13, "SemiBold"), T(kind, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), T(total, 12, "SemiBold", TH["green"])),
                    row(progress(share, c, 6), T(f"{int(share * 100)}%", 10, "SemiBold", TH["text2"], sizingH="hug"), gap=8), pad=14, gap=10)
    body = [row(T("Sumber penghasilan", 20, "SemiBold"), circle(40, TH["primary"], [ico("plus", 20, TH["onPrimary"], 2.5)]), mainAlign="spaceBetween"),
            card(T("Total diterima 12 bulan", 11, "Medium", TH["text2"]), T("Rp 78.500.000", 22, "SemiBold"),
                 row(chip("Konsentrasi 85%", TH["warning"] + "26", TH["warning"], 10), tercatat(), gap=6),
                 T("Hanya yang diterima dihitung sebagai penghasilan.", 10, "Regular", TH["muted"]), gap=6),
            src("bank", TH["primary"], "Gaji kantor", "Gaji · bulanan", "Rp 66.700.000", .85),
            src("edit", TH["green"], "Freelance desain", "Freelance · tidak tetap", "Rp 9.300.000", .12),
            src("piggy", "#14B8A6", "Bunga tabungan", "Pendapatan investasi", "Rp 2.500.000", .03),
            card(T("Stabilitas", 12, "SemiBold"), T("Belum cukup data. Perlu minimal 6 bulan penghasilan.", 11, "Regular", TH["text2"]), pad=14, gap=6)]
    return scr("S-30 Sumber penghasilan", x, y, body, "Profil", h=844)


# ============ S-31..S-33 Tujuan ============
def tujuan_tabs(i):
    return tabs_row(["Kebebasan", "Tabungan", "Anggaran", "Utang", "Investasi"], i)


def tujuan(x=0, y=0):
    def goal(icon, c, name, cur, tgt, pct, date):
        return card(row(badge_icon(icon, c, 40), col(T(name, 13, "SemiBold"), T(date, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), T(f"{int(pct * 100)}%", 13, "SemiBold", c)),
                    progress(pct, c), row(T(cur, 10, "Medium", TH["text2"], sizingH="fill"), T(tgt, 10, "Medium", TH["text2"])), pad=14, gap=10)
    body = [T("Tujuan", 22, "SemiBold"), tujuan_tabs(1),
            goal("shield", TH["green"], "Dana darurat", "Rp 5.000.000", "Rp 6.000.000", .83, "Target Des 2026"),
            goal("globe", TH["primary"], "Liburan Bali", "Rp 1.600.000", "Rp 5.000.000", .32, "Target Jun 2027"),
            goal("card", TH["warning"], "Uang muka motor", "Rp 2.000.000", "Rp 12.000.000", .17, "Tanpa tenggat"),
            card(row(ico("info", 16, TH["primary"]), T("Alokasi menandai uang tanpa memindahkannya. Alokasi melebihi saldo likuid rekening akan diblokir.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12),
            btn("Tambah tujuan", icon="plus")]
    return scr("S-31 Tujuan", x, y, body, "Tujuan", h=844)


def anggaran(x=0, y=0):
    def bud(icon, c, name, used, tot, pct, state):
        k = "ok" if pct < .8 else ("warn" if pct < 1 else "bad")
        col_ = {"ok": TH["green"], "warn": TH["warning"], "bad": TH["danger"]}[k]
        return card(row(badge_icon(icon, c, 36, 10, 18), col(T(name, 13, "SemiBold"), T(f"{used} dari {tot}", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), status_chip(state, k)),
                    progress(min(pct, 1), col_), pad=14, gap=10)
    body = [T("Tujuan", 22, "SemiBold"), tujuan_tabs(2),
            card(row(col(T("Sisa budget November", 11, "Medium", TH["text2"]), T("Rp 1.020.000", 20, "SemiBold"), gap=0, sizingH="fill"), tercatat()),
                 T("Memakai pengeluaran bersih. Refund mengurangi, transfer tidak dihitung.", 10, "Regular", TH["muted"]), pad=14, gap=6),
            bud("coffee", "#F59E0B", "Makanan", "Rp 1.200.000", "Rp 1.500.000", .8, "Hampir habis"),
            bud("car", TH["primary"], "Transport", "Rp 380.000", "Rp 600.000", .63, "Aman"),
            bud("bag", TH["danger"], "Belanja", "Rp 940.000", "Rp 800.000", 1.17, "Melebihi"),
            bud("bulb", TH["warning"], "Tagihan", "Rp 760.000", "Rp 900.000", .84, "Hampir habis"),
            btn("Buat anggaran", icon="plus")]
    return scr("S-32 Anggaran", x, y, body, "Tujuan", h=880)


def utang(x=0, y=0):
    body = [T("Tujuan", 22, "SemiBold"), tujuan_tabs(3),
            card(T("Total utang", 11, "Medium", TH["text2"]), T("Rp 1.200.000", 22, "SemiBold", TH["danger"]), T("Membayar utang adalah transfer. Bunga dicatat sebagai pengeluaran.", 10, "Regular", TH["muted"]), pad=14, gap=4),
            card(row(badge_icon("card", TH["danger"], 40), col(T("Kartu Kredit", 14, "SemiBold"), T("Bunga 2,25%/bulan", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), T("Rp 1.200.000", 13, "SemiBold", TH["danger"])), divider(),
                 kv("Pembayaran minimum", "Rp 120.000"), kv("Jatuh tempo", "5 Desember"), progress(.4, TH["danger"]), T("Terbayar 40% dari tagihan awal", 10, "Regular", TH["text2"]), btn("Catat pembayaran", "tonal"), pad=14, gap=10)]
    return scr("S-33 Utang", x, y, body, "Tujuan", h=844)


# ============ S-34 Kebebasan finansial ============
def kebebasan(x=0, y=0):
    banner = F("Banner", [ico("info", 16, TH["warning"]), T("Perkiraan, bukan janji. Asumsi tertulis di samping tiap angka.", 11, "Medium", TH["warning"], sizingH="fill")],
               layout="horizontal", gap=8, crossAlign="center", padding=12, fill="none", stroke=TH["warning"], dashes=[5, 4], cornerRadius=12, sizingH="fill", sizingV="hug")
    scen = lambda n, yrs, rng, c: F(f"Scenario {n}", [row(T(n, 12, "SemiBold", sizingH="fill"), perkiraan()), T(yrs, 20, "SemiBold", c), T(rng, 10, "Regular", TH["text2"])],
                                    layout="vertical", gap=4, padding=14, fill="none", stroke=TH["border"], dashes=[5, 4], cornerRadius=14, sizingH="fill", sizingV="hug")
    body = [T("Tujuan", 22, "SemiBold"), tujuan_tabs(0), banner,
            card(T("Target kebebasan finansial", 11, "Medium", TH["text2"]), T("Rp 1.200.000.000", 22, "SemiBold"), row(progress(.011, TH["primary"]), T("1,1%", 11, "SemiBold", TH["primary"], sizingH="hug"), gap=8),
                 row(tercatat(), T("Tercatat: Rp 13,2 jt aset bersih", 10, "Regular", TH["text2"])), gap=8, pad=14),
            T("Skenario", 12, "SemiBold", TH["text2"]),
            scen("Konservatif", "± 34 tahun", "Imbal hasil 4%, inflasi 4%", TH["text"]),
            scen("Dasar", "± 27 tahun", "Imbal hasil 7%, inflasi 4%", TH["text"]),
            scen("Optimistis", "± 22 tahun", "Imbal hasil 10%, inflasi 3%", TH["text"]),
            card(T("Asumsi (bisa diubah)", 12, "SemiBold"), kv("Basis pengeluaran", "Esensial Rp 2,4 jt/bln"), kv("Tingkat penarikan", "4%"), kv("Kontribusi bulanan", "Rp 1,6 jt"), kv("Cakupan data", "5 bulan"), pad=14, gap=10),
            btn("Simpan asumsi", "tonal")]
    return scr("S-34 Kebebasan finansial", x, y, body, "Tujuan", h=1120)


# ============ S-35 Kekayaan bersih ============
def kekayaan(x=0, y=0):
    bars = [("Jul", 40), ("Agu", 52), ("Sep", 58), ("Okt", 66), ("Nov", 78)]
    chart = card(row(col(T("Kekayaan bersih", 11, "Medium", TH["text2"]), T("Rp 13.220.000", 22, "SemiBold"), gap=0, sizingH="fill"), tercatat()),
                 F("Bars", [col(block(32, h, TH["primary"] if k == 4 else TH["primarySoft"], 8), T(m, 10, "Medium", TH["text2"]), gap=6, crossAlign="center") for k, (m, h) in enumerate(bars)],
                   layout="horizontal", mainAlign="spaceBetween", crossAlign="max", padding=[8, 8, 0, 8], sizingH="fill", sizingV="hug"), pad=14, gap=14)
    body = [appbar("Kekayaan bersih"), chart,
            card(T("Aset", 12, "SemiBold", TH["green"]), kv("BCA Tabungan", "Rp 8.450.000"), kv("Dana Darurat (Jago)", "Rp 5.000.000"), kv("GoPay", "Rp 650.000"), kv("Kas", "Rp 320.000"), pad=14, gap=10),
            card(T("Utang", 12, "SemiBold", TH["danger"]), kv("Kartu Kredit", "Utang Rp 1.200.000", TH["danger"]), pad=14, gap=10),
            card(row(T("Tampilkan catatan memo", 12, "SemiBold", sizingH="fill"), toggle(False)), T("Piutang dan modal bisnis tidak dihitung secara default.", 10, "Regular", TH["muted"]), pad=14, gap=6),
            card(row(ico("info", 16, TH["warning"]), T("1 rekening belum punya saldo awal, jadi total ditandai Belum lengkap.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), pad=12)]
    return scr("S-35 Kekayaan bersih", x, y, body, pad=(54, 20, 24, 20), h=844, gap=12)


# ============ S-36 Tinjauan mingguan ============
def mingguan(x=0, y=0):
    cmp_ = lambda a, v, p, c: card(T(a, 10, "Medium", TH["text2"]), T(v, 13, "SemiBold"), T(p, 10, "SemiBold", c), pad=12, gap=3)
    body = [appbar("Tinjauan mingguan"), row(tercatat(), T("21 - 27 Nov", 11, "Medium", TH["text2"]), gap=8),
            row(cmp_("Pemasukan", "Rp 6,5 jt", "▲ 12%", TH["green"]), cmp_("Pengeluaran", "Rp 0,9 jt", "▼ 8%", TH["green"]), cmp_("Ditabung", "Rp 5,6 jt", "▲ 20%", TH["green"]), gap=8, crossAlign="min"),
            card(row(ico("receipt", 16, TH["warning"]), T("3 item belum ditinjau", 12, "SemiBold", sizingH="fill"), chip("Tinjau", TH["primarySoft"], TH["primary"], 10)), pad=12),
            card(T("Saran untuk minggu depan", 13, "SemiBold"), *[row(circle(22, TH["primarySoft"], [T(str(k + 1), 10, "SemiBold", TH["primary"])]), T(t, 12, "Medium", sizingH="fill"), crossAlign="min")
                                                               for k, t in enumerate(["Tinjau 3 transaksi di antrean", "Isi saldo awal Kartu Kredit", "Alokasikan Rp 200.000 ke Liburan Bali"])], pad=14, gap=10),
            field("Refleksi (opsional)", "Apa yang berjalan baik minggu ini?"),
            spacer(fill=True), btn("Selesai, ambil +20 XP")]
    return scr("S-36 Tinjauan mingguan", x, y, body, pad=(54, 20, 24, 20), gap=12)


# ============ Progres ============
def progres(x=0, y=0):
    ranks = [("Pemula", "0"), ("Pencatat", "1.000"), ("Pengatur", "2.000"), ("Penabung", "3.000"), ("Investor", "4.500"), ("Pembangun Aset", "6.000"), ("Ahli Kebiasaan", "8.000"), ("Master Kebiasaan", "10.000")]
    colors = ["#8B8B8B", "#4CAF50", "#2196F3", "#9C27B0", "#FF9800", "#F44336", "#E91E63", "#FFD700"]
    cur = 2
    ladder = card(T("Tangga rank", 13, "SemiBold"), *[row(circle(26, colors[k] if k <= cur else TH["fill"], [ico("star", 13, "#FFFFFF" if k <= cur else TH["muted"], 2)]),
                                                         T(n, 12, "SemiBold" if k == cur else "Medium", TH["text"] if k <= cur else TH["text2"], sizingH="fill"),
                                                         T(xp + " XP", 10, "Medium", TH["text2"]) if k != cur else chip("Kamu di sini", TH["primarySoft"], TH["primary"], 9)) for k, (n, xp) in enumerate(ranks)], pad=14, gap=10)
    top = hero_card(row(circle(56, "#FFFFFF26", [ico("target", 26, "#FFFFFF")]), col(T("Pengatur", 20, "SemiBold", "#FFFFFF"), T("2.340 XP", 12, "Regular", "#FFFFFFCC"), gap=0, sizingH="fill"),
                        col(row(ico("flame", 16, "#FFB347"), T("12", 16, "SemiBold", "#FFFFFF"), gap=4, sizingH="hug"), T("hari streak", 9, "Regular", "#FFFFFFCC"), gap=0, crossAlign="center")),
                    progress(.34, "#3DD598", 8, "#FFFFFF33"), T("660 XP lagi menuju Penabung", 11, "Medium", "#FFFFFFCC"), gap=12)
    sc = lambda icn, c, t: col(badge_icon(icn, c, 44, 14, 22), T(t, 10, "SemiBold"), gap=6, crossAlign="center", sizingH="fill")
    shortcuts = card(row(sc("check", TH["green"], "Misi"), sc("trophy", TH["gold"], "Peringkat"), sc("medal", TH["primary"], "Lencana"), sc("sword", "#EF4444", "Boss"), sc("sparkle", "#8B5CF6", "Asisten"), gap=4, crossAlign="min"), pad=12)
    weekly = card(row(T("Tantangan minggu ini", 13, "SemiBold", sizingH="fill"), chip("+80 XP", TH["gold"][:7] + "26", TH["gold"][:7], 10)), T("Catat setiap hari selama 5 hari", 11, "Regular", TH["text2"]), progress(.6, TH["green"]), T("3 dari 5 hari", 10, "Medium", TH["text2"]), pad=14, gap=8)
    insight = card(row(circle(32, TH["primarySoft"], [ico("sparkle", 16, TH["primary"])]), col(T("Insight Asisten", 11, "SemiBold", TH["primary"]), T("Kamu paling konsisten di hari kerja. Coba catat juga di akhir pekan.", 12, "Medium"), gap=2, sizingH="fill")), pad=14)
    ach = card(row(T("Pencapaian", 13, "SemiBold", sizingH="fill"), T("4 / 12", 11, "SemiBold", TH["primary"])),
               row(*[col(circle(44, c if on else TH["fill"], [ico("star", 20, "#FFFFFF" if on else TH["muted"])]), T(n, 9, "Medium", TH["text2"] if not on else TH["text"]), gap=4, crossAlign="center", sizingH="fill")
                     for n, c, on in [("Catat 7 hari", TH["green"], 1), ("Hemat", TH["primary"], 1), ("Dana darurat", TH["gold"], 1), ("Review", "#14B8A6", 1), ("No-spend", TH["fill"], 0)]], gap=6, crossAlign="min"), pad=14, gap=12)
    body = [T("Progres", 22, "SemiBold"), top, shortcuts, weekly, ach, insight, ladder,
            T("XP dari mencatat, meninjau dan menabung. Tidak pernah dari besar uang atau risiko.", 10, "Regular", TH["muted"], **C())]
    return scr("Progres", x, y, body, "Progres", h=1560)


# ============ Profil & S-50 ============
def profil(x=0, y=0):
    def item(icon, c, t, sub=None, right=None):
        return row(badge_icon(icon, c, 36, 10, 18), col(T(t, 13, "SemiBold"), *([T(sub, 10, "Regular", TH["text2"])] if sub else []), gap=0, sizingH="fill"), right or ico("chevR", 16, TH["muted"]))
    body = [T("Profil", 22, "SemiBold"),
            card(row(avatar("R", TH["primary"], 56, 22), col(T("Rahmat Bahari", 15, "SemiBold"), T("Pengatur · Strategist Moderat", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), ico("edit", 18, TH["muted"])), pad=14),
            card(item("bank", TH["primary"], "Rekening", "5 rekening"), divider(), item("wallet", TH["green"], "Sumber penghasilan", "3 sumber"), divider(),
                 item("upload", TH["warning"], "Impor transaksi"), divider(), item("bell", "#14B8A6", "Pencatatan otomatis", "Aktif"), divider(), item("sync", TH["primary"], "Sinkron cloud", "Mati"), pad=14, gap=12),
            card(item("gear", TH["primary"], "Fitur lanjutan", "Bisnis, trading, aset, asisten AI"), divider(), item("shield", TH["green"], "Privasi dan keamanan"), divider(), item("globe", TH["warning"], "Bahasa", "Indonesia"),
                 divider(), row(badge_icon("eye", TH["text2"], 36, 10, 18), T("Mode gelap", 13, "SemiBold", sizingH="fill"), toggle(TH["dark"])), pad=14, gap=12),
            card(item("download", TH["primary"], "Ekspor semua data"), divider(), item("trash", TH["danger"], "Hapus akun dan data"), pad=14, gap=12)]
    return scr("Profil", x, y, body, "Profil", h=1080)


def fitur(x=0, y=0):
    def mod(icon, c, t, d, on):
        return card(row(badge_icon(icon, c, 40), col(T(t, 13, "SemiBold"), T(d, 10, "Regular", TH["text2"]), gap=2, sizingH="fill"), toggle(on)), pad=14)
    body = [appbar("Fitur lanjutan"),
            T("Fitur ini menambah menu saja. Mematikannya menyembunyikan menu dan menyimpan datamu.", 11, "Regular", TH["text2"]),
            mod("bag", TH["primary"], "Bisnis dan freelance", "Klien, faktur, piutang, arus kas bisnis. Pendapatan bisnis bukan penghasilan pribadi sampai ditarik.", False),
            mod("chart", TH["warning"], "Trading", "Jurnal trade dengan P&L terealisasi dan belum terealisasi dipisah. Tanpa XP untuk untung atau jumlah trade.", False),
            mod("piggy", TH["green"], "Investasi dan aset", "Kepemilikan, nilai terbaru, dan alokasi. Penilaian tidak membuat uang tunai.", True),
            mod("bulb", "#14B8A6", "Asisten AI", "Menjelaskan dan menyarankan. Tidak mengubah catatan tanpa konfirmasimu.", False),
            card(row(ico("info", 16, TH["primary"]), T("Mematikan modul menyembunyikan menunya. Datamu tetap tersimpan.", 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12)]
    return scr("S-50 Fitur lanjutan", x, y, body, pad=(54, 20, 24, 20), gap=12)
