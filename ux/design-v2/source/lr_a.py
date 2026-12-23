"""Daily Rank screens, part A: onboarding/auth/setup and the transaction core (S-01..S-14)."""
from lr import *  # noqa: F401,F403
from lr import TH, F, T, ico, row, col, spacer, divider, circle, block, badge_icon, card, chip, tone, status_chip, \
    tercatat, perkiraan, btn, field, toggle, progress, segmented, tabs_row, avatar, section, tx_row, appbar, idr, \
    scr, hero_card, HERO


def C(**p):
    return dict(textAlign="center", sizingH="fill", **p)


def dots(i, n=3):
    return F("Dots", [F("Dot", [], width=22 if k == i else 7, height=7, fill=TH["primary"] if k == i else TH["border"],
                        cornerRadius=4, sizingH="fixed", sizingV="fixed") for k in range(n)], layout="horizontal",
             gap=6, sizingH="hug", sizingV="hug")


def center(*kids, **p):
    return F("Center", kids, layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fill",
             sizingV="hug", gap=p.pop("gap", 0), clip=False, **p)


def at(node, x, y):
    node[2].update(x=x, y=y)
    return node


# ============ S-01 Welcome (3 slides) ============
def welcome(i, x=0, y=0):
    P = TH["primary"]
    if i == 0:
        mini = card(tx_row("coffee", "#F59E0B", "Makan siang", "GoPay", "Rp 35.000"), divider(),
                    tx_row("arrowDown", TH["green"], "Gaji November", "BCA", "Rp 6.000.000", "in"), divider(),
                    tx_row("swap", P, "BCA → GoPay", "Transfer", "Rp 300.000", "neutral"),
                    width=272, sizingH="fixed", pad=12, gap=8)
        kids = [at(mini, 14, 55)]
        title, desc = "Catat uang tanpa ribet", "Pengeluaran, pemasukan dan transfer antar rekening, cukup dua ketukan."
    elif i == 1:
        kids = [at(circle(130, HERO, [col(T("Kekayaan bersih", 10, "Medium", "#FFFFFFCC"),
                                       T("Rp 13,2 jt", 18, "SemiBold", "#FFFFFF"), gap=2, crossAlign="center")]), 85, 40),
                at(card(row(T("Dana darurat", 11, "SemiBold"), T("83%", 11, "SemiBold", TH["green"]),
                            mainAlign="spaceBetween"), progress(.83, TH["green"]), width=230, sizingH="fixed", pad=12, gap=8), 35, 185),
                at(card(row(T("Liburan Bali", 11, "SemiBold"), T("32%", 11, "SemiBold", P), mainAlign="spaceBetween"),
                        progress(.32), width=230, sizingH="fixed", pad=12, gap=8), 55, 235)]
        title, desc = "Pantau tujuan dan kekayaan bersih", "Lihat gambaran utuh keuanganmu dan seberapa dekat kamu ke tujuan."
    else:
        kids = [at(circle(70, TH["gold"], [ico("trophy", 32, "#FFFFFF")]), 115, 30),
                at(chip("Pengatur", TH["primarySoft"], P, 12), 124, 112),
                at(F("XP", [T("2.340 XP", 12, "SemiBold", "#FFFFFF")], fill=P, cornerRadius=999, layout="horizontal",
                     padding=[6, 14, 6, 14], sizingH="hug", sizingV="hug"), 108, 150),
                at(card(row(ico("flame", 18, TH["gold"]), T("Streak 12 hari", 12, "SemiBold"), gap=8),
                        width=190, sizingH="fixed", pad=12), 55, 205)]
        title, desc = "Naik rank dari kebiasaan baik", "XP didapat dari mencatat, meninjau dan menabung, bukan dari besar uangmu."
    ill = F("Illustration", kids, width=300, height=300, fill=TH["primarySoft"], cornerRadius=150, clip=False,
            sizingH="fixed", sizingV="fixed")
    body = [row(row(circle(28, P, [T("D", 13, "Bold", TH["onPrimary"])]), T("Daily Rank", 14, "SemiBold"), gap=8, sizingH="hug"),
                T("Lewati", 13, "Medium", TH["text2"]), mainAlign="spaceBetween"),
            F("Hero", [ill], layout="vertical", crossAlign="center", mainAlign="center", sizingH="fill", sizingV="fill"),
            col(T(title, 22, "SemiBold", **C()), T(desc, 13, "Regular", TH["text2"], **C()), gap=8, sizingH="fill"),
            center(dots(i)),
            btn("Mulai" if i == 2 else "Lanjut"), btn("Saya sudah punya akun", "outline") if i == 2 else spacer(4)]
    return scr(f"S-01 Welcome {i + 1}", x, y, body, pad=(60, 24, 32, 24), gap=18)


