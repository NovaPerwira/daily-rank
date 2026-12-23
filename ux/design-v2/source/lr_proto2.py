"""Prototipe interaktif PENUH Daily Rank (terang + gelap) di FigCraft.

Semua layar (halaman Desain) dibangun ulang dengan tinggi 844 dan isi yang bisa di-scroll, lalu diberi interaksi:
 - saklar    : dua keadaan (on/off) yang berganti lewat variabel boolean
 - segmen dan deretan chip : pilihan tunggal (radio) lewat variabel boolean per pilihan
 - tombol, kartu, baris menu, ikon : pindah layar, kembali, atau toast umpan balik
 - kolom isian : papan ketik (overlay)
 - mode gelap : saklar di Profil berpindah antara versi terang dan gelap
Jalankan: python lr_proto2.py  (FigCraft terbuka dengan Daily-Rank.figcraft). Membuat ulang halaman 'Prototype'.
"""
import sys
import math
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
import lr
from lr import LIGHT, DARK, set_theme, T, F, TH, col, row, card, chip, ico, badge_icon, spacer, scr, hero_card
import lr_build as BLD
import lr_v3 as V
import lr_v4 as V4
import lr_v5 as V5
import lr_v6 as V6
from fc import FC

OUT = "C:/Users/novap/figcraft-app/DailyRank/Daily-Rank.figcraft"
X, ROWH, PER_ROW = 450, 984, 8
COLL = "Prototipe"
# Pegas (massa 1) dari parameter Apple: kekakuan k = (2*pi/response)^2, redaman kritis c = 2*sqrt(k); rasio redaman 1.0 = tanpa pantulan.
SPRING_STD = {"customSpring": {"mass": 1, "stiffness": 247, "damping": 31.4}}    # response 0.4, damping 1.0: pindah layar, toast
SPRING_SHEET = {"customSpring": {"mass": 1, "stiffness": 439, "damping": 33.5}}  # response 0.3, damping 0.8: sheet dan papan ketik
NAVTAB = ("Kebebasan", "Tabungan", "Anggaran", "Utang", "Investasi")

# ---------- tujuan: kunci pendek -> awalan nama layar ----------
DEST = {"beranda": "V3-03", "tutup": "V3-05", "tertutup": "V3-06", "cek": "V3-07", "kembali": "V3-08", "tahap": "V3-09", "progres": "V3-10", "pengingat": "V3-11",
        "widget": "V3-12", "tenang": "V3-04", "ob1": "V3-01", "transaksi": "S-11", "catat": "S-12", "transfer": "S-13", "detail": "S-14", "rekening": "S-16", "rekon": "S-17",
        "antrean": "S-18", "impor": "S-19", "tujuan": "S-31", "profil": "Profil", "fitur": "S-50", "misi": "G-01", "papan": "G-02", "capai": "G-03", "karakter": "G-05",
        "asisten": "A-01", "jalur": "Q-02", "capaian": "Q-00", "scan": "A-03", "scan_hasil": "A-04", "hub": "H-01", "notif_on": "H-02a", "notif_off": "H-02b", "web3_on": "H-04", "peta": "P-00", "indeks": "P-01"}
NAVMAP = {"Nav Beranda": "beranda", "Nav Transaksi": "transaksi", "Nav Tujuan": "jalur", "Nav Progres": "capaian", "Center Add": "catat"}
SUBNAV = {"catatan": {"Transaksi": "S-11", "Perlu ditinjau": "S-18", "Rekening": "S-16"},
          "komunitas": {"Grup": "W-04", "Template": "W-06", "Tanya jawab": "W-07"},
          "jalur": {"Peta": "Q-02", "Tujuan": "S-31", "Anggaran": "S-32", "Utang": "S-33", "Kekayaan": "S-35"}}

ICON_ACT = {"back": "back", "close": "back", "plus": "toast:Tambah baru", "bell": "pengingat", "search": "toast:Cari transaksi", "camera": "scan", "edit": "toast:Mode ubah aktif",
            "gear": "fitur", "eye": "toast:Tampilan diubah", "link": "toast:Hubungkan wallet", "send": "toast:Pertanyaan terkirim", "swap": "toast:Rekening dibalik",
            "bolt": "toast:Lampu kilat diganti", "info": "toast:Data belum cukup", "chevR": "toast:Bulan berikutnya", "lightning": "toast:+10 XP", "clock": "toast:Riwayat percakapan"}
CHIP_ACT = {"Tinjau": "antrean", "Cek": "cek", "Buka": "Q-01", "Petakan": "toast:Petakan sumber notifikasi", "Isi saldo awal": "toast:Isi saldo awal", "Ambil XP": "toast:+20 XP diambil"}
BADGE = {"Tercatat": "Tercatat: berasal dari catatan nyata", "Perkiraan": "Perkiraan: dihitung dari asumsi", "Aktif": "Sumber aktif", "Nonaktif": "Sumber nonaktif",
         "Diraih": "Pencapaian diraih", "Terkunci": "Belum terbuka", "Mungkin duplikat": "Mirip transaksi lain", "Notifikasi": "Sumber: notifikasi", "Impor": "Sumber: impor",
         "Web3": "Sumber: wallet", "Manual": "Sumber: catatan manual", "Dibagikan": "Sumber: menu Bagikan", "Dibaca otomatis": "Dibaca di perangkat", "Didukung": "Format didukung",
         "Selesai": "Impor selesai", "Melacak": "Wallet dilacak", "Kamu di sini": "Rank sekarang", "Sekarang": "Tahap sekarang", "Cocok": "Saldo cocok", "Belum dicek": "Belum dicocokkan",
         "Selisih": "Ada selisih saldo", "Aman": "Anggaran aman", "Hampir habis": "Anggaran hampir habis", "Melebihi": "Anggaran terlampaui", "bukan kekayaan": "Rank ini mengukur kebiasaan"}
