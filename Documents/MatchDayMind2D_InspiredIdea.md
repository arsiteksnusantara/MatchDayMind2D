## 1. PitWall Mind 2D — *Manajemen Tim Balap Formula / Motorsport*

Anda mengelola sebuah tim balap dari kelas bawah (Tier 2) hingga kejuaraan utama, mengendalikan dua pembalap, pengembangan mobil, dan strategi *pit wall* secara langsung di sirkuit 2D.

* **Simulasi Balapan 2D (*Live Race*):** Lapangan sepak bola diganti menjadi jalur sirkuit 2D *top-down* dengan titik mobil yang bergerak halus (*LERP*). Stamina diganti menjadi **keausan ban & suhu mesin**, substitusi diganti menjadi **strategi *pit-stop* & ganti kompon ban** (*Soft/Medium/Hard/Wet*), sedangkan instruksi taktik diganti menjadi mode **Push / Balanced / Conserve** untuk bahan bakar dan ERS.
* **Adaptasi Sistem Inti:**
* *Scouting & Akademi:* Memantau pembalap muda dari ajang *karting* dengan *Fog-of-War* (atribut: *Cornering, Braking, Overtaking, Wet Skill, Consistency, Focus*).
* *Fasilitas & Ekonomi:* *Training/Medical/Youth Facility* berubah menjadi **Aero Wind Tunnel, Powertrain Lab, dan Pit Crew Center**, lengkap dengan aturan *Cost Cap* (adaptasi dari FFP).
* *Board & Sponsor:* Target klasemen konstruktor dan ekspektasi sponsor utama menggantikan *Board Confidence*.


* **Pembeda Utama:** Sistem **cuaca dinamis** (kering ke hujan di tengah balapan) dan kejadian **Safety Car** yang memicu dilema *pit-stop* mendadak—menciptakan drama mirip *momentum wave* di sepak bola.

---

## 2. Nexus Mind 2D — *Manajemen Organisasi Esports (MOBA / Tactical Arena)*

Anda menjadi manajer sekaligus pelatih tim esports profesional (5 pemain inti + 2 cadangan) yang bersaing di liga regional hingga turnamen *Major*, dengan antarmuka bertema *cyber* yang sangat menyatu dengan genrenya.

* **Simulasi Pertandingan 2D (*Minimap Engine*):** Mesin 18-zona dari `uMatchEngine` bisa dipakai hampir 1:1 sebagai **minimap 3-jalur (*Top/Mid/Bot + Jungle/Objective*)**. Pergerakan organik, *pressing*, dan *covering* berubah menjadi rotasi *ganking*, perebutan objektif (*Boss/Tower*), dan *teamfight* 5v5 secara *real-time* (1x/2x/4x).
* **Adaptasi Sistem Inti:**
* *Tactics -> Draft & Strategy:* Pemilihan formasi diganti menjadi **Hero/Role Draft & Komposisi Tim** (*Early Aggro, Late Scaling, Split-Push, Teamfight*).
* *Training -> Scrim & Mental Health:* Fokus latihan teknis/taktis digabung dengan manajemen **Burnout & Tilt** (menggantikan cedera fisik dan moral).
* *Transfer & Ekonomi:* Bursa transfer *buyout* antar-tim, rekrutmen *free agent* dari papan peringkat *Ranked* (*Fog-of-War*), serta pendapatan dari sponsor, *streaming*, dan hadiah turnamen.


* **Pembeda Utama:** Sistem **Patch Meta Shift** setiap beberapa bulan dalam kalender yang mengubah efektivitas strategi tertentu, memaksa Anda terus beradaptasi agar tim tidak tertinggal *meta*.

---

## 3. MechaLeague Mind 2D — *Manajemen Tim Pertarungan Robot Taktis (Sci-Fi)*

Menggabungkan sensasi manajemen skuad dengan kustomisasi unit mekanis: Anda memimpin tim liga pertarungan *Mecha* 4v4 di arena 2D bergaya *cyber-sport*.

* **Simulasi Arena 2D:** Arena 2D memiliki zona *cover*, *high ground*, dan titik kontrol energi. Atribut pilot (*Reflexes, Composure, Positioning, Teamwork*) digabungkan dengan spesifikasi *Mecha* (*Armor, Heat Capacity, Mobility, Firepower*). Saat energi atau panas (*Heat*) melewati ambang kritis (adaptasi ambang stamina 65%/45%), unit melambat atau mengalami *overheat*.
* **Adaptasi Sistem Inti:**
* *Skuad & Kontrak:* Mengelola kontrak **Pilot** sekaligus inventaris **Chassis & Senjata Mecha** yang butuh biaya perbaikan (*Upkeep*) setiap selesai laga.
* *Fasilitas:* Bengkel Riset (*R&D Hangar*), Simulator Pilot (*Training*), dan Tim Mekanik Cepat (*Medical/Repair*).
* *Database & Asset Editor:* Pemain bisa mendesain tim sendiri, mengunggah logo faksi, dan membuat profil pilot kustom langsung dari editor yang sudah ada.


* **Pembeda Utama:** Manajemen risiko **kerusakan komponen permanen**—memaksakan taktik *All-Out Attack* bisa memenangkan laga, tetapi menguras kas klub untuk biaya perbaikan *Mecha* sebelum pekan berikutnya.

---

### Perbandingan Tingkat *Reuse* dari MatchDay Mind 2D

| Ide Game | Tingkat *Reuse* Kode | Cocok dengan UI *Cyber* | Tantangan Pengembangan Utama |
| --- | --- | --- | --- |
| **PitWall Mind 2D** | ~75% | Sangat Cocok (gaya telemetri) | Pembuatan jalur *spline* sirkuit 2D & logika *overtaking* |
| **Nexus Mind 2D** | ~90% | Paling Cocok (esports *native*) | Desain fase *Draft/Pick* dan simulasi *teamfight* berbasis objektif |
| **MechaLeague Mind 2D** | ~80% | Sangat Cocok (*sci-fi sport*) | Penyeimbangan sistem ganda (atribut Pilot + spesifikasi *Mecha*) |

