"""Daily Rank v6: fitur sebar dari mulut ke mulut (tanpa nominal, opt-in, tanpa forum terbuka).

W-01 Bagikan kartu pencapaian · W-02 Ajak teman (hadiah dua arah, kosmetik) · W-03 Cerita Uangku (4 kartu cerita) ·
W-04 Komunitas (grup kecil tertutup) · W-05 Detail grup · W-06 Template · W-07 Tanya jawab terkurasi.
Prinsip: yang dibagikan adalah pencapaian kebiasaan, bukan angka uang; hadiah bukan uang; tidak ada impor kontak; semua opt-in.
Semua angka dan nama adalah contoh.
"""
import sys
sys.path.insert(0, "C:/Users/novap/figcraft-scripts")
from lr import (TH, F, T, ico, row, col, spacer, divider, circle, badge_icon, card, chip, tone, btn, toggle, progress, avatar, appbar, scr, hero_card,
                HERO, subnav, page_header)
import lr_v4 as V4

KOMUNITAS = ["Grup", "Template", "Tanya jawab"]
WHITE = "#FFFFFF"


def grad(node, c1, c2):
    """Ganti latar solid sebuah frame dengan gradien vertikal."""
    k, nm, props, kids = node
    props = {key: v for key, v in props.items() if key != "fill"}
    props["fills"] = [{"type": "gradient", "kind": "linear", "stops": [{"position": 0.0, "color": c1}, {"position": 1.0, "color": c2}], "from": [0.5, 0.0], "to": [0.5, 1.0]}]
    return (k, nm, props, kids)


def story_bars(n, on):
    return row(*[F("Bar", [], height=4, fill=WHITE if i < on else "#FFFFFF4D", cornerRadius=2, sizingH="fill", sizingV="fixed") for i in range(n)], gap=4)


def wbtn(label, outline=False, icon=None):
    kids = ([ico(icon, 18, HERO if not outline else WHITE, 2)] if icon else []) + [T(label, 15, "SemiBold", WHITE if outline else HERO)]
    st = dict(fill="none", stroke="#FFFFFF99") if outline else dict(fill=WHITE)
    return F("Button", kids, cornerRadius=14, padding=[15, 20, 15, 20], layout="horizontal", gap=8, mainAlign="center", crossAlign="center", sizingH="fill", sizingV="hug", clip=False, **st)


def share_card(w=250, h=400):
    """Kartu pencapaian yang dibagikan. Hanya kebiasaan: tidak ada nominal, saldo, atau nama rekening."""
    c = F("Share Card", [row(T("Daily Rank", 12, "SemiBold", WHITE, sizingH="fill"), chip("Tanpa nominal", "#FFFFFF33", WHITE, 9)),
                         spacer(8),
                         col(circle(88, "#FFFFFF26", [ico("flame", 52, "#FFB347", 2.2)]), gap=0, crossAlign="center", sizingH="fill"),
                         T("42", 76, "SemiBold", WHITE, textAlign="center", sizingH="fill"),
                         T("hari tertutup", 18, "Medium", "#FFFFFFE6", textAlign="center", sizingH="fill"),
                         spacer(4, True),
                         col(T("Rahmat", 15, "SemiBold", WHITE), T("Level 7 · Terjaga · streak 6 minggu", 11, "Regular", "#FFFFFFCC"), gap=1, sizingH="fill"),
                         T("Tutup hari dalam 10 detik.", 11, "Medium", "#FFFFFFB3")],
          padding=22, layout="vertical", gap=6, width=w, height=h, cornerRadius=26, sizingH="fixed", sizingV="fixed", clip=True,
          effects=[{"type": "dropShadow", "color": "#3629B755", "offset": [0, 14], "radius": 30}])
    return grad(c, "#3629B7", "#8A80FF")


