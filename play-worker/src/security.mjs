const enc = new TextEncoder(), dec = new TextDecoder();
export const now = () => Math.floor(Date.now()/1000);
export const utf8 = s => enc.encode(s);
export const b64 = bytes => btoa(String.fromCharCode(...new Uint8Array(bytes)))
  .replaceAll('+','-').replaceAll('/','_').replace(/=+$/,'');
export const un64 = s => Uint8Array.from(atob(s.replaceAll('-','+').replaceAll('_','/')), c=>c.charCodeAt(0));
export const nonce = () => b64(crypto.getRandomValues(new Uint8Array(32)));
export const sha = async s => new Uint8Array(await crypto.subtle.digest('SHA-256',utf8(s)));
export const digest = async s => Array.from(await sha(s), c=>c.toString(16).padStart(2,'0')).join('');
export const requireOk = (ok, status=403) => { if(!ok) throw new HttpError(status); };
export class HttpError extends Error {
  constructor(status) { super('request rejected'); this.status=status; }
}
export async function importKey(raw) {
  const key = un64(raw);
  requireOk(key.length===32,503);
  return crypto.subtle.importKey('raw',key,'AES-GCM',false,['encrypt','decrypt']);
}
// An encrypted token belongs to a single account, purpose and environment.
export async function seal(key, label, value) {
  const iv=crypto.getRandomValues(new Uint8Array(12));
  const data=await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:utf8(label)},key,utf8(value));
  return b64(iv)+'.'+b64(data);
}
export async function open(key,label,value) {
  const [iv,data]=value.split('.');
  const result=await crypto.subtle.decrypt({name:'AES-GCM',iv:un64(iv),additionalData:utf8(label)},key,un64(data));
  return dec.decode(result);
}
export async function google(url,options={}) {
  return fetch(url,{...options,redirect:'manual',signal:AbortSignal.timeout(9000)});
}
export const tokenURL='https://oauth2.googleapis.com/token';
export async function exchange(fields) {
  const res=await google(tokenURL,{method:'POST',body:new URLSearchParams(fields)});
  requireOk(res.ok, res.status===400 ? 403 : 503);
  const tokens=await res.json();
  requireOk(typeof tokens.access_token==='string' && tokens.access_token.length>0,503);
  return tokens;
}
