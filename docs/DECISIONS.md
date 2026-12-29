# Cotton - keputusan implementasi (awal)

## Status
Dokumen kerja untuk TODO 1-3. Keputusan security-critical di bawah sudah diputuskan untuk implementasi backend scaffold saat ini (masih perlu review sebelum production deployment).

## TODO 1 (UI/UX + cotton_ui)
- Sumber desain komponen: `apps/frontend/packages/cotton_ui`.
- Tema app: `CottonTheme` (cotton_ui) sebagai default.
- Lokalisasi: ARB/gen-l10n sebagai sumber utama (`lib/l10n`). `assets/lang/app_en.json` masih disinkronkan untuk kompatibilitas; dipensiunkan bertahap.
- Dashboard: redesign "Secure vault at a glance" diterapkan (cotton_ui cards/alerts/badges/empty state, copy localized EN/FR).

## TODO 2 (Logo)
- Sumber logo: `assets/logo.jpg` (root) -> `apps/frontend/assets/images/logo.png`.
- Konfigurasi: `icons_launcher.yaml`, `flutter_native_splash.yaml`, `pubspec.yaml`.
- Aset platform sudah diregenerasi via `icons_launcher` dan `flutter_native_splash`.

## TODO 3 (Backend / Sync / E2E)
### Prinsip keamanan (wajib)
- Backend **ciphertext-only**: hanya simpan metadata + payload terenkripsi (`cipherText`, `nonce`, `mac`, `algorithm`, jadwal, status).
- Backend **tidak boleh** menerima/menyimpan: plaintext note, PIN, raw secret key dekripsi.
- Client melakukan enkripsi/dekripsi lokal.
- `secretKey` lokal **tidak boleh** disync/dikirim mentah ke backend.

### Keputusan yang ditetapkan (implemented in backend scaffold)
- **Auth password KDF (final): Argon2id** (`hashlib`, pure Dart) dengan parameter versioned/self-describing (PHC string): Argon2id v=19, m=19456 KiB, t=2, p=1, hashLen=32, random 16-byte salt.
  - Kompatibilitas migrasi: verifikasi legacy `pbkdf2-sha256$...` dan legacy `sha256(salt:password)` tetap didukung saat login; hash di-*rehash* ke Argon2id setelah login sukses.
- **Session/token model:** access token Bearer random (hash SHA-256 disimpan di DB, TTL 15 menit) + refresh token random (hash SHA-256, TTL 30 hari).
  - **Refresh rotation policy:** rotate on refresh (refresh token baru diterbitkan, token lama di-revoke dengan `replaced_by`).
  - **Reuse detection:** replay refresh token yang sudah revoked+replaced => revoke session terkait (safety measure).
  - **Per-device/session management:** session record (`sessionId`, optional `deviceId`/`deviceName`, created/last_seen/expires/revoked). Refresh token terikat ke session.
  - **Logout:** revoke current session + refresh token terkait.
  - **Revocation endpoints:** `POST /api/auth/sessions/revoke-current`, `POST /api/auth/sessions/revoke-all`, `POST /api/auth/sessions/<id>/revoke`, `GET /api/auth/sessions`.
- **Sync (delta):** `GET /v1/sync/pull?since=<iso>&limit=` dan `POST /v1/sync/push` (juga alias `/api/sync/*`).
  - Pagination: `limit` (max 500), response `nextSince` + `hasMore`.
  - Urutan pull memakai waktu terima server (`received_at`, selalu naik), bukan `updatedAt` dari client, supaya perubahan yang terlambat diunggah (device offline) tetap sampai ke device lain. Cursor bersifat opaque bagi client.
  - Conflict resolution: **LWW (last-write-wins)** berdasarkan `updatedAt`; tie/older => conflict, server record authoritative. Tombstone (`deletedAt`) ikut tersync.
  - Push ulang record yang sama bukan konflik, walau envelope DEK-nya dibungkus ulang (nonce baru tiap push). Client juga tidak menerapkan "konflik" yang isinya sama persis.
  - **Recycle bin vs hapus permanen:** keduanya punya `deletedAt`; pembedanya urutan tanggal. `deletedAt` lebih baru dari `updatedAt` = di recycle bin (tetap tampil dan bisa dipulihkan di semua device); `updatedAt` lebih baru = dihapus permanen (baris lokal dihapus di semua device). Rilis lama memberi tanggal yang sama: dianggap recycle bin, kecuali note terjadwal yang sudah dibuka/kedaluwarsa. Client harus menjaga urutan ini pada setiap perubahan, dan server menggeser `deletedAt` bersama `updatedAt` saat clamp.
  - Setelah update, tiap device menarik semua note sekali lagi supaya note yang dulu terhapus keliru masuk ke recycle bin.
  - Client sync saat ada perubahan, saat app dibuka kembali, tiap 30 detik selama terlihat, dan lewat tarik-untuk-menyegarkan.
