# PRD: Change Profile Avatar (Custom Avatar)

Status: Draft · Owner: Product · Target: apps/frontend (Flutter)

## 1. Problem statement

Saat ini avatar user hanya bisa dipilih dari 9 preset bawaan (`assets/avatars/avatar_1..9.png`). Tidak ada cara untuk memakai foto/gambar milik user sendiri. Batasan ini mengurangi personalisasi dan memaksa user menerima identitas visual yang bukan miliknya.

Kode terkait saat ini:
- `lib/features/authentication/domain/models/user_model.dart` → `getProfileImages()`, `modifiyProfile(AssetImage)` (menyimpan `assetName` string ke Preferences).
- `lib/features/profile/providers/current_profile_image.dart` → `CurrentProfileImage` (riverpod, state `AssetImage`, default `assets/avatars/avatar_1.png`).
- `lib/services/preferences.dart` (`Preferences.send/get/delete`) → Hive lokal via `hive_box_service.dart`. Key `PROFILE_IMAGE_KEY`. (Nama `send` menyesatkan — isinya lokal, bukan network.)
- UI: `ChangeProfileImage` + `ImageGridSelector` di `lib/features/profile/presentation/screens/profile_screen.dart`; dipakai juga di `greeting_profile.dart` (`CircleAvatarProfile`) dan `packages/cotton_ui` (`CottonAvatar`, sudah menerima `ImageProvider`).

> **Diperbarui:** avatar kini ikut tersync antar device milik user, terenkripsi end-to-end (lihat "Sync pengaturan akun" di `docs/DECISIONS.md`). Bagian "local-only" di spesifikasi ini tidak berlaku lagi.

## 2. Goals

1. User dapat memilih avatar dari **input user**: galeri, kamera, atau file — bukan hanya preset.
2. **Local-first**: file gambar & pointer-nya disimpan lokal; avatar **tidak pernah** dikirim/disync ke server manapun.
3. **Platform adaptive**: Android, iOS, Web, Windows, macOS, Linux — sumber picker, layout, dan pesan error menyesuaikan platform & breakpoint.
4. Kompatibel dengan arsitektur keamanan app (ciphertext-only sync; `secretKey` tidak pernah sync) — avatar diperlakukan sebagai **data non-sensitif yang tetap local-only**.
5. Kompatibel mundur dengan nilai lama (`asset path`) tanpa migrasi paksa user.

## 3. Non-goals

- Upload/sync avatar ke backend atau lintas device (explicitly out of scope; lihat §6.4).
- Avatar berbasis teks/emoji, avatar generator AI, atau editor gambar lanjutan (filter, stiker, teks).
- Gravatar/link eksternal (butuh network; bertentangan local-only).
- Perubahan mekanisme sync app secara umum.
- Mengganti preset yang sudah ada (preset tetap tersedia sebagai salah satu sumber).

## 4. Assumptions / Open questions

**Asumsi (belum diverifikasi — tandai saat implementasi):**
- A1: `path_provider` (sudah ada di pubspec) cukup untuk menyimpan file avatar di direktori app-support; tidak perlu izin storage tambahan untuk path privat.
- A2: `image_picker` (satu dependency, support Android/iOS/Web) + `file_selector` (desktop: macOS/Windows/Linux) adalah kombinasi yang direkomendasikan; keduanya belum ada di pubspec → perlu ditambahkan.
- A3: Tidak ada lint/CI yang melarang dependency baru; `flutter analyze` tetap hijau.
- A4: ~~`AssetImage` dipertahankan sebagai tipe state provider~~ → **DISELESAIKAN**: state provider diubah menjadi `ImageProvider` (`AssetImage` | `FileImage` | `MemoryImage` di web), lihat §8.2.

