# Panduan Bermain MatchDay Mind 2D

---

## Daftar Isi

- [Pengantar](#pengantar)
- [Bab 1: Memulai Karier & Mengenal Antarmuka Utama](#bab-1-memulai-karier--mengenal-antarmuka-utama)
- [Bab 2: Manajemen Skuad & Profil Pemain](#bab-2-manajemen-skuad--profil-pemain)
- [Bab 3: Meracik Taktik & Formasi](#bab-3-meracik-taktik--formasi)
- [Bab 4: Hari Pertandingan (Live Matchday 2D)](#bab-4-hari-pertandingan-live-matchday-2d)
- [Bab 5: Bursa Transfer & Scouting](#bab-5-bursa-transfer--scouting)
- [Bab 6: Latihan, Keuangan & Kepercayaan Direksi](#bab-6-latihan-keuangan--kepercayaan-direksi)
- [Bab 7: Menggunakan Database & Asset Editor](#bab-7-menggunakan-database--asset-editor)
- [Lampiran](#lampiran)
  - [Lampiran A: Daftar Pintasan Keyboard & Interaksi Cepat](#lampiran-a-daftar-pintasan-keyboard--interaksi-cepat)
  - [Lampiran B: Glosarium Istilah & Singkatan](#lampiran-b-glosarium-istilah--singkatan)
  - [Lampiran C: Spesifikasi Aset Gambar & Struktur Direktori](#lampiran-c-spesifikasi-aset-gambar--struktur-direktori)
  - [Lampiran D: Panduan Pemecahan Masalah (Troubleshooting)](#lampiran-d-panduan-pemecahan-masalah-troubleshooting)

---

## Pengantar

**MatchDay Mind 2D** adalah gim simulasi manajemen klub sepak bola berbasis 2D di mana Anda berperan penuh sebagai manajer klub—mengendalikan taktik di lapangan, membangun skuad, menegosiasikan transfer, mengelola keuangan, serta menjaga kepercayaan jajaran direksi (*Board*) dari musim ke musim.

Berbeda dari gim sepak bola aksi yang mengandalkan kendali langsung atas satu pemain, kemenangan di **MatchDay Mind 2D** ditentukan oleh ketajaman analisis dan keputusan manajerial Anda. Setiap pilihan—mulai dari menentukan formasi, mengatur intensitas latihan, memantau kebugaran pemain, hingga mengganti taktik dari pinggir lapangan saat laga berjalan—akan langsung memengaruhi hasil pertandingan dan nasib karier Anda.

### Apa yang Bisa Anda Lakukan di MatchDay Mind 2D?

* **Mengelola Karier Penuh Lintas Musim:** Mulai karier dari berbagai liga dan klub, ikuti kalender kompetisi harian hingga pergantian musim (*Season Rollover*), dan catat sejarah prestasi klub Anda.
* **Meracik Taktik & Skuad:** Susun *Starting XI* dan bangku cadangan (*bench*), atur formasi, mentalitas, *pressing*, serta tempo permainan, lalu pantau kondisi fisik, *sharpness*, dan moral setiap pemain.
* **Simulasi Pertandingan 2D Interaktif:** Saksikan jalannya laga secara langsung di lapangan 2D dengan kecepatan 1x, 2x, hingga 4x, ubah taktik dari pinggir lapangan (*touchline*), lakukan hingga 5 pergantian pemain, atau gunakan *Instant Result* jika ingin hasil cepat.
* **Scouting (*Fog-of-War*) & Bursa Transfer:** Nilai pemain luar tidak langsung terbuka sepenuhnya sebelum dipantau (*scout*). Anda dapat mengajukan tawaran transfer, merekrut pemain *Free Agent*, dan memantau kesesuaian anggaran secara langsung.
* **Keuangan, Fasilitas & Direksi:** Seimbangkan kas klub, anggaran transfer, dan batas gaji mingguan, tingkatkan fasilitas klub, serta penuhi target klasemen agar terhindar dari ultimatum pemecatan.
* **Editor Database & Aset Visual:** Ubah profil klub dan pemain, serta unggah logo klub dan foto pemain kustom secara langsung dari dalam aplikasi.

### Alur Permainan Utama

Secara umum, ritme permainan **MatchDay Mind 2D** berputar pada siklus sederhana:
**Persiapan** (cek *Inbox*, atur skuad, latihan, dan taktik) → **Majukan Kalender** (tombol *Continue* atau tombol `Space`) → **Hari Pertandingan** (kelola laga 2D hingga *Full Time*) → **Evaluasi** (tinjau klasemen, laporan keuangan, dan kepercayaan *Board*).

---

## Bab 1: Memulai Karier & Mengenal Antarmuka Utama

Saat pertama kali membuka **MatchDay Mind 2D**, aplikasi otomatis menampilkan jendela **Career Setup** yang memuat data liga dan klub dari database master. Dari jendela ini, Anda dapat memulai karier manajerial baru atau melanjutkan karier yang sudah tersimpan.

### 1.1 Membuat Karier Baru (*New Career*)

Pastikan tab **New Career** aktif di pojok kanan atas, lalu ikuti langkah berikut:

1. **Isi Nama Manajer (*Manager Name*):** Masukkan nama Anda (minimal 2 karakter).
2. **Atur Nama Slot Simpanan (*Save Slot Name*):** Kolom ini terisi otomatis berdasarkan nama manajer dan kode klub pilihan Anda, tetapi bisa diubah secara manual. Jika nama file `.db` sudah ada, gim akan meminta konfirmasi sebelum menimpanya.
3. **Pilih Liga Awal (*Starting League*):** Pilih liga yang diinginkan dari daftar dropdown (menampilkan nama liga beserta *Tier*-nya).
4. **Pilih Klub:** Klik salah satu klub pada daftar kiri. Daftar diurutkan berdasarkan reputasi klub dan menampilkan logo, nama klub, reputasi (`REP`), anggaran transfer (`BUDGET`), serta target direksi (`TARGET`).
5. **Tinjau *Club Dossier*:** Panel kanan menampilkan detail lengkap klub yang dipilih—termasuk logo klub, reputasi (skala 0–99), nama dan kapasitas stadion, target klasemen, saldo kas, anggaran transfer, anggaran gaji mingguan, jumlah pemain, dan rata-rata OVR skuad.
6. **Opsional — Edit Data Sebelum Mulai:** Klik tombol **Data & Assets** di bagian bawah jika Anda ingin mengubah data klub/pemain atau mengunggah logo dan foto terlebih dahulu sebelum karier dimulai.
7. **Mulai Karier:** Klik **Start Career** (atau klik ganda pada baris klub / tekan `Enter`) untuk langsung masuk ke layar utama.

### 1.2 Memuat & Mengelola File Simpanan (*Load Career*)

Untuk melanjutkan permainan sebelumnya, klik tab **Load Career** di pojok kanan atas jendela *Career Setup*:

* Aplikasi memindai file `.db` dan `.sqlite` di folder `asset\data\saves\` dan mengurutkannya dari yang paling terakhir dimodifikasi.
* Daftar menampilkan nama karier, ukuran file (KB/MB), serta tanggal dan jam terakhir disimpan.
* Klik **Load Career** (atau klik ganda pada baris simpanan) untuk membuka karier tersebut.
* Gunakan **Refresh** untuk memindai ulang folder simpanan, atau **Delete Save** untuk menghapus file simpanan secara permanen (disertai dialog konfirmasi).

### 1.3 Mengenal Antarmuka Utama

Setelah karier dimuat, layar utama **MatchDay Mind 2D** terbagi menjadi tiga area kerja: **Bilah Atas (*Top Bar*)**, **Menu Samping (*Sidebar*)**, dan **Area Konten** di tengah.

#### Bilah Atas (*Top Bar / HUD*)
Bilah atas selalu tampil di semua layar agar Anda bisa memantau status klub setiap saat:

* **Identitas Klub & Manajer (Kiri):** Menampilkan logo klub, nama klub beserta peringkat klasemen dan nama liga saat ini, nama manajer, serta persentase dan status kepercayaan direksi (*Board*).
* **Saldo Kas (*Cash Badge*):** Menampilkan kas klub saat ini dengan warna indikator status keuangan.
* **Tanggal & Bursa Transfer:** Menampilkan tanggal berjalan dalam gim dan status bursa transfer (*Open* berwarna hijau atau *Closed* berwarna abu-abu).
* **Tombol Aksi Utama (`Continue ->`):** Memajukan kalender hingga kejadian penting berikutnya (jadwal pertandingan, pesan *Inbox* yang butuh tindakan, atau pergantian musim). Saat tiba di hari pertandingan, teks tombol berubah menjadi **`Play Matchday ->`**. Anda juga bisa menekan tombol **`Space`** di keyboard (tidak aktif saat sedang mengetik di kotak pencarian).

#### Menu Samping (*Sidebar*)
Di bagian atas *sidebar* tertera judul aplikasi dan musim yang sedang berjalan (misalnya *Season 2026/27*), diikuti 9 menu navigasi utama:

| Menu | Fungsi Utama |
| :--- | :--- |
| **Dashboard** | Ringkasan jadwal laga berikutnya, performa klub, klasemen mini, dan status keuangan. |
| **Inbox** | Pusat pesan dari direksi, staf, laporan laga, dan tawaran transfer (dilengkapi lencana angka pesan belum dibaca). |
| **Squad** | Daftar lengkap pemain klub dengan filter (*Senior/Academy*, posisi), pencarian, dan pengurutan kolom. |
| **Tactics** | Pengaturan formasi, *Starting XI*, bangku cadangan, serta gaya bermain tim. |
| **League Table** | Klasemen penuh seluruh liga lengkap dengan statistik gol dan tren 5 laga terakhir (*Form*). |
| **Training** | Jadwal fokus latihan, intensitas, serta peningkatan fasilitas klub. |
| **Transfers** | Bursa pemain, *shortlist*, *scouting*, serta pengelolaan tawaran masuk dan keluar. |
| **Finance & Board** | Rincian keuangan, alokasi anggaran transfer/gaji, dan permintaan ke direksi. |
| **History** | Arsip klasemen musim-musim sebelumnya dan daftar juara (*Hall of Champions*). |

Di bagian bawah *sidebar*, tersedia tiga tombol utilitas cepat:

* **Data & Assets (`Ctrl+E`):** Membuka editor CRUD klub/pemain serta unggah logo dan foto.
* **Save Career (`Ctrl+S`):** Menyimpan progres karier saat ini ke file database.
* **New / Load Career:** Membuka kembali jendela *Career Setup* untuk membuat atau memuat karier lain.

### 1.4 Memahami Layar Dashboard

**Dashboard** adalah halaman awal setiap kali Anda masuk ke karier, terdiri dari empat kartu informasi:

* **Next Fixture:** Menampilkan logo dan nama lawan berikutnya, nomor pekan (*MD*), status kandang/tandang (*HOME/AWAY*) beserta stadion, tanggal laga, dan hitung mundur hari. Klik **Advance to Match** (atau **Go To Matchday ->**) untuk langsung melaju ke pertandingan.
* **Club Pulse & Board Status:** Menampilkan peringkat liga saat ini, target direksi, 5 lencana hasil laga terakhir (*Recent Form*), serta bilah persentase kepercayaan direksi (*Board Confidence*).
* **League Standings (Mini):** Klasemen ringkas liga Anda lengkap dengan logo klub, jumlah laga (`P`), selisih gol (`GD`), dan poin (`PTS`). Baris klub Anda diberi sorotan warna khusus, dan tepi kiri menunjukkan zona klasemen.
* **Club Overview & Quick Actions:** Menampilkan ringkasan kas, anggaran transfer, perbandingan gaji mingguan terhadap batas anggaran, jumlah pesan *Inbox* belum dibaca, serta tombol pintas **Open Inbox** dan **Manage Tactics**.

### 1.5 Menyimpan Progres & Keluar dari Gim

* Tekan **`Ctrl+S`** atau klik **Save Career** kapan saja (di luar sesi pertandingan) untuk menyimpan progres secara manual.
* Jika Anda menutup aplikasi saat masih ada perubahan yang belum disimpan, gim akan memunculkan dialog **Unsaved Progress** untuk menawarkan opsi **Save & Exit**.
* Selama pertandingan langsung (*Live Matchday*) berlangsung, seluruh menu *sidebar* dan tombol simpan akan terkunci sementara hingga laga selesai.

---

## Bab 2: Manajemen Skuad & Profil Pemain

Menu **Squad** adalah pusat kendali untuk memantau seluruh pemain yang berada di bawah kontrak klub Anda—baik tim utama (*Senior*) maupun pemain muda (*Academy*). Menjaga keseimbangan komposisi skuad (ukuran ideal berada di kisaran 18 hingga 32 pemain) sangat krusial agar tim tetap kompetitif sepanjang musim tanpa membebani anggaran gaji.

### 2.1 Navigasi & Filter di Layar Squad

Pada bilah alat (*toolbar*) di bagian atas layar **Squad**, tersedia tiga alat penyaring untuk mempermudah pencarian pemain:

* **Filter Lingkup Skuad:** Pilih antara **All Squad** (semua pemain), **Senior Only** (tim utama saja), atau **Academy Only** (pemain akademi).
* **Filter Posisi:** Saring daftar berdasarkan sektor bermain, yaitu **All Positions**, **GK** (kiper), **DEF** (bek), **MID** (gelandang), atau **FWD** (penyerang).
* **Kotak Pencarian (*Search player...*):** Ketik nama pemain untuk menyaring tabel secara langsung.
* **Pengurutan & Akses Detail:** Klik tajuk kolom pada tabel skuad untuk mengurutkan pemain, lalu **klik ganda (*double-click*)** pada baris pemain mana pun untuk membuka jendela **Player Profile**.

### 2.2 Membaca Jendela Profil Pemain (*Player Profile*)

Jendela **Player Profile** merangkum seluruh informasi teknis, fisik, kontrak, dan statistik pemain dalam satu layar.

#### 1. Header & Peringkat Utama
* **Foto Pemain & Lencana Posisi:** Menampilkan foto profil (dengan bingkai warna sesuai sektor posisi) serta kode posisi utama pemain.
* **Identitas Singkat:** Nama lengkap, nomor punggung (`#`), kode kewarganegaraan, usia, klub saat ini (atau *Free Agent*), serta status khusus (*Youth Academy* atau *Transfer Listed*).
* **OVR & POT:** Menampilkan nilai kemampuan menyeluruh saat ini (**OVR**) dan batas potensi perkembangan maksimal (**POT**, skala 1–99).

#### 2. Strip Status (*Condition, Sharpness, Morale & Recent Form*)
* **Condition (Kebugaran):** Tingkat stamina pemain dari 0–100%. Di atas 75% pemain berada dalam kondisi normal; di bawah 65% performa mulai menurun; di bawah 55% risiko cedera meningkat; dan di bawah 45% masuk kategori kritis sehingga sebaiknya diistirahatkan.
* **Sharpness (Ketajaman Laga):** Kesiapan bertanding pemain berdasarkan menit bermain dan latihan.
* **Morale (Moral):** Tingkat kepercayaan diri pemain (0–100) yang memengaruhi konsistensi di pertandingan.
* **Recent Form:** Lima lencana hasil/performa terakhir pemain.

#### 3. Panel Atribut (*Attributes*)
Kemampuan pemain terbagi ke dalam tiga kelompok utama (masing-masing atribut inti menggunakan skala 1–20):

| Kelompok | Daftar Atribut |
| :--- | :--- |
| **TECHNICAL** | Finishing, Dribbling, Passing, Vision, Tackling, Positioning, Reflexes |
| **PHYSICAL** | Pace, Stamina, Strength |
| **MENTAL** | Composure, Teamwork, Determination |

#### 4. Kartu Kontrak, Ketersediaan & Statistik Musim
* **Contract & Status:** Menampilkan logo klub, nama klub, estimasi nilai pasar (*Market Value*), gaji mingguan (*Weekly Wage*), masa berlaku kontrak, serta status ketersediaan (*FIT*, cedera beserta jenis dan durasinya, atau skorsing). Sebagai catatan disiplin, akumulasi **5 kartu kuning** atau **kartu merah langsung** (skorsing 2 pertandingan) akan membuat pemain absen sementara.
* **Season Stats & Scouting:** Merangkum jumlah penampilan (*Appearances*), gol dan *assist*, rata-rata rating pertandingan (*Avg Rating*, skala 1.0–10.0), catatan kartu kuning/merah, serta ringkasan penilaian *scout* (*Scout Verdict*).

### 2.3 Memahami Sistem *Fog-of-War*

**MatchDay Mind 2D** menerapkan sistem *Fog-of-War* untuk menjaga realisme pemantauan pemain:

* **Pemain Klub Sendiri:** Seluruh nilai **OVR**, **POT**, dan 13 atribut teknis/fisik/mental langsung terlihat secara presisi.
* **Pemain Klub Lain & *Free Agent*:** Sebelum dipantau (*scout*), angka atribut dan peringkat tampil sebagai rentang perkiraan dengan warna netral. Lakukan tindakan **Scout Player** agar laporan lengkap, angka pasti, dan skor kecocokan (*Fit Score*) terbuka.

### 2.4 Aksi Cepat pada Profil Pemain

Di bilah bawah jendela **Player Profile**, tombol aksi menyesuaikan secara otomatis tergantung kepemilikan pemain:

#### Jika Membuka Pemain Klub Sendiri
* **Transfer List / Remove from List:** Memasukkan pemain ke daftar jual agar menarik minat klub AI di bursa transfer, atau menariknya kembali dari daftar jual.
* **Renew Contract (Pemain Senior):** Memperpanjang masa kontrak pemain dengan rekomendasi gaji wajar dan durasi baru.
* **Promote to Senior (Pemain Akademi):** Mempromosikan pemain muda akademi ke skuad tim utama.
* **Release Free:** Memutus kontrak pemain secara langsung ke status *Free Agent* tanpa biaya transfer (disertai dialog konfirmasi).

#### Jika Membuka Pemain Luar / *Free Agent*
* **Make Offer / Sign Free Agent:** Mengajukan tawaran transfer ke klub pemiliknya, atau langsung menawarkan kontrak untuk pemain tanpa klub (*Free Agent*).
* **Add Shortlist / Unshortlist:** Menyimpan atau menghapus pemain dari daftar pantauan (*Shortlist*) Anda.
* **Scout Player:** Meminta tim pemandu bakat memantau pemain tersebut (tombol otomatis hilang jika pemain sudah terpantau penuh).

### 2.5 Siklus Usia & Pembinaan Akademi

* **Usia Akademi (15–17 tahun):** Pemain muda dengan potensi tinggi yang bisa dibina lalu dipromosikan ke tim utama.
* **Usia Prima (23–28 tahun):** Periode puncak performa dan kestabilan atribut pemain.
* **Usia Pensiun:** Pemain lapangan (*outfield*) mulai memasuki masa pensiun sejak usia **33 tahun**, sementara penjaga gawang (*GK*) umumnya bertahan lebih lama hingga usia **36 tahun**.

Tekan tombol **`Esc`** atau klik **Close** kapan saja untuk menutup jendela **Player Profile**.

---

## Bab 3: Meracik Taktik & Formasi

Menu **Tactics** adalah ruang strategi tempat Anda menentukan struktur permainan tim sebelum melangkah ke lapangan. Di sini Anda mengatur formasi, memilih 11 pemain inti (*Starting XI*) beserta 7 pemain cadangan (*Bench*), serta menyetel gaya bermain tim secara menyeluruh.

### 3.1 Memilih Formasi Dasar

**MatchDay Mind 2D** menyediakan 6 formasi bawaan yang dapat Anda ganti kapan saja sesuai komposisi skuad dan karakter lawan:

| Formasi | Karakteristik Utama | Cocok Digunakan Saat |
| :--- | :--- | :--- |
| **4-4-2** | Seimbang di semua lini dengan dua penyerang tengah (`ST`). | Ingin permainan klasik yang solid dan duet lini depan. |
| **4-3-3** | Tiga penyerang (`LW`, `ST`, `RW`) dengan satu gelandang bertahan (`DM`). | Mengandalkan serangan sayap dan tekanan tinggi. |
| **4-2-3-1** | Dua gelandang bertahan (`DM`) menopang satu gelandang serang (`AM`). | Mengontrol lini tengah sekaligus melindungi lini belakang. |
| **3-5-2** | Tiga bek tengah (`CB`) dengan dominasi lima pemain di lini tengah. | Menguasai penguasaan bola dan menyerang lewat dua striker. |
| **5-3-2** | Lima bek (termasuk dua *wing-back*) yang sangat rapat di belakang. | Menghadapi lawan lebih kuat atau mempertahankan keunggulan. |
| **4-1-4-1** | Satu jangkar (`DM`) di depan empat bek dan empat gelandang sejajar. | Meredam serangan tengah lawan dan mengandalkan serangan balik. |

Semakin konsisten tim berlatih dan bermain dengan satu formasi, semakin tinggi tingkat **Tactical Familiarity** tim (hingga maksimal 100).

### 3.2 Mengatur Starting XI & Bangku Cadangan (*Bench*)

Setiap skuad hari pertandingan terdiri dari **18 slot**: **11 pemain inti** di lapangan dan **7 pemain cadangan** di bangku cadangan. Pada kanvas lapangan taktik 2D, setiap node pemain menampilkan:

* **Kode Posisi (Atas Node):** Peran taktis slot tersebut (`GK`, `LB`, `CB`, `DM`, `CM`, `AM`, `LW`, `RW`, atau `ST`).
* **Lingkaran Node & Nomor Punggung:** Menampilkan nomor punggung pemain (warna emas untuk kiper dan biru untuk pemain lapangan). Jika slot masih kosong, node berwarna gelap dengan tanda **`+`**.
* **Garis Tepi Peringatan (*Out-of-Position*):** Jika pemain dipasang di luar sektor aslinya, tepi lingkaran node berubah menjadi warna peringatan sebagai penanda bahwa efektivitas pemain akan berkurang.
* **Bilah Stamina Mikro:** Garis tipis di bawah node yang menunjukkan sisa kebugaran pemain saat ini.
* **Label Nama & OVR:** Menampilkan nama belakang pemain beserta nilai **OVR** di bawah node.

### 3.3 Interaksi Lapangan Taktik & *Auto-Pick*

1. **Tukar via Klik (*Click-to-Swap*):** Klik satu node pemain (muncul lingkaran sorotan), lalu klik node lain atau pemain di daftar cadangan untuk menukar posisi keduanya.
2. **Seret & Lepas (*Drag-and-Drop*):** Klik tahan node pemain, seret ke slot tujuan di lapangan, lalu lepas untuk langsung bertukar tempat.
3. **Kosongkan Slot (*Right-Click*):** Klik kanan pada node pemain untuk mengeluarkan pemain tersebut dari slot lapangan.
4. **Cek Profil Cepat (*Double-Click*):** Klik ganda pada node pemain mana pun untuk membuka jendela **Player Profile** tanpa meninggalkan layar taktik.

Gunakan tombol **Auto-Pick Best XI** untuk menyusun komposisi terkuat secara instan berdasarkan kebugaran dan nilai OVR terbaik di setiap posisi.

### 3.4 Instruksi Gaya Bermain Tim

| Parameter | Pilihan yang Tersedia | Pengaruh di Lapangan |
| :--- | :--- | :--- |
| **Mentality** | *Very Defensive*, *Defensive*, *Balanced*, *Attacking*, *All-Out Attack* | Mengatur keseimbangan risiko: seberapa agresif tim naik menyerang dibanding menjaga area pertahanan. |
| **Pressing** | *Low Block*, *Balanced*, *High Press* | Menentukan seberapa tinggi dan agresif pemain menekan lawan saat kehilangan bola (tekanan tinggi lebih cepat menguras stamina). |
| **Tempo** | *Slow*, *Normal*, *Fast* | Mengatur kecepatan aliran umpan dan transisi permainan. Tempo cepat mempercepat serangan, sedangkan tempo lambat lebih menjaga penguasaan bola dan menghemat tenaga. |

### 3.5 Tips Praktis Sebelum Hari Pertandingan

* **Periksa Kebugaran & Status Absen:** Hindari menurunkan pemain dengan kondisi di bawah **65%** (dan terutama di bawah **55%** karena risiko cedera meningkat). Pastikan tidak ada pemain cedera atau terkena skorsing di *Starting XI*.
* **Hindari Slot Kosong & *Out-of-Position*:** Cek kembali seluruh 11 node sebelum menekan tombol *Continue* menuju hari laga.
* **Siapkan Bangku Cadangan Serbaguna:** Isi 7 slot *bench* dengan kombinasi minimal 1 kiper cadangan, 2 bek, 2 gelandang, dan 2 penyerang agar leluasa merespons cedera atau perubahan strategi selama laga.

---

## Bab 4: Hari Pertandingan (Live Matchday 2D)

Ketika kalender tiba pada jadwal pertandingan klub Anda, tombol aksi di bilah atas berubah menjadi **`Play Matchday ->`** (atau **`Go To Matchday ->`** di *Dashboard*). Selama laga berlangsung, seluruh menu *sidebar*, tombol simpan, dan *Data Editor* terkunci sementara hingga peluit akhir berbunyi.

### 4.1 Tata Letak Layar Matchday

* **Papan Skor (*Scoreboard*):** Menampilkan logo dan nama tim tuan rumah di kiri, skor langsung serta menit pertandingan di tengah, logo dan nama tim tamu di kanan, ditambah informasi pekan (*MD*), stadion, dan tanggal laga di bawahnya.
* **Bilah Kontrol Simulasi:** Berada tepat di bawah papan skor untuk mengatur jalannya waktu, kecepatan simulasi, *Instant Result*, dan tombol selesai laga.
* **Kanvas Lapangan 2D & Bilah Statistik:** Menampilkan pergerakan pemain secara horizontal lengkap dengan nama pemain, bilah stamina, dan garis arah umpan (*pass vector*). Di bawah lapangan terdapat statistik langsung: *Possession*, *Shots*, *On Target*, dan *Fouls*.
* **Panel Manajemen Pinggir Lapangan (Kanan):** Berisi tiga kartu interaktif: **Touchline Tactics**, **Substitutions**, dan **Live Commentary**.

### 4.2 Kontrol Simulasi & Kecepatan Laga

Sebelum menekan tombol mulai, pertandingan selalu berada dalam kondisi jeda (*paused*).

| Tombol | Fungsi |
| :--- | :--- |
| **Kick Off / Pause / Resume** | Memulai pertandingan, menjeda simulasi kapan saja, atau melanjutkan laga. Saat jeda babak pertama selesai, tombol ini berubah menjadi **Start 2nd Half**. |
| **1x / 2x / 4x** | Mengatur kecepatan simulasi pertandingan dari tempo normal hingga 4 kali lebih cepat tanpa menghilangkan animasi 2D. |
| **Instant Result** | Langsung mensimulasikan sisa pertandingan hingga *Full Time* secara instan. |
| **Finish Match ->** | Muncul dan aktif hanya setelah pertandingan selesai (*Full Time*) untuk kembali ke layar *Dashboard*. |

> **Tips Interaktif:** Klik langsung ikon pemain mana pun di atas lapangan 2D untuk membuka jendela **Player Profile**. Simulasi akan otomatis terjeda selama jendela profil terbuka dan kembali berjalan setelah ditutup.

### 4.3 Mengubah Taktik & Melakukan Pergantian Pemain

#### 1. Taktik Pinggir Lapangan (*Touchline Tactics*)
Anda dapat mengubah **Mentality**, **Pressing**, dan **Tempo** secara langsung dari panel kanan. Setiap perubahan segera diterapkan ke mesin simulasi pada *tick* berikutnya.

#### 2. Pergantian Pemain (*Substitutions*)
Setiap tim memiliki jatah maksimal **5 pergantian pemain** per pertandingan (sisa kuota ditampilkan pada tajuk `SUBSTITUTIONS (X LEFT)`):

1. Pilih pemain yang sedang berada di lapangan pada dropdown pertama (menampilkan posisi, nama belakang, dan sisa stamina dalam persen).
2. Pilih pemain cadangan yang belum bermain pada dropdown kedua (menampilkan posisi, nama belakang, dan nilai **OVR**).
3. Klik **Make Substitution** untuk langsung memasukkan pemain pengganti ke lapangan dan mencatatnya di *Live Commentary*.

### 4.4 Membaca *Live Commentary*, Jeda Babak Pertama & Pasca-Laga

* **Live Commentary:** Kejadian terbaru selalu muncul di baris paling atas lengkap dengan menit kejadian, teks deskripsi, dan strip warna aksen di tepi kiri (gol, kartu kuning/merah, penyelamatan, pelanggaran, pergantian pemain), disertai efek suara stadion serta peluit wasit.
* **Jeda Otomatis *Half-Time* (Menit 45):** Simulasi otomatis berhenti saat turun minum agar Anda bisa mengevaluasi statistik babak pertama, mengubah taktik, atau melakukan substitusi sebelum menekan **Start 2nd Half**.
* **Peluit Akhir (*Full-Time*) & Evaluasi:** Saat laga berakhir di menit 90, sistem otomatis menghitung rating akhir seluruh pemain (pemain pengganti yang masuk di menit 80 atau setelahnya tidak mendapatkan rating), memperbarui klasemen liga, mencatat pemasukan tiket, mengirim laporan ke *Inbox*, dan mengevaluasi kepercayaan direksi (*Board*). Klik **Finish Match ->** untuk kembali ke *Dashboard*.

---

## Bab 5: Bursa Transfer & Scouting

Menu **Transfers** (*Transfer Hub & Scouting*) adalah pusat aktivitas jual-beli pemain, pemantauan bakat, dan negosiasi kontrak. Bilah atas menampilkan sisa **Transfer Budget**, sisa anggaran gaji mingguan (**Avail. Wage**), status jendela transfer (**OPEN** atau **CLOSED**), serta tiga tab utama: **Market**, **Shortlist**, dan **Offers**.

### 5.1 Mencari & Memantau Pemain (*Market* & *Shortlist*)

Tab **Market** menampilkan seluruh pemain yang tersedia di bursa, sedangkan tab **Shortlist** menyimpan daftar pemain incaran yang telah Anda tandai. Gunakan bilah penyaring (*filter bar*) di bagian atas untuk menyaring berdasarkan **Posisi**, **Status Pasar** (semua, *Transfer Listed*, *Free Agent*), **Usia**, **Mode Pengurutan**, serta **Kotak Pencarian** (nama pemain, posisi, atau klub). Klik **Reset** untuk mengembalikan semua filter.

Tombol aksi cepat di bagian bawah daftar:
* **Player Profile:** Membuka profil lengkap pemain (juga dapat diakses lewat klik ganda pada baris pemain).
* **Scout Player:** Membuka *Fog-of-War* sehingga angka pasti OVR, POT, 13 atribut, dan *Fit Score* terlihat jelas.
* **Add Shortlist / Unshortlist:** Menambah atau menghapus pemain dari tab **Shortlist**.
* **Make Offer:** Membuka jendela negosiasi tawaran transfer atau perekrutan *Free Agent*.

### 5.2 Mengajukan Tawaran Transfer & Merekrut *Free Agent*

* **Pemain Berkontrak:** Tawaran hanya dapat diajukan saat **jendela transfer terbuka** dan memerlukan biaya transfer ditambah kesepakatan gaji.
* **Pemain Tanpa Klub (*Free Agent*):** Dapat direkrut **kapan saja** meskipun jendela transfer tutup, tanpa biaya transfer (`$0`), cukup menyepakati gaji mingguan dan durasi kontrak.

Jendela **Transfer Offer** terdiri dari empat bagian:
1. **Header & Strip Anggaran:** Foto pemain, lencana posisi, identitas, logo klub pemilik (tersembunyi untuk *Free Agent*), serta ringkasan sisa anggaran dan status jendela transfer.
2. **Transfer Fee Offer *(pemain berkontrak)*:** Estimasi valuasi klub pemilik, input nominal tawaran, dan tombol cepat **`-10%`**, **`Match`**, **`+10%`**.
3. **Weekly Wage & Contract:** Estimasi tuntutan gaji pemain, input gaji mingguan (minimal **`$250/wk`**), tombol cepat **`-10%`**, **`Match`**, **`+10%`**, serta pilihan durasi kontrak (**1 Year** hingga **5 Years**).
4. **Negotiation Preview (Pratinjau Langsung):**
   * **Cek Kemampuan Finansial:** Memastikan biaya transfer tidak melebihi *Transfer Budget* maupun *Cash Balance*, serta gaji tidak melebihi sisa *Wage Budget*.
   * **Reaksi Klub (*Club Reaction*):** Di atas **105%** sangat berpeluang diterima, **90%–104%** kompetitif/bisa dinegosiasikan, dan di bawah **90%** cenderung ditolak.
   * **Reaksi Pemain (*Player Reaction*):** **100% ke atas** puas, **88%–99%** ragu-ragu, dan di bawah **88%** cenderung menolak.

Tekan **`Enter`** untuk langsung mengirimkan tawaran valid, atau **`Esc`** untuk membatalkan.

### 5.3 Mengelola Tawaran Masuk & Keluar (*Tab Offers*)

Untuk menjual pemain skuad sendiri, buka profilnya lalu klik **Transfer List** agar klub AI tertarik mengajukan tawaran saat bursa buka. Pemberitahuan tawaran masuk akan muncul di **Inbox** dan dapat langsung menavigasi ke tab **Offers**.

| Tombol | Fungsi |
| :--- | :--- |
| **Player Profile** | Meninjau ulang profil dan peran pemain yang terlibat dalam tawaran. |
| **Accept Bid** | Menyetujui tawaran masuk dari klub lain untuk memproses penjualan pemain. |
| **Reject Bid** | Menolak tawaran masuk dan mempertahankan pemain di skuad Anda. |
| **Withdraw Bid** | Membatalkan tawaran keluar yang sebelumnya Anda ajukan ke klub lain. |

### 5.4 Tips Praktis Bursa Transfer

> * **Selalu *Scout* Sebelum Menawar:** Hindari membeli pemain sebelum laporan *scout* membuka angka atribut pastinya.
> * **Jaga Ruang Gaji Mingguan (*Wage Headroom*):** Transaksi akan tertahan jika sisa anggaran gaji tidak mencukupi, meskipun anggaran transfer masih besar.
> * **Manfaatkan *Free Agent* di Luar Bursa:** Gunakan pemain *Free Agent* untuk menambal skuad saat badai cedera terjadi di luar jendela transfer.

---

## Bab 6: Latihan, Keuangan & Kepercayaan Direksi

Kesuksesan jangka panjang dikelola melalui dua menu utama di *sidebar*: **Training** dan **Finance & Board**.

### 6.1 Mengelola Program Latihan (*Menu Training*)

Program latihan dievaluasi secara rutin setiap hari Senin:

* **Fokus & Intensitas Latihan:** Tentukan prioritas latihan tim (teknis, taktis, fisik, atau seimbang) serta tingkat intensitas dari ringan hingga berat. Perhatikan pratinjau dampak latihan terhadap pertumbuhan atribut dan risiko cedera—turunkan intensitas saat jadwal laga padat.
* **Peningkatan Fasilitas Klub (*Facility Upgrades*):**

| Fasilitas | Dampak Jangka Panjang bagi Klub |
| :--- | :--- |
| **Training Facility** | Mempercepat pertumbuhan atribut pemain dari sesi latihan mingguan. |
| **Medical Facility** | Menekan risiko cedera saat latihan/pertandingan dan mempercepat pemulihan pemain cedera. |
| **Youth Facility** | Meningkatkan kualitas prospek pemain muda pada regenerasi akademi setiap pergantian musim. |

### 6.2 Mengelola Keuangan Klub (*Menu Finance & Board*)

Tiga indikator keuangan utama klub:
* **Cash Balance (Saldo Kas):** Total uang tunai klub saat ini (bertambah dari tiket laga kandang & penjualan pemain; berkurang untuk gaji mingguan, pembelian pemain, & *upgrade* fasilitas).
* **Transfer Budget:** Batas dana khusus untuk membayar biaya transfer pemain baru.
* **Wage Budget:** Batas total pengeluaran gaji seluruh pemain per minggu dibanding beban gaji aktual (*Weekly Wages*).

Di layar **Finance & Board**, Anda dapat menggeser alokasi antara **Transfer Budget** dan **Wage Budget** sesuai kebutuhan, serta memantau tren transaksi lewat grafik batang keuangan. Pemasukan tiket dicatat setiap laga kandang, sedangkan pemotongan gaji mingguan diproses setiap hari Senin.

### 6.3 Hubungan dengan Direksi (*Board Confidence, Requests & Ultimatum*)

* **Evaluasi Bulanan (*Monthly Board Review*):** Setiap tanggal 1, direksi mengevaluasi posisi liga terhadap target klub, tren performa, dan keuangan, lalu mengirim laporan ke **Inbox**.
* **Permintaan ke Direksi (*Boardroom Requests*):** Anda dapat mengajukan permintaan dukungan (seperti tambahan anggaran). Peluang persetujuan bergantung pada *Board Confidence* dan kecukupan kas klub.
* **Ultimatum & Pemecatan (*Sacked*):** Jika performa terus merosot jauh di bawah target, direksi akan menerbitkan **Ultimatum**. Jika tidak segera membaik, kontrak Anda akan diputus (*Contract Terminated*) dan gim kembali ke **Career Setup**.

### 6.4 Pergantian Musim (*Season Rollover*)

Setelah seluruh laga dalam satu musim selesai, lanjutkan kalender hingga tanggal **1 Juli** untuk memicu **Season Rollover**, yang secara otomatis memproses:
* Pencatatan klasemen akhir ke arsip **History** dan daftar juara (*Hall of Champions*).
* Promosi dan degradasi klub antar-tier liga.
* Regenerasi pemain muda akademi, penuaan skuad, dan pensiun pemain senior.
* Pembaruan anggaran klub, target direksi, dan penyusunan jadwal musim baru.

---

## Bab 7: Menggunakan Database & Asset Editor

**MatchDay Mind 2D** menyertakan fitur **Database & Asset Editor** (*Data & Assets*) langsung di dalam aplikasi untuk mengubah data klub/pemain sekaligus memasang logo klub dan foto pemain kustom.

### 7.1 Cara Membuka *Data & Assets Editor*

1. **Sebelum Memulai Karier (*Career Setup*):** Pada tab **New Career**, klik tombol **Data & Assets** di bilah bawah. Perubahan langsung menyegarkan daftar klub dan *Club Dossier*.
2. **Saat Karier Berjalan (Layar Utama):** Klik tombol **Data & Assets (`Ctrl+E`)** di bagian bawah *sidebar* atau tekan **`Ctrl+E`** di keyboard.

> **Catatan:** Tombol dan pintasan **`Ctrl+E`** terkunci sementara selama *Live Matchday 2D* berlangsung.

### 7.2 Mengelola Data Klub & Logo

* **CRUD Klub:** Ubah nama lengkap, *Short Name* (3 huruf), stadion, kapasitas, reputasi, target direksi, dan anggaran keuangan; atau tambah/hapus klub.
* **Unggah & Timpa Logo:** Pilih file **PNG** atau **JPG** dari komputer Anda. Sistem mengonversi dan menyimpannya ke `asset\graphics\crests\` sebagai file PNG serta langsung menyegarkan *cache* tampilan.
* **Hapus Logo Kustom:** Jika dihapus, gim otomatis kembali menampilkan lencana inisial berbasis kode klub (*Short Name*).

### 7.3 Mengelola Data Pemain & Foto

* **CRUD Pemain:** Ubah biodata, nomor punggung, posisi, kontrak, nilai pasar, gaji, dan 13 atribut inti; atau tambah/hapus pemain.
* **Unggah & Hapus Foto:** Unggah foto potret berformat **PNG** atau **JPG** yang otomatis disimpan ke `asset\graphics\players\` dan langsung tampil tanpa perlu memulai ulang gim.

### 7.4 Di Mana Logo & Foto Kustom Ditampilkan?

| Jenis Aset | Lokasi Tampilan di Dalam Gim |
| :--- | :--- |
| **Logo Klub** | *Top Bar* (klub Anda), kartu *Next Fixture* di *Dashboard* (lawan berikutnya), *Mini League Table* & *Full League Table*, daftar klub & *Club Dossier* di *Career Setup*, kartu kontrak di *Player Profile*, header *Transfer Offer*, serta papan skor *Live Matchday 2D*. |
| **Foto Pemain** | Header jendela *Player Profile* (bingkai warna sesuai posisi) dan header jendela negosiasi *Transfer Offer*. |

### 7.5 Tips & Praktik Terbaik

* **Simpan Karier (`Ctrl+S`):** Pastikan menekan **`Ctrl+S`** setelah mengedit data saat karier berjalan agar perubahan tersimpan permanen ke file `.db`.
* **Gunakan Gambar Persegi (1:1):** Idealnya beresolusi 128×128 hingga 256×256 piksel (PNG transparan untuk logo klub).
* **Cadangkan Database:** Buat salinan cadangan (*backup*) file database sebelum melakukan pengeditan massal.

---

## Lampiran

### Lampiran A: Daftar Pintasan Keyboard & Interaksi Cepat

#### Pintasan Keyboard (*Shortcuts*)

| Pintasan | Lokasi Aktif | Fungsi |
| :--- | :--- | :--- |
| **`Space`** | Layar Utama | Menjalankan tombol **Continue ->** / **Play Matchday ->** *(nonaktif saat mengetik di kotak pencarian/dropdown atau saat laga berjalan)*. |
| **`Ctrl + S`** | Layar Utama | Menyimpan progres karier saat ini (**Save Career**) *(terkunci saat Matchday)*. |
| **`Ctrl + E`** | Layar Utama | Membuka **Data & Assets Editor** *(terkunci saat Matchday)*. |
| **`Enter`** | *Career Setup*, *Transfer Offer* | Menjalankan tombol aksi utama (**Start Career**, **Load Career**, atau **Submit Offer**) jika input valid. |
| **`Esc`** | Dialog Modal (*Career Setup*, *Player Profile*, *Transfer Offer*) | Menutup atau membatalkan jendela dialog yang sedang terbuka. |

#### Interaksi Mouse Praktis
* **Klik Ganda Baris Pemain:** Membuka **Player Profile** dari layar *Squad*, *Tactics*, maupun *Transfers*.
* **Klik Ganda Baris Klub / Slot Simpanan:** Langsung memulai atau memuat karier di *Career Setup*.
* **Klik Kanan Node Taktik:** Mengosongkan slot pemain di kanvas formasi 2D.
* **Klik Ikon Pemain di Lapangan 2D (*Live Matchday*):** Membuka **Player Profile** sekaligus menjeda simulasi otomatis.

---

### Lampiran B: Glosarium Istilah & Singkatan

| Istilah / Singkatan | Penjelasan |
| :--- | :--- |
| **OVR** (*Overall*) | Nilai kemampuan menyeluruh pemain saat ini (skala 1–99). |
| **POT** (*Potential*) | Batas maksimal perkembangan kemampuan pemain di masa depan (skala 1–99). |
| **GK / DEF / MID / FWD** | Empat sektor posisi utama: *Goalkeeper*, *Defender*, *Midfielder*, dan *Forward*. |
| **Condition** | Tingkat kebugaran/stamina pemain (0–100%). Di bawah 65% performa menurun; di bawah 55% risiko cedera meningkat. |
| **Sharpness** | Tingkat ketajaman dan kesiapan bertanding pemain berdasarkan menit bermain serta latihan. |
| **Morale** | Tingkat kepercayaan diri pemain (0–100) yang memengaruhi konsistensi performa. |
| **Fog-of-War** | Mekanisme penyembunyian nilai pasti atribut pemain klub lain sebelum dilakukan pemantauan (*scouting*). |
| **Fit Score** | Skor kecocokan pemain terhadap tim berdasarkan laporan *scout* penuh. |
| **Free Agent** | Pemain tanpa klub yang dapat direkrut kapan saja tanpa biaya transfer (`$0`), bahkan saat jendela transfer tutup. |
| **Transfer Listed** | Status pemain yang masuk daftar jual agar menarik minat tawaran dari klub AI. |
| **REP** (*Reputation*) | Tingkat reputasi klub (skala 0–99) yang memengaruhi daya tarik klub di bursa transfer. |
| **MD** (*Matchday*) | Nomor pekan pertandingan dalam kalender liga. |
| **P / W / D / L** | Kolom statistik klasemen: *Played*, *Won*, *Drawn*, *Lost*. |
| **GF / GA / GD / PTS** | *Goals For*, *Goals Against*, *Goal Difference*, dan *Points*. |
| **Board Confidence** | Persentase kepercayaan jajaran direksi (0–100%) terhadap kinerja manajerial Anda. |
| **Season Rollover** | Proses transisi pergantian musim pada 1 Juli (promosi/degradasi, regenerasi akademi, arsip sejarah, dan jadwal baru). |

---

### Lampiran C: Spesifikasi Aset Gambar & Struktur Direktori

#### Lokasi Folder Utama
* **Logo Klub:** `asset\graphics\crests\`
* **Foto Pemain:** `asset\graphics\players\`
* **File Simpanan Karier:** `asset\data\saves\` (mendukung file `.db` dan `.sqlite`)

#### Panduan Format & Ukuran Gambar
* **Format Input:** **PNG** atau **JPG** melalui menu **Data & Assets (`Ctrl+E`)**; otomatis dikonversi dan disimpan sebagai PNG.
* **Rasio & Resolusi Ideal:** Persegi (**1:1**), disarankan **128×128** hingga **256×256 piksel** (PNG transparan untuk logo klub).
* **Ukuran Render di Antarmuka:**
  * *Logo Klub:* `18×18` px (Mini Table), `24×24` px (Klasemen Penuh & Daftar Klub), `44×44` px (*Top Bar* & *Player Profile*), `48×48` px (*Transfer Offer*), `52×52` px (*Career Setup* & *Matchday Scoreboard*), dan `84×84` px (*Next Fixture* di *Dashboard*).
  * *Foto Pemain:* `56×56` px (*Transfer Offer*) dan `60×60` px (*Player Profile*).
* **Tampilan Cadangan (*Fallback*):** Jika file gambar belum diunggah atau dihapus, aplikasi otomatis menggambar lencana inisial berbasis kode klub (*Short Name*) atau bingkai potret bawaan.

---

### Lampiran D: Panduan Pemecahan Masalah (Troubleshooting)

| Masalah yang Ditemui | Kemungkinan Penyebab & Solusi |
| :--- | :--- |
| **Pesan *Master Database Error* saat pertama kali membuka gim** | File database master belum berada di jalur yang dikonfigurasi atau sedang dikunci oleh aplikasi eksternal (seperti DB Browser for SQLite). Tutup aplikasi database lain dan pastikan file master tersedia. |
| **Tombol *Submit Offer* tidak bisa diklik** | Periksa tiga hal: (1) jendela transfer sedang tutup—hanya *Free Agent* yang bisa direkrut, (2) input gaji di bawah batas minimum **`$250/wk`**, atau (3) biaya/gaji melebihi *Transfer Budget*, *Cash Balance*, atau sisa *Wage Budget*. |
| **Tombol *Space* tidak memajukan kalender** | Pastikan kursor tidak sedang berada di dalam kotak pencarian (*Edit*) atau *ComboBox*, dan Anda tidak sedang berada di layar *Live Matchday*. |
| **Menu *Sidebar*, *Save*, dan *Data & Assets* tidak bisa diklik** | Perilaku normal saat sesi *Live Matchday 2D* sedang berjalan. Selesaikan pertandingan hingga *Full Time* lalu klik **Finish Match ->** untuk membuka kembali navigasi. |
| **File simpanan tidak muncul di tab *Load Career*** | Pastikan file berada di folder penyimpanan aktif dengan ekstensi `.db` atau `.sqlite`, lalu klik tombol **Refresh**. |
| **Logo klub atau foto pemain belum berubah setelah diganti** | Lakukan penggantian melalui **Data & Assets (`Ctrl+E`)** agar *cache* gambar langsung disegarkan, dan pastikan file sumber berupa PNG/JPG yang valid. |
| **Sebagian elemen UI terlihat sempit atau terpotong** | Aplikasi dirancang dengan ukuran jendela minimum **`1120 × 680`** piksel; perbesar jendela atau aktifkan mode layar penuh (*Maximize*). |