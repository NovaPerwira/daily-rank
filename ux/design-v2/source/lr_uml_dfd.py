"""Data flow diagrams (Yourdon/DeMarco style) for Daily Rank: level 0, level 1 and two level-2 decompositions."""
from lr_uml import entity, process, store, flow, dfd


def dfd0():
    k = [process(520, 250, 260, 260, "0", "Daily Rank\n(sistem keuangan pribadi)", r=44),
         entity(40, 335, 200, 70, "Pengguna"), entity(545, 80, 210, 70, "Bank dan e-wallet\n(aplikasi lain di perangkat)"),
         entity(1040, 120, 250, 70, "Layanan blockchain dan harga\n(Etherscan V2, CoinGecko)"), entity(40, 600, 220, 70, "Penyedia identitas\n(Google OAuth, wallet SIWE)"),
         entity(545, 660, 210, 70, "Penyedia AI\n(lewat ai-proxy)"), entity(1040, 560, 250, 70, "Toko aplikasi\n(Google Play Billing)")]
    k += flow([(240, 350), (520, 350)], "Catatan, saklar, persetujuan, pertanyaan")
    k += flow([(520, 395), (240, 395)], "Ringkasan, saldo, XP, peringkat, jawaban")
    k += flow([(650, 150), (650, 250)], "Notifikasi pembayaran (diproses di perangkat)", at=(662, 196))
    k += flow([(1040, 140), (860, 140), (860, 290), (780, 290)], "Riwayat on-chain + harga IDR", at=(868, 120))
    k += flow([(780, 330), (960, 330), (960, 185), (1040, 185)], "Alamat terverifikasi, permintaan sinkron", at=(968, 240))
    k += flow([(260, 625), (560, 625), (560, 510)], "Token sesi, tanda tangan terverifikasi", at=(262, 606))
    k += flow([(610, 510), (610, 660), (260, 660)], "Permintaan masuk, pesan SIWE", at=(270, 664))
    k += flow([(690, 510), (690, 660)], "Konteks minimal + pertanyaan", at=(698, 560))
    k += flow([(740, 660), (740, 510)], "Jawaban dan usulan", at=(748, 600))
    k += flow([(1040, 595), (790, 595), (790, 480), (780, 480)], "Status langganan", at=(870, 575))
    k += flow([(760, 510), (760, 560), (1040, 560)], "Permintaan pembelian", at=(880, 540))
    return dfd("DFD Level 0 · Diagram konteks", "Satu proses, semua pihak luar, dan data yang keluar masuk. Penyimpanan data baru muncul di Level 1.", 1360, 780, k)