- **Sync pengaturan akun (PIN, nama, avatar):** `GET /api/settings?after=<revision>` dan `PUT /api/settings/<pin|name|avatar>`, tabel `user_settings`. Nilai dienkripsi di device dengan AMK (AES-256-GCM, AAD = nama pengaturan), jadi server tidak pernah menerima PIN, nama, atau gambar yang bisa dibaca. LWW berdasarkan `updatedAt`; yang lebih lama ditolak (409).
  - Nilai dari sebelum fitur ini ada: device yang pertama sync menang. Nama/avatar bawaan aplikasi tidak pernah menimpa pilihan user.
- **Username dan email:** email = identitas login (`login.username` di device, kolom `users.username` di server) dan belum bisa diubah. Username = bagian email sebelum @, tidak disimpan terpisah. Layar edit profil dihapus; nama depan/belakang yang pernah diisi tetap tersimpan dan ikut sync, tapi tidak ditampilkan. API memakai field `email`; `username` tetap diterima dan dikirim untuk aplikasi lama.
- **Update aplikasi Android:** `GET /api/app/android/latest` (publik) memberi versi, nomor build, dan alamat APK yang dirilis bersama image backend. Aplikasi membandingkan nomor build saat Profil dibuka dan saat aplikasi aktif lagi, lalu membuka unduhan di browser. Aplikasi tidak memasang APK sendiri, jadi tidak butuh izin `REQUEST_INSTALL_PACKAGES`; Android menolak APK dengan kunci tanda tangan lain.
  - Avatar maksimal 180 KB supaya muat dalam batas body 256 KB. Avatar kini disimpan per user, bukan per device.
  - Ownership per-user enforced; server menolak overwrite lintas user.
  - `updatedAt` future-skew di-clamp (max +5 menit) untuk mitigasi abuse clock skew.
- **ID strategy sync:** client-provided **string ID (UUID direkomendasikan)** sebagai identitas canonical sync untuk encryptbox; backend menerima string ID non-UUID legacy untuk kompatibilitas/migrasi. SQLite schema tetap TEXT PK (UUID-friendly).
- **Hardening scaffold (implemented):** in-memory rate limit (per IP + route bucket), CORS origin configurable via env, DB path configurable, env validation, safe logging default (tidak log body/ciphertext/secrets), startup schema migration additive.

### Implementasi saat ini (progress)
- `apps/backend` (Dart, shelf) + SQLite (`AppDb`, WAL).
- Auth DB-persisted: register/login/logout/refresh + session records + revocation endpoints.
- Pendaftaran wajib memakai email dengan format sah, divalidasi di aplikasi dan di backend (field API tetap `username`). Akun lama dengan username biasa tetap bisa login. Aplikasi mendaftar ke backend lebih dulu: bila ditolak, akun lokal tidak dibuat; bila backend tidak terjangkau, akun dibuat lokal dan didaftarkan saat login berikutnya.
- Verifikasi email (aktif bila `RESEND_API_KEY` dan `EMAIL_FROM` terisi): akun baru di server dibuat hanya setelah kode 6 digit yang dikirim ke email dimasukkan. Pendaftaran yang menunggu disimpan di `pending_registrations` (hash saja, dihapus setelah 24 jam), bukan di `users`, jadi akun lama tidak terpengaruh.
  - Kode terikat pada `verificationId` yang hanya diketahui perangkat pendaftar, sehingga orang lain yang mendaftarkan email yang sama tidak bisa memakai kode milik pemilik email.
  - Batas: kode berlaku 15 menit, 5 kali salah, jeda kirim ulang 1 menit, 5 email per alamat per jam, 20 permintaan kirim per IP per jam.
  - Akun yang dibuat saat offline tetap bisa dipakai di perangkat itu; kode diminta saat login online berikutnya, dan sinkronisasi baru jalan setelah terverifikasi.
  - Aplikasi versi lama yang belum mengenal verifikasi ditolak (403 `verification_required`) tanpa mengirim email.
