# Cotton Landing Page

Static marketing landing page for Cotton (encrypted notes vault).

## Stack
- Vite + vanilla HTML/CSS/JS

## Run locally
```bash
npm install
npm run dev
```

## Build
```bash
npm run build
npm run preview
```

## Web app at `/app/`
The "Log in" buttons open `/app/`, the Flutter web build of `apps/frontend`. CD copies it to `public/app`, which is not committed. To try it locally, run this from `apps/frontend`, then build the landing page:
```bash
flutter build web --release --csp --base-href /app/ --no-web-resources-cdn --web-content-hash \
  --dart-define=COTTON_API_BASE_URL=http://localhost:8080
rm -rf ../landing_page/public/app
cp -r build/web ../landing_page/public/app
bash ../../deploy/fingerprint-web.sh ../landing_page/public/app
```
The hash in the file names makes every release load its own code: Cloudflare tells browsers to keep `.js`, font and image files for 4 hours, whatever `nginx.conf` asks for. Only `index.html` is always fetched again. `sqflite_sw.js` keeps its name because tabs share one database worker per URL.

## Notes
- "Get Cotton" buttons scroll to the `#get-cotton` section, the only place that links to `/downloads/cotton.apk`. CD bundles the APK; it is not in the repo, so the link is a 404 locally.
- The footer "Source", "Privacy policy" and "Contact" links are still placeholders — update them before launch.
- Copy and security claims should be reviewed against the current product behavior (especially sync/recovery/platform availability).
- Brand assets are copied from the repo (`assets/logo.jpg`, `apps/frontend/assets/images/logo.png`).