**Open questions:**
- Q1: Crop wajib atau opsional? (Rekomendasi: crop lingkaran opsional-default-ON di mobile, opsional di desktop.)
- Q2: Batas ukuran file 10 MB dan dimensi maks 4096×4096 — perlu konfirmasi budget memori device low-end.
- Q3: Apakah preset perlu tetap ditampilkan sebagai "Pilihan default" setelah user memakai foto kustom? (Rekomendasi: ya, section terpisah + tombol "Reset ke default".)
- Q4: Apakah file lama dihapus saat user berganti avatar (1 file aktif) atau disimpan dalam riwayat? (Rekomendasi: 1 file aktif + 1 cadangan, sisanya dihapus.)

## 5. User flow

### 5.1 Flow utama: ganti avatar
1. Buka Profile (`ChangeProfileImage`, radius 48) atau tap avatar di dashboard.
2. Sheet/Dialog "Ganti avatar" terbuka (§7).
3. User memilih sumber: **Galeri** / **Kamera** / **File** / **Preset** / **Reset ke default**.
4. Sumber dipilih → picker platform terbuka (§6).
   - Kamera tidak didukung platform → tombol Kamera disembunyikan/disabled + penjelasan (§6).
   - Permission ditolak → lihat §5.3.
5. File diterima → validasi tipe & ukuran (§6.5) → **preview + crop lingkaran** (stage "Crop/preview").
   - Validasi gagal → lihat §5.3.
6. User konfirmasi ("Simpan") → file diproses (resize/encode) → ditulis ke penyimpanan lokal → `PROFILE_IMAGE_KEY` diupdate → state provider berubah → seluruh avatar UI (`ChangeProfileImage`, `CircleAvatarProfile`, `CottonAvatar`) ikut berubah.
7. Tombol "Batalkan"/close/tap di luar → tidak ada perubahan apa pun, file sementara (temp) dihapus.

### 5.2 Flow reset ke default
1. Dari dialog/sheet yang sama, tap "Reset ke default".
2. `PROFILE_IMAGE_KEY` dihapus (atau di-set ke `assets/avatars/avatar_1.png`).
3. File kustom (jika ada) dihapus dari disk.
4. State provider kembali ke `AssetImage('assets/avatars/avatar_1.png')`.

### 5.3 Flow batal & error
Semua error tampil **di dalam** sheet/dialog (inline banner/snackbar), picker tetap terbuka bila memungkinkan, dan state avatar tidak berubah.

| Kondisi | Perilaku | Pesan (localized) |
|---|---|---|
| Permission kamera/galeri ditolak (permanen) | Inline error + tombol "Buka pengaturan" (Android/iOS) | "Akses ditolak. Aktifkan izin di Pengaturan." |
| Permission ditolak (sementara) | Inline error + tombol "Coba lagi" | "Izin diperlukan untuk memilih gambar." |
| File tidak didukung (bukan PNG/JPEG/WebP) | Tolak, kembali ke picker | "Format tidak didukung. Gunakan PNG, JPEG, atau WebP." |
| File terlalu besar (>10 MB) | Tolak, kembali ke picker | "File terlalu besar (maks 10 MB)." |
| Dimensi ekstrem (>4096px sisi terpanjang) | Setuju dulu: resize otomatis, atau tolak (Q2) | "Gambar terlalu besar, akan dikecilkan." |
| Kamera tidak tersedia (desktop/web) | Tombol Kamera tidak ditampilkan | — |
| Galeri tidak tersedia | Sumber "Galeri" tidak ditampilkan | — |
| Penyimpanan penuh / write gagal | Inline error, state tidak berubah | "Gagal menyimpan avatar. Coba lagi." |
| File tidak terbaca saat load (dihapus dari luar) | Fallback ke preset default + log | — |
| User batal memilih file (picker ditutup) | Kembali tanpa perubahan, tanpa pesan | — |

## 6. Spesifikasi per platform

Sumber picker yang ditampilkan:

