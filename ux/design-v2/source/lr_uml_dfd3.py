"""DFD v3 untuk Daily Rank: fokus Tutup Hari (lihat blueprint/08 dan 09). Level 1 plus dua dekomposisi Level 2."""
from lr_uml import entity, process, store, flow, dfd


def dfd1_v3():
    P = lambda y, n, t: process(330, y, 250, 100, n, t)
    names = [("1.0", "Onboarding dan jalur hambatan"), ("2.0", "Pemicu dan pengingat"), ("3.0", "Penangkapan\n(notifikasi, Bagikan, impor, manual)"), ("4.0", "Tutup Hari dan Cek saldo"),
             ("5.0", "Buku besar\n(satu jalur tulis idempoten)"), ("6.0", "Perhitungan dan fakta keuangan"), ("7.0", "Konsistensi, streak, rank kebiasaan"), ("8.0", "Tahap Kebebasan Finansial")]
    k = [entity(30, 130, 110, 1290, "Pengguna")]
    k += [P(130 + 150 * i, n, t) for i, (n, t) in enumerate(names)]
    k += [store(1000, 230, 380, 56, "D1", "Profil, persona, hambatan, jam"), store(1000, 527, 380, 56, "D4", "Antrean tinjauan dan batch impor"),
          store(1000, 752, 380, 56, "D3", "Transaksi dan rekening"), store(1000, 672, 380, 56, "D7", "Audit dan kunci idempoten"),
          store(1000, 1052, 380, 56, "D5", "Hari tertutup, streak, XP, rank"), store(1000, 1202, 380, 56, "D10", "Tahap dan tujuan")]
    k += [entity(1840, 295, 250, 70, "Sistem notifikasi dan widget\n(pengingat)"), entity(1840, 420, 250, 80, "Bank, e-wallet,\nmenu Bagikan OS")]
    ins = {130: "Jawaban assessment (5 soal)", 280: "Jam, nada, saklar pengingat", 430: "Saklar sumber, struk, file impor, catatan manual",
           580: "Betul/Ubah, Tidak ada transaksi, saldo sekarang", 1030: "Opt-in liga, mode tenang", 1180: "Tujuan dan target"}
    outs = {130: "Jalur masuk, persona", 430: "Item masuk antrean", 580: "Hasil hari + insight kecil", 730: "Ringkasan, kekayaan bersih", 880: "Hari tertutup",
            1030: "Streak, rank kebiasaan, pemulihan", 1180: "Tahap dan quest berikutnya"}
    for y, t in ins.items():
        k += flow([(140, y + 28), (330, y + 28)], t, at=(146, y + 8))
    for y, t in outs.items():
        k += flow([(330, y + 74), (140, y + 74)], t, at=(146, y + 78))
    k += flow([(580, 160), (900, 160), (900, 245), (1000, 245)], "Persona, hambatan", both=True, at=(640, 140))
    k += flow([(580, 300), (900, 300), (900, 270), (1000, 270)], "Jam dan nada (baca)", at=(640, 282))
    k += flow([(1840, 330), (580, 330)], "Jadwal tercapai (picu)", at=(1500, 312))
    k += flow([(580, 345), (1700, 345), (1700, 355), (1840, 355)], "Pengingat Tutup Hari", at=(1450, 350))
    k += flow([(1840, 455), (580, 455)], "Notifikasi pembayaran, struk dibagikan", at=(1450, 437))
    k += flow([(580, 495), (900, 495), (900, 545), (1000, 545)], "Kandidat transaksi", both=True, at=(640, 498))
    k += flow([(580, 610), (900, 610), (900, 565), (1000, 565)], "Item hari ini, keputusan", both=True, at=(640, 612))
    k += flow([(455, 680), (455, 730)], "Item dikonfirmasi", at=(463, 696))
    k += flow([(580, 780), (1000, 780)], "Transaksi, transfer berpasangan", both=True, at=(640, 762))
    k += flow([(580, 760), (920, 760), (920, 700), (1000, 700)], "Audit, kunci idempoten", at=(640, 740))
    k += flow([(1000, 800), (960, 800), (960, 950), (580, 950)], "Transaksi untuk dihitung", at=(640, 930))
    k += flow([(580, 665), (700, 665), (700, 1060), (580, 1060)], "Hari tertutup", at=(706, 880))
    k += flow([(580, 1080), (1000, 1080)], "Hari tertutup, streak, XP, rank", both=True, at=(640, 1062))
    k += flow([(580, 960), (780, 960), (780, 1250), (580, 1250)], "Fakta keuangan (Tercatat)", at=(786, 1100))
    k += flow([(580, 1230), (1000, 1230)], "Tahap dan tujuan", both=True, at=(640, 1212))
    return dfd("DFD Level 1 (v3) · Fokus Tutup Hari", "Delapan proses. Penangkapan hanya menyiapkan item; Tutup Hari yang menutup hari; konsistensi dihitung dari hari tertutup; tahap dari fakta.", 2150, 1500, k)