def dfd1():
    P = lambda y, n, t: process(330, y, 250, 100, n, t)
    k = [entity(30, 130, 110, 1290, "Pengguna"),
         P(130, "1.0", "Autentikasi dan profil"), P(300, "2.0", "Pencatatan manual\n(cepat, teks, scan struk)"), P(470, "3.0", "Penangkapan otomatis\n(notifikasi, impor, Web3)"),
         P(640, "4.0", "Tinjauan dan buku besar"), P(810, "5.0", "Perhitungan dan pelaporan"), P(980, "6.0", "Gamifikasi\n(XP, rank, misi)"), P(1150, "7.0", "Asisten AI"), P(1320, "8.0", "Langganan Premium"),
         store(1000, 250, 380, 56, "D1", "Profil dan preferensi"), store(1000, 400, 380, 56, "D6", "Wallet dan aktivitas on-chain"), store(1000, 500, 380, 56, "D4", "Antrean tinjauan dan batch impor"),
         store(1000, 640, 380, 56, "D3", "Transaksi (buku besar)"), store(1000, 740, 380, 56, "D2", "Rekening dan saldo awal"), store(1000, 850, 380, 56, "D7", "Audit dan kunci idempoten"),
         store(1000, 990, 380, 56, "D5", "XP, rank, pencapaian"), store(1000, 1330, 380, 56, "D8", "Langganan"),
         entity(1840, 140, 250, 80, "Penyedia identitas\n(Google, wallet SIWE)"), entity(1840, 445, 250, 70, "Bank dan e-wallet\n(notifikasi)"),
         entity(1840, 530, 250, 70, "Layanan blockchain\ndan harga"), entity(1840, 1160, 250, 70, "Penyedia AI"), entity(1840, 1390, 250, 70, "Toko aplikasi")]
    ins = {130: "Kredensial, assessment", 300: "Jumlah, akun, kategori, teks, foto struk", 470: "Saklar, izin, file impor", 640: "Terima, ubah, tolak, refund, urungkan",
           810: "Permintaan laporan", 980: "Misi diambil, opt-in papan", 1150: "Pertanyaan", 1320: "Pembelian"}
    outs = {130: "Sesi, profil", 300: "Konfirmasi tersimpan", 470: "Status sumber", 640: "Antrean untuk ditinjau", 810: "Saldo, ringkasan, kekayaan bersih",
            980: "XP, rank, streak", 1150: "Jawaban + usulan", 1320: "Status Premium"}
    for y, t in ins.items():
        k += flow([(140, y + 28), (330, y + 28)], t, at=(146, y + 8))
    for y, t in outs.items():
        k += flow([(330, y + 74), (140, y + 74)], t, at=(146, y + 78))
    k += flow([(580, 200), (760, 200), (760, 278), (1000, 278)], "Profil, persona, preferensi", both=True, at=(770, 262))
    k += flow([(580, 500), (900, 500), (900, 428), (1000, 428)], "Wallet terverifikasi, aktivitas", both=True, at=(790, 478))
    k += flow([(580, 545), (950, 545), (950, 528), (1000, 528)], "Kandidat transaksi, batch impor", both=True, at=(640, 548))
    k += flow([(580, 658), (920, 658), (920, 540), (1000, 540)], "Antrean, keputusan", both=True, at=(640, 640))
    k += flow([(580, 690), (1000, 690)], "Transaksi, transfer berpasangan", both=True, at=(640, 672))
    k += flow([(580, 715), (940, 715), (940, 768), (1000, 768)], "Saldo rekening", both=True, at=(640, 718))
    k += flow([(580, 730), (900, 730), (900, 878), (1000, 878)], "Audit, kunci idempoten", at=(610, 735))
    k += flow([(1000, 675), (980, 675), (980, 830), (580, 830)], "Transaksi untuk dihitung", at=(700, 812))
    k += flow([(1000, 760), (960, 760), (960, 850), (580, 850)], "Saldo", at=(700, 854))
    k += flow([(580, 1040), (940, 1040), (940, 1018), (1000, 1018)], "XP, rank, streak", both=True, at=(640, 1042))
    k += flow([(580, 1350), (1000, 1350)], "Status langganan", both=True, at=(640, 1330))
    k += flow([(455, 570), (455, 640)], "Transaksi otomatis", at=(463, 596))
    k += flow([(580, 340), (650, 340), (650, 680), (580, 680)], "Catatan manual", at=(656, 360))
    k += flow([(580, 705), (700, 705), (700, 1010), (580, 1010)], "Kejadian sehat", at=(706, 880))
    k += flow([(580, 880), (740, 880), (740, 1180), (580, 1180)], "Angka ringkas dari server", at=(746, 1000))
    k += flow([(580, 165), (1840, 165)], "Kredensial dan token sesi", both=True, at=(1180, 146))
    k += flow([(1840, 480), (580, 480)], "Notifikasi pembayaran", at=(1400, 462))
    k += flow([(580, 565), (1840, 565)], "Permintaan sinkron dan alamat terverifikasi ke riwayat on-chain + harga IDR", both=True, at=(1100, 570))
    k += flow([(580, 1190), (1840, 1190)], "Konteks minimal + pertanyaan", at=(1180, 1172))
    k += flow([(1840, 1220), (580, 1220)], "Jawaban", at=(1180, 1224))
    k += flow([(580, 1405), (1840, 1405)], "Permintaan pembelian dan status", both=True, at=(1180, 1386))
    return dfd("DFD Level 1 · Proses utama dan penyimpanan data", "Delapan proses, delapan penyimpanan data. Proses lain menulis ke buku besar lewat 4.0.", 2150, 1500, k)


def dfd2_penangkapan():
    P = lambda x, y, n, t, h=96: process(x, y, 240, h, n, t)
    k = [entity(40, 120, 200, 80, "Bank dan e-wallet"), entity(40, 360, 200, 80, "Pengguna"), entity(40, 660, 200, 80, "Layanan blockchain\ndan harga"),
         P(360, 100, "3.1", "Baca notifikasi\n(di perangkat)"), P(360, 340, "3.2", "Urai file impor"), P(360, 620, "3.3", "Sinkronkan wallet Web3"),
         P(820, 340, "3.4", "Normalisasi\n(jumlah, tanggal, jenis)", 110), P(1240, 340, "3.5", "Deteksi duplikat\ndan terapkan mode", 110),
         entity(1640, 340, 220, 110, "Proses 4.0\nTinjauan dan buku besar\n(lihat Level 1)"),
         store(360, 830, 300, 56, "D6", "Wallet dan aktivitas on-chain"), store(1160, 720, 320, 56, "D4", "Antrean dan batch impor")]
    k += flow([(240, 155), (360, 155)], "Notifikasi pembayaran", at=(250, 135))
    k += flow([(240, 385), (300, 385), (300, 190), (360, 190)], "Saklar, izin, mode, sumber aktif", at=(248, 232))
    k += flow([(240, 410), (360, 410)], "File impor, teks tempel", at=(252, 392))
    k += flow([(240, 700), (360, 700)], "Riwayat + harga IDR ke permintaan sinkron", both=True, at=(160, 740))
    k += flow([(480, 716), (480, 830)], "Alamat, cursor, aktivitas", both=True, at=(488, 770))
    k += flow([(600, 145), (700, 145), (700, 375), (820, 375)], "Data notifikasi terekstrak (teks mentah dibuang)", at=(706, 200))
    k += flow([(600, 395), (820, 395)], "Baris impor, format dikenali", at=(612, 376))
    k += flow([(600, 668), (700, 668), (700, 430), (820, 430)], "Aktivitas on-chain + nominal Rupiah", at=(706, 590))
    k += flow([(1060, 395), (1240, 395)], "Transaksi ternormalisasi", at=(1062, 376))
    k += flow([(1360, 450), (1360, 720)], "Hash baris, aturan, batch", both=True, at=(1368, 560))
    k += flow([(1480, 395), (1640, 395)], "Kandidat + status (otomatis, antrean, duplikat)", at=(1450, 372))
    return dfd("DFD Level 2 · Proses 3.0 Penangkapan otomatis", "Saklar sumber di 3.1 dan 3.3 menentukan apakah apa pun dibaca. Sumber mati tidak masuk ke 3.4.", 1920, 960, k)