GLOBAL_TXT = {"Tutup Hari  ·  10 detik": "tutup", "Tutup Hari": "tutup", "Cek saldo": "cek", "Kembali": "back"}

# awalan layar -> {teks pertama | @card | @shutter | @icon:nama : aksi}. Aksi: kunci DEST / awalan nama layar / back / toast:… / kbd / other:<tujuan>
OVR = {
    "P-00": {"10 · Alasan masuk: kenapa Daily Rank": "R-01", "11 · Jalur Kebebasan": "Q-02", "12 · Liga dan teman streak": "Q-03", "13 · Cara kerja gamifikasi": "R-06", "14 · Sebar: kartu bagikan, ajak teman, Cerita Uangku": "W-01", "15 · Komunitas kecil, template, tanya jawab": "W-04",
             "1 · Pengguna baru": "R-01", "2 · Hari biasa": "V3-03", "3 · Kembali setelah 9 hari": "V3-08", "4 · Mode tenang": "V3-04", "5 · Widget dan menu Bagikan": "V3-12",
             "6 · Notifikasi otomatis bisa dinonaktifkan": "H-01", "7 · Pengingat dan pemicu": "V3-11", "8 · Antrean tinjauan": "S-18", "9 · Jelajah semua layar": "P-01",
             "Ganti tema terang/gelap": "other:P-00"},
    "S-01 Welcome 1": {"Lanjut": "S-01 Welcome 2"}, "S-01 Welcome 2": {"Lanjut": "S-01 Welcome 3"},
    "S-01 Welcome 3": {"Mulai": "V3-01", "Saya sudah punya akun": "S-03 Login"},
    "S-02 Assessment": {"@icon:check": "S-02 Hasil"}, "S-02 Hasil": {"Simpan karakterku, buat akun": "S-03 Daftar", "Ubah jawaban": "S-02 Assessment"},
    "S-03 Login": {"Masuk": "V3-03", "Lanjut dengan Google": "V3-03"}, "S-03 Daftar": {"Buat akun": "S-03 Setup 1"},
    "S-03 Setup 1": {"Lanjut": "S-03 Setup 2"}, "S-03 Setup 2": {"Lanjut": "S-03 Setup 3", "Tambah rekening kedua": "toast:Rekening kedua ditambahkan"},
    "S-03 Setup 3": {"Lanjut": "S-03 Setup 4"}, "S-03 Setup 4": {"Selesai, mulai catat": "V3-03"},
    "S-10 Beranda (kosong)": {"Tambah rekening": "S-16", "Belum ada rekening": "S-16", "Catat transaksi pertama": "S-12"},
    "S-10 Beranda (gam": {"Lihat rinciannya": "S-36", "Tanya Asisten": "A-01", "Misi hari ini": "G-01", "Saran Asisten": "A-01", "3 transaksi perlu ditinjau": "S-18",
                          "Makan siang": "S-14"},
    "S-11": {"@card": "S-14"}, "S-12": {"Simpan": "S-11", "Simpan dan tambah lagi": "toast:Tersimpan, siap mencatat lagi"},
    "S-13": {"Simpan transfer": "S-11", "Dari": "toast:Pilih rekening asal", "Ke": "toast:Pilih rekening tujuan"},
    "S-14": {"Batalkan transaksi": "undo:Transaksi dibatalkan", "Refund": "undo:Refund dicatat sebagai transaksi baru", "Duplikat": "undo:Transaksi diduplikasi"},
    "S-16": {"BCA Tabungan": "S-17", "Total aset": "S-35"}, "S-17": {"Cari transaksi yang hilang": "S-11"},
    "S-18": {"Ubah": "S-12", "Terima": "undo:Transaksi diterima", "Terima semua yang yakin (0)": "toast:Belum ada item yang yakin", "@card": "S-14"},
    "S-19": {"Lanjut ke pertanyaan": "S-18"}, "S-20": {"Tangkap dari notifikasi": "H-02a"},
    "S-31": {"Dana darurat": "V3-09", "Tambah tujuan": "toast:Tujuan baru ditambahkan"}, "S-34": {"Simpan asumsi": "toast:Asumsi disimpan"},
    "S-36": {"Tinjau": "S-18", "3 item belum ditinjau": "S-18", "Selesai, ambil +20 XP": "V3-03"},
    "Progres": {"Tantangan minggu ini": "G-01", "Pencapaian": "G-03", "Insight Asisten": "A-01", "Tangga rank": "G-05"},
    "Profil": {"R": "G-05", "Rekening": "S-16", "Sumber penghasilan": "toast:Sumber penghasilan: 3 sumber", "Impor transaksi": "S-19", "Pencatatan otomatis": "H-01",
               "Sinkron cloud": "toast:Sinkron cloud butuh akun", "Fitur lanjutan": "S-50", "Privasi dan keamanan": "toast:Privasi dan keamanan", "Bahasa": "toast:Bahasa: Indonesia",
               "Ekspor semua data": "toast:Ekspor data dimulai", "Hapus akun dan data": "confirm:Akun dan data dihapus", "Rahmat Bahari": "G-05"},
    "G-01": {"Tinjau 3 transaksi di antrean": "S-18", "Catat 3 transaksi": "S-12", "Cek saldo rekening": "V3-07", "Baca materi dana darurat": "toast:Membuka materi 5 menit"},
    "G-04": {"@icon:chest": "toast:Hadiah belum bisa diambil"}, "G-05": {"Nilai ulang karakter": "S-02 Assessment", "@icon:target": "toast:Misi utama: Dana darurat"},
    "G-08": {"Lanjut": "V3-03"}, "A-01": {"Tolak": "undo:Usulan ditolak", "Terapkan": "undo:Kategori diubah untuk 3 transaksi"},
    "A-02 Asisten (kuota": {"Lihat Pendamping (jatah lebih besar)": "toast:Premium: Pendamping"}, "A-02 Asisten (data": {"Isi perkiraan manual": "S-12"},
    "A-03": {"@shutter": "A-04"}, "A-04": {"Simpan transaksi": "S-11", "Foto ulang": "A-03"}, "A-05": {"Simpan": "S-11", "Ubah manual": "S-12"},
    "H-01": {"Notifikasi bank dan e-wallet": "H-02a", "Impor transaksi": "S-19", "Impor sekarang": "S-19", "Riwayat": "H-03", "Wallet Web3": "H-04", "Sinkron cloud": "toast:Sinkron cloud butuh akun"},
    "H-02b": {"Nyalakan lagi": "H-02a", "Hapus data tangkapan lokal": "confirm:Data tangkapan lokal dihapus"},
    "H-03": {"@icon:plus": "S-19", "@card": "S-19"}, "H-05": {"Hubungkan wallet": "H-04", "Pelajari cara kerjanya": "toast:Penjelasan pelacakan wallet"},
    "H-06": {"Tinjau": "S-18", "Otomatis dari 3 sumber · 2 perlu ditinjau": "S-18", "@card": "S-14"},
    "V3-01": {"Lanjut": "V3-02"}, "V3-02": {"Mulai": "R-03", "Isi riwayat 1 bulan dari impor": "S-19"},
    "V3-03": {"Minggu ini": "V3-10", "Cek saldo 10 detik": "V3-07", "Jalur Kebebasan": "Q-02", "Misi hari ini": "G-01", "Peti Mingguan": "Q-01", "Liga Perunggu": "Q-03",
              "@streak": "G-06"},
    "Q-00": {"Ajak teman": "W-02", "Cerita Uangku": "W-03 Cerita 1", "Komunitas": "W-04", "Misi": "G-01", "Liga": "Q-03", "Teman streak": "Q-05", "Lencana": "G-03", "Streak": "G-06", "Karakter": "G-05", "Peti Harian": "Q-01", "Cara kerjanya": "R-06"},
    "R-01": {"Mulai, gratis": "R-02", "Saya sudah punya akun": "S-03 Login"}, "R-02": {"Lanjut": "V3-01"},
    "R-03": {"Ini rencanaku": "R-04", "Atur ulang": "toast:Rencana disusun ulang"}, "R-04": {"Impor mutasi 1 bulan saya": "S-19", "Lewati, mulai dari nol": "R-05"},
    "R-05": {"Mulai hari pertama": "V3-03", "Ajak teman streak": "Q-05"}, "R-06": {"Mengerti": "back"},
    "Q-01": {"Ambil semua": "Q-04"}, "Q-02": {"Setor ke dana darurat": "toast:Setoran dicatat sebagai alokasi tujuan", "Quest aktif · Tahap 3": "V3-09", "Rincian kebebasan finansial": "S-34"},
    "Q-04": {"Lanjut": "V3-03", "Bagikan pencapaian": "W-01"},
    "W-01": {"WhatsApp": "toast:Dibuka di WhatsApp (contoh)", "Instagram": "toast:Dibuka di Instagram Story (contoh)", "Tautan": "toast:Tautan disalin", "Simpan": "toast:Gambar disimpan ke galeri"},
    "W-02": {"Bagikan undangan": "toast:Pesan undangan dibuka di WhatsApp (contoh)", "Salin kode": "toast:Kode RAHMAT-7K2 disalin"},
    "W-03 Cerita 1": {"Mulai": "W-03 Cerita 2", "@icon:close": "Q-00"}, "W-03 Cerita 2": {"Lanjut": "W-03 Cerita 3", "@icon:close": "Q-00"},
    "W-03 Cerita 3": {"Lanjut": "W-03 Cerita 4", "@icon:close": "Q-00"}, "W-03 Cerita 4": {"Bagikan Cerita": "W-01", "Selesai": "Q-00", "@icon:close": "Q-00"},
    "W-04": {"Tim Finance Kantor": "W-05", "Kos Merpati": "W-05", "Buat grup": "toast:Grup baru dibuat", "Gabung dengan kode": "toast:Masukkan kode grup"},
    "W-05": {"Colek yang belum tutup": "toast:2 anggota dicolek", "Undang anggota": "W-02", "Keluar dari grup": "undo:Kamu keluar dari grup", "Laporkan grup": "toast:Laporan dikirim ke tim"},
    "W-06": {"Pakai": "toast:Template dipakai"}, "W-07": {"Tanya kami": "kbd"},
    "Q-05": {"Ajak teman lain": "W-02", "Tutup hari sekarang": "V3-05", "Colek Dimas": "toast:Dimas dicolek", "Tantangan bersama": "toast:Tantangan bersama: 7 dari 10 hari"},
    "V3-04": {"Hari ini": "V3-05", "Ringkasan November": "S-36", "Mode tenang aktif": "V3-11", "Matikan mode tenang": "V3-03"},
    "V3-05": {"Betul semua (1 tersisa)": "V3-06", "Tidak ada transaksi lain": "V3-06", "Betul": "V3-06", "@card": "S-14"},
    "V3-06": {"Bagikan kartu": "W-01", "Buka Peti Harian": "Q-01", "Peti Harian terbuka": "Q-01", "Lihat ringkasan minggu ini": "V3-10", "Minggu ini": "V3-10", "Misi hari ini": "G-01"},
    "V3-07": {"Tandai sebagai Tunai": "V3-06", "Tidak terperinci (satu baris)": "V3-06", "Cari transaksinya": "S-11"},
    "V3-08": {"Tutup 1 hari sekarang": "V3-05", "Mulai dari awal minggu": "V3-03"},
    "V3-09": {"Atur tujuan dana darurat": "S-31"},
    "V3-10": {"Streak mingguan": "G-06", "Pembeku": "G-06", "Liga kecil": "Q-03", "8 minggu terakhir": "S-36"},
    "V3-12": {"Masukkan ke antrean Tutup Hari": "V3-05", "@icon:camera": "A-03"},
}
SEGNAV = {("S-12", "Transfer"): "S-13", ("S-13", "Pengeluaran"): "S-12", ("S-13", "Pemasukan"): "S-12"}
SWITCH_NAV = {("H-02a", 0): "H-02b", ("H-02b", 0): "H-02a", ("Profil", 0): "other:Profil"}