- Password hashing: **Argon2id final** + legacy pbkdf2-sha256/sha256 verification & rehash-on-login.
- Middleware auth Bearer token untuk endpoint protect; ownership per-user enforced.
- Encryptbox CRUD ciphertext-only + delta sync pull/push + pagination + LWW conflict handling.
- Validasi penolakan field terlarang (`plaintext/note/pin/secretKey/key/message`, dll).
- Frontend: `CottonApiClient` selaras dengan kontrak backend auth/sync (Bearer access token + refresh rotation, session revocation, `/v1/sync/pull` + `/v1/sync/push`, guard field terlarang) + `CottonSyncService` local-first (delta pull/push, cursor `since`, LWW conflict apply, debounce/best-effort, trigger login/session-restore + mutasi lokal, manual "Sync now" di Profile).
- Sync ID mapping (frontend): local SQLite tetap int PK; remote sync ID = UUIDv4 acak per note, disimpan di `sync_remote_map`. ID lama yang diturunkan dari local ID (UUIDv5 `cotton.encryptbox.local.<id>` dan `local-<id>`) sama di semua device/user, jadi hanya diadopsi bila kunci note (atau ciphertext, jika tanpa envelope) cocok. Tidak mengirim `secretKey`.
- State sync (cursor, watermark push, AMK) dan row yang di-push dipisah per akun backend + user lokal. Session lama tanpa info akun perlu login ulang sekali.
- DB lokal frontend: migrasi additive v4 menambah `encryptbox.updatedAt` untuk LWW/cursor delta; data lama di-backfill best-effort.

## Backend - catatan lanjutan
Status: **scaffold ditingkatkan** (keputusan postponed utama sudah diimplementasikan). Belum production-ready.

Sudah diimplementasikan:
- Migrasi password KDF final ke Argon2id (format hash versioned/PHC) + legacy verify/rehash.
- Refresh token rotation policy + device/session management + revocation endpoint.
- Delta sync endpoint (`pull/push` by `updatedAt`), pagination, conflict resolution (LWW).
- Strategi ID sync: client-provided UUID/string ID (TEXT PK) diterima; kompatibel dengan ID string legacy.
- Hardening dasar: rate limit in-memory, CORS/config env, logging aman, catatan backup/migrasi.
- Integrasi client sync otomatis awal (frontend): auto trigger saat session restore/login lokal dan setelah mutasi encryptbox lokal (create/update/delete/restore) + manual sync; offline/error tidak memblokir UI.

Masih ditunda / perlu sebelum production:
- Desain E2E key lintas device (Step 6, v1 A1 diimplementasikan): `secretKey` lokal tidak boleh disync mentah.
  - AMK (Account Master Key) random 32-byte dibuat client-side sekali per akun, disimpan lokal (secure storage, local-only). Tidak pernah dikirim mentah.
  - Bundle kunci per-user (`user_key_bundles`, endpoint `GET/PUT /api/keys/bundle`): simpan hanya metadata KDF + `amk_nonce/cipher_text/mac` (AES-256-GCM). `kdf_name=pbkdf2-hmac-sha256` (frontend, via `cryptography`) + params + salt; backend menerima metadata ciphertext-only (whitelist alg).
  - Per-encryptbox envelope: `key_version`, `dek_wrap_alg`, `dek_wrap_nonce/cipher_text/mac` = DEK (kunci lokal note) dibungkus AMK (AES-256-GCM). Dikirim bersama sync push/payload encryptbox; server simpan hanya field terenkripsi.
  - Pull: jika row lokal ada -> update metadata/ciphertext; kunci note ikut diperbarui dari envelope (edit di device lain memakai kunci device itu), atau dipertahankan jika tanpa envelope. Jika row belum ada tapi envelope+AMK tersedia -> materialize row lokal (id lokal baru, kunci note didekripsi lokal saja, mapping remote->local persisten di SQLite v6). Jika tidak bisa didekripsi/envelope tidak ada -> safe skip.
  - Penyimpanan kunci note di device (SQLite v7, `NoteKeyVault`): tiap note punya DEK acak sendiri. DEK disimpan di kolom `wrappedKey`, dibungkus AES-256-GCM dengan kunci akun lokal (satu per user, hanya di secure storage, terpisah dari AMK supaya akun offline juga terlindungi). Kolom `secretKey` hanya untuk baris lama yang belum dimigrasi (`[]` = kosong). Format sync tidak berubah.
    - Nama algoritma note (`AesGcm`, `Chacha20`, `Xchacha20`) ditulis eksplisit di `CipherX.name`, tidak pernah dari nama class: build web release memendekkannya jadi `minified:Zd`. Note yang terlanjur tersimpan dengan nama itu dikenali dari panjang kunci + nonce saat baris dibaca, dan nama yang benar ikut tersimpan pada perubahan note berikutnya.
    - Migrasi jalan saat app start (`migrateNoteKeys`) dan bisa dilanjutkan: kunci akun disimpan lalu dibaca ulang, tiap DEK dibungkus lalu dibuka ulang, baru kunci lama dikosongkan. Kunci global lama (`SECRET_KEY` di Hive) dihapus paling akhir. Isi note lama tidak dienkripsi ulang.
    - "Generate new key" membungkus ulang semua DEK; kunci lama dibuang pada start berikutnya. UI hanya menampilkan sidik jari kunci.
    - Kunci akun hilang: note yang pernah sync ditarik ulang dari server, note yang belum pernah sync tidak bisa dipulihkan. Note yang kuncinya tidak bisa dibuka tidak pernah di-push. Secure storage yang gagal sementara menghentikan sync, bukan dianggap hilang.
    - Web: tiap tab adalah salinan aplikasi sendiri, jadi perubahan kunci akun antre lewat Web Locks (`TabLock`). `localStorage` dari tab lain baru terlihat sesaat kemudian (di Chrome < 20 ms), jadi sebelum kunci akun dibuat atau ditimpa vault menunggu 100 ms lalu membaca ulang.
    - Web, sesi dan sync: refresh token hanya berlaku sekali dan server mencabut seluruh sesi bila token lama dipakai lagi. Karena itu hanya satu tab yang boleh refresh (`TabLock`), token baru langsung disimpan, dan tab lain mengambil token itu. Sync juga antre antar tab. Saat aplikasi aktif lagi, daftar note dimuat ulang dan sync dijadwalkan; tab web juga ikut keluar bila sesi diakhiri di tab lain.
  - Tanggal note (`scheduleAt`, `latestDecryptionAt`, `deletedAt`) disimpan dan dikirim dalam UTC, dipakai dalam waktu lokal. Versi lama mengirim jam lokal tanpa zona dan server membacanya dalam zonanya sendiri, sehingga jadwal bergeser di device lain. Baris lama di device dibaca sebagai jam lokal; jadwal yang sudah telanjur bergeser di server tidak bisa dikenali.
  - Login di device baru: bila username belum ada di device, kredensial diverifikasi ke `POST /api/auth/login`, lalu user lokal dibuat. Jalur ini tidak pernah mendaftarkan akun baru dan butuh koneksi. Username yang sudah ada di device tetap diverifikasi lokal.
  - Trigger: saat login/register (password diketahui) best-effort fetch/create/unwrap bundle dan cache AMK lokal; restore session memuat AMK dari secure storage. Offline/error tidak memblokir auth lokal.
  - Belum: rotasi AMK/password-change rewrap, multi-device recovery UX, Argon2id di frontend (saat ini PBKDF2-HMAC-SHA256; upgradeable via bundle metadata).