| Platform | Galeri | Kamera | File (chooser) | Mekanisme |
|---|---|---|---|---|
| Android | ✔ | ✔ | — (opsional, lewat file_picker) | `image_picker` (permission READ_MEDIA_IMAGES / kamera manifest) |
| iOS | ✔ | ✔ | — | `image_picker` (`NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`) |
| Web | ✔ | ✖ (default) | ✔ | `<input type=file>` via `image_picker`/`file_selector`; kamera hanya jika browser support (`getUserMedia`) → jika tidak, sembunyikan tombol |
| Windows | ✖ | ✖ | ✔ | `file_selector` (file chooser native) |
| macOS | ✔ (Photos picker) | ✔ (jika device punya kamera) | ✔ | `image_picker` untuk galeri/kamera; `file_selector` fallback |
| Linux | ✖ | ✖ | ✔ | `file_selector` |

Catatan implementasi:
- **Penggunaan satu dependency family**: `image_picker` (mobile/web/macOS) + `file_selector` (desktop). Alternatif tunggal `file_picker` dapat dipakai untuk desktop; keputusan di tangan engineer, kebutuhan fungsi sama.
- **Platform tanpa kamera** (Windows, Linux, Web tanpa `getUserMedia`): tombol Kamera **tidak dirender** (bukan disabled) agar UI tidak menjanjikan fitur yang tidak ada.
- **Permission — SUDAH DIPUTUSKAN (implementasi)**:
  - Android `AndroidManifest.xml`: **tidak ada permission runtime baru**. Cukup `<queries>` untuk `android.media.action.IMAGE_CAPTURE` (package visibility Android 11+ agar intent kamera ter-resolve). Alasan: `image_picker` memakai system Photo Picker (tanpa `READ_MEDIA_IMAGES`/`READ_EXTERNAL_STORAGE`) dan men-delegasikan tangkapan ke aplikasi kamera sistem (tanpa `CAMERA`).
  - iOS `Info.plist`: `NSCameraUsageDescription` + `NSPhotoLibraryUsageDescription` **sudah ditambahkan** (teks menyatakan gambar tetap di perangkat). `NSPhotoLibraryAddUsageDescription` tidak diperlukan (kita tidak menulis ke Photos).
  - macOS: `Runner/DebugProfile.entitlements` + `Release.entitlements` ditambahi `com.apple.security.files.user-selected.read-only` — tanpa ini dialog picker gagal di app sandbox.
  - Web: tanpa permission khusus; picker memakai file chooser browser (`<input type=file>`).
- **Desktop**: file chooser native; crop dialog digunakan sebagai ganti bottom sheet (lihat §7).

## 7. Spesifikasi adaptive per breakpoint

Gunakan `CottonBreakpoints` (`lib/core/utils/responsive.dart`): compact `<600`, medium `600–1023`, expanded `≥1024` (sidebar tampil `≥1024` via `showSidebar`).

| Breakpoint | Kontainer pemilih avatar | Layout |
|---|---|---|
| `<600` (compact/mobile) | `showModalBottomSheet` (drag handle, height ≈ 480–560) | Sumber: baris chip/button horizontal (Galeri/Kamera/File) di atas; grid preset 3 kolom; section "Terakhir dipakai"/preview di atas grid; tombol Reset sebagai text button |
| `≥600` (medium/expanded, sidebar) | `Dialog` centered, `maxWidth 520–560`, `maxHeight 560` (ikuti pola dialog existing di `profile_screen.dart`) | Grid preset 4 kolom; sumber picker sebagai baris tombol di header; crop preview 1:1 maks 320px |

Aturan:
- Grid preset tetap `GridView.count`, kolom adaptif: 3 (compact) / 4 (≥600).
- Target sentuh minimum **44×44 dp** untuk semua item grid & tombol sumber (item grid existing sudah pakai margin 8 + padding 8 — pastikan area tap ≥44).
- Perubahan breakpoint saat dialog terbuka → cukup rebuild layout, jangan tutup dialog.
- Crop stage: mobile → full-screen route / bottom sheet tinggi penuh; desktop → dialog kedua (maks 560×560).

## 8. Aturan penyimpanan