S = {"theme": "L", "screen": "", "n": 0, "sw": 0}
PEND, VARS = [], []
RADIOS, TOGGLES = [], []


def nid():
    S["n"] += 1
    return f"{S['theme']}{S['n']}"


def texts(n, acc=None):
    acc = [] if acc is None else acc
    if n[0] == "text":
        acc.append(n[1])
    for c in n[3]:
        texts(c, acc)
    return acc


def icons(n, acc=None):
    acc = [] if acc is None else acc
    if n[0] == "vector":
        acc.append(n[1])
    for c in n[3]:
        icons(c, acc)
    return acc


def has_frame(n, name):
    return any(c[0] == "frame" and (c[1] == name or has_frame(c, name)) for c in n[3])


def rn(n, name, **props):
    return (n[0], name, {**n[2], **props}, n[3])


def ovr_for(scr_name):
    for p in sorted(OVR, key=len, reverse=True):
        if scr_name.startswith(p):
            return OVR[p]
    return {}


def pend(act):
    name = f"Go:{nid()}"
    PEND.append(dict(theme=S["theme"], screen=S["screen"], name=name, act=act))
    return name


# ---------- keadaan: saklar dan radio ----------
def toggle_group(n):
    idx = S["sw"]
    S["sw"] += 1
    nav = next((v for (p, i), v in SWITCH_NAV.items() if S["screen"].startswith(p) and i == idx), None)
    if nav:
        return rn(n, pend(nav))
    on = n[2].get("fill") == TH["primary"]
    g = nid()
    a = rn(lr.toggle(True), f"Var:{g}")
    b = rn(lr.toggle(False), f"Var:{g}n")
    VARS.extend([(g, on), (g + "n", not on)])
    TOGGLES.append((S["theme"], g))
    return F("Toggle", [a, b], layout="horizontal", sizingH="hug", sizingV="hug", clip=False)


