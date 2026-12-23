"""Diagrams for Daily Rank, drawn in FigCraft: the feature map and the automatic-data logic flow."""
from lr import TH, F, T, ico, circle, chip

LINE = 2


def box(x, y, w, h, title, lines=(), accent=None, tag=None, tag_color=None, dim=False, fill=None):
    kids = []
    if tag:
        kids.append(chip(tag, (tag_color or TH["primary"])[:7] + "26", tag_color or TH["primary"], 9))
    kids.append(T(title, 12, "SemiBold", TH["muted"] if dim else TH["text"]))
    kids += [T(s, 10, "Regular", TH["text2"]) for s in lines]
    return F("Box", kids, x=x, y=y, width=w, height=h, fill=fill or TH["card"], stroke=accent or TH["border"], strokeWeight=1.5 if accent else 1,
             cornerRadius=14, padding=12, layout="vertical", gap=4, sizingH="fixed", sizingV="fixed", clip=False)


def hline(x, y, w, color=None):
    return F("Line", [], x=x, y=y, width=max(w, 1), height=LINE, fill=color or TH["muted"], sizingH="fixed", sizingV="fixed")


def vline(x, y, h, color=None):
    return F("Line", [], x=x, y=y, width=LINE, height=max(h, 1), fill=color or TH["muted"], sizingH="fixed", sizingV="fixed")


def harrow(x1, x2, y, color=None):
    c = color or TH["muted"]
    return [hline(x1, y, x2 - x1 - 8, c), at(ico("chevR", 18, c, 2.5), x2 - 18, y - 8)]


def varrow(x, y1, y2, color=None):
    c = color or TH["muted"]
    return [vline(x, y1, y2 - y1 - 8, c), at(ico("chevD", 18, c, 2.5), x - 8, y2 - 18)]


def at(node, x, y):
    node[2].update(x=x, y=y)
    return node


def label(x, y, text, color=None, size=10, w=None):
    p = dict(x=x, y=y)
    return ("text", text, {"fontFamily": "Poppins", "fontSize": size, "fontStyle": "SemiBold", "fill": color or TH["text2"], **p}, [])


def frame(name, w, h, kids):
    return F(name, kids, x=0, y=0, width=w, height=h, fill=TH["bg"], cornerRadius=28, layout="none", sizingH="fixed", sizingV="fixed", clip=False)


