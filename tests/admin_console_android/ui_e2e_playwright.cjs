const { chromium } = require('C:/Users/fajar/AppData/Local/npm-cache/_npx/e41f203b7505f1fb/node_modules/playwright');
const fs = require('fs');
const path = require('path');
const outDir = 'D:/Project/cotton/tests/admin_console_android/screenshots';
fs.mkdirSync(outDir, { recursive: true });

const BASE_WEB = process.env.ADMIN_WEB_URL || 'http://127.0.0.1:8787';
const BASE_API = process.env.ADMIN_API_URL || 'http://127.0.0.1:8788';
const PASSWORD = process.env.ADMIN_PASSWORD || 'TestPass123!@#Strong';

function log(m){ console.log(m); }
async function shot(page, name){
  const p = path.join(outDir, name);
  await page.screenshot({ path: p, fullPage: true });
  log('screenshot: ' + p);
}

(async () => {
  const browser = await chromium.launch({ executablePath: 'C:/Users/fajar/AppData/Local/ms-playwright/chromium-1259/chrome-win64/chrome.exe', headless: true });
  const context = await browser.newContext({
    ...{
      userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
      viewport: { width: 412, height: 915 },
      deviceScaleFactor: 2.625,
      isMobile: true,
      hasTouch: true,
      locale: 'en-US',
    }
  });
  const page = await context.newPage();
  const consoleErrors = [];
  page.on('pageerror', err => consoleErrors.push(String(err)));
  page.on('console', msg => { if(msg.type()==='error') consoleErrors.push('console:'+msg.text()); });
  page.on('requestfailed', req => consoleErrors.push('reqfail:'+req.url()+' '+req.failure()?.errorText));

  log('== load ==');
  await page.goto(BASE_WEB, { waitUntil: 'networkidle', timeout: 30000 });
  await page.waitForTimeout(500);
  log('title: ' + await page.title());
  log('url: ' + page.url());
  await shot(page, '01-login-mobile.png');

  // Set API base
  await page.fill('#api-base', BASE_API);
  log('api base set');

  // bad login
  log('== bad login ==');
  await page.fill('#login-username', 'owner');
  await page.fill('#login-password', 'wrongpass');
  await page.click('#login-btn', {force:true});
  await page.waitForTimeout(1000);
  const errText = await page.textContent('#login-error');
  log('bad login error: ' + (errText||'').trim());
  await shot(page, '02-bad-login.png');

  // good login
  log('== good login ==');
  await page.fill('#login-password', PASSWORD);
  await page.click('#login-btn', {force:true});
  await page.waitForTimeout(1500);
  log('after login view title: ' + await page.textContent('#page-title'));
  log('whoami: ' + await page.textContent('#actor'));
  log('health status: ' + await page.textContent('#m-status'));
  await shot(page, '03-overview-mobile.png');

  // Users view
  log('== users ==');
  await page.click('.nav-item[data-view="users"]', {force:true});
  await page.waitForTimeout(500);
  await page.fill('#user-query', 'alice');
  await page.click('#user-search', {force:true});
  await page.waitForTimeout(1000);
  const rows = await page.$$eval('#users-body tr', trs => trs.map(t => t.innerText.trim()));
  log('user rows: ' + JSON.stringify(rows.slice(0,3)));
  await shot(page, '04-users-list.png');

  // select alice
  const aliceRow = page.locator('#users-body tr', { hasText: 'alice' }).first();
  await aliceRow.click({force:true});
  await page.waitForTimeout(1000);
  const detail = await page.textContent('#user-detail');
  log('detail has alice: ' + (detail||'').includes('alice'));
  log('detail has disabledAt field: ' + (detail||'').includes('disabledAt'));
  await shot(page, '05-user-detail.png');

  // disable
  page.once('dialog', d => d.accept());
  await page.fill('#reason', 'android e2e disable');
  await page.click('#disable-user', {force:true});
  await page.waitForTimeout(1000);
  log('action msg: ' + (await page.textContent('#user-action-msg')||'').trim());
  await shot(page, '06-user-disabled.png');

  // enable
  page.once('dialog', d => d.accept());
  await page.fill('#reason', 'android e2e enable');
  await page.click('#enable-user', {force:true});
  await page.waitForTimeout(1000);
  log('action msg: ' + (await page.textContent('#user-action-msg')||'').trim());
  await shot(page, '07-user-enabled.png');

  // revoke sessions
  page.once('dialog', d => d.accept());
  await page.fill('#reason', 'android e2e revoke');
  await page.click('#revoke-user', {force:true});
  await page.waitForTimeout(1000);
  log('action msg: ' + (await page.textContent('#user-action-msg')||'').trim());
  await shot(page, '08-user-revoked.png');

  // Audit
  log('== audit ==');
  await page.click('.nav-item[data-view="audit"]', {force:true});
  await page.waitForTimeout(500);
  await page.click('#refresh-audit', {force:true});
  await page.waitForTimeout(1000);
  const auditRows = await page.$$eval('#audit-body tr', trs => trs.map(t => t.innerText.trim()));
  log('audit row count: ' + auditRows.length);
  log('audit sample: ' + JSON.stringify(auditRows.slice(0,3)));
  await shot(page, '09-audit.png');

  // Admins
  log('== admins ==');
  await page.click('.nav-item[data-view="admins"]', {force:true});
  await page.waitForTimeout(500);
  await page.click('#refresh-admins', {force:true});
  await page.waitForTimeout(1000);
  const adminRows = await page.$$eval('#admins-body tr', trs => trs.map(t => t.innerText.trim()));
  log('admin rows: ' + JSON.stringify(adminRows.slice(0,4)));
  await shot(page, '10-admins.png');

  // select op1 and reset mfa (owner action) - op1 currently has mfa disabled; but exercise the flow
  // Use selectAdmin by clicking row
  const op1Row = page.locator('#admins-body tr', { hasText: 'op1' }).first();
  if (await op1Row.count() > 0) {
    await op1Row.click({force:true});
    await page.waitForTimeout(300);
    log('selected admin id: ' + await page.inputValue('#admin-target'));
    await page.fill('#admin-reason', 'android e2e reset mfa');
    page.once('dialog', d => d.accept());
    await page.click('#reset-mfa', {force:true});
    await page.waitForTimeout(1000);
    log('admins msg: ' + (await page.textContent('#admins-msg')||'').trim());
    await shot(page, '11-admin-reset-mfa.png');
  } else {
    log('op1 row not found');
  }

  // Settings / self MFA
  log('== settings mfa ==');
  await page.click('.nav-item[data-view="settings"]', {force:true});
  await page.waitForTimeout(500);
  await shot(page, '12-settings.png');

  // Enroll
  await page.click('#mfa-enroll', {force:true});
  await page.waitForTimeout(1000);
  const secretBox = await page.isVisible('#secret-box:not(.hidden)');
  log('secret box visible: ' + secretBox);
  const secretText = await page.textContent('#secret-content');
  log('secret has secret_base32: ' + (secretText||'').includes('secret_base32'));
  await shot(page, '13-mfa-enrolled.png');

  // Extract secret and generate TOTP via node crypto? easier call python
  let secret = null;
  try {
    const obj = JSON.parse(secretText);
    secret = obj.secret_base32;
  } catch(e) { log('parse secret failed: ' + e); }

  if (secret) {
    const { execSync } = require('child_process');
    function base32Decode(str) {
      const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
      const clean = str.replace(/=+$/,'').toUpperCase().replace(/[^A-Z2-7]/g,'');
      let bits = 0, value = 0; const out = [];
      for (const ch of clean) { value = (value << 5) | alphabet.indexOf(ch); bits += 5; if (bits >= 8) { out.push((value >>> (bits-8)) & 255); bits -= 8; } }
      return Buffer.from(out);
    }
    function totp(secret) {
      const key = base32Decode(secret);
      const t = Math.floor(Date.now()/1000/30);
      const msg = Buffer.alloc(8);
      msg.writeBigUInt64BE(BigInt(t));
      const h = require('crypto').createHmac('sha1', key).update(msg).digest();
      const o = h[h.length-1] & 0x0f;
      const val = ((h[o]&0x7f)<<24)|((h[o+1]&0xff)<<16)|((h[o+2]&0xff)<<8)|(h[o+3]&0xff);
      return String(val % 1000000).padStart(6,'0');
    }
    const gen = () => totp(secret);
    let code = gen();
    await page.fill('#mfa-code', code);
    await page.click('#mfa-confirm', {force:true});
    await page.waitForTimeout(1500);
    log('mfa msg after confirm: ' + (await page.textContent('#mfa-msg')||'').trim());
    await shot(page, '14-mfa-confirmed.png');

    // After confirm with revoke_all_sessions default? check if we got logged out
    const loggedOut = await page.isVisible('#view-login:not(.hidden)');
    log('logged out after confirm: ' + loggedOut);

    if (loggedOut) {
      // login again with OTP
      await page.fill('#login-username', 'owner');
      await page.fill('#login-password', PASSWORD);
      // wait for next window
      await page.waitForTimeout(2000);
      let code2 = gen();
      // may need to wait for new window
      await page.fill('#login-otp', code2);
      await page.click('#login-btn', {force:true});
      await page.waitForTimeout(1500);
      let who = await page.textContent('#actor');
      log('who after relogin: ' + (who||'').trim());
      if ((who||'').includes('Not signed in')) {
        // wait for next window
        log('waiting for next TOTP window...');
        await page.waitForTimeout(31000);
        code2 = gen();
        await page.fill('#login-username', 'owner');
        await page.fill('#login-password', PASSWORD);
        await page.fill('#login-otp', code2);
        await page.click('#login-btn', {force:true});
        await page.waitForTimeout(1500);
        who = await page.textContent('#actor');
        log('who after relogin retry: ' + (who||'').trim());
      }
      await shot(page, '15-relogin-after-mfa.png');
      // go to settings to disable
      await page.click('.nav-item[data-view="settings"]', {force:true});
      await page.waitForTimeout(500);
    }

    // Disable MFA
    log('== disable mfa ==');
    // Need fresh code; might be same window - wait if needed
    await page.waitForTimeout(1000);
    let code3 = gen();
    await page.fill('#mfa-code', code3);
    await page.fill('#mfa-reason', 'android e2e disable mfa');
    page.once('dialog', d => d.accept());
    await page.click('#mfa-disable', {force:true});
    await page.waitForTimeout(1500);
    log('mfa msg after disable: ' + (await page.textContent('#mfa-msg')||'').trim());
    const loggedOut2 = await page.isVisible('#view-login:not(.hidden)');
    log('logged out after disable: ' + loggedOut2);
    await shot(page, '16-mfa-disabled.png');

    if (loggedOut2) {
      await page.fill('#login-username', 'owner');
      await page.fill('#login-password', PASSWORD);
      await page.fill('#login-otp', '');
      await page.click('#login-btn', {force:true});
      await page.waitForTimeout(1500);
      log('who after final relogin: ' + (await page.textContent('#actor')||'').trim());
    }
  }

  // Final overview
  await page.click('.nav-item[data-view="overview"]', {force:true});
  await page.waitForTimeout(1000);
  await shot(page, '17-final-overview.png');

  // Responsiveness check - already at 412px; also capture a landscape-ish small
  await page.setViewportSize({ width: 915, height: 412 });
  await page.waitForTimeout(500);
  await shot(page, '18-landscape.png');
  await page.setViewportSize({ width: 412, height: 915 });

  // Filter console errors for real issues
  const bad = consoleErrors.filter(e => !e.includes('favicon') && !e.includes('third-party') && !e.includes('Failed to load resource') && !e.includes('ERR_ABORTED'));
  log('== console errors (filtered) ==');
  bad.forEach(e => log('ERR: ' + e));
  log('== console errors total: ' + consoleErrors.length + ' filtered: ' + bad.length + ' ==');

  await browser.close();
  log('DONE');
})().catch(e => { console.error(e); process.exit(1); });