def make_radio(make, n, active, labels=None, nav=None):
    """make(k) -> node dengan anak-anak = pilihan. Pilihan k terlihat bila variabel s<g>_k true."""
    g = nid()
    variants = []
    for k in range(n):
        v = make(k)
        kids = [rn(c, f"It{g}_{k}_{i}") for i, c in enumerate(v[3])]
        variants.append((v[0], f"Var:s{g}_{k}", v[2], kids))
        VARS.append((f"s{g}_{k}", k == active))
    RADIOS.append(dict(theme=S["theme"], g=g, n=n, labels=labels, screen=S["screen"], nav=nav or {}))
    return F("Radio", variants, layout="vertical", gap=0, sizingH=variants[0][2].get("sizingH", "fill"), sizingV="hug", clip=False)


def restyle(c, fill, text_color):
    t = [(x[0], x[1], {**x[2], "fill": text_color}, x[3]) if x[0] == "text" else x for x in c[3]]
    return (c[0], c[1], {**c[2], "fill": fill}, t)


def group_make(node, on_fill, off_fill, on_text, off_text):
    def make(k):
        return (node[0], node[1], node[2], [restyle(c, on_fill if i == k else off_fill, on_text if i == k else off_text) for i, c in enumerate(node[3])])
    return make


def active_index(kids):
    for i, c in enumerate(kids):
        if c[2].get("fill") == TH["primary"]:
            return i
    return 0