# ============ Peta fitur ============
def feature_map():
    CORE, TOG, OPT, FUT = TH["primary"], TH["green"], TH["warning"], TH["muted"]
    cols = [
        ("Masuk dan akun", TH["primary"], [("Welcome dan assessment", CORE), ("Masuk: email, Google, wallet", CORE), ("Setup 4 langkah (bisa dilewati)", CORE),
                                          ("Karakter dan persona", CORE), ("Ekspor dan hapus akun", CORE)]),
        ("Pencatatan", "#14B8A6", [("Catat cepat dan transfer", CORE), ("Catat lewat teks", CORE), ("Scan struk (OCR di perangkat)", CORE), ("Notifikasi otomatis (Android)", TOG),
                                   ("Impor file (CSV, XLSX, PDF)", CORE), ("Wallet Web3 (on-chain)", TOG), ("Antrean tinjauan", CORE)]),
        ("Pahami", "#3B82F6", [("Beranda dan ringkasan bulan", CORE), ("Rekening dan rekonsiliasi", CORE), ("Kekayaan bersih", CORE), ("Sumber penghasilan", CORE), ("Tinjauan mingguan", CORE)]),
        ("Rencanakan", "#F97316", [("Anggaran per kategori", CORE), ("Tujuan dengan alokasi", CORE), ("Utang dan cicilan", CORE), ("Kebebasan finansial (Perkiraan)", CORE)]),
        ("Kebiasaan", TH["gold"][:7], [("Misi harian dan mingguan", TOG), ("Streak dan pembeku", TOG), ("XP dan rank", TOG), ("Pencapaian", TOG), ("Boss tagihan", TOG), ("Papan peringkat (opt-in)", TOG)]),
        ("AI dan lanjutan", "#8B5CF6", [("Asisten AI", TOG), ("Saran Asisten di Beranda", TOG), ("Bisnis dan freelance", OPT), ("Trading", OPT), ("Investasi dan aset", OPT)]),
        ("Privasi dan pengaturan", "#EC4899", [("Sinkron cloud (mati bawaan)", TOG), ("Pengingat dan nada", TOG), ("Mode gelap", TOG), ("Bahasa", CORE), ("Privasi papan peringkat", TOG)]),
    ]
    W, colw, gap = 40 * 2 + 7 * 270 + 6 * 18, 270, 18
    kids = [label(40, 28, "Peta fitur Daily Rank", TH["text"], 22), label(40, 62, "Warna garis kiri menunjukkan sifat fitur. Fitur hijau bisa dimatikan atau dijeda pengguna kapan saja tanpa menghapus data yang sudah tercatat.", TH["text2"], 11)]
    maxh = 0
    for i, (title, color, items) in enumerate(cols):
        x = 40 + i * (colw + gap)
        kids.append(F("Head", [T(title, 13, "SemiBold", "#FFFFFF")], x=x, y=110, width=colw, height=40, fill=color, cornerRadius=12, layout="horizontal", mainAlign="center", crossAlign="center", sizingH="fixed", sizingV="fixed"))
        for j, (name, c) in enumerate(items):
            yy = 164 + j * 62
            kids.append(F("Item", [T(name, 11, "SemiBold")], x=x, y=yy, width=colw, height=52, fill=TH["card"], stroke=TH["border"], cornerRadius=12, padding=[0, 14, 0, 18],
                          layout="horizontal", crossAlign="center", sizingH="fixed", sizingV="fixed", clip=False))
            kids.append(F("Accent", [], x=x, y=yy + 10, width=4, height=32, fill=c, cornerRadius=2, sizingH="fixed", sizingV="fixed"))
            if c == TOG:
                kids.append(at(ico("sliders", 14, TOG, 2) if False else ico("check", 14, TOG, 2.5), x + colw - 28, yy + 19))
        maxh = max(maxh, 164 + len(items) * 62)
    ly = maxh + 24
    legend = [(CORE, "Inti: selalu tersedia"), (TOG, "Bisa dimatikan atau dijeda pengguna"), (OPT, "Modul opsional (Fitur lanjutan, mati bawaan)")]
    for k, (c, t) in enumerate(legend):
        kids.append(F("Key", [], x=40 + k * 380, y=ly, width=14, height=14, fill=c, cornerRadius=4, sizingH="fixed", sizingV="fixed"))
        kids.append(label(62 + k * 380, ly - 1, t, TH["text2"], 11))
    return frame("Diagram · Peta fitur", W, ly + 50, kids)