# ============ S-02 Assessment question ============
def assess_q(x=0, y=0):
    opts = [("Risiko yang juga lebih tinggi", True), ("Pasti untung besar", False), ("Bebas risiko", False),
            ("Dijamin pemerintah", False)]
    segs = row(*[F("Seg", [], width=1, height=5, fill=TH["primary"] if k < 3 else TH["border"], cornerRadius=3,
                   sizingH="fill", sizingV="fixed") for k in range(5)], gap=6)
    ol = [F(f"Option {k}", [circle(22, TH["primary"] if sel else "none", [ico("check", 13, TH["onPrimary"], 3)] if sel else [],
                                   **({} if sel else {"stroke": TH["border"]})),
                            T(t, 13, "SemiBold" if sel else "Medium", sizingH="fill")],
            fill=TH["primarySoft"] if sel else TH["card"], stroke=TH["primary"] if sel else TH["border"], cornerRadius=14,
            layout="horizontal", gap=12, crossAlign="center", padding=[14, 14, 14, 14], sizingH="fill", sizingV="hug")
          for k, (t, sel) in enumerate(opts)]
    body = [row(circle(44, TH["card"], [ico("back", 20)], stroke=TH["border"]),
                col(T("Bab 3 dari 5", 11, "Medium", TH["text2"]), T("Uji Pengetahuan", 15, "SemiBold"), gap=0, sizingH="fill"),
                T("Lewati", 13, "Medium", TH["text2"])),
            segs,
            spacer(8),
            chip("Pertanyaan 6 dari 11", TH["primarySoft"], TH["primary"]),
            T("Imbal hasil yang tinggi biasanya berarti…", 21, "SemiBold"),
            col(*ol, gap=10, sizingH="fill"),
            spacer(fill=True),
            F("Hint", [ico("info", 16, TH["muted"]), T("Pilih jawaban untuk lanjut otomatis. Kamu bisa kembali kapan saja.", 11,
                                                       "Regular", TH["muted"], sizingH="fill")],
              layout="horizontal", gap=8, crossAlign="center", sizingH="fill", sizingV="hug")]
    return scr("S-02 Assessment", x, y, body, pad=(56, 20, 28, 20), gap=14)