# ---------- keputusan aksi untuk satu elemen ----------
def decide(n, nchips):
    name, scr_name = n[1], S["screen"]
    t, ic, ov = texts(n), icons(n), ovr_for(scr_name)
    ft = t[0] if t else ""
    if scr_name.startswith("P-01"):
        return "name:" + ft if (name == "Card" and ft) else None
    if name.startswith("Nav ") or name == "Center Add":
        d = NAVMAP[name]
        return None if scr_name.startswith(DEST[d]) else d
    if name == "Circle":
        if t:
            return None
        if ic:
            return ov.get("@icon:" + ic[0], ICON_ACT.get(ic[0]))
        return ov.get("@shutter") if n[2].get("width", 0) >= 60 else None
    if name == "Input":
        return "kbd"
    if name == "Me":
        return "profil"
    if name == "Streak Pill":
        return ov.get("@streak", "G-06")
    if name == "XP":
        return "toast:XP hanya dari kebiasaan sehat, bukan dari besar uang"
    if name == "Ring":
        return ov.get("@ring")
    if name == "Row":
        if "chevR" not in ic or has_frame(n, "Toggle") or not ft:
            return None
        return ov.get(ft, f"toast:{ft}")
    if name in ("Button", "Hero Btn", "W Btn", "Ok"):
        return ov.get(ft) or GLOBAL_TXT.get(ft) or f"toast:✓ {ft}"
    if name == "Chip":
        if ft in ov:
            return ov[ft]
        if ft in CHIP_ACT:
            return CHIP_ACT[ft]
        if ft.startswith("+") and "XP" in ft:
            return "toast:XP hanya dari kebiasaan sehat"
        if ft in BADGE:
            return "toast:" + BADGE[ft]
        return f"toast:Dipilih: {ft}" if nchips >= 3 else None
    if name == "Card":
        if ft in ov:
            return ov[ft]
        if "@card" in ov:
            return ov["@card"]
        return None if (len(ft) > 45 or len(t) < 2) else f"toast:Membuka {ft}"
    return None


CLICKABLE = {"Button", "Hero Btn", "W Btn", "Ok", "Chip", "Card", "Input", "Center Add", "Row", "Circle", "Streak Pill", "XP", "Ring", "Me"}


def option_toggle(n):
    """Kartu pilihan (multi-pilih) menjadi dua keadaan: terpilih dan tidak, berganti saat diketuk."""
    on = n[2].get("stroke") == TH["primary"]
    g = nid()

    def mk(sel):
        return (n[0], n[1], {**n[2], "fill": TH["primarySoft"] if sel else TH["card"], "stroke": TH["primary"] if sel else TH["border"]}, n[3][:-1] + [V.ring(sel)])
    a, b = rn(mk(True), f"Var:{g}"), rn(mk(False), f"Var:{g}n")
    VARS.extend([(g, on), (g + "n", not on)])
    TOGGLES.append((S["theme"], g))
    return F("Toggle", [a, b], layout="vertical", gap=0, sizingH="fill", sizingV="hug", clip=False)


def process(n, nchips=0):
    k, name, props, kids = n
    if k != "frame":
        return n
    if name == "Switch":
        return toggle_group(n)
    if name == "Option" and kids and kids[-1][1] == "Circle":
        return option_toggle(n)
    if name.startswith("Subnav:"):
        group, new = name[7:], []
        for c in kids:
            act = SUBNAV[group].get(c[1][4:])
            keep = act is None or c[2].get("fill") == TH["primary"] or S["screen"].startswith(act)
            new.append(c if keep else rn(c, pend(act)))
        return (k, name, props, new)
    if name == "Segments":
        labels = [c[1][4:] for c in kids]
        nav = {i: d for i, lab in enumerate(labels) for (p, l), d in SEGNAV.items() if S["screen"].startswith(p) and l == lab}
        return make_radio(group_make(n, TH["primary"], "none", TH["onPrimary"], TH["text2"]), len(kids), active_index(kids), labels, nav)
    chips = [c for c in kids if c[0] == "frame" and c[1] == "Chip"]
    if len(kids) >= 3 and len(chips) == len(kids):
        labels = [(texts(c) or [""])[0] for c in kids]
        if tuple(labels) == NAVTAB:
            acts = {"Kebebasan": "S-34", "Tabungan": "S-31", "Anggaran": "S-32", "Utang": "S-33", "Investasi": "toast:Modul Investasi nonaktif (Profil, Fitur lanjutan)"}
            new = [c if S["screen"].startswith(acts[lab]) else rn(c, pend(acts[lab])) for c, lab in zip(kids, labels)]
            return (k, name, props, new)
        return make_radio(group_make(n, TH["primary"], TH["fill"], TH["onPrimary"], TH["text2"]), len(kids), active_index(kids), labels)
    new = [process(c, len(chips)) for c in kids]
    if name in CLICKABLE or name.startswith("Nav "):
        act = decide(n, nchips)
        if act:
            name = pend(act)
    return (k, name, props, new)


