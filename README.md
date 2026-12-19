# Klasifikasi Kesegaran Ikan dari Citra Mata

Kode penelitian **"Perbandingan Efisiensi Arsitektur VGG16, ResNet50, dan InceptionV3 untuk Klasifikasi
Tingkat Kesegaran Ikan Berdasarkan Citra Mata dengan Inferensi di Ponsel"** (Ahmad Safrudin Kurniawan,
Teknik Informatika IIB Darmajaya, 2026).

- 3 kelas: **Sangat Segar** (Highly Fresh), **Segar** (Fresh), **Tidak Segar** (Not Fresh)
- Dataset utama **MFED** v2 (DOI 10.17632/67nmx3mhwh.2): kepala ikan mas dan ikan koki, latar polos, cahaya terkontrol
- Dataset eksternal **FFE** v1 (DOI 10.17632/xzyx7pbr3w.1): 8 spesies, hanya untuk uji lintas dataset **tanpa pelatihan ulang**
- Transfer learning ImageNet, input 224×224, `preprocess_input` per arsitektur ditanam di dalam model
- Seluruh eksperimen dijalankan di **Mac mini M1 (CPU)**; latensi ponsel disimulasikan dengan membatasi thread CPU
- Model dikonversi ke **TensorFlow Lite float16** dan dijalankan di aplikasi Android **IkanSegar**

<p align="center"><img src="docs/gif/crop_mata.gif" width="720" alt="Tahapan crop mata"></p>

## Alur penelitian

```
 Mendeley Data            Pemeriksaan data              Pembagian data            Praproses
 MFED v2 + FFE v1  ──►  SHA-256, berkas rusak,   ──►  MFED 70:15:15 per grup  ──►  baseline: citra utuh 224 px
 (checksum)             duplikat identik,             (StratifiedGroupKFold,     eye_mask: deteksi mata OWLv2
                        hampir-duplikat pHash ≤4       seed 42 / 123 / 2026)      → crop + masker lingkaran
                                                                                            │
   ┌────────────────────────────────────────────────────────────────────────────────────────┘
   ▼
 Pelatihan 2 fase (×3 arsitektur ×3 seed)  ──►  Evaluasi                    ──►  Efisiensi & penerapan
 fase 1: backbone beku, lr 1e-3                 MFED uji + FFE (lintas)          latensi CPU 1/2/4/8 thread,
 fase 2: fine-tune 30% atas, lr 1e-5            F1 makro, confusion matrix,      parameter, ukuran, waktu latih,
                                                McNemar, Grad-CAM                TFLite float16 → aplikasi Android
```

### Pelatihan dua fase

Setiap arsitektur (VGG16, ResNet50, InceptionV3) memakai bobot ImageNet tanpa lapisan atas, lalu diberi *head*
yang sama: `GlobalAveragePooling → Dropout 0,5 → Dense 256 ReLU → Dropout 0,5 → Dense 3 softmax`.

| | Fase 1: *feature extraction* | Fase 2: *fine-tuning* |
|---|---|---|
| Lapisan yang dilatih | hanya *head* (backbone beku) | *head* + 30% lapisan teratas backbone (BatchNorm tetap beku) |
| Optimizer, learning rate | Adam, 1e-3 | Adam, 1e-5 |
| Epoch maksimum | 30 | 30 |
| Penghentian | *early stopping* pada `val_loss` (patience 7), bobot terbaik dipulihkan | sama |
| Penurunan lr | `ReduceLROnPlateau` faktor 0,2, patience 3 | sama |

Batch 32, augmentasi hanya pada data latih: rotasi ±15°, gamma 0,8–1,2, *noise* Gaussian, perspektif, *flip*
horizontal, dan kecerahan. Kurva di bawah menunjukkan lonjakan akurasi saat fase 2 dimulai.

<p align="center"><img src="docs/gif/kurva_pelatihan.gif" width="900" alt="Kurva pelatihan dua fase"></p>

### Evaluasi

1. **MFED data uji:** accuracy, precision, recall, dan F1 makro, serta confusion matrix.
2. **FFE tanpa pelatihan ulang:** mengukur generalisasi; ΔF1 = F1 MFED − F1 FFE.
3. **Uji McNemar** (binomial eksak) untuk membandingkan pasangan arsitektur pada citra uji yang sama.
4. **Grad-CAM** pada lapisan konvolusi terakhir untuk melihat area yang diperhatikan model.
5. **Efisiensi:** latensi batch 1 di CPU (warm-up 10, 200 citra, diulang 3×), memori puncak, jumlah parameter, ukuran model, dan waktu latih.