# ============ Alur logika data otomatis ============
def data_flow():
    g, r, w, p = TH["green"], TH["danger"], TH["warning"], TH["primary"]
    kids = [label(40, 28, "Alur logika: dari sumber ke buku besar", TH["text"], 22),
            label(40, 62, "Saklar sumber (hijau) bisa dimatikan. Sumber mati dilewati sepenuhnya; data yang sudah tercatat tetap, dan pencatatan manual selalu tersedia.", TH["text2"], 11)]
    # sources
    src = [("Notifikasi bank dan e-wallet", "Android · opt-in", True), ("Impor file", "CSV, XLSX, PDF teks, tempel", False), ("Wallet Web3", "6 jaringan · bisa dijeda", True),
           ("Scan struk", "OCR di perangkat", False), ("Catat manual atau teks", "dua ketukan", False)]
    cy = []
    for i, (t, s, tog) in enumerate(src):
        y = 110 + i * 112
        kids.append(box(40, y, 240, 96, t, [s], accent=g if tog else None, tag="Bisa dimatikan" if tog else "Selalu ada", tag_color=g if tog else p))
        cy.append(y + 48)
        kids += [hline(280, y + 48, 24)]
    kids.append(vline(304, cy[0], cy[-1] - cy[0]))
    mid = (cy[0] + cy[-1]) // 2
    kids += harrow(304, 340, mid)
    kids.append(box(340, mid - 100, 230, 200, "Saklar sumber aktif?", ["Ya: lanjut ke normalisasi.", "Tidak: sumber dilewati, tidak ada yang dibaca atau dicatat.", "Data lama tidak dihapus."], accent=w))
    kids += harrow(570, 610, mid)
    kids.append(box(610, mid - 85, 230, 170, "Normalisasi", ["Ambil jumlah, tanggal, jenis.", "Teks notifikasi mentah dibuang.", "Format tidak dikenali: ditolak, tidak ditebak."]))
    kids += harrow(840, 880, mid)
    kids.append(box(880, mid - 85, 230, 170, "Cek duplikat", ["Hash baris dan sumber.", "Duplikat ditandai untuk ditinjau, tidak dihapus diam-diam.", "Impor ulang: 0 baru."]))
    kids += harrow(1110, 1150, mid)
    kids.append(box(1150, mid - 125, 260, 250, "Mode tangkapan", ["Otomatis: catat semua.", "Hybrid: catat yang yakin, tanya sisanya.", "Selalu tanya: semua ke antrean.", "Web3 dan impor memakai aturan yang sama."], accent=p))
    # branches
    top_y, bot_y = mid - 190, mid + 40
    kids += [hline(1410, mid - 60, 40), vline(1450, top_y + 55, mid - 60 - (top_y + 55)), *harrow(1450, 1490, top_y + 55)]
    kids.append(box(1490, top_y, 250, 110, "Tercatat otomatis", ["Keyakinan tinggi.", "Bisa diubah atau dibatalkan."], accent=g))
    kids += [hline(1410, mid + 60, 40), vline(1450, mid + 60, bot_y + 70 - (mid + 60)), *harrow(1450, 1490, bot_y + 70)]
    kids.append(box(1490, bot_y, 250, 210, "Antrean tinjauan", ["Terima · Ubah lalu terima · Tolak.", "Ini transfer: pasangkan dengan sisi lawan.", "Tautkan sebagai refund.", "Tidak ada yang diterima karena waktu habis."], accent=w))
    kids += [hline(1740, top_y + 55, 40), hline(1740, bot_y + 70, 40), vline(1780, top_y + 55, (bot_y + 70) - (top_y + 55)), *harrow(1780, 1820, mid + 4)]
    kids.append(box(1820, mid - 90, 250, 190, "Buku besar", ["Transaksi, rekening, transfer berpasangan.", "Transfer bukan pemasukan atau pengeluaran.", "Refund mengurangi pengeluaran.", "Satu jalur tulis, idempoten."], accent=p))
    kids += varrow(1945, mid + 100, mid + 150)
    kids.append(box(1820, mid + 150, 250, 112, "Server menghitung", ["Saldo, ringkasan bulan, kekayaan bersih (fv1)."]))
    kids += harrow(2070, 2110, mid)
    kids.append(box(2110, mid - 90, 230, 190, "Hasil untuk pengguna", ["Beranda: saldo dan ringkasan.", "Tinjauan mingguan.", "XP sekali per kejadian, hanya untuk kebiasaan sehat (mencatat, meninjau)."]))
    # rejected
    kids += [vline(1615, bot_y + 210, 30), ]
    kids.append(box(1490, bot_y + 240, 250, 84, "Ditolak", ["Tidak dicatat. Hash diingat agar tidak muncul lagi."], accent=r))
    kids.append(box(40, 700, 560, 110, "Catatan privasi", ["Pemrosesan notifikasi dan scan terjadi di perangkat. Cloud hanya jika pengguna menyalakannya.", "Wallet Web3: hanya alamat terverifikasi (SIWE), hanya baca riwayat publik, tanpa izin transfer."]))
    return frame("Diagram · Alur data otomatis", 2380, 860, kids)