def dfd2_buku_besar():
    dy = 60
    P = lambda x, y, n, t: process(x, y + dy, 250, 100, n, t)
    pts = lambda *p: [(x, y + dy) for x, y in p]
    k = [entity(40, 150 + dy, 210, 80, "Proses 2.0\nPencatatan manual"), entity(40, 330 + dy, 210, 80, "Proses 3.0\nPenangkapan otomatis"), entity(40, 600 + dy, 210, 80, "Pengguna"),
         P(420, 140, "4.1", "Validasi dan\ncek kunci idempoten"), P(420, 440, "4.2", "Antrean tinjauan"), P(900, 140, "4.3", "Tulis transaksi\ndan transfer"),
         P(900, 600, "4.4", "Refund, batalkan,\nurungkan, koreksi"), P(1380, 380, "4.5", "Catat audit"),
         store(420, 780 + dy, 300, 56, "D4", "Antrean dan batch impor"), store(900, 330 + dy, 180, 56, "D2", "Rekening"), store(900, 420 + dy, 300, 56, "D3", "Transaksi (buku besar)"),
         store(900, 20 + dy, 300, 56, "D7", "Audit dan kunci idempoten")]
    k += flow(pts((250, 180), (420, 180)), "Catatan + kunci", at=(262, 160 + dy))
    k += flow(pts((250, 360), (330, 360), (330, 215), (420, 215)), "Kandidat yakin", at=(258, 300 + dy))
    k += flow(pts((250, 390), (300, 390), (300, 470), (420, 470)), "Kandidat perlu tinjau", at=(258, 450 + dy))
    k += flow(pts((250, 640), (340, 640), (340, 505), (420, 505)), "Terima, ubah, tolak", both=True, at=(258, 620 + dy))
    k += flow(pts((545, 540), (545, 780)), "Antrean, batch", both=True, at=(553, 735 + dy))
    k += flow(pts((670, 470), (790, 470), (790, 215), (670, 215)), "Keputusan diterima", at=(676, 440 + dy))
    k += flow(pts((670, 190), (900, 190)), "Permintaan valid", at=(690, 168 + dy))
    k += flow(pts((1025, 240), (1025, 330)), "Saldo", both=True, at=(1033, 275 + dy))
    k += flow(pts((1120, 240), (1120, 420)), "Baris transaksi", both=True, at=(1128, 300 + dy))
    k += flow(pts((250, 660), (900, 660)), "Refund, batalkan, urungkan", at=(500, 668 + dy))
    k += flow(pts((1025, 600), (1025, 476)), "Baris asal, tautan", both=True, at=(1033, 520 + dy))
    k += flow(pts((1150, 190), (1505, 190), (1505, 380)), "Peristiwa perubahan", at=(1160, 168 + dy))
    k += flow(pts((1150, 650), (1300, 650), (1300, 455), (1380, 455)), "Peristiwa perubahan", at=(1160, 632 + dy))
    k += flow(pts((1560, 380), (1560, 48), (1200, 48)), "Jejak audit", at=(1566, 200 + dy))
    k += flow(pts((900, 48), (545, 48), (545, 140)), "Kunci terpakai? (baca)", both=True, at=(560, 28 + dy))
    return dfd("DFD Level 2 · Proses 4.0 Tinjauan dan buku besar", "Satu jalur tulis yang idempoten. Transfer selalu dua sisi, dan refund tidak pernah jadi pemasukan.", 1760, 960, k)


DFDS = [dfd0, dfd1, dfd2_penangkapan, dfd2_buku_besar]