- Rate limit terdistribusi / reverse-proxy-aware yang lebih kuat, audit log terstruktur, metrics/tracing.
- Deploy produksi: TLS/secret manager, backup terjadwal teruji, migrasi ke Postgres bila perlu, monitoring/alerting.
- Review parameter Argon2id terhadap kapasitas server produksi (kalibrasi cost factor).

## Backend hardening follow-up (implemented in code, this pass)
- Rate limit refactor: pluggable store interface (RateLimitStore) + in-memory default + Redis fixed-window store (REDIS_URL, RATE_LIMIT_STORE=redis) for multi-instance-safe counters. Keying includes explicit prefix + client IP + bucket + window slot. Fail-open configurable (RATE_LIMIT_FAIL_OPEN).
- Production hardening: structured JSON request logging option (LOG_FORMAT=json, no secrets/bodies/tokens/ciphertext), safe metrics endpoint (GET /metrics, optional METRICS_TOKEN) with counters (requests/status/401/403/409/429/5xx/sync conflicts), request timeout (REQUEST_TIMEOUT_SECONDS, 504), graceful shutdown (SIGINT/SIGTERM where supported), tighter prod config validation (APP_ENV=production rejects wildcard CORS, validates Redis config).
- Key bundle lifecycle: PUT /api/keys/bundle supports password-change rewrap (same version, new KDF/wrap metadata + new ciphertext bundle) and AMK rotation (version+1, previous_version, 
otated_at). Version downgrade rejected (409). Ciphertext-only; raw AMK/DEK/KEK/password never accepted.
- Ops safety: SQLite backup/restore PowerShell scripts (pps/backend/scripts/backup_db.ps1, 
estore_db.ps1), README migration/startup notes, "/ready" retained.

Still requires external infra/ops (not fully solvable in code only):
- Managed Redis deployment/HA/TLS/auth (code supports Redis URL; infra must provide it).
- Distributed tracing/centralized log sink/alerting dashboards.
- TLS termination/reverse proxy config and real proxy client-IP policy in deployment.
- Scheduled/verified backups to off-host storage + restore drills.
- Postgres migration for multi-node durable primary store (currently SQLite single-node).
- Stronger production secret management and key-rotation operational runbooks.