def dfd2_tutup_hari():
    k = [entity(40, 330, 200, 80, "Pengguna"), entity(1640, 300, 230, 150, "Proses 5.0\nBuku besar"), entity(1640, 520, 230, 100, "Proses 7.0\nKonsistensi"),
         entity(1640, 820, 230, 100, "Proses 6.0\nPerhitungan"),
         process(360, 100, 240, 96, "4.1", "Kumpulkan item\nhari ini"), process(360, 300, 240, 96, "4.2", "Konfirmasi atau\nubah item"),
         process(360, 500, 240, 96, "4.3", 'Tandai "tidak ada\ntransaksi"'), process(360, 700, 240, 96, "4.4", "Cek saldo dan\nhitung selisih"),
         process(900, 480, 260, 110, "4.5", "Tentukan Hari Tertutup\n(interaksi bermakna)"), process(1000, 820, 260, 100, "4.6", "Insight kecil"),
         store(900, 120, 300, 56, "D4", "Antrean tinjauan"), store(360, 960, 300, 56, "D2", "Rekening dan saldo")]
    k += flow([(900, 148), (600, 148)], "Item belum ditinjau", at=(700, 128))
    k += flow([(480, 196), (480, 300)], "Daftar item hari ini", at=(488, 240))
    k += flow([(240, 370), (360, 370)], "Betul, ubah, tolak", both=True, at=(246, 350))
    k += flow([(240, 390), (300, 390), (300, 548), (360, 548)], "Tidak ada transaksi hari ini", at=(180, 470))
    k += flow([(240, 410), (280, 410), (280, 748), (360, 748)], "Saldo sekarang", at=(150, 640))
    k += flow([(480, 796), (480, 960)], "Saldo tercatat", both=True, at=(488, 860))
    k += flow([(600, 320), (1000, 320), (1000, 176)], "Status item", at=(720, 300))
    k += flow([(600, 348), (1640, 348)], "Item dikonfirmasi (lewat jalur tulis idempoten)", at=(1100, 352))
    k += flow([(600, 372), (700, 372), (700, 520), (900, 520)], "Item selesai ditinjau", at=(706, 440))
    k += flow([(600, 548), (900, 548)], "Penanda hari kosong", at=(640, 528))
    k += flow([(600, 748), (780, 748), (780, 575), (900, 575)], "Selisih dijelaskan atau ditandai", at=(560, 700))
    k += flow([(600, 715), (1500, 715), (1500, 420), (1640, 420)], "Selisih ditandai Tunai atau Tidak terperinci", at=(1180, 695))
    k += flow([(1160, 535), (1640, 535)], "Hari tertutup (jenis, jam)", at=(1260, 515))
    k += flow([(1030, 590), (1030, 820)], "Hari tertutup", at=(1038, 640))
    k += flow([(1640, 870), (1260, 870)], "Ringkasan 3 hari atau 1 bulan", at=(1330, 850))
    k += flow([(1130, 920), (1130, 1060), (140, 1060), (140, 410)], "Kartu insight kecil", at=(500, 1066))
    return dfd("DFD Level 2 (v3) · Proses 4.0 Tutup Hari dan Cek saldo", "Hari tertutup hanya bila ada interaksi bermakna: konfirmasi, tandai kosong, atau saldo yang selisihnya dijelaskan.", 1920, 1120, k)


def dfd2_konsistensi():
    k = [entity(40, 170, 220, 90, "Proses 4.0\nTutup Hari"), entity(1700, 150, 200, 560, "Pengguna"),
         process(360, 150, 240, 96, "7.1", "Catat hari tertutup\n(unik per tanggal)"), process(800, 150, 240, 96, "7.2", "Hitung streak mingguan\ndan pembeku"),
         process(1240, 150, 240, 96, "7.4", "Beri XP dan\nrank kebiasaan"), process(360, 560, 240, 100, "7.5", "Liga kecil\n(opt-in)"),
         process(1060, 560, 240, 100, "7.3", "Pemulihan setelah\nhilang"), store(600, 400, 700, 56, "D5", "Hari tertutup, streak, XP, rank")]
    k += flow([(260, 205), (360, 205)], "Hari tertutup (jenis, jam)", at=(262, 185))
    k += flow([(400, 246), (400, 420), (600, 420)], "Hari tertutup unik", both=True, at=(408, 330))
    k += flow([(600, 198), (800, 198)], "Hari tertutup baru", at=(620, 178))
    k += flow([(1040, 198), (1240, 198)], "Streak berubah", at=(1050, 178))
    k += flow([(920, 246), (920, 400)], "Streak, pembeku", both=True, at=(928, 310))
    k += flow([(1360, 246), (1360, 428), (1300, 428)], "XP, rank", both=True, at=(1368, 330))
    k += flow([(1480, 198), (1700, 198)], "XP, rank kebiasaan, ucapan", at=(1490, 178))
    k += flow([(540, 560), (540, 440), (600, 440)], "Peringkat liga", both=True, at=(548, 500))
    k += flow([(1180, 456), (1180, 560)], "Tanggal tutup terakhir", both=True, at=(1188, 500))
    k += flow([(1300, 610), (1700, 610)], "Tawaran pulihkan dan sambutan kembali", at=(1320, 590))
    k += flow([(1700, 690), (480, 690), (480, 660)], "Opt-in dan posisi liga, mode tenang", both=True, at=(900, 696))
    return dfd("DFD Level 2 (v3) · Proses 7.0 Konsistensi dan rank kebiasaan", "Streak mingguan yang pemaaf; hari tertutup tidak pernah berkurang; liga dan mode tenang bergantung pada pilihan pengguna.", 1960, 780, k)


DFDS_V3 = [dfd1_v3, dfd2_tutup_hari, dfd2_konsistensi]
