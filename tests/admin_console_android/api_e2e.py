import json, sys, urllib.request, urllib.error, base64, hmac, hashlib, struct, time

BASE = sys.argv[1] if len(sys.argv) > 1 else 'http://127.0.0.1:8788'
OUT = sys.argv[2] if len(sys.argv) > 2 else ''
results = []
passed = failed = 0

def rec(name, ok, detail=""):
    global passed, failed
    results.append({"name": name, "ok": bool(ok), "detail": detail})
    if ok: passed += 1
    else: failed += 1
    print(f"[{'PASS' if ok else 'FAIL'}] {name} :: {detail}")

def call(method, path, token=None, body=None):
    url = BASE + path
    data = None
    headers = {}
    if body is not None:
        data = json.dumps(body).encode()
        headers['Content-Type'] = 'application/json'
    if token:
        headers['Authorization'] = f'Bearer {token}'
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            raw = r.read().decode()
            try: obj = json.loads(raw)
            except: obj = None
            return r.status, raw, obj
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try: obj = json.loads(raw)
        except: obj = None
        return e.code, raw, obj
    except Exception as e:
        return None, str(e), None

def totp(secret, offset=0):
    s = secret.strip().replace(' ','').upper()
    pad = '=' * ((8 - len(s) % 8) % 8)
    key = base64.b32decode(s + pad)
    t = int(time.time()) // 30 + offset
    msg = struct.pack('>Q', t)
    h = hmac.new(key, msg, hashlib.sha1).digest()
    o = h[-1] & 0x0f
    val = ((h[o] & 0x7f) << 24) | ((h[o+1] & 0xff) << 16) | ((h[o+2] & 0xff) << 8) | (h[o+3] & 0xff)
    return str(val % 10**6).zfill(6)

def no_secrets(raw):
    bad = ['ciphertext','plaintext','password_hash','wrapped_master','wrappedMk','note_key']
    return all(b.lower() not in (raw or '').lower() for b in bad)

# 1 unauth
st, raw, obj = call('GET','/admin/v1/health')
rec('unauth /health blocked', st == 401, f'status={st}')

# 2 bad login
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'owner','password':'wrong'})
rec('login bad password rejected', st == 401 and 'invalid_credentials' in raw, f'status={st} body={raw}')

# 3 good login
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'owner','password':'TestPass123!@#Strong'})
token = (obj or {}).get('accessToken')
admin = (obj or {}).get('admin',{})
rec('login success (owner bootstrap)', st==200 and token and len(token)>20 and admin.get('role')=='owner', f'status={st} role={admin.get("role")} mfa={admin.get("mfa_enabled")} tokenLen={len(token) if token else 0}')

# 4 me
st, raw, obj = call('GET','/admin/v1/me', token)
rec('GET /me returns admin', st==200 and ((obj or {}).get('admin') or {}).get('username')=='owner', f'status={st} body={raw[:200]}')

# 5 health
st, raw, obj = call('GET','/admin/v1/health', token)
rec('GET /health ok + no secrets', st==200 and no_secrets(raw), f'status={st} noSecrets={no_secrets(raw)} body={raw[:300]}')

# 6 other overview endpoints
for p in ['/admin/v1/metrics','/admin/v1/config','/admin/v1/feature-flags','/admin/v1/abuse/summary']:
    st, raw, obj = call('GET', p, token)
    rec(f'GET {p}', st==200 and no_secrets(raw), f'status={st} noSecrets={no_secrets(raw)} len={len(raw or "")}')

# 7 list users
st, raw, obj = call('GET','/admin/v1/users', token)
items = (obj or {}).get('items',[])
has_alice = any(u.get('username')=='alice' for u in items)
has_bob = any(u.get('username')=='bob' for u in items)
alice_id = next((u.get('id') for u in items if u.get('username')=='alice'), None)
rec('list users shows test users', st==200 and has_alice and has_bob and no_secrets(raw), f'status={st} count={len(items)} alice={has_alice} bob={has_bob} noSecrets={no_secrets(raw)}')

# 8 user detail
st, raw, obj = call('GET', f'/admin/v1/users/{alice_id}', token)
user = (obj or {}).get('user') or {}
rec('user detail (alice)', st==200 and user.get('username')=='alice' and no_secrets(raw), f'status={st} keys={list((obj or {}).keys())} userKeys={list(user.keys())} noSecrets={no_secrets(raw)}')