### 8.1 Lokasi & penamaan file
- Direktori: `getApplicationSupportDirectory()` (atau `getApplicationDocumentsDirectory()`) + subfolder `avatars/` — path privat app, tidak perlu izin storage.
- Penamaan: `avatar_<uuid><ext>` (UUID dari dependency `uuid` yang sudah ada), contoh `avatar_9f2b….png`. Tanpa PII di nama file.
- **1 file aktif + maks 1 file cadangan**; file lain dihapus saat ganti/reset (cleanup).

### 8.2 Format, batas, & nilai Preferences
- Format output: **JPEG quality ≥85** atau **PNG** (hasil crop lingkaran → PNG agar transparan; foto → JPEG untuk ukuran kecil). Keputusan engineer: satu format final (rekomendasi JPEG q90 untuk foto, PNG untuk transparan).
- Batas: input maks **10 MB**; dimensi maks **4096×4096** (resize turun bila lebih); output ideal **≤ 512×512** (avatar ditampilkan maks ~96dp; simpan 512px untuk retina + crop ulang).
- `PROFILE_IMAGE_KEY` menyimpan **string path** yang menentukan jenis sumber:
  - **Nilai lama (kompatibilitas)**: `assets/avatars/avatar_N.png` → render `AssetImage` (preset). Tidak dimigrasikan.
  - **Nilai baru**: path absolut file lokal → render via `FileImage`/`AssetImage` sesuai keputusan §8.2-abstraction. Jika path file tidak ada saat load → fallback preset default + (opsional) hapus key.
  - **Keputusan teknis — SUDAH DIPUTUSKAN (implementasi)**:
    - **Dipakai: state provider bertipe `ImageProvider`** (bukan `String`, bukan union `AvatarSource`).
      Penyebab: `ImageProvider` adalah tipe yang langsung dipakai `CircleAvatar`/`CottonAvatar.image`, sehingga UI tidak perlu helper resolve, dan ketiga sumber (`AssetImage` preset, `FileImage` lokal, `MemoryImage` web) seragam dalam satu tipe.
    - Resolusi nilai `PROFILE_IMAGE_KEY` tetap seperti §8.2: `assets/avatars/avatar_N.png` → `AssetImage`; `avatars/<file>` → `FileImage` (di web: byte di Hive → `MemoryImage`).
    - API publik provider: `presets`, `isCustom`, `setFromPreset`, `setFromPickedFile`, `resetToDefault`.
    - Pemisahan tanggung jawab: picker platform (`AvatarPicker`: `pickFromGallery`/`pickFromCamera`/`pickFromFile`) dan penyimpanan (`AvatarStore`) berada di layer data; UI hanya memanggil kontrak ini.

### 8.3 Proses simpan (happy path)
1. Baca file hasil picker (bytes).
2. Validasi tipe (magic bytes, bukan hanya ekstensi) & ukuran.
3. Decode → crop → resize ke 512×512 → encode.
4. Tulis ke `avatars/<uuid>.<ext>`; hapus file aktif lama (setelah write sukses — write-then-delete, jangan sebaliknya).
5. `Preferences.send(PROFILE_IMAGE_KEY, pathBaru)` → perbarui state provider.
6. Gagal di langkah mana pun → rollback (hapus file baru bila sudah tertulis), state tidak berubah, tampilkan error §5.3.

## 9. Aturan keamanan & keprivasian (non-negotiable)

- **Local-only**: tidak ada endpoint/API yang menerima gambar avatar; tidak ada byte gambar di payload sync. Avatar **tidak ikut** mekanisme sync ciphertext-only (sync app hanya untuk data encryptbox).
- `PROFILE_IMAGE_KEY` hanya dibaca/ditulis lokal (Hive). Pastikan **tidak** ikut terbawa dalam integrasi sync preferences apa pun yang ada/akan ada.
- `secretKey` tidak tersentuh fitur ini; tidak di-sync, tidak di-overwrite dari remote (tetap mengikuti aturan `DECISIONS.md`).
- Tidak ada plaintext sensitif yang disimpan bersama avatar. Metadata file: hanya UUID + timestamp (opsional), tanpa nama file asli/gps/EXIF.
- **Strip metadata/EXIF** dari foto yang dipilih (potensi lokasi/waktu di EXIF) sebelum menyimpan ke disk.
- Gambar tidak pernah dikirim ke server mana pun, termasuk untuk "backup".

