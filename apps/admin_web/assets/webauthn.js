// Passkeys: converts between the JSON of the API and what the browser wants.

export const passkeysSupported = Boolean(window.PublicKeyCredential && navigator.credentials);

function toBuffer(text) {
  const base64 = text.replace(/-/g, '+').replace(/_/g, '/');
  return Uint8Array.from(atob(base64.padEnd(Math.ceil(base64.length / 4) * 4, '=')), (c) => c.charCodeAt(0)).buffer;
}

function toText(buffer) {
  let binary = '';
  for (const byte of new Uint8Array(buffer)) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function publicKey(options) {
  const key = structuredClone(options.publicKey ?? options);
  key.challenge = toBuffer(key.challenge);
  if (key.user?.id) key.user.id = toBuffer(key.user.id);
  for (const list of ['excludeCredentials', 'allowCredentials']) {
    if (Array.isArray(key[list])) key[list] = key[list].map((item) => ({ ...item, id: toBuffer(item.id) }));
  }
  return key;
}

function toJson(credential) {
  const { response } = credential;
  const result = { clientDataJSON: toText(response.clientDataJSON) };
  for (const name of ['attestationObject', 'authenticatorData', 'signature', 'userHandle']) {
    if (response[name]) result[name] = toText(response[name]);
  }
  if (typeof response.getTransports === 'function') result.transports = response.getTransports();
  return {
    id: credential.id,
    rawId: toText(credential.rawId),
    type: credential.type,
    authenticatorAttachment: credential.authenticatorAttachment ?? null,
    response: result,
  };
}

export async function createPasskey(options) {
  return toJson(await navigator.credentials.create({ publicKey: publicKey(options) }));
}

export async function usePasskey(options) {
  return toJson(await navigator.credentials.get({ publicKey: publicKey(options) }));
}

/** The browser's own errors, such as a closed prompt, in plain words. */
export function passkeyError(error) {
  if (error?.name === 'NotAllowedError') return 'The passkey prompt was closed or timed out. Try again when you are ready.';
  if (error?.name === 'InvalidStateError') return 'This device already has a passkey for your account.';
  if (error instanceof DOMException) return 'Your browser could not use a passkey here.';
  return null;
}
