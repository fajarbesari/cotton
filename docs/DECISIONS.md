# Cotton - keputusan implementasi (awal)

## Status
Dokumen kerja untuk TODO 1-3. Keputusan keamanan/sync di bawah harus dikonfirmasi sebelum production.

## TODO 1 (UI/UX + cotton_ui)
- Sumber desain komponen: `apps/frontend/packages/cotton_ui`.
- Tema app: `CottonTheme` (cotton_ui) sebagai default.
- Lokalisasi: ARB/gen-l10n sebagai sumber utama (`lib/l10n`). `assets/lang/app_en.json` masih disinkronkan untuk kompatibilitas; dipensiunkan bertahap.
- Dashboard: redesign "Secure vault at a glance" diterapkan (cotton_ui cards/alerts/badges/empty state, copy lokalized EN/FR).

## TODO 2 (Logo)
- Sumber logo: `assets/logo.jpg` (root) -> `apps/frontend/assets/images/logo.png`.
- Konfigurasi: `icons_launcher.yaml`, `flutter_native_splash.yaml`, `pubspec.yaml`.
- Aset platform sudah diregenerasi via `icons_launcher` dan `flutter_native_splash`.

## TODO 3 (Backend / Sync / E2E)
### Prinsip keamanan (wajib)
- Backend **ciphertext-only**: hanya simpan metadata + payload terenkripsi (`cipherText`, `nonce`, `mac`, `algorithm`, jadwal, status).
- Backend **tidak boleh** menerima/menyimpan: plaintext note, PIN, raw secret key dekripsi.
- Client melakukan enkripsi/dekripsi lokal.

### Keputusan yang perlu ditetapkan
- **Auth (production)**: migrasi final ke Argon2id (disarankan) untuk password; tambah refresh-token/rotation policy dan revocation device-level.
- **Kunci E2E**: `secretKey` lokal saat ini tidak boleh disync mentah. Pilihan: turunkan key dari master secret/PIN dengan KDF + salt per-user/per-note; atau model device key dengan envelope encryption.
- **Sync**: conflict resolution (last-write-wins + version/updatedAt), endpoint pull/push delta, pagination, dan strategi ID (UUID client) karena local DB saat ini integer ID.
- **Storage/deploy**: migrasi/backup policy, environment config produksi.

### Implementasi saat ini (progress)
- `apps/backend` (Dart, shelf) + SQLite (`AppDb`).
- Auth DB-persisted: register/login/logout, session token random disimpan sebagai hash di SQLite, token punya expiry (default 7 hari).
- Password hashing ditingkatkan ke PBKDF2-HMAC-SHA256 (pure Dart, scaffold upgrade) + verifikasi kompatibel dengan hash sha256 lama.
- Middleware auth Bearer token untuk endpoint encryptbox; ownership per-user enforced (user hanya bisa akses box miliknya).
- Encryptbox CRUD SQLite (ciphertext-only) + validasi penolakan field terlarang (`plaintext/note/pin/secretKey`) + field `updatedAt` untuk dasar sync.
- Frontend: `CottonApiClient` (ciphertext-only, menolak field terlarang) + provider + `CottonSyncService` scaffold (local-first, belum auto-wired; butuh keputusan ID mapping/conflict).
- Belum: Argon2id final, refresh-token rotation, delta sync/version conflict penuh, integrasi sync otomatis ke flow lokal.

## Backend - ditunda (catatan)
Status: **DITUNDA** (fokus ke frontend/local-first dulu). Jangan lanjutkan backend produksi sampai ada keputusan/slot kerja.

Yang sudah ada (cukup untuk scaffold/dev): auth DB+token expiry+refresh rotation dasar, ownership per-user, encryptbox CRUD ciphertext-only, `updatedAt`, validasi field terlarang.

Yang ditunda:
- Migrasi password KDF final ke Argon2id (format hash sudah versioned).
- Refresh token rotation policy lanjutan + device/session management + revocation endpoint.
- Delta sync endpoint (`pull/push` by `updatedAt`/version), pagination, conflict resolution (last-write-wins/versioning).
- Strategi ID sync final (UUID client) dan migrasi mapping local-int-id.
- Hardening produksi: rate limit, CORS/config env, logging/audit aman, backup/migrasi DB, deployment.
- Integrasi client sync otomatis ke flow lokal (tetap local-first, ciphertext-only, tanpa sync `secretKey`).
