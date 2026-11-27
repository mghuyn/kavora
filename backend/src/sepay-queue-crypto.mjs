import { createHash, createHmac, createCipheriv, createDecipheriv, randomBytes, timingSafeEqual } from 'node:crypto';
export const shopValid = s => typeof s === 'string' && /^[A-Za-z0-9_-]{1,100}$/.test(s);
export const secretValid = s => typeof s === 'string' && s.length >= 32 && s.length <= 256;
export function equal(a,b) {
  const x=Buffer.from(String(a ?? '')), y=Buffer.from(String(b ?? ''));
  return x.length === y.length && timingSafeEqual(x,y);
}
export function normalize(p) {
  if (!p || typeof p !== 'object' || Array.isArray(p)) throw Error('Invalid payload');
  const number = v => typeof v === 'string' && /^\d+$/.test(v.trim()) ? Number(v) : v;
  const id = number(p.id);
  if (id === 0) return {id}; // SePay send-test, never a real payment
  const v = {id, accountNumber: typeof p.accountNumber === 'number' ? String(p.accountNumber) : p.accountNumber,
    content:p.content, code:p.code ?? null, transferAmount:number(p.transferAmount),
    transferType:typeof p.transferType === 'string' ? p.transferType.trim().toLowerCase() : p.transferType};
  if (!Number.isSafeInteger(v.id) || v.id < 1 || !Number.isSafeInteger(v.transferAmount) || v.transferAmount < 1 || v.transferAmount > 1000000000 ||
    typeof v.accountNumber !== 'string' || !v.accountNumber.length || v.accountNumber.length > 60 || typeof v.content !== 'string' || v.content.length > 500 ||
    !['in','out'].includes(v.transferType) || (v.code !== null && (typeof v.code !== 'string' || v.code.length > 100))) throw Error('Invalid payload');
  return v;
}
const key = secret => createHash('sha256').update('kavora/sepay/queue/v1\0').update(secret).digest();
const aad = (shop,id) => Buffer.from(`kavora-sepay-v1:${shop}:${id}`);
export function seal(shop,payload,secret) {
  if (!shopValid(shop) || !secretValid(secret)) throw Error('Invalid configuration');
  const p=normalize(payload); if (!p.id) throw Error('Test payload cannot be queued');
  const text=JSON.stringify(p), iv=randomBytes(12), k=key(secret);
  const cipher=createCipheriv('aes-256-gcm',k,iv); cipher.setAAD(aad(shop,p.id));
  const data=Buffer.concat([cipher.update(text,'utf8'),cipher.final()]);
  return {v:1, iv:iv.toString('base64url'), tag:cipher.getAuthTag().toString('base64url'), data:data.toString('base64url'), fingerprint:createHmac('sha256',k).update(aad(shop,p.id)).update(text).digest('hex')};
}
export function unseal(shop,id,e,secret) {
  if (!shopValid(shop)||!secretValid(secret)||!/^\d+$/.test(String(id))||e?.v!==1||typeof e.data!=='string'||e.data.length>8192) throw Error('Invalid queue envelope');
  const k=key(secret), cipher=createDecipheriv('aes-256-gcm',k,Buffer.from(e.iv,'base64url'));
  cipher.setAAD(aad(shop,id)); cipher.setAuthTag(Buffer.from(e.tag,'base64url'));
  const text=Buffer.concat([cipher.update(Buffer.from(e.data,'base64url')),cipher.final()]).toString('utf8');
  if (!equal(e.fingerprint,createHmac('sha256',k).update(aad(shop,id)).update(text).digest('hex'))) throw Error('Invalid fingerprint');
  const p=normalize(JSON.parse(text)); if (String(p.id)!==String(id)||!p.id) throw Error('Invalid transaction ID'); return p;
}
export function queueDecision(current, envelope) {
  if (current === null) return envelope;
  if (equal(current?.fingerprint,envelope.fingerprint)) return current;
  return undefined; // abort on conflicting same-id payload
}