# ---------- W-01 Bagikan kartu ----------
def bagikan():
    def target(icn, color, label):
        return card(badge_icon(icn, color, 40, 12, 20), T(label, 10, "SemiBold", textAlign="center", sizingH="fill"), pad=8, gap=6, crossAlign="center", sizingH="fill")
    body = [appbar("Bagikan"),
            col(share_card(), gap=0, crossAlign="center", sizingH="fill"),
            row(chip("Streak", TH["primary"], TH["onPrimary"], 12), chip("Level", TH["fill"], TH["text2"], 12), chip("Tahap", TH["fill"], TH["text2"], 12), chip("Cerita", TH["fill"], TH["text2"], 12), gap=8, mainAlign="center"),
            card(row(col(T("Sembunyikan nominal", 13, "SemiBold"), T("Selalu aktif. Kartu tidak pernah memuat angka uang.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(True)),
                 divider(), row(col(T("Tampilkan namaku", 13, "SemiBold"), T("Matikan untuk tampil sebagai anonim.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(True)), pad=14, gap=12),
            row(target("send", TH["green"], "WhatsApp"), target("camera", "#EC4899", "Instagram"), target("link", TH["primary"], "Tautan"), target("download", TH["gold"], "Simpan"), gap=8),
            V4.note("Kartu hanya berisi pencapaian kebiasaan. Tidak ada saldo, nominal, atau nama rekening.")]
    return scr("W-01 Bagikan kartu", 0, 0, body, "Progres", h=1200)


# ---------- W-02 Ajak teman ----------
def ajak():
    reward = lambda icn, color, who, what: card(badge_icon(icn, color, 44, 14, 22), T(who, 11, "SemiBold", TH["text2"]), T(what, 13, "SemiBold", sizingH="fill"), pad=12, gap=6, sizingH="fill")
    body = [appbar("Ajak teman"),
            hero_card(T("Kalian sama-sama dapat", 24, "SemiBold", "#FFFFFF", sizingH="fill"),
                      T("Ajak satu teman. Setelah dia menutup hari pertamanya, kalian berdua dapat hadiah. Bukan uang.", 12, "Regular", "#FFFFFFCC", sizingH="fill")),
            row(reward("snow", TH["primary"], "Untukmu", "+1 Pembeku streak"), reward("chest", TH["gold"], "Untuk temanmu", "Peti Pemula + Bingkai Fajar"), gap=12, crossAlign="min"),
            card(T("Kode undanganmu", 12, "Medium", TH["text2"]),
                 row(T("RAHMAT-7K2", 24, "SemiBold", TH["primary"], sizingH="fill"), chip("Salin kode", TH["primarySoft"], TH["primary"], 12)), gap=8, pad=14),
            card(T("Pesan yang dikirim", 12, "SemiBold", TH["text2"]),
                 F("Bubble", [T("Aku lagi pakai Daily Rank buat nutup hari 10 detik tiap malam, nggak perlu ngetik pengeluaran. Coba bareng? Kodeku RAHMAT-7K2", 12, "Regular", sizingH="fill")],
                   fill=TH["primarySoft"], cornerRadius=14, padding=12, layout="vertical", sizingH="fill", sizingV="hug", clip=False),
                 gap=8, pad=14),
            btn("Bagikan undangan", icon="send"),
            card(row(T("Undanganmu", 13, "SemiBold", sizingH="fill"), chip("Lencana Pengajak 1 / 3", tone(TH["gold"]), TH["gold"], 10)),
                 row(col(T("3", 20, "SemiBold"), T("diundang", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"), col(T("2", 20, "SemiBold"), T("bergabung", 10, "Regular", TH["text2"]), gap=0, sizingH="fill"),
                     col(T("1", 20, "SemiBold", TH["green"]), T("hari pertama", 10, "Regular", TH["text2"]), gap=0, sizingH="fill")), progress(1 / 3, TH["gold"]), gap=12, pad=14),
            V4.note("Hadiah hanya kosmetik dan pembeku streak, tidak pernah uang atau poin yang bisa ditukar. Kami tidak mengambil kontakmu; kamu yang memilih siapa yang diajak.")]
    return scr("W-02 Ajak teman", 0, 0, body, "Progres", h=1500)


# ---------- W-03 Cerita Uangku ----------
def _story(name, n, content, bottom):
    body = [story_bars(4, n), row(T("Cerita Uangku · November", 12, "SemiBold", "#FFFFFFCC", sizingH="fill"), circle(36, "#FFFFFF26", [ico("close", 16, WHITE, 2.4)])), *content, spacer(4, True), *bottom]
    node = scr(name, 0, 0, body, pad=(56, 20, 24, 20), gap=14, bg="#3629B7", sc=WHITE, hero=True)
    return grad(node, "#3629B7", "#6C63FF" if n < 4 else "#8A80FF")


def cerita1():
    c = [spacer(30), col(circle(120, "#FFFFFF26", [ico("flame", 72, "#FFB347", 2.2)]), gap=0, crossAlign="center", sizingH="fill"),
         T("Cerita Uangku", 16, "Medium", "#FFFFFFCC", textAlign="center", sizingH="fill"), T("November", 48, "SemiBold", WHITE, textAlign="center", sizingH="fill"),
         T("Rahmat · Level 7 · Terjaga", 13, "Regular", "#FFFFFFCC", textAlign="center", sizingH="fill"),
         col(chip("Tanpa nominal", "#FFFFFF33", WHITE, 11), gap=0, crossAlign="center", sizingH="fill")]
    return _story("W-03 Cerita 1 · Sampul", 1, c, [wbtn("Mulai"), T("Ketuk untuk lanjut", 11, "Regular", "#FFFFFF99", textAlign="center", sizingH="fill")])


def cerita2():
    inner = col(T("24", 52, "SemiBold", WHITE, sizingH="hug"), T("dari 30 hari", 12, "Regular", "#FFFFFFCC", sizingH="hug"), gap=0, crossAlign="center", mainAlign="center", sizingH="fixed", sizingV="fixed", width=170, height=170)
    c = [spacer(10), T("Kamu menutup", 18, "Medium", "#FFFFFFCC", textAlign="center", sizingH="fill"),
         col(V4.ring(190, .8, "#FFB347", "#FFFFFF33", 10, inner), gap=0, crossAlign="center", sizingH="fill"),
         T("hari bulan ini", 18, "Medium", "#FFFFFFCC", textAlign="center", sizingH="fill"),
         row(chip("Streak terbaik 12 hari", "#FFFFFF33", WHITE, 11), chip("+6 dari Oktober", "#FFFFFF33", "#3DD598", 11), gap=8, mainAlign="center")]
    return _story("W-03 Cerita 2 · Hari tertutup", 2, c, [wbtn("Lanjut")])


def cerita3():
    days = [("S", .55), ("S", 1.0), ("R", .7), ("K", .6), ("J", .5), ("S", .3), ("M", .4)]
    bars = row(*[col(F("B", [], width=26, height=int(110 * p), fill="#FFB347" if i == 1 else "#FFFFFF59", cornerRadius=8, sizingH="fixed", sizingV="fixed"), T(lab, 11, "Medium", "#FFFFFFCC"),
                     gap=6, crossAlign="center", mainAlign="max", sizingH="fill") for i, (lab, p) in enumerate(days)], gap=6, crossAlign="max", sizingH="fill")
    c = [spacer(10), T("Kebiasaan terbaikmu", 16, "Medium", "#FFFFFFCC", sizingH="fill"), T("Kamu paling konsisten di hari Selasa", 30, "SemiBold", WHITE, sizingH="fill"), bars,
         F("Pill", [ico("clock", 16, WHITE, 2), T("Rata-rata menutup hari jam 20:41", 13, "Medium", WHITE, sizingH="hug")], fill="#FFFFFF26", cornerRadius=14, padding=[12, 16, 12, 16], layout="horizontal", gap=10,
          crossAlign="center", sizingH="fill", sizingV="hug", clip=False)]
    return _story("W-03 Cerita 3 · Kebiasaan", 3, c, [wbtn("Lanjut")])


def cerita4():
    def prog(icn, t, a, b):
        return F("Row", [circle(40, "#FFFFFF26", [ico(icn, 20, WHITE, 2)]), col(T(t, 12, "Medium", "#FFFFFFCC"), T(f"{a}  →  {b}", 18, "SemiBold", WHITE), gap=0, sizingH="fill")],
                 layout="horizontal", gap=12, crossAlign="center", sizingH="fill", sizingV="hug", clip=False)
    c = [spacer(10), T("Kemajuanmu", 16, "Medium", "#FFFFFFCC", sizingH="fill"), T("Satu hari kecil tiap hari, kelihatan hasilnya.", 28, "SemiBold", WHITE, sizingH="fill"),
         F("Card", [prog("lightning", "Level", "6", "7"), prog("shield", "Tahap Kebebasan", "2 · Stabil", "3 · Aman"), prog("piggy", "Dana darurat", "0,5 bulan", "0,8 bulan")],
           fill="#FFFFFF1F", cornerRadius=20, padding=16, layout="vertical", gap=16, sizingH="fill", sizingV="hug", clip=False),
         T("Angka uang tidak ditampilkan di kartu yang dibagikan.", 11, "Regular", "#FFFFFFB3", sizingH="fill")]
    return _story("W-03 Cerita 4 · Kemajuan", 4, c, [wbtn("Bagikan Cerita", icon="send"), wbtn("Selesai", outline=True)])


# ---------- W-04..W-07 Komunitas ----------
def komunitas_head(idx, sub):
    return [page_header("Komunitas", sub, circle(44, TH["card"], [ico("plus", 18)], stroke=TH["border"])), subnav("komunitas", KOMUNITAS, idx)]


def komunitas():
    def grup(title, meta, members, chip_txt):
        return card(row(badge_icon("user", TH["primary"], 44, 14, 22), col(T(title, 14, "SemiBold"), T(meta, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), ico("chevR", 16, TH["muted"])),
                    row(*[avatar(i, c, 28, 11) for i, c in members], chip(chip_txt, tone(TH["green"]), TH["green"], 10), gap=6), pad=14, gap=10)
    body = komunitas_head(0, "Grup kecil tertutup untuk saling menjaga konsisten") + [
        grup("Tim Finance Kantor", "8 anggota · 6 sudah tutup hari ini", [("N", "#EC4899"), ("D", "#3B82F6"), ("S", "#F59E0B"), ("R", TH["primary"])], "Tantangan 4 / 5"),
        grup("Kos Merpati", "5 anggota · 3 sudah tutup hari ini", [("A", "#14B8A6"), ("B", "#8B5CF6"), ("R", TH["primary"])], "Tantangan 2 / 5"),
        btn("Buat grup", icon="plus"), btn("Gabung dengan kode", "outline", icon="link"),
        card(T("Aturan semua grup", 13, "SemiBold"),
             T("Hanya status hari tertutup yang terlihat. Tidak ada nominal, tidak ada ajakan investasi, tidak ada tautan keluar. Anggota bisa melaporkan dan keluar kapan saja.", 12, "Regular", TH["text2"], sizingH="fill"),
             fill=TH["primarySoft"], stroke=TH["primarySoft"], gap=6, pad=14)]
    return scr("W-04 Komunitas", 0, 0, body, "Progres", h=1000)


def grup_detail():
    def member(i, c, name, done, me=False):
        return row(avatar(i, c, 36, 14), T(name + (" (kamu)" if me else ""), 13, "SemiBold" if me else "Medium", sizingH="fill"),
                   chip("Sudah tutup" if done else "Belum tutup", tone(TH["green"] if done else TH["warning"]), TH["green"] if done else TH["warning"], 10), gap=10)
    inner = col(T("4/5", 26, "SemiBold", sizingH="hug"), gap=0, crossAlign="center", mainAlign="center", sizingH="fixed", sizingV="fixed", width=90, height=90)
    body = [appbar("Tim Finance Kantor"),
            card(row(V4.ring(110, .8, TH["gold"], TH["border"], 8, inner), col(T("Tantangan minggu ini", 11, "SemiBold", TH["primary"]), T("Tutup hari bersama 5 hari berturut-turut", 14, "SemiBold", sizingH="fill"), V4.xp_chip("+100 XP"), gap=6, sizingH="fill"),
                     gap=16, crossAlign="center"), pad=16),
            card(T("Hari ini · 6 dari 8 sudah tutup", 13, "SemiBold"), member("N", "#EC4899", "Nadia", True), member("D", "#3B82F6", "Dimas", True), member("S", "#F59E0B", "Siti", True),
                 member("R", TH["primary"], "Rahmat", False, True), member("B", "#8B5CF6", "Budi", False), gap=12, pad=14),
            btn("Colek yang belum tutup", icon="bell"), btn("Undang anggota", "tonal", icon="user"),
            card(T("Aturan grup", 13, "SemiBold"), T("1. Hanya status hari tertutup yang terlihat. 2. Tanpa nominal dan ajakan investasi. 3. Hormati sesama; laporkan jika ada yang melanggar.", 12, "Regular", TH["text2"], sizingH="fill"), gap=6, pad=14),
            row(T("Laporkan grup", 12, "SemiBold", TH["text2"], sizingH="fill"), T("Keluar dari grup", 12, "SemiBold", TH["danger"]))]
    return scr("W-05 Detail grup", 0, 0, body, "Progres", h=1150)


def template():
    def tpl(icn, color, title, desc, meta):
        return card(row(badge_icon(icn, color, 44, 14, 22), col(T(title, 14, "SemiBold"), T(desc, 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill")),
                    row(chip(meta, TH["fill"], TH["text2"], 10), chip("Pakai", TH["primary"], TH["onPrimary"], 12), mainAlign="spaceBetween"), pad=14, gap=10)
    body = komunitas_head(1, "Rencana siap pakai, tanpa nominal pribadi siapa pun") + [
        tpl("target", TH["primary"], "Rencana 90 hari", "Tutup hari tiap hari, Tahap 1 dalam 3 minggu.", "Oleh Daily Rank"),
        tpl("chart", TH["green"], "Anggaran 50/30/20", "Kebutuhan, keinginan, tabungan. Angka mengikuti penghasilanmu.", "Oleh Daily Rank"),
        tpl("shield", TH["gold"], "Dana darurat 3 bulan", "Setor rutin saat gajian sampai 3 bulan pengeluaran esensial.", "Oleh Daily Rank"),
        tpl("card", "#EF4444", "Bebas utang bertahap", "Urutan melunasi dan jadwal bulanan. Edukasi, bukan saran keuangan.", "Oleh Daily Rank"),
        card(row(col(T("Bagikan rencanamu sebagai template", 13, "SemiBold"), T("Opt-in. Semua nominal dan nama dihapus otomatis.", 11, "Regular", TH["text2"], sizingH="fill"), gap=1, sizingH="fill"), toggle(False)), pad=14)]
    return scr("W-06 Template", 0, 0, body, "Progres", h=1100)


def tanya():
    def qa(q, a):
        return card(row(T(q, 13, "SemiBold", sizingH="fill"), ico("chevR", 16, TH["muted"])), T(a, 11, "Regular", TH["text2"], sizingH="fill"), pad=14, gap=6)
    body = komunitas_head(2, "Jawaban singkat yang dikurasi tim, bukan forum terbuka") + [
        F("Input", [ico("search", 18, TH["muted"]), T("Cari pertanyaan", 14, "Regular", TH["muted"], sizingH="fill")], fill=TH["fill"], cornerRadius=12, padding=[13, 14, 13, 14], layout="horizontal", gap=10,
          crossAlign="center", sizingH="fill", sizingV="hug", clip=False),
        row(chip("Semua", TH["primary"], TH["onPrimary"], 12), chip("Dana darurat", TH["fill"], TH["text2"], 12), chip("Utang", TH["fill"], TH["text2"], 12), chip("Privasi", TH["fill"], TH["text2"], 12), gap=8),
        qa("Berapa dana darurat yang cukup?", "Umumnya 3 sampai 6 bulan pengeluaran esensial. Ini edukasi umum; sesuaikan kondisimu."),
        qa("Apa beda Tercatat dan Perkiraan?", "Tercatat berasal dari catatan nyata. Perkiraan dihitung dari asumsi dan selalu berlabel."),
        qa("Apakah teks notifikasi saya disimpan?", "Tidak. Hanya jumlah, tanggal, dan jenis yang dinormalisasi; teks asli dibuang."),
        qa("Streak putus, apa yang terjadi?", "Total hari tertutup tidak berkurang. Pembeku streak dan pemulihan membantumu kembali."),
        card(row(ico("info", 18, TH["primary"]), col(T("Kenapa belum ada forum terbuka?", 13, "SemiBold"),
                                                       T("Forum terbuka rawan ajakan investasi bodong dan membuka data pribadi. Untuk sekarang: grup tertutup dan jawaban terkurasi.", 11, "Regular", TH["text2"], sizingH="fill"), gap=2, sizingH="fill"), crossAlign="min"),
             fill=TH["primarySoft"], stroke=TH["primarySoft"], pad=14),
        btn("Tanya kami", "outline", icon="send"),
        V4.note("Jawaban bersifat edukasi umum dan bukan nasihat investasi atau keuangan personal.")]
    return scr("W-07 Tanya jawab", 0, 0, body, "Progres", h=1150)


SCREENS = [bagikan, ajak, cerita1, cerita2, cerita3, cerita4, komunitas, grup_detail, template, tanya]