# ---------- layar tambahan ----------
def peta():
    go = lambda icn, title, sub: card(row(badge_icon(icn, TH["primary"], 40), col(T(title, 14, "SemiBold"), T(sub, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"),
                                           ico("chevR", 18, TH["muted"])), pad=14)
    body = [spacer(6),
            hero_card(row(chip("Prototipe v3", "#FFFFFF26", "#FFFFFF", 10), chip("semua interaktif", "#FFFFFF26", "#FFFFFF", 10), gap=8, sizingH="hug"),
                      T("Daily Rank · Tutup Hari", 24, "SemiBold", "#FFFFFF", sizingH="fill"),
                      T("Pilih skenario. Ketuk apa saja: saklar, tab, pilihan, tombol, kartu, kolom isian. Mode gelap ada di Profil.", 12, "Regular", "#FFFFFFCC", sizingH="fill")),
            T("Skenario", 15, "SemiBold"),
            go("user", "1 · Pengguna baru", "Onboarding hambatan sampai Beranda"), go("check", "2 · Hari biasa", "Beranda, Tutup Hari, Cek saldo, Hari tertutup"),
            go("flame", "3 · Kembali setelah 9 hari", "Sambutan dan pemulihan tanpa rasa bersalah"), go("snow", "4 · Mode tenang", "Tanpa streak, XP, dan peringkat"),
            go("send", "5 · Widget dan menu Bagikan", "Tutup Hari dari layar utama dan dari galeri"),
            go("bolt", "6 · Notifikasi otomatis bisa dinonaktifkan", "Sumber otomatis, saklar on/off"), go("bell", "7 · Pengingat dan pemicu", "Jam, gajian, tagihan, widget"),
            go("receipt", "8 · Antrean tinjauan", "Item dari notifikasi dan impor"), go("list", "9 · Jelajah semua layar", "Daftar semua layar prototipe"),
            go("sparkle", "10 · Alasan masuk: kenapa Daily Rank", "Dari masalah, tujuan, rencana 90 hari, sampai komitmen"),
            go("target", "11 · Jalur Kebebasan", "Peta tahap 1 sampai 6 dengan quest dan peti"),
            go("trophy", "12 · Liga dan teman streak", "Liga mingguan opt-in dan teman akuntabilitas"),
            go("book", "13 · Cara kerja gamifikasi", "Lingkaran tangkap, tutup hari, XP, peti, tahap"),
            go("send", "14 · Sebar: kartu bagikan, ajak teman, Cerita Uangku", "Tanpa nominal, hadiah bukan uang"),
            go("globe", "15 · Komunitas kecil, template, tanya jawab", "Grup tertutup tanpa forum terbuka"),
            go("eye", "Ganti tema terang/gelap", "Pindah ke versi " + ("gelap" if not TH["dark"] else "terang")),
            spacer(4, True), T("Semua angka adalah contoh. Ini bukan aplikasi yang berjalan.", 10, "Regular", TH["muted"], textAlign="center", sizingH="fill")]
    return scr("P-00 Peta prototipe", 0, 0, body, pad=(54, 20, 20, 20))


def indeks(names):
    body = [T("Indeks semua layar", 20, "SemiBold"), T("Ketuk nama layar untuk membukanya.", 12, "Regular", TH["text2"], sizingH="fill")]
    for nm in names:
        body.append(card(T(nm, 12, "SemiBold"), pad=12))
    return scr("P-01 Indeks layar", 0, 0, body, pad=(54, 20, 20, 20), gap=8)


def overlays():
    pill = TH["text"] if not TH["dark"] else "#2A2F3A"
    label = T("Tersimpan", 13, "Medium", "#FFFFFF", sizingH="hug")
    toast = F("Toast", [ico("check", 16, "#3DD598", 3), (label[0], "ToastText", label[2], [])], fill=pill, cornerRadius=14, padding=[12, 16, 12, 16], layout="horizontal", gap=10,
              crossAlign="center", sizingH="hug", sizingV="hug", clip=False)
    key = lambda s, w=33: F("Key", [T(s, 15, "Medium")], fill=TH["card"], cornerRadius=8, layout="horizontal", mainAlign="center", crossAlign="center", width=w, height=42,
                           sizingH="fixed", sizingV="fixed", clip=False)
    done = F("KbdDone", [T("Selesai", 14, "SemiBold", TH["onPrimary"])], fill=TH["primary"], cornerRadius=8, layout="horizontal", mainAlign="center", crossAlign="center", width=96, height=42,
             sizingH="fixed", sizingV="fixed", clip=False)
    r = lambda s: row(*[key(c) for c in s], gap=6, mainAlign="center", sizingH="fill")
    space = F("Space", [T("spasi", 13, "Regular", TH["text2"])], fill=TH["card"], cornerRadius=8, layout="horizontal", mainAlign="center", crossAlign="center", height=42,
              sizingH="fill", sizingV="fixed", clip=False)
    kbd = F("Keyboard", [r("qwertyuiop"), r("asdfghjkl"), r("zxcvbnm"), row(key("123", 56), space, done, gap=6)],
            fill=TH["fill"], padding=[10, 8, 24, 8], layout="vertical", gap=10, width=390, height=250, sizingH="fixed", sizingV="fixed", clip=False)
    label2 = T("Dibatalkan", 13, "Medium", "#FFFFFF", sizingH="hug")
    undo = F("UndoBtn", [T("Urungkan", 13, "SemiBold", "#ABA5FF", sizingH="hug")], layout="horizontal", padding=[4, 4, 4, 8], sizingH="hug", sizingV="hug", clip=False)
    toast_undo = F("ToastUndo", [ico("check", 16, "#3DD598", 3), (label2[0], "ToastText2", label2[2], []), undo], fill=pill, cornerRadius=14, padding=[12, 12, 12, 16],
                   layout="horizontal", gap=12, crossAlign="center", sizingH="hug", sizingV="hug", clip=False)
    cancel = F("ConfCancel", [T("Batal", 15, "SemiBold")], fill=TH["fill"], cornerRadius=14, padding=[15, 20, 15, 20], layout="horizontal", mainAlign="center", sizingH="fill", sizingV="hug", clip=False)
    ok = F("ConfOk", [T("Hapus", 15, "SemiBold", "#FFFFFF")], fill=TH["danger"], cornerRadius=14, padding=[15, 20, 15, 20], layout="horizontal", mainAlign="center", sizingH="fill", sizingV="hug", clip=False)
    confirm = F("Confirm", [F("Grab", [], width=40, height=4, fill=TH["border"], cornerRadius=2, sizingH="fixed", sizingV="fixed"),
                            T("Hapus permanen?", 18, "SemiBold"), T("Tindakan ini tidak bisa diurungkan. Data yang dihapus tidak bisa dikembalikan.", 13, "Regular", TH["text2"], textAlign="center", sizingH="fill"),
                            row(cancel, ok, gap=10)],
                fill=TH["surface"], cornerRadius=24, padding=[12, 20, 28, 20], layout="vertical", gap=12, crossAlign="center", width=390, sizingH="fixed", sizingV="hug", clip=False,
                effects=[{"type": "dropShadow", "color": "#00000033", "offset": [0, -6], "radius": 30}])
    return toast, kbd, toast_undo, confirm


# ---------- bangun ----------
PID = [None]


def emit_screen(fc, node, x, y, names):
    if PID[0] is not None:
        fc.run("page.select", id=PID[0])  # tahan terhadap pergantian halaman aktif selama build
    node[2].update(x=x, y=y)
    s = len(lr.cmds)
    lr.emit(node)
    res = fc.batch(lr.cmds[s:])
    top = None
    for c, r in zip(lr.cmds[s:], res):
        p = c["params"]
        if p.get("type") == "frame":
            names[p["name"]] = r["id"]
            top = top if top is not None else r["id"]
        elif p.get("type") == "text" and p.get("text") in ("ToastText", "ToastText2"):
            names[p["text"]] = r["id"]
    return top


def build():
    fc = FC()
    for p in fc.run("page.list"):
        if p["name"] == "Prototype":
            fc.run("page.delete", id=p["id"])
    try:
        fc.run("variable.deleteCollection", collection=COLL)
    except RuntimeError:
        pass
    pid = fc.run("page.add", name="Prototype")["id"]
    PID[0] = pid
    fc.run("page.setBackground", color="#E6E5EF")
    fns = V5.remap([fn for _, group in BLD.FLOWS for fn in group] + list(V4.V3_FIXED)) + list(V4.NEW_SCREENS) + [V5.capaian] + list(V6.SCREENS)
    IDS, NAMES, OV = {}, {}, {}
    zone_y = 0
    V.GROUP_HOOK = lambda builder: [make_radio(lambda k: F("Col", builder(k), layout="vertical", gap=14, sizingH="fill", sizingV="hug", clip=False), 5, 0)]
    for letter, th in (("L", LIGHT), ("D", DARK)):
        set_theme(th)
        S.update(theme=letter, n=0)
        IDS[letter], NAMES[letter] = {}, {}
        built = [fn() for fn in [peta] + fns]
        built.insert(1, indeks([b[1] for b in built]))
        for i, node in enumerate(built):
            orig = node[1]
            S.update(screen=orig, sw=0)
            node = process(node)
            props = dict(node[2])
            props["height"] = 844
            kids = list(node[3])
            kids[0] = (kids[0][0], kids[0][1], {**kids[0][2], "overflow": "vertical"}, kids[0][3])
            node = (node[0], orig + (" · Gelap" if letter == "D" else ""), props, kids)
            r, c = divmod(i, PER_ROW)
            IDS[letter][orig] = emit_screen(fc, node, c * X, zone_y + r * ROWH, NAMES[letter])
            print("ok", letter, orig, flush=True)
        toast, kbd, toast_undo, confirm = overlays()
        OV[letter] = {"toast": emit_screen(fc, toast, -700, zone_y, NAMES[letter]), "kbd": emit_screen(fc, kbd, -700, zone_y + 200, NAMES[letter]),
                      "undo": emit_screen(fc, toast_undo, -700, zone_y + 520, NAMES[letter]), "confirm": emit_screen(fc, confirm, -700, zone_y + 640, NAMES[letter])}
        zone_y += math.ceil(len(built) / PER_ROW) * ROWH + 500
    wire(fc, IDS, NAMES, OV)
    fc.run("page.select", id=pid)
    fc.run("view.zoomFit")
    print(fc.run("file.saveAs", path=OUT))


def other(letter):
    return "D" if letter == "L" else "L"


def resolve(letter, key, IDS):
    if key.startswith("other:"):
        letter, key = other(letter), key[6:]
    prefix = DEST.get(key, key)
    for nm, i in IDS[letter].items():
        if nm.startswith(prefix):
            return i
    raise KeyError(f"{letter}: tujuan '{key}' tidak ditemukan")


def chunked(fc, cmds, n=200):
    for i in range(0, len(cmds), n):
        fc.batch(cmds[i:i + n])


def wire(fc, IDS, NAMES, OV):
    fc.run("variable.createCollection", name=COLL)
    chunked(fc, [{"command": "variable.create", "params": {"collection": COLL, "name": g, "type": "boolean", "value": v}} for g, v in VARS])
    fc.run("variable.create", collection=COLL, name="toast_text", type="string", value="Tersimpan")
    binds = []
    for letter in ("L", "D"):
        for nm, i in NAMES[letter].items():
            if nm.startswith("Var:"):
                binds.append({"command": "variable.bind", "params": {"ids": [i], "field": "visible", "variable": nm[4:]}})
        for tn in ("ToastText", "ToastText2"):
            binds.append({"command": "variable.bind", "params": {"ids": [NAMES[letter][tn]], "field": "characters", "variable": "toast_text"}})
    chunked(fc, binds)
    cmds, miss = [], []

    def add(i, actions, trans=None, dur=400, trig=None, easing=None):
        cmds.append({"command": "proto.interaction.add", "params": {"id": i, "trigger": trig or {"type": "onClick"}, "actions": actions,
                                                                      "transition": trans or {"type": "push", "direction": "left"}, "durationMs": dur,
                                                                      "easing": easing or SPRING_STD}})
    for letter in ("L", "D"):
        toast_open = {"type": "openOverlay", "dest": OV[letter]["toast"], "position": "topCenter", "closeOnOutside": False}
        add(OV[letter]["toast"], [{"type": "closeOverlay"}], {"type": "moveOut", "direction": "top"}, 300, {"type": "afterDelay", "ms": 1700})
        add(OV[letter]["undo"], [{"type": "closeOverlay"}], {"type": "moveOut", "direction": "top"}, 300, {"type": "afterDelay", "ms": 4000})
        add(NAMES[letter]["UndoBtn"], [{"type": "closeOverlay"}, {"type": "setVariable", "variable": "toast_text", "value": "Dikembalikan"}, toast_open], {"type": "dissolve"}, 150)
        add(NAMES[letter]["KbdDone"], [{"type": "closeOverlay"}], {"type": "moveOut", "direction": "bottom"}, 300, easing=SPRING_SHEET)
        add(NAMES[letter]["ConfCancel"], [{"type": "closeOverlay"}], {"type": "moveOut", "direction": "bottom"}, 300, easing=SPRING_SHEET)
        add(NAMES[letter]["ConfOk"], [{"type": "closeOverlay"}, toast_open], {"type": "dissolve"}, 150)
    for p in PEND:
        L = p["theme"]
        node = NAMES[L].get(p["name"])
        if node is None:
            miss.append(p["name"])
            continue
        act = p["act"]
        if act == "back":
            add(node, [{"type": "back"}])
        elif act == "kbd":
            add(node, [{"type": "openOverlay", "dest": OV[L]["kbd"], "position": "bottomCenter", "closeOnOutside": True, "background": "#00000055"}], {"type": "moveIn", "direction": "bottom"}, 350,
                easing=SPRING_SHEET)
        elif act.startswith("toast:") or act.startswith("undo:"):
            kind = "undo" if act.startswith("undo:") else "toast"
            add(node, [{"type": "setVariable", "variable": "toast_text", "value": act.split(":", 1)[1]},
                       {"type": "openOverlay", "dest": OV[L][kind], "position": "topCenter", "closeOnOutside": False}], {"type": "moveIn", "direction": "top"}, 350)
        elif act.startswith("confirm:"):
            add(node, [{"type": "setVariable", "variable": "toast_text", "value": act[8:]},
                       {"type": "openOverlay", "dest": OV[L]["confirm"], "position": "bottomCenter", "closeOnOutside": True, "background": "#00000066"}], {"type": "moveIn", "direction": "bottom"}, 350,
                easing=SPRING_SHEET)
        else:
            d = IDS[L][act[5:]] if act.startswith("name:") else resolve(L, act, IDS)
            nav = act in NAVMAP.values() or act.startswith("other:")
            add(node, [{"type": "navigate", "dest": d}], {"type": "dissolve"} if nav else None, 220 if nav else 400, easing="easeOut" if nav else None)
    for L, g in TOGGLES:
        for suf in ("", "n"):
            add(NAMES[L][f"Var:{g}{suf}"], [{"type": "setVariable", "variable": g, "expression": f"not {g}"}, {"type": "setVariable", "variable": g + "n", "expression": f"not {g}n"}],
                {"type": "instant"}, 0)
    for r in RADIOS:
        L, g, n = r["theme"], r["g"], r["n"]
        for k in range(n):
            for i in range(n):
                node = NAMES[L].get(f"It{g}_{k}_{i}")
                if node is None:
                    continue
                dest = r["nav"].get(i)
                if dest:
                    add(node, [{"type": "navigate", "dest": resolve(L, dest, IDS)}])
                else:
                    add(node, [{"type": "setVariable", "variable": f"s{g}_{j}", "value": j == i} for j in range(n)], {"type": "instant"}, 0)
    chunked(fc, cmds)
    flows = [("Peta prototipe", "P-00"), ("Alasan masuk", "R-01"), ("Jalur Kebebasan", "Q-02"), ("Liga", "Q-03"), ("Pengguna baru", "R-01"), ("Hari biasa", "V3-03"), ("Kembali setelah 9 hari", "V3-08"), ("Mode tenang", "V3-04"),
             ("Widget dan Bagikan", "V3-12"), ("Notifikasi on/off", "H-01"), ("Antrean tinjauan", "S-18")]
    for L in ("L", "D"):
        for nm, key in flows:
            fc.run("proto.flow.add", start=resolve(L, key, IDS), name=nm + (" (gelap)" if L == "D" else ""))
    print("interaksi:", len(cmds), "variabel:", len(VARS) + 1, "tanpa node:", miss[:5])


if __name__ == "__main__":
    build()
