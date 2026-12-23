"""Daily Rank screens, part D: automatic sources (notification capture on/off, import history, Web3 wallet tracking)."""
from lr import TH, F, T, ico, row, col, spacer, divider, circle, block, badge_icon, card, chip, tone, status_chip, \
    tercatat, perkiraan, btn, field, toggle, progress, segmented, tabs_row, avatar, section, tx_row, appbar, idr, \
    scr, hero_card, HERO
from lr_a import C, center, at
from lr_c import xp_chip

CHAIN = {"Ethereum": "#627EEA", "Polygon": "#8247E5", "Arbitrum": "#28A0F0", "Base": "#0052FF", "Optimism": "#FF0420", "BNB": "#F3BA2F"}


def note(icon, text, soft=True):
    return card(row(ico(icon, 16, TH["primary"]), T(text, 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"),
                **({"fill": TH["primarySoft"], "stroke": TH["primarySoft"]} if soft else {}), pad=12)


def source_card(icon, color, title, sub, on, status, extra=None, switch=True):
    kids = [row(badge_icon(icon, color, 44, 14, 22), col(T(title, 14, "SemiBold"), T(sub, 10, "Regular", TH["text2"]), gap=1, sizingH="fill"),
                toggle(on) if switch else ico("chevR", 18, TH["muted"])),
            row(status_chip(status[0], status[1]) if status else spacer(1), T(status[2] if status else "", 10, "Regular", TH["text2"], sizingH="fill"))]
    if extra:
        kids.append(extra)
    return card(*kids, pad=14, gap=12)


# ============ H-01 Sumber data otomatis ============
def sumber_hub(x=0, y=0):
    steps = row(*[col(circle(30, TH["primarySoft"], [ico(i, 15, TH["primary"])]), T(t, 10, "SemiBold", **C()), T(s, 9, "Regular", TH["text2"], **C()), gap=4, crossAlign="center", sizingH="fill")
                  for i, t, s in [("bell", "Tertangkap", "dari sumber"), ("receipt", "Ditinjau", "kamu atau otomatis"), ("check", "Tercatat", "masuk buku besar")]], gap=6, crossAlign="min")
    body = [appbar("Sumber otomatis"),
            note("shield", "Semua sumber bisa dimatikan kapan saja. Mematikan tidak menghapus data yang sudah tercatat, dan pencatatan manual tetap tersedia."),
            source_card("bell", TH["primary"], "Notifikasi bank dan e-wallet", "Android · diproses di perangkat", True, ("Aktif", "ok", "12 tertangkap minggu ini")),
            source_card("upload", TH["warning"], "Impor transaksi", "CSV, XLSX, PDF teks, tempel", True, ("Terakhir 26 Nov", "info", "48 baru · 6 ditinjau"), switch=False,
                        extra=row(btn("Impor sekarang", "tonal", icon="upload"), btn("Riwayat", "outline"), gap=10)),
            source_card("link", "#627EEA", "Wallet Web3", "0x12ab…9f3a · 6 jaringan", True, ("Melacak", "ok", "Sinkron 3 menit lalu")),
            source_card("sync", TH["muted"], "Sinkron cloud", "Mati secara bawaan · butuh akun", False, ("Nonaktif", "warn", "Data tetap di perangkat")),
            card(T("Cara kerja", 13, "SemiBold"), steps, pad=14, gap=12)]
    return scr("H-01 Sumber otomatis", x, y, body, "Profil", h=1100, pad=(54, 20, 24, 20), gap=12)


# ============ H-02 Pencatatan otomatis dari notifikasi (aktif dan nonaktif) ============
def notif_aktif(x=0, y=0):
    def mode(title, sub, on):
        return F("Mode", [circle(22, TH["primary"] if on else "none", [circle(8, TH["onPrimary"])] if on else [], **({} if on else {"stroke": TH["border"]})),
                          col(T(title, 13, "SemiBold"), T(sub, 10, "Regular", TH["text2"]), gap=0, sizingH="fill")],
                 layout="horizontal", gap=12, crossAlign="center", padding=12, fill=TH["primarySoft"] if on else "none", stroke=TH["primary"] if on else TH["border"], cornerRadius=14, sizingH="fill", sizingV="hug")
    cats = card(T("Sumber yang dibaca", 13, "SemiBold"),
                row(badge_icon("bank", TH["primary"], 36, 10, 18), T("Bank", 13, "SemiBold", sizingH="fill"), toggle(True)),
                row(badge_icon("wallet", TH["green"], 36, 10, 18), T("E-wallet", 13, "SemiBold", sizingH="fill"), toggle(True)),
                row(badge_icon("bag", TH["warning"], 36, 10, 18), T("Belanja online", 13, "SemiBold", sizingH="fill"), toggle(False)), pad=14, gap=12)
    body = [appbar("Pencatatan otomatis"),
            card(row(badge_icon("bell", TH["primary"], 44, 14, 22), col(T("Tangkap dari notifikasi", 14, "SemiBold"), T("Android saja · hanya data ternormalisasi", 10, "Regular", TH["text2"]), gap=1, sizingH="fill"), toggle(True)),
                 row(status_chip("Aktif", "ok"), T("Akses notifikasi diizinkan", 10, "Regular", TH["text2"])), pad=14, gap=10),
            T("Apa yang terjadi pada transaksi terdeteksi", 12, "SemiBold", TH["text2"]),
            mode("Otomatis", "Catat semua, bisa diubah nanti", False), mode("Hybrid (disarankan)", "Catat yang yakin, tanya sisanya", True), mode("Selalu tanya", "Semua masuk antrean tinjauan", False),
            cats,
            note("lock", "Teks notifikasi mentah tidak pernah disimpan atau diunggah. Hanya jumlah, tanggal, dan jenis yang dinormalisasi.")]
    return scr("H-02a Notifikasi (aktif)", x, y, body, pad=(54, 20, 24, 20), gap=12, h=1100)


def notif_nonaktif(x=0, y=0):
    body = [appbar("Pencatatan otomatis"),
            card(row(badge_icon("bell", TH["muted"], 44, 14, 22), col(T("Tangkap dari notifikasi", 14, "SemiBold"), T("Dinonaktifkan", 10, "Regular", TH["text2"]), gap=1, sizingH="fill"), toggle(False)),
                 row(status_chip("Nonaktif", "warn"), T("Tidak ada notifikasi yang dibaca", 10, "Regular", TH["text2"])), pad=14, gap=10),
            F("Off", [circle(72, TH["fill"], [ico("bell", 32, TH["muted"])]), T("Pencatatan otomatis mati", 18, "SemiBold", **C()),
                      T("Transaksi tidak lagi ditangkap dari notifikasi. Kamu tetap bisa mencatat manual, lewat teks, scan struk, atau impor file.", 12, "Regular", TH["text2"], **C()),
                      btn("Nyalakan lagi", "tonal")],
              layout="vertical", gap=10, crossAlign="center", padding=[24, 8, 8, 8], sizingH="fill", sizingV="hug"),
            card(T("Data tangkapan di perangkat", 13, "SemiBold"), row(T("Tersimpan lokal", 12, "Medium", TH["text2"], sizingH="fill"), T("34 item", 12, "SemiBold")),
                 T("Mematikan fitur tidak menghapus transaksi yang sudah tercatat. Kamu bisa menghapus data tangkapan lokal kapan saja.", 10, "Regular", TH["muted"]),
                 btn("Hapus data tangkapan lokal", "danger"), pad=14, gap=10),
            note("info", "Mau mengatur ulang? Kamu bisa menyalakan lagi dan memilih mode serta sumber yang dibaca.")]
    return scr("H-02b Notifikasi (nonaktif)", x, y, body, pad=(54, 20, 24, 20), gap=12, h=900)


# ============ H-03 Riwayat impor ============
def riwayat_impor(x=0, y=0):
    def batch(icon, name, date, new, review, err, status, kind):
        return card(row(badge_icon(icon, TH["primary"], 40), col(T(name, 13, "SemiBold"), T(date, 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), status_chip(status, kind)),
                    row(col(T(str(new), 18, "SemiBold", TH["green"]), T("Baru", 9, "Medium", TH["text2"]), gap=0), col(T(str(review), 18, "SemiBold", TH["warning"]), T("Ditinjau", 9, "Medium", TH["text2"]), gap=0),
                        col(T(str(err), 18, "SemiBold", TH["danger"]), T("Error", 9, "Medium", TH["text2"]), gap=0), spacer(), T("Urungkan impor", 11, "SemiBold", TH["danger"]), gap=22),
                    pad=14, gap=12)
    body = [appbar("Riwayat impor", right=circle(40, TH["primary"], [ico("plus", 18, TH["onPrimary"], 2.5)])),
            note("sync", "Impor ulang file yang sama tidak membuat data baru: 0 baru, semua sudah ada. Setiap impor bisa diurungkan sebagai satu batch."),
            batch("file", "mutasi-bca-nov.csv", "26 Nov · BCA CSV", 48, 6, 2, "Selesai", "ok"),
            batch("wallet", "riwayat-gopay.xlsx", "14 Nov · GoPay", 31, 0, 0, "Selesai", "ok"),
            batch("file", "Teks ditempel", "3 Nov · Paste", 9, 2, 0, "Menunggu tinjauan", "warn"),
            card(row(badge_icon("tag", TH["primary"], 36, 10, 18), col(T("Aturan kategori diingat", 13, "SemiBold"), T("12 merchant dikoreksi sekali, otomatis berikutnya", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), ico("chevR", 16, TH["muted"])), pad=12),
            T("Format yang tidak dikenali ditandai Belum didukung, bukan ditebak.", 10, "Regular", TH["muted"], **C())]
    return scr("H-03 Riwayat impor", x, y, body, pad=(54, 20, 24, 20), gap=12, h=1000)


# ============ H-04 / H-05 Wallet Web3 ============
def _act(icon, color, title, sub, amount, sign, chain):
    c = {"+": TH["green"], "-": TH["text"], "": TH["text2"]}[sign]
    return row(badge_icon(icon, color, 40), col(T(title, 13, "SemiBold"), row(chip(chain, CHAIN[chain] + "26", CHAIN[chain], 9), T(sub, 10, "Regular", TH["text2"]), gap=6, sizingH="hug"), gap=3, sizingH="fill"),
               T(f"{sign}{amount}", 13, "SemiBold", c))


def web3_aktif(x=0, y=0):
    chains = row(*[chip(n, c + "26", c, 10) for n, c in list(CHAIN.items())[:3]], gap=6)
    chains2 = row(*[chip(n, c + "26", c, 10) for n, c in list(CHAIN.items())[3:]], gap=6)
    body = [appbar("Wallet Web3"),
            hero_card(row(circle(40, "#FFFFFF26", [ico("link", 20, "#FFFFFF")]), col(T("0x12ab…9f3a", 16, "SemiBold", "#FFFFFF"), T("Terverifikasi lewat tanda tangan (SIWE)", 10, "Regular", "#FFFFFFCC"), gap=0, sizingH="fill"), chip("Melacak", "#3DD59855", "#FFFFFF", 10)),
                      row(col(T("Masuk 30 hari", 10, "Medium", "#FFFFFFCC"), T("Rp 3,4 jt", 16, "SemiBold", "#FFFFFF"), gap=0, sizingH="fill"), col(T("Keluar 30 hari", 10, "Medium", "#FFFFFFCC"), T("Rp 1,1 jt", 16, "SemiBold", "#FFFFFF"), gap=0, sizingH="fill"), col(T("Gas", 10, "Medium", "#FFFFFFCC"), T("Rp 48 rb", 16, "SemiBold", "#FFFFFF"), gap=0, sizingH="fill")), gap=14, pad=18),
            card(row(col(T("Lacak otomatis", 13, "SemiBold"), T("Sinkron 3 menit lalu · tiap 15 menit di server", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), toggle(True)),
                 T("Jeda pelacakan kapan saja. Transaksi yang sudah tercatat tidak dihapus.", 10, "Regular", TH["muted"]), pad=14, gap=8),
            card(T("Jaringan dipantau", 12, "SemiBold"), chains, chains2, pad=14, gap=10),
            row(T("Aktivitas terbaru", 15, "SemiBold", sizingH="fill"), tercatat()),
            card(_act("arrowDown", TH["green"], "Kripto Masuk", "2 jam lalu · 0x8f3a…c21", "Rp 1.250.000", "+", "Base"), divider(),
                 _act("arrowUp", TH["danger"], "Kripto Keluar", "Kemarin · USDC", "Rp 380.000", "-", "Polygon"), divider(),
                 _act("swap", TH["primary"], "Swap Kripto", "26 Nov · selisih bersih", "Rp 95.000", "", "Ethereum"), divider(),
                 _act("bolt", TH["warning"], "Biaya Gas", "26 Nov", "Rp 14.200", "-", "Ethereum"), pad=14, gap=12),
            note("info", "Hanya koin native dan stablecoin yang dikenali dari alamat kontrak. NFT dan token lain tidak dicatat karena nilainya tak bisa dihargai andal. Nominal Rupiah memakai harga terdekat; bila harga tak tersedia, transaksi menunggu, tidak ditebak.")]
    return scr("H-04 Wallet Web3 (terlacak)", x, y, body, pad=(54, 20, 24, 20), gap=12, h=1260)


def web3_belum(x=0, y=0):
    body = [appbar("Wallet Web3"),
            F("Empty", [circle(84, TH["primarySoft"], [ico("link", 38, TH["primary"])]), T("Lacak transaksi on-chain otomatis", 20, "SemiBold", **C()),
                        T("Hubungkan wallet dan aktivitas masuk, keluar, swap, dan biaya gas tercatat sendiri. Kamu bisa menjeda kapan saja.", 12, "Regular", TH["text2"], **C()),
                        btn("Hubungkan wallet", icon="link"), btn("Pelajari cara kerjanya", "tonal")],
              layout="vertical", gap=12, crossAlign="center", sizingH="fill", sizingV="hug", padding=[20, 0, 0, 0]),
            card(T("Yang kami lakukan", 13, "SemiBold"),
                 *[row(ico("check", 15, TH["green"], 2.5), T(t, 11, "Regular", TH["text2"], sizingH="fill"), crossAlign="min") for t in
                   ["Hanya alamat yang kamu verifikasi dengan tanda tangan (gratis, tanpa gas)", "Hanya membaca riwayat publik; tidak pernah meminta izin transfer", "Enam jaringan: Ethereum, Polygon, Arbitrum, Base, Optimism, BNB"]], pad=14, gap=10),
            note("lock", "Kami tidak pernah meminta frasa pemulihan atau kunci privat. Jika ada yang memintanya, itu penipuan."),
            note("info", "Saat ini pelacakan tersedia untuk akun yang masuk dengan wallet. Menautkan wallet ke akun email atau Google belum tersedia.")]
    return scr("H-05 Wallet Web3 (belum terhubung)", x, y, body, pad=(54, 20, 24, 20), gap=12, h=900)


# ============ H-06 Transaksi dengan label sumber ============
def transaksi_sumber(x=0, y=0):
    src = lambda t, ic, c: chip(t, c[:7] + "26", c[:7], 9)

    def tx(icon, color, title, sub, amount, kind, badge):
        return tx_row(icon, color, title, sub, amount, kind, badge)
    body = [row(T("Transaksi", 22, "SemiBold", sizingH="fill"), circle(44, TH["card"], [ico("search", 18)], stroke=TH["border"])),
            row(*[chip(t, TH["primary"] if i == 0 else TH["fill"], TH["onPrimary"] if i == 0 else TH["text2"], 11) for i, t in enumerate(["Semua", "Manual", "Notifikasi", "Impor", "Web3"])], gap=6),
            card(row(ico("bell", 14, TH["primary"]), T("Otomatis dari 3 sumber · 2 perlu ditinjau", 11, "SemiBold", sizingH="fill"), chip("Tinjau", TH["primary"], TH["onPrimary"], 10)), pad=12),
            col(T("Kamis, 28 Nov", 11, "SemiBold", TH["text2"]),
                card(tx("coffee", "#F59E0B", "Kopi Kenangan", "Makanan · GoPay", "Rp 32.000", "out", src("Notifikasi", "bell", TH["primary"])), divider(),
                     tx("arrowDown", TH["green"], "Kripto Masuk", "Web3 · Base", "Rp 1.250.000", "in", src("Web3", "link", "#627EEA")), divider(),
                     tx("receipt", TH["danger"], "Belanja bulanan", "Belanja · Kas", "Rp 187.500", "out", src("Impor", "upload", TH["warning"])), divider(),
                     tx("car", TH["primary"], "Ojek ke kantor", "Transport · GoPay", "Rp 25.000", "out", src("Manual", "edit", TH["text2"])), pad=12, gap=10), gap=8, sizingH="fill"),
            card(row(ico("info", 14, TH["muted"]), T("Setiap transaksi otomatis bisa diubah atau dibatalkan. Label sumber membantu kamu menelusuri asalnya.", 10, "Regular", TH["text2"], sizingH="fill"), crossAlign="min"), pad=12)]
    return scr("H-06 Transaksi (label sumber)", x, y, body, "Transaksi", pad=(54, 20, 24, 20), gap=12, h=860)