<p align="center"><img src="docs/gif/gradcam.gif" width="900" alt="Grad-CAM baseline dan eye_mask"></p>

## Hasil

F1 makro, rata-rata ± simpangan baku 3 seed (42, 123, 2026) kecuali ditandai.

| Skenario | VGG16 MFED | VGG16 FFE | ResNet50 MFED | ResNet50 FFE | InceptionV3 MFED | InceptionV3 FFE |
|---|---|---|---|---|---|---|
| **Baseline** (citra utuh) | **0,898 ± 0,017** | 0,326 ± 0,023 | 0,840 ± 0,050 | 0,360 ± 0,024 | 0,772 ± 0,026 | 0,337 ± 0,019 |
| Eye mask (crop mata) | 0,834 ± 0,021 | 0,353 ± 0,003 | 0,797 ± 0,025 | 0,314 ± 0,002 | 0,713 ± 0,022 | 0,327 ± 0,011 |
| K2: tanpa fine-tuning | 0,701 ± 0,069 | 0,317 ± 0,027 | 0,717 ± 0,018 | 0,335 ± 0,028 | 0,631 ± 0,021 | 0,352 ± 0,009 |
| K4: tanpa augmentasi | 0,960 ± 0,003 | 0,326 ± 0,002 | 0,945 ± 0,011 | 0,309 ± 0,020 | 0,871 ± 0,027 | 0,346 ± 0,007 |
| K5: class weight + label smoothing | 0,889 ± 0,013 | 0,349 ± 0,013 | 0,817 ± 0,039 | 0,386 ± 0,014 | 0,770 ± 0,029 | 0,346 ± 0,014 |
| K6: fine-tune 60% lapisan | 0,919 ± 0,022 | 0,361 ± 0,009 | 0,891 ± 0,005 | 0,368 ± 0,026 | 0,770 ± 0,023 | 0,338 ± 0,014 |
| K3: InceptionV3 299 px (seed 42) | – | – | – | – | 0,728 | 0,333 |
| K14: regularisasi kuat (seed 42) | 0,818 | 0,319 | 0,639 | 0,353 | 0,684 | 0,334 |

**Efisiensi** (baseline seed 42, diukur saat mesin tidak menjalankan pekerjaan lain):

| | VGG16 | ResNet50 | InceptionV3 |
|---|---|---|---|
| Latensi CPU 4 thread | 122,6 ms | 41,7 ms | 36,7 ms |
| Latensi 1 / 2 / 8 thread (K7) | 446,9 / 229,3 / 93,3 ms | 116,6 / 65,0 / 41,3 ms | 90,1 / 54,6 / 36,2 ms |
| Parameter | 14,85 juta | 24,11 juta | 22,33 juta |
| Ukuran `.keras` / TFLite float16 | 56,7 / 28,3 MB | 92,6 / 45,9 MB | 86,2 / 42,6 MB |
| Waktu latih | 419,1 menit | 109,9 menit | 89,4 menit |

Ringkasan temuan:

- **VGG16 paling akurat di MFED, tetapi 3× lebih lambat.** ResNet50 dan InceptionV3 memberi latensi jauh lebih rendah. Uji McNemar menunjukkan perbedaan signifikan pada sebagian besar pasangan; VGG16 vs ResNet50 pada seed 42 tidak signifikan (p = 0,46).
- **Semua model turun tajam di FFE** (F1 sekitar 0,31–0,39, mendekati tebakan acak 3 kelas). Ini menunjukkan *domain shift*: kamera, pencahayaan, dan spesies FFE berbeda dari MFED.
- **Crop mata tidak meningkatkan akurasi**, walaupun Grad-CAM memperlihatkan perhatian model berpindah ke area mata.
- **K9:** tidak ada citra FFE yang identik atau hampir identik dengan MFED pada ambang pHash ≤ 4; jarak terdekat 8, median 16.
- **K10:** F1 FFE pada spesies air tawar (nila, mujair) dan 6 spesies laut sama-sama rendah. MFED berisi ikan mas dan ikan koki, jadi tidak ada spesies FFE yang pernah dilihat model.
- Konversi ke TFLite float16 tidak mengubah prediksi: kecocokan top-1 dengan Keras 100%, selisih skor maksimum 0,002.

## Aplikasi Android