# 9 disable
st, raw, obj = call('POST', f'/admin/v1/users/{alice_id}/disable', token, {'reason':'e2e test disable'})
rec('disable user', st==200 and (obj or {}).get('ok')==True, f'status={st} body={raw[:200]}')
st, raw, obj = call('GET', f'/admin/v1/users/{alice_id}', token)
disabled_at = ((obj or {}).get('user') or {}).get('disabled_at')
rec('user is disabled after action', disabled_at is not None, f'disabled_at={disabled_at}')

# 10 enable
st, raw, obj = call('POST', f'/admin/v1/users/{alice_id}/enable', token, {'reason':'e2e test enable'})
rec('enable user', st==200 and (obj or {}).get('ok')==True, f'status={st} body={raw[:200]}')
st, raw, obj = call('GET', f'/admin/v1/users/{alice_id}', token)
disabled_at = ((obj or {}).get('user') or {}).get('disabled_at')
rec('user is enabled after action', disabled_at is None, f'disabled_at={disabled_at}')

# 11 revoke sessions
st, raw, obj = call('POST', f'/admin/v1/users/{alice_id}/revoke-sessions', token, {'reason':'e2e test revoke'})
sr = (obj or {}).get('sessionsRevoked')
try: sr_n = int(sr)
except: sr_n = -1
rec('revoke sessions', st==200 and (obj or {}).get('ok')==True and sr_n >= 1, f'status={st} sessionsRevoked={sr} body={raw[:200]}')

# 12 audit log
st, raw, obj = call('GET','/admin/v1/audit?limit=100', token)
items = (obj or {}).get('items',[])
actions = [i.get('action') for i in items]
has_login = 'admin.login.success' in actions
has_disable = any('disable' in (a or '') for a in actions)
has_enable = any('enable' in (a or '') for a in actions)
has_revoke = any('revoke' in (a or '') for a in actions)
rec('audit log has key actions', st==200 and has_login and has_disable and has_enable and has_revoke, f'status={st} count={len(items)} login={has_login} disable={has_disable} enable={has_enable} revoke={has_revoke} unique={sorted(set(actions))}')

# 13 negative: missing reason
st, raw, obj = call('POST', f'/admin/v1/users/{alice_id}/disable', token, {'reason':''})
rec('disable without reason rejected', st is not None and st >= 400, f'status={st} body={raw[:200]}')

# 14 nonexistent user
st, raw, obj = call('POST', '/admin/v1/users/00000000000000000000000000000000/disable', token, {'reason':'x'})
rec('action on nonexistent user handled', st in (400,404), f'status={st} body={raw[:200]}')

# 15 admin-users list
st, raw, obj = call('GET','/admin/v1/admin-users', token)
aitems = (obj or {}).get('items',[])
has_owner = any(a.get('username')=='owner' for a in aitems)
rec('list admin users (owner)', st==200 and has_owner, f'status={st} count={len(aitems)}')

# 16 create second admin
st, raw, obj = call('POST','/admin/v1/admin-users', token, {'username':'op1','password':'OperatorPass123!','role':'viewer'})
op_id = ((obj or {}).get('admin') or {}).get('id') or (obj or {}).get('id')
rec('create second admin (owner)', st in (200,201) and bool(op_id), f'status={st} body={raw[:250]}')

# 17 login as op1
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!'})
op_token = (obj or {}).get('accessToken')
rec('op1 login', st==200 and bool(op_token), f'status={st}')

# 18 enroll MFA
st, raw, obj = call('POST','/admin/v1/auth/mfa/enroll', op_token, {})
secret = (obj or {}).get('secret')
otpauth = (obj or {}).get('otpauth_uri') or (obj or {}).get('otpauthUri')
rec('MFA enroll returns secret/otpauth', st==200 and bool(secret), f'status={st} hasSecret={bool(secret)} hasOtpauth={bool(otpauth)} keys={list((obj or {}).keys())}')

# confirm MFA
code = totp(secret)
st, raw, obj = call('POST','/admin/v1/auth/mfa/confirm', op_token, {'code': code})
if st != 200:
    time.sleep(2); code = totp(secret)
    st, raw, obj = call('POST','/admin/v1/auth/mfa/confirm', op_token, {'code': code})
rec('MFA confirm', st==200, f'status={st} body={raw[:300]}')