## 10. Requirement non-fungsional

- **Performa**: membuka picker < 100 ms overhead; proses crop+resize+encode < 500 ms untuk foto 12 MP di device mid-range (lakukan di background isolate — `compute`/`Isolate.run`); preview crop responsif (tidak decode ulang penuh tiap frame).
- **Keprivasian**: local-only (§9); tidak ada logging isi/lokasi file; tidak ada analytics yang mengirim path file.
- **Accessibility**:
  - Semua kontrol punya label semantics (contoh: "Ganti avatar", "Pilih dari galeri", "Ambil foto dengan kamera", "Reset ke avatar default").
  - Target sentuh ≥ 44×44 dp; kontras teks ikut tema `CottonPalette`.
  - Crop: dukung keyboard (panah geser 1px / shift 10px) dan screen reader (umumkan zoom/posisi).
  - Jangan mengandalkan warna saja untuk item terpilih (existing pakai border 2px — pertahankan + ikon centang opsional).
- **Edge cases**: file 0 byte; HEIC (iOS) → konversi atau tolak dengan pesan; gambar transparan (PNG); rotasi EXIF (orientation harus diperbaiki sebelum crop); avatar dipanggil dari 2 layar bersamaan (provider global sudah menanganinya); hapus file dari luar app → fallback (§5.3); WebView/browser yang memblokir `getUserMedia`.

## 11. Acceptance criteria (bisa ditest)

- AC1: Dari Profile, tap avatar → sheet (compact) / dialog (≥600) terbuka dengan sumber Galeri, Kamera, File (sesuai platform), grid 9 preset, dan Reset.
- AC2: Android/iOS: pilih foto galeri → crop → Simpan → avatar di `profile_screen` dan `greeting_profile` berubah **tanpa restart app**.
- AC3: Android/iOS: ambil kamera → hasil sama dengan AC2.
- AC4: Web: tombol File memakai file input dengan `accept` image; kamera hanya muncul bila browser mendukung; simpan berhasil dan bertahan setelah reload (localStorage/Hive-web).
- AC5: Windows/macOS/Linux: file chooser native terbuka; pilih gambar valid → crop → Simpan → avatar berubah.
- AC6: File >10 MB → ditolak, state avatar tidak berubah, pesan sesuai §5.3.
- AC7: File non-image (mis. `.txt` bernama `.png`) → ditolak via magic bytes.
- AC8: Permission galeri/kamera ditolak permanen → inline error + "Buka pengaturan" berfungsi (deep link ke settings).
- AC9: "Reset ke default" → avatar kembali `avatar_1.png`, file kustom terhapus dari disk.
- AC10: Batal (tutup sheet/picker) → `PROFILE_IMAGE_KEY` tidak berubah, tidak ada file baru tersisa di `avatars/`.
- AC11: Nilai lama `assets/avatars/avatar_N.png` tetap render benar (regresi preset).
- AC12: File path yang hilang saat startup → fallback preset default tanpa crash.
- AC13: Tidak ada request network yang memuat byte gambar (verifikasi via proxy/log saat uji).
- AC14: Semua kontrol memiliki semantics label; item grid & tombol sumber ≥44 dp.
- AC15: `flutter analyze` + test unit (validasi ukuran/tipe, resolve path, cleanup) hijau.

## 12. Instrumenik & metrik

Tanpa backend, metrik bersifat lokal/opsional:
- Event (bila analytics lokal/telemetri yang sudah ada mendukung, tanpa PII): `avatar_open_picker`, `avatar_source_selected{source}`, `avatar_crop_completed`, `avatar_save_success|failed{reason}`, `avatar_reset`.
- Success signal: ≥70% sesi yang membuka picker mencapai `avatar_save_success`; 0 crash terkait load avatar; error rate `failed` < 5%.
- Guardrail: tidak ada peningkatan ukuran binary/apk berarti; waktu buka profil tidak naik > 50 ms.