Aplikasi **IkanSegar** menjalankan model TFLite di ponsel (LiteRT) dan menampilkan skor ketiga kelas. Model
diunduh dari [rilis GitHub](https://github.com/ahmdsyfk/klasifikasi-kesegaran-ikan/releases) repo ini lewat
`registry.json`, lalu inferensi berjalan *offline*. Aplikasi juga punya fitur pengambilan data primer (foto + label)
yang diunggah ke Supabase. Fitur ini disiapkan untuk validasi lapangan dan belum dipakai dalam penelitian ini.
Penjelasan lengkap ada di **[mobile/README.md](mobile/README.md)**.

| Pindai | Konfigurasi · Model | Tentang |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-pindai.png" width="220"> | <img src="docs/screenshots/04-konfigurasi-model.png" width="220"> | <img src="docs/screenshots/08-tentang-ciri-mata.png" width="220"> |

## Instalasi

Membutuhkan [uv](https://docs.astral.sh/uv/). Python 3.13 akan diunduh otomatis oleh uv.

```bash
uv sync                            # TensorFlow 2.21 + Keras 3.15.1 dan pustaka lain
uv run --group dev pytest -q       # cek instalasi
```

Pelatihan berjalan di CPU. Untuk GPU NVIDIA, gunakan Linux atau WSL2 (`uv sync --extra cuda`), karena TensorFlow
≥ 2.11 tidak mendukung GPU di Windows native.

## Menjalankan ulang

Pembagian data yang dipakai penelitian sudah tersedia di `data/splits/` (baseline) dan `data/splits_eye/`
(eye_mask) dengan path relatif. Untuk baseline cukup unduh dataset mentah lalu latih; untuk eye_mask jalankan
`roi` dulu agar citra crop mata terbentuk.

```bash
uv run fishfresh download                 # MFED (~3,7 GB) + FFE (~4.392 citra) dari Mendeley, cek checksum
uv run fishfresh prepare                  # (opsional) buat ulang split: verifikasi, dedup, 70:15:15
uv run --extra roi fishfresh roi          # crop mata OWLv2 (wajib untuk skenario eye_mask)
uv run fishfresh train                    # latih VGG16, ResNet50, InceptionV3 (2 fase)
uv run fishfresh evaluate                 # uji MFED + FFE
uv run fishfresh benchmark                # efisiensi CPU 4 thread
uv run fishfresh gradcam                  # visualisasi Grad-CAM
uv run fishfresh summarize                # tabel perbandingan + uji McNemar
# atau sekaligus untuk 3 seed:
uv run fishfresh all --seeds 42 123 2026
uv run fishfresh all -c configs/eye_mask.yaml --seeds 42 123 2026
uv run fishfresh all -c configs/skenario/k6_finetune_dalam.yaml --seeds 42 123 2026
```

Lain-lain:

```bash
uv run python scripts/analisis_k9_k10.py                                         # K9 & K10 dari prediksi tersimpan
uv run python scripts/buat_gif.py                                                # GIF di README
uv run python -m fishfresh.export_mobile -c configs/eye_mask.yaml --publish      # TFLite + rilis GitHub
uv run python -m fishfresh.export_mobile --refresh-registry                      # perbarui metrik registry saja
```

Opsi umum: `--archs vgg16 resnet50`, `--seeds 42 123 2026`, `-c configs/skenario/<file>.yaml`,
`--set train.batch_size=16 image_size=299`, `--exclude-ffe-overlap`.

## Struktur

```
configs/default.yaml        konfigurasi utama (baseline)
configs/eye_mask.yaml       skenario crop mata
configs/skenario/*.yaml     ablasi K2–K7, K14
src/fishfresh/
  data.py                   scan, verifikasi, SHA-256/pHash, dedup, split, tf.data
  eye_roi.py                deteksi mata OWLv2, crop + masker lingkaran, filter kualitas
  augment.py                rotasi, gamma, noise, perspektif, flip, kecerahan
  models.py                 VGG16/ResNet50/InceptionV3 + head, preprocess di dalam model
  train.py                  2 fase: feature extraction → fine-tuning
  evaluate.py               metrik makro, confusion matrix, per spesies (FFE), ΔF1
  efficiency.py             benchmark CPU di subprocess terisolasi
  gradcam.py                heatmap lapisan konvolusi terakhir
  summarize.py              rekap CSV + uji McNemar
  export_mobile.py          konversi TFLite, rilis GitHub, registry.json
data/splits/, splits_eye/   pembagian data per seed (CSV, path relatif)
data/processed/eye_roi/     kotak mata & metrik kualitas per citra (CSV)
mobile/                     aplikasi Android IkanSegar (Kotlin Multiplatform)
supabase/                   skema basis data data primer + uji RLS
outputs/<run>/seed<k>/<arch>/  model, kurva, metrik, prediksi, efisiensi, Grad-CAM (tidak di-commit)
```

## Lisensi data

MFED dan FFE berlisensi CC BY 4.0. Kutip DOI di atas saat menggunakannya.