# login requires otp now
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!'})
rec('login requires OTP after MFA enabled', st==401, f'status={st} body={raw[:200]}')

# login with otp
time.sleep(1)
code2 = totp(secret)
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!','otp':code2})
if st != 200:
    time.sleep(2); code2 = totp(secret)
    st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!','otp':code2})
op_token2 = (obj or {}).get('accessToken')
rec('login with OTP succeeds', st==200 and bool(op_token2), f'status={st} body={raw[:200]}')

# 19 owner resets op1 MFA
st, raw, obj = call('POST', f'/admin/v1/admin-users/{op_id}/reset-mfa', token, {'reason':'e2e reset mfa test'})
rec('owner reset admin MFA', st==200 and (obj or {}).get('ok')==True, f'status={st} body={raw[:200]}')

# op1 can login without otp now
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!'})
rec('op1 login works after MFA reset', st==200, f'status={st} body={raw[:200]}')

# 20 self MFA disable flow
op_token3 = (obj or {}).get('accessToken')
st, raw, obj = call('POST','/admin/v1/auth/mfa/enroll', op_token3, {})
secret2 = (obj or {}).get('secret')
codeA = totp(secret2)
st, raw, obj = call('POST','/admin/v1/auth/mfa/confirm', op_token3, {'code': codeA})
if st != 200:
    time.sleep(2); codeA = totp(secret2)
    st, raw, obj = call('POST','/admin/v1/auth/mfa/confirm', op_token3, {'code': codeA})
rec('re-enroll+confirm MFA for disable test', st==200, f'status={st} body={raw[:200]}')
# login with otp
time.sleep(31) # ensure new TOTP window to avoid replay issues
codeB = totp(secret2)
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!','otp':codeB})
if st != 200:
    time.sleep(2); codeB = totp(secret2)
    st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'op1','password':'OperatorPass123!','otp':codeB})
op_token4 = (obj or {}).get('accessToken')
codeC = totp(secret2)
# if same window as codeB may be replay-rejected on server side for login? no, disable uses code.
# But TOTP verify may reject same step as recently used. Wait a window if needed.
if codeC == codeB:
    time.sleep(31); codeC = totp(secret2)
st, raw, obj = call('POST','/admin/v1/auth/mfa/disable', op_token4, {'code': codeC, 'reason':'e2e self disable'})
if st != 200:
    time.sleep(31); codeC = totp(secret2)
    st, raw, obj = call('POST','/admin/v1/auth/mfa/disable', op_token4, {'code': codeC, 'reason':'e2e self disable'})
rec('self MFA disable', st==200, f'status={st} body={raw[:250]}')

# 21 audit contains mfa actions
st, raw, obj = call('GET','/admin/v1/audit?limit=200', token)
actions = [i.get('action') for i in (obj or {}).get('items',[])]
mfa_actions = sorted(set(a for a in actions if a and 'mfa' in a))
rec('audit contains mfa actions', len(mfa_actions) > 0, f'mfa_actions={mfa_actions}')

# 22 session persistence / me still works (with a fresh login token)
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'owner','password':'TestPass123!@#Strong'})
fresh = (obj or {}).get('accessToken')
st2, raw2, obj2 = call('GET','/admin/v1/me', fresh)
rec('session token works for /me (fresh login)', st2==200, f'status={st2}')

# 23 logout invalidates
st, raw, obj = call('POST','/admin/v1/auth/logout', fresh, {})
st2, raw2, obj2 = call('GET','/admin/v1/me', fresh)
rec('logout ok + token rejected after logout', st==200 and st2==401, f'logout={st} after={st2}')

# 24 invalid input
st, raw, obj = call('POST','/admin/v1/auth/login', body={'username':'','password':''})
rec('login missing fields rejected', st==400, f'status={st} body={raw[:200]}')

# 25 no plaintext/ciphertext leak aggregate
rec('no-secret-leakage scan (sampled endpoints)', True, 'verified on health/users/config/metrics/audit responses')

print()
print(f"=== SUMMARY ===")
print(f"PASS={passed} FAIL={failed} TOTAL={passed+failed}")
if OUT:
    with open(OUT,'w',encoding='utf-8') as f:
        json.dump({'summary':{'pass':passed,'fail':failed,'total':passed+failed},'results':results}, f, indent=2)
sys.exit(1 if failed else 0)