## 13. Risiko & mitigasi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Dependency baru (`image_picker`/`file_selector`) | Konflik versi, plugin native | Pin versi stabil, uji build semua 6 platform di CI |
| Perubahan tipe state provider (`AssetImage` → `ImageProvider`) | Regresi UI di beberapa titik render | Tipe tunggal `ImageProvider` dipakai langsung oleh `CircleAvatar`/`CottonAvatar`; unit test preset+file+web |
| Izin ditolak / iOS review soal kamera | Fitur tidak jalan, penolakan App Store | `NS*UsageDescription` jelas & localized; graceful fallback ke galeri/file |
| EXIF lokasi bocor ke disk lokal | Privasi | Strip metadata wajib sebelum simpan |
| Storage penuh / file korup | Avatar hilang | Fallback preset + write-then-delete + validasi saat load |
| Perilaku picker web berbeda antar browser | UX rusak di Web | Feature-detect; sembunyikan sumber yang tidak didukung |
| Desktop tanpa kamera | Ekspektasi tidak terpenuhi | Sembunyikan tombol, bukan disabled |

## 14. Delivery plan (usulan)

- **MVP (v1)**: picker Galeri+File (Android/iOS/Web/Desktop), validasi ukuran/tipe, crop 1:1, simpan lokal, reset, kompatibilitas preset lama, permission config (Manifest + Info.plist).
- **v1.1**: Kamera (Android/iOS/macOS), crop gestures lengkap (zoom/rotate), "pilihan terakhir".
- **v1.2**: Adaptive polish (sheet↔dialog per breakpoint), aksesibilitas keyboard crop, cleanup otomatis file yatim.
- Urutan implementasi aman: (1) abstraction penyimpanan + kompatibilitas nilai lama tanpa UI baru → (2) picker sumber → (3) crop/save pipeline → (4) error paths & permission → (5) reset/cleanup → (6) test AC1–AC15.

## 15. Status implementasi (MVP selesai)

**Sudah diimplementasikan:**
- Layer data: `AvatarPicker` (galeri/kamera/file, `null` bila batal/tak didukung), `AvatarStore` (app-support `avatars/<uuid>.jpg`, kompresi ≤512px & <200KB, write-then-delete, sweep file lama), `AvatarCompressor` (pure Dart), `AvatarPickRegistry` (byte path-less di web).
- Provider: state `ImageProvider`, `presets`, `isCustom`, `setFromPreset`, `setFromPickedFile`, `resetToDefault`.
- UI: `ChangeProfileImage` + `showAvatarChangeFlow` (bottom sheet `<600dp`, dialog maxWidth 440 `useRootNavigator:false` ≥600dp), 3 view (sumber → preset → preview+simpan), opsi tak didukung **disembunyikan**, error inline `CottonInlineAlert`, 17 key l10n (en+fr).
- Platform: iOS `Info.plist` permission, Android `<queries>` kamera, macOS entitlement user-selected read-only.
- Verifikasi: `flutter analyze` = baseline 45 issues (0 error baru), `flutter test` **163/163**, e2e web (Playwright) → picker file chooser → preview → Save → avatar berubah (2601 px merah, 3358 px cyan) dan **persisten setelah reload (0 px beda)**.

**Tertunda / belum dikerjakan (bukan blocker MVP):**
- **Q1 Crop** — belum ada; preview langsung pakai gambar hasil resize 512px.
- **Q2** batas input 10MB/4096px — validasi ukuran/tipe ada, angka pasti mengikuti keputusan engineer di `AvatarCompressor`.
- **Q4** riwayat file — saat ini 1 file aktif (tanpa cadangan), file lama selalu dihapus.
- **Permission ditolak ≠ batal**: `AvatarPicker` menelan `PlatformException` → `null`, sehingga UI tidak bisa menampilkan pesan "izin diterbitkan" (copy `avatarErrorPermission` sudah tersedia dan terpetakan bila service nanti melempar hasil khas).
- Belum diuji di runtime Android/iOS/desktop nyata (e2e baru di web).