# ============ S-02 Assessment result ============
def assess_result(x=0, y=0):
    def stat(label, v, c):
        return col(row(T(label, 11, "Medium", "#FFFFFFCC"), T(f"{v}%", 11, "SemiBold", "#FFFFFF"), mainAlign="spaceBetween"),
                   progress(v / 100, c, 6, "#FFFFFF33"), gap=6, sizingH="fill")
    reveal = hero_card(
        row(chip("PERSONA", "#FFFFFF26", "#FFFFFF", 10), chip("Moderat", TH["gold"] + "55", "#FFFFFF", 10), mainAlign="spaceBetween"),
        row(circle(64, "#FFFFFF26", [ico("target", 30, "#FFFFFF")]),
            col(T("Strategist", 24, "SemiBold", "#FFFFFF"), T("Si Perencana Seimbang", 12, "Regular", "#FFFFFFCC"), gap=0), gap=14),
        stat("Kapasitas", 58, "#3DD598"), stat("Keberanian", 50, "#FFB347"), stat("Literasi", 100, "#8A80FF"), gap=14, pad=20)
    why = card(T("Kenapa profil ini", 14, "SemiBold"),
               *[row(ico("check", 16, TH["green"], 2.5), T(t, 12, "Regular", TH["text2"], sizingH="fill"), gap=10, crossAlign="min")
                 for t in ["Penghasilan tetap dengan sisa cukup setiap bulan.", "Dana darurat kamu baru 3 bulan.",
                           "Kamu memilih checklist dan rencana yang jelas."]], gap=10)
    lock = F("Locked", [ico("lock", 18, TH["muted"]),
                        col(T("Moderat Agresif terkunci", 12, "SemiBold"),
                            T("Selesaikan quest dana darurat untuk membukanya.", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")],
             layout="horizontal", gap=12, crossAlign="center", padding=14, stroke=TH["border"], dashes=[5, 4], cornerRadius=14,
             sizingH="fill", sizingV="hug")
    quests = card(T("Starter pack: 3 quest pertama", 14, "SemiBold"),
                  *[row(badge_icon(ic, TH["primary"], 32, 10, 16), T(t, 12, "Medium", sizingH="fill"), chip(xp, TH["gold"] + "26", TH["gold"], 10))
                    for ic, t, xp in [("receipt", "Catat 3 transaksi hari ini", "+30 XP"), ("wallet", "Tambah rekening pertama", "+20 XP"),
                                      ("book", "Baca materi dana darurat", "+25 XP")]], gap=10)
    body = [T("Karaktermu sudah jadi", 20, "SemiBold"), reveal, why, lock, quests,
            T("Profil bersifat edukatif, bukan rekomendasi produk atau asesmen resmi OJK.", 10, "Regular", TH["muted"], **C()),
            btn("Simpan karakterku, buat akun"), btn("Ubah jawaban", "tonal")]
    return scr("S-02 Hasil profil", x, y, body, h=1320, pad=(56, 20, 24, 20), gap=14)


# ============ Auth ============
def login(x=0, y=0):
    body = [spacer(10), col(circle(52, TH["primary"], [T("D", 22, "Bold", TH["onPrimary"])]), T("Selamat datang kembali", 22, "SemiBold"),
                            T("Masuk untuk melanjutkan progresmu.", 13, "Regular", TH["text2"]), gap=8, sizingH="fill"),
            spacer(6),
            field("Email", "kamu@email.com", icon="mail"),
            field("Kata sandi", "••••••••", True, icon="lock", trailing=ico("eye", 18, TH["muted"])),
            row(row(F("Cb", [], width=18, height=18, stroke=TH["border"], cornerRadius=5, sizingH="fixed", sizingV="fixed"),
                    T("Ingat saya", 12, "Medium", TH["text2"]), gap=8, sizingH="hug"),
                T("Lupa kata sandi?", 12, "SemiBold", TH["primary"]), mainAlign="spaceBetween"),
            btn("Masuk"),
            row(F("L", [], width=1, height=1, fill=TH["border"], sizingH="fill", sizingV="fixed"), T("atau", 11, "Medium", TH["muted"]),
                F("L", [], width=1, height=1, fill=TH["border"], sizingH="fill", sizingV="fixed"), gap=10),
            btn("Lanjut dengan Google", "outline", icon="globe"),
            spacer(fill=True),
            center(T("Belum punya akun?", 12, "Regular", TH["text2"]), T("Daftar", 12, "SemiBold", TH["primary"]), gap=4)]
    return scr("S-03 Login", x, y, body, pad=(60, 24, 28, 24), gap=14)


def register(x=0, y=0):
    body = [col(T("Buat akun", 22, "SemiBold"), T("Hasil assessment kamu akan tersimpan di akun ini.", 13, "Regular", TH["text2"]),
                gap=6, sizingH="fill"),
            spacer(4),
            field("Nama lengkap", "Rahmat Bahari", True, icon="user"), field("Email", "kamu@email.com", icon="mail"),
            field("Kata sandi", "Minimal 8 karakter", icon="lock", hint="Gunakan huruf besar, angka, dan simbol."),
            row(F("Cb", [ico("check", 12, TH["onPrimary"], 3)], width=18, height=18, fill=TH["primary"], cornerRadius=5,
                  layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed"),
                T("Saya setuju dengan Ketentuan dan Kebijakan Privasi", 11, "Medium", TH["text2"], sizingH="fill"), crossAlign="min"),
            spacer(fill=True), btn("Buat akun"),
            center(T("Sudah punya akun?", 12, "Regular", TH["text2"]), T("Masuk", 12, "SemiBold", TH["primary"]), gap=4)]
    return scr("S-03 Daftar", x, y, body, pad=(60, 24, 28, 24), gap=14)


# ============ S-03 Setup (4 steps) ============
def setup(step, x=0, y=0):
    titles = ["Konfirmasi karakter", "Dompet pertama", "Misi utama", "Budget dan pengingat"]
    head = [row(T(f"Langkah {step} dari 4", 11, "Medium", TH["text2"]), T("Lewati", 13, "Medium", TH["text2"]), mainAlign="spaceBetween"),
            row(*[F("Seg", [], width=1, height=5, fill=TH["primary"] if k < step else TH["border"], cornerRadius=3, sizingH="fill",
                    sizingV="fixed") for k in range(4)], gap=6),
            T(titles[step - 1], 22, "SemiBold")]
    if step == 1:
        mid = [hero_card(row(circle(52, "#FFFFFF26", [ico("target", 26, "#FFFFFF")]),
                             col(T("Strategist", 18, "SemiBold", "#FFFFFF"), T("Moderat · Standar 3 quest/hari", 11, "Regular", "#FFFFFFCC"), gap=0), gap=12)),
               T("Karakter dari assessment kamu sudah tersinkron. Aplikasi akan menyesuaikan quest, materi dan nada pengingat.", 12,
                 "Regular", TH["text2"]),
               card(*[row(T(a, 12, "Medium", TH["text2"], sizingH="fill"), T(b, 12, "SemiBold")) for a, b in
                      [("Misi utama", "Dana darurat"), ("Penghasilan", "Tetap + sampingan"), ("Gaya bantuan", "Checklist")]], gap=12)]
    elif step == 2:
        mid = [field("Nama rekening", "BCA Tabungan", True, icon="bank"),
               col(T("Jenis", 12, "Medium", TH["text2"]), row(*[chip(t, TH["primary"] if k == 1 else TH["fill"],
                                                                      TH["onPrimary"] if k == 1 else TH["text2"], 11)
                                                            for k, t in enumerate(["Kas", "Bank", "E-wallet", "Tabungan"])], gap=6),
                   gap=8, sizingH="fill"),
               field("Saldo awal", "Rp 8.450.000", True, hint="Boleh dikosongkan. Kosong dicatat sebagai Belum diisi, bukan nol."),
               field("Per tanggal", "28 November 2026", True, icon="calendar"),
               btn("Tambah rekening kedua", "tonal", icon="plus")]
    elif step == 3:
        mid = [card(row(badge_icon("shield", TH["green"], 40), col(T("Dana darurat", 14, "SemiBold"), T("Misi utama dari assessment", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"))),
               field("Target", "Rp 15.000.000", True), field("Tenggat (opsional)", "Desember 2027", True, icon="calendar"),
               card(row(ico("info", 16, TH["primary"]), T("Tujuan memakai alokasi: uang tidak berpindah rekening, hanya ditandai.", 11, "Regular", TH["text2"], sizingH="fill"),
                        crossAlign="min"), fill=TH["primarySoft"], stroke=TH["primarySoft"])]
    else:
        mid = [card(T("Template budget 50/30/20", 13, "SemiBold"),
                    *[col(row(T(a, 12, "Medium", sizingH="fill"), T(b, 12, "SemiBold", TH["primary"])), progress(p), gap=6, sizingH="fill")
                      for a, b, p in [("Kebutuhan 50%", "Rp 3.250.000", .5), ("Keinginan 30%", "Rp 1.950.000", .3), ("Tabungan 20%", "Rp 1.300.000", .2)]], gap=14),
               card(row(badge_icon("bell", TH["primary"], 40), col(T("Pengingat catat harian", 13, "SemiBold"), T("Nada: ringkas, pukul 20:00", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"), toggle(True)))]
    body = head + mid + [spacer(fill=True), btn("Lanjut" if step < 4 else "Selesai, mulai catat"), btn("Kembali", "outline") if step > 1 else spacer(2)]
    return scr(f"S-03 Setup {step}", x, y, body, pad=(56, 20, 28, 20), gap=14)


# ============ S-10 Beranda ============
def beranda(x=0, y=0):
    top = row(avatar("R", TH["primary"], 42, 16),
              col(T("Halo, Rahmat", 15, "SemiBold"), T("Kamis, 28 November 2026", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
              F("Bell", [ico("bell", 20), F("Dot", [], width=8, height=8, fill=TH["danger"], cornerRadius=4, absolute=True, x=24, y=8,
                                           sizingH="fixed", sizingV="fixed")],
                width=42, height=42, fill=TH["card"], stroke=TH["border"], cornerRadius=21, layout="horizontal", mainAlign="center",
                crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False))
    nw = hero_card(
        row(T("Kekayaan bersih", 12, "Medium", "#FFFFFFCC"), chip("Tercatat", "#FFFFFF26", "#FFFFFF", 10), mainAlign="spaceBetween"),
        T("Rp 13.220.000", 30, "SemiBold", "#FFFFFF"),
        row(ico("arrowUp", 14, "#3DD598", 2.5), T("Rp 1.150.000 dari bulan lalu", 11, "Medium", "#3DD598"), gap=4, sizingH="hug"),
        F("Div", [], width=1, height=1, fill="#FFFFFF33", sizingH="fill", sizingV="fixed"),
        row(T("2 rekening belum ada saldo awal", 11, "Regular", "#FFFFFFCC", sizingH="fill"), T("Lihat detail", 11, "SemiBold", "#FFFFFF"), ico("chevR", 14, "#FFFFFF")))
    def stat(icn, c, label, val):
        return card(badge_icon(icn, c, 32, 10, 16), T(label, 11, "Medium", TH["text2"]), T(val, 13, "SemiBold"), pad=12, gap=6)
    summary = [section("Ringkasan November", "Tercatat"),
               row(stat("arrowDown", TH["green"], "Pemasukan", "Rp 6,5 jt"), stat("arrowUp", TH["danger"], "Pengeluaran", "Rp 3,3 jt"),
                   stat("piggy", TH["primary"], "Menabung", "49,5%"), gap=10, crossAlign="min")]
    review = card(row(badge_icon("receipt", TH["warning"], 40), col(T("3 transaksi perlu ditinjau", 13, "SemiBold"),
                                                                  T("Dari notifikasi dan impor", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                      chip("Tinjau", TH["primary"], TH["onPrimary"], 11)), pad=14)
    nxt = card(T("Langkah berikutnya", 11, "SemiBold", TH["primary"]), T("Isi saldo awal Kartu Kredit", 13, "SemiBold"),
               T("Supaya kekayaan bersihmu lengkap dan akurat.", 11, "Regular", TH["text2"]), btn("Isi sekarang", "tonal"), gap=6, pad=14)
    recent = [section("Transaksi terakhir", "Lihat semua"),
              card(tx_row("coffee", "#F59E0B", "Makan siang", "Makanan · GoPay", "Rp 35.000"), divider(),
                   tx_row("car", TH["primary"], "Ojek ke kantor", "Transport · GoPay", "Rp 25.000"), divider(),
                   tx_row("swap", TH["primary"], "BCA → GoPay", "Transfer", "Rp 300.000", "neutral", chip("Transfer", TH["fill"], TH["text2"], 9)), divider(),
                   tx_row("arrowDown", TH["green"], "Gaji November", "BCA", "Rp 6.000.000", "in"), gap=10, pad=14)]
    goals = [section("Tujuan", "Semua"),
             row(card(T("Dana darurat", 12, "SemiBold"), progress(.83, TH["green"]), T("Rp 5 jt dari 6 jt", 10, "Regular", TH["text2"]), pad=12, gap=8),
                 card(T("Liburan Bali", 12, "SemiBold"), progress(.32), T("Rp 1,6 jt dari 5 jt", 10, "Regular", TH["text2"]), pad=12, gap=8), gap=10, crossAlign="min")]
    weekly = card(row(badge_icon("calendar", TH["primary"], 40), col(T("Tinjauan mingguan", 13, "SemiBold"), T("2 menit, +20 XP", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                      ico("chevR", 18, TH["muted"])), pad=14)
    body = [top, nw] + summary + [review, nxt] + recent + goals + [weekly]
    return scr("S-10 Beranda", x, y, body, "Beranda", h=1500, hero=False)


def beranda_empty(x=0, y=0):
    top = row(avatar("R", TH["primary"], 42, 16), col(T("Halo, Rahmat", 15, "SemiBold"), T("Mari mulai dari satu rekening", 11, "Regular", TH["text2"]), gap=0, sizingH="fill"))
    empty = card(circle(76, TH["primarySoft"], [ico("wallet", 34, TH["primary"])]), T("Belum ada rekening", 16, "SemiBold", **C()),
                 T("Mulai dengan satu rekening. Cukup nama dan saldo awal, bisa dikosongkan.", 12, "Regular", TH["text2"], **C()),
                 btn("Tambah rekening", icon="plus"), crossAlign="center", gap=10, pad=22)
    def stat(label):
        return card(T(label, 11, "Medium", TH["text2"]), T("Belum diisi", 13, "SemiBold", TH["muted"]), pad=12, gap=6)
    body = [top, empty, section("Ringkasan bulan ini"), row(stat("Pemasukan"), stat("Pengeluaran"), stat("Menabung"), gap=10, crossAlign="min"),
            card(row(badge_icon("receipt", TH["primary"], 40), col(T("Catat transaksi pertama", 13, "SemiBold"), T("Dua ketukan dari tombol +", 11, "Regular", TH["text2"]), gap=0, sizingH="fill")), pad=14)]
    return scr("S-10 Beranda (kosong)", x, y, body, "Beranda")


# ============ S-11 Transaksi ============
def transaksi(x=0, y=0):
    head = row(T("Transaksi", 22, "SemiBold"), circle(44, TH["card"], [ico("search", 18)], stroke=TH["border"]), mainAlign="spaceBetween")
    month = row(circle(32, TH["fill"], [ico("back", 16)]), col(T("November 2026", 14, "SemiBold"), T("Pemasukan Rp 6,5 jt · Pengeluaran Rp 3,3 jt", 10, "Regular", TH["text2"]), gap=0, crossAlign="center", sizingH="fill"),
                circle(32, TH["fill"], [ico("chevR", 16)]))
    chips = row(*[chip(t, TH["primary"] if k == 0 else TH["fill"], TH["onPrimary"] if k == 0 else TH["text2"], 11) for k, t in enumerate(["Semua", "Akun", "Kategori", "Jenis", "Status", "Sumber"])], gap=6)
    def day(label, net, *rows_):
        return col(row(T(label, 11, "SemiBold", TH["text2"], sizingH="fill"), T(net, 11, "Medium", TH["text2"])), card(*rows_, gap=10, pad=12), gap=8, sizingH="fill")
    body = [head, month, chips,
            day("Kamis, 28 Nov", "Net −Rp 60.000", tx_row("coffee", "#F59E0B", "Makan siang", "Makanan · GoPay", "Rp 35.000"),
                tx_row("car", TH["primary"], "Ojek ke kantor", "Transport · GoPay", "Rp 25.000")),
            day("Rabu, 27 Nov", "Net +Rp 5.800.000", tx_row("arrowDown", TH["green"], "Gaji November", "Pemasukan · BCA", "Rp 6.000.000", "in"),
                tx_row("bulb", TH["warning"], "Token listrik", "Tagihan · BCA", "Rp 200.000"),
                tx_row("swap", TH["primary"], "BCA → GoPay", "Transfer", "Rp 300.000", "neutral", chip("Transfer", TH["fill"], TH["text2"], 9))),
            day("Selasa, 26 Nov", "Net −Rp 187.500", tx_row("bag", TH["danger"], "Belanja bulanan", "Belanja · Kas", "Rp 187.500", "out", chip("Impor", TH["primarySoft"], TH["primary"], 9)),
                tx_row("arrowDown", TH["green"], "Freelance desain", "Pemasukan · BCA", "Rp 500.000", "in", chip("Otomatis", TH["primarySoft"], TH["primary"], 9))),
            T("Geser ke kiri untuk membatalkan transaksi. Transfer tampil sebagai satu baris.", 10, "Regular", TH["muted"], **C())]
    return scr("S-11 Transaksi", x, y, body, "Transaksi", h=844)


# ============ S-12 / S-13 Catat cepat & Transfer ============
def catat(x=0, y=0):
    cats = [("coffee", "Makanan", "#F59E0B", True), ("car", "Transport", None, False), ("bag", "Belanja", None, False),
            ("bulb", "Tagihan", None, False), ("star", "Hiburan", None, False), ("tag", "Lainnya", None, False)]
    grid = [F(f"Cat {n}", [badge_icon(i, c or TH["text2"], 36, 12, 18), T(n, 10, "SemiBold" if sel else "Medium", TH["primary"] if sel else TH["text2"])],
              layout="vertical", gap=6, crossAlign="center", padding=[10, 4, 8, 4], cornerRadius=14, sizingH="fill", sizingV="hug",
              fill=TH["primarySoft"] if sel else "none", stroke=TH["primary"] if sel else TH["border"]) for i, n, c, sel in cats]
    body = [appbar("Catat transaksi", right=circle(44, TH["card"], [ico("camera", 18)], stroke=TH["border"])),
            segmented(["Pengeluaran", "Pemasukan", "Transfer"], 0),
            col(T("Jumlah", 11, "Medium", TH["text2"]), row(T("Rp", 18, "SemiBold", TH["text2"], sizingH="hug"), T("35.000", 34, "SemiBold", sizingH="hug"), gap=8, crossAlign="max"),
                row(*[chip(t, TH["fill"], TH["text2"], 11) for t in ["+10 rb", "+50 rb", "+100 rb"]], gap=6), gap=8, sizingH="fill"),
            row(badge_icon("wallet", TH["primary"], 36, 10, 18), col(T("Akun", 10, "Medium", TH["text2"]), T("GoPay · terakhir dipakai", 12, "SemiBold"), gap=0, sizingH="fill"), ico("chevD", 18, TH["muted"]),
                fill=TH["card"], stroke=TH["border"], cornerRadius=14, padding=12),
            col(T("Kategori", 11, "Medium", TH["text2"]), row(*grid[:3], gap=8, crossAlign="min"), row(*grid[3:], gap=8, crossAlign="min"), gap=8, sizingH="fill"),
            row(field("Tanggal", "Hari ini", True, icon="calendar"), field("Catatan", "Opsional", icon="edit")),
            spacer(fill=True), btn("Simpan"), btn("Simpan dan tambah lagi", "tonal")]
    return scr("S-12 Catat cepat", x, y, body, pad=(54, 20, 24, 20), gap=14)


def transfer(x=0, y=0):
    acct = lambda lbl, name, bal: card(T(lbl, 10, "Medium", TH["text2"]), row(badge_icon("bank", TH["primary"], 32, 10, 16), col(T(name, 13, "SemiBold"), T(bal, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), ico("chevD", 16, TH["muted"])), pad=12, gap=6)
    body = [appbar("Catat transaksi"), segmented(["Pengeluaran", "Pemasukan", "Transfer"], 2),
            acct("Dari", "BCA", "Saldo Rp 8.450.000"),
            center(circle(36, TH["primarySoft"], [ico("swap", 18, TH["primary"])])),
            acct("Ke", "GoPay", "Saldo Rp 650.000"),
            col(T("Jumlah", 11, "Medium", TH["text2"]), row(T("Rp", 18, "SemiBold", TH["text2"], sizingH="hug"), T("300.000", 34, "SemiBold", sizingH="hug"), gap=8, crossAlign="max"), gap=6, sizingH="fill"),
            card(row(ico("info", 18, TH["primary"]), T("Transfer tidak dihitung sebagai pemasukan atau pengeluaran.", 12, "Medium", TH["primary"], sizingH="fill"), crossAlign="min"),
                 fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=12),
            row(field("Tanggal", "Hari ini", True, icon="calendar"), field("Catatan", "Opsional", icon="edit")),
            F("Note", [ico("lock", 14, TH["muted"]), T("Transfer pribadi ke bisnis atau trading aktif setelah modulnya dinyalakan.", 10, "Regular", TH["muted"], sizingH="fill")],
              layout="horizontal", gap=8, crossAlign="center", sizingH="fill", sizingV="hug"),
            spacer(fill=True), btn("Simpan transfer")]
    return scr("S-13 Transfer", x, y, body, pad=(54, 20, 24, 20), gap=12)


# ============ S-14 Detail transaksi ============
def detail(x=0, y=0):
    top = card(center(badge_icon("bag", TH["danger"], 56, 18, 26)), T("−Rp 187.500", 28, "SemiBold", **C()),
               T("Belanja bulanan · Indomaret", 12, "Regular", TH["text2"], **C()),
               center(tercatat(), chip("Impor", TH["primarySoft"], TH["primary"], 10), gap=8), pad=18, gap=8, crossAlign="center")
    kv = lambda a, b: row(T(a, 12, "Medium", TH["text2"], sizingH="fill"), T(b, 12, "SemiBold"))
    info = card(kv("Kategori", "Belanja"), divider(), kv("Rekening", "Kas"), divider(), kv("Tanggal", "26 November 2026"), divider(),
                kv("Sumber", "Impor CSV · batch #2"), divider(), kv("Rekonsiliasi", "Cocok"), gap=10, pad=14)
    hist = card(T("Riwayat perubahan", 13, "SemiBold"),
                *[row(circle(8, TH["primary"]), col(T(a, 12, "Medium"), T(b, 10, "Regular", TH["text2"]), gap=0, sizingH="fill")) for a, b in
                  [("Kategori: Lainnya → Belanja", "Kamu · 26 Nov 21:14"), ("Diimpor dari batch #2", "Sistem · 26 Nov 21:10")]], gap=10, pad=14)
    body = [appbar("Detail transaksi", right=circle(44, TH["card"], [ico("edit", 18)], stroke=TH["border"])), top, info, hist,
            row(btn("Refund", "tonal"), btn("Duplikat", "tonal"), gap=10), btn("Batalkan transaksi", "danger")]
    return scr("S-14 Detail transaksi", x, y, body, h=880, pad=(54, 20, 24, 20), gap=12)
