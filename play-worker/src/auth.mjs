import {nonce, now, digest, b64, un64, sha, utf8, google, exchange, requireOk, seal, open} from './security.mjs';
const driveScope='https://www.googleapis.com/auth/drive.appdata';
const cookieName='__Host-centavento=';
const cookie=(data,ttl)=>cookieName+data+'; Path=/; Max-Age='+ttl+'; HttpOnly; Secure; SameSite=Lax';
const label=env=>env.STAGE+':oauth:'+env.PUBLIC_URL;
const driveLabel=(env,uid)=>env.STAGE+':drive:'+uid;
const oauth=env=>({client_id:env.GOOGLE_CLIENT_ID, client_secret:env.GOOGLE_CLIENT_SECRET});

export async function login(env,key,url) {
  const challenge=url.searchParams.get('challenge');
  requireOk(challenge && /^[a-f0-9]{64}$/.test(challenge),400);
  const data={challenge,state:nonce(),nonce:nonce(),verifier:nonce(),drive:url.searchParams.get('drive')==='1',until:now()+480};
  const params=new URLSearchParams({
    client_id:env.GOOGLE_CLIENT_ID,redirect_uri:env.PUBLIC_URL+'/callback',response_type:'code',
    state:data.state,nonce:data.nonce,scope:'openid email',prompt:'select_account',
    code_challenge_method:'S256',code_challenge:b64(await sha(data.verifier))
  });
  if (data.drive) {
    params.set('access_type','offline');
    params.set('scope','openid email '+driveScope);
    params.set('prompt','consent select_account');
  }
  return new Response(null,{status:302,headers:{
    Location:'https://accounts.google.com/o/oauth2/v2/auth?'+params,
    'Set-Cookie':cookie(await seal(key,label(env),JSON.stringify(data)),480)
  }});
}

async function googleIdentity(jwt,client,expectedNonce) {
  const parse=s=>JSON.parse(new TextDecoder().decode(un64(s)));
  const parts=jwt?.split('.');
  requireOk(parts?.length===3);
  const [header,payload,sig]=parts;
  const h=parse(header);
  requireOk(h.alg==='RS256' && !!h.kid);
  const res=await google('https://www.googleapis.com/oauth2/v3/certs');
  requireOk(res.ok,503);
  const jwk=(await res.json()).keys.find(k=>k.kid===h.kid && k.kty==='RSA' && k.use==='sig' && k.alg==='RS256');
  requireOk(jwk);
  const pub=await crypto.subtle.importKey('jwk',jwk,{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['verify']);
  requireOk(await crypto.subtle.verify('RSASSA-PKCS1-v1_5',pub,un64(sig),utf8(header+'.'+payload)));
  const user=parse(payload);
  requireOk(['accounts.google.com','https://accounts.google.com'].includes(user.iss) &&
    user.aud===client && (!user.azp || user.azp===client) && user.nonce===expectedNonce &&
    user.exp>now() && user.iat<=now()+60 && user.email_verified===true &&
    typeof user.sub==='string' && user.sub.length>0 && typeof user.email==='string' && user.email.includes('@'));
  return user;
}

// A closed tester must also be registered in Google OAuth and Play license testing.
// Keep the allowlist in a Worker secret, separate from the app and public source.
export async function testAccountAllowed(env,email) {
  if (env.STAGE==='production') return true;
  if (env.STAGE!=='internal' || !env.TEST_EMAIL || typeof email!=='string') return false;
  const id=email.trim().toLowerCase();
  if (id===env.TEST_EMAIL.trim().toLowerCase()) return true;
  const list=(env.TESTER_EMAIL_HASHES||'').split(',');
  return !!id && list.length<=100 && list.includes(await digest(id));
}

// Only a verified Google sign-in can reach this check. Never import the
// internal allowlist into production. Removing the stage-specific secret
// revokes the server grant on the next request, including existing sessions.
export async function reviewAccount(env,email) {
  const expected=env.STAGE==='production' ? env.PRODUCTION_REVIEW_EMAIL_SHA256 :
    env.STAGE==='internal' && env.TEST_EMAIL ? env.REVIEW_EMAIL_SHA256 : null;
  if (typeof email!=='string' || !/^[a-f0-9]{64}$/.test(expected||'')) return false;
  const id=email.trim().toLowerCase();
  const canonical=s=>s.trim().toLowerCase().replace(/@googlemail[.]com$/,'@gmail.com')
    .replace(/[+][^@]*@/,'@').replaceAll('.','');
  if (!/^[a-z0-9.]+@gmail[.]com$/.test(id) ||
      canonical(id)===canonical(env.TEST_EMAIL||'') ||
      canonical(id)===canonical('figueiredomotion@gmail.com')) return false;
  return (await digest(id))===expected;
}

export async function callback(env,key,request,url) {
  const enc=(request.headers.get('cookie')||'').split(/;\s*/).find(c=>c.startsWith(cookieName));
  requireOk(enc);
  let data;
  try { data=JSON.parse(await open(key,label(env),enc.slice(cookieName.length))); }
  catch { requireOk(false); }
  const code=url.searchParams.get('code');
  requireOk(data.until>now() && code && data.state===url.searchParams.get('state'));
  const tokens=await exchange({...oauth(env),grant_type:'authorization_code',code,
    redirect_uri:env.PUBLIC_URL+'/callback',code_verifier:data.verifier});
  const user=await googleIdentity(tokens.id_token,env.GOOGLE_CLIENT_ID,data.nonce);
  requireOk(await testAccountAllowed(env,user.email) || await reviewAccount(env,user.email));
  const uid=await digest('centavento:'+user.sub);
  let drive=null;
  if (data.drive) {
    requireOk(tokens.scope?.split(' ').includes(driveScope) && !!tokens.refresh_token);
    drive=await seal(key,driveLabel(env,uid),tokens.refresh_token);
  }
  const pin=nonce();
  await env.DB.prepare('INSERT INTO logins (code,challenge,uid,email,until,drive) VALUES (?,?,?,?,?,?)')
    .bind(await digest(pin),data.challenge,uid,user.email,now()+180,drive).run();
  const html='<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'+
    '<title>Entrar no Centavento</title><style>body{max-width:30rem;margin:8vh auto;padding:24px;font:17px/1.55 system-ui;color:#113b31}'+
    'code{display:block;overflow-wrap:anywhere;padding:16px;background:#dbfaec;border-radius:14px;user-select:all}small{color:#236d57}</style>'+
    '<small>Centavento · Figueiredo Motion</small><h1>Volte ao Centavento</h1><p>Copie o código e cole no app em que você iniciou a conexão. Ele vale por três minutos e só funciona uma vez.</p>'+
    '<code>'+pin+'</code><p>Se você não pediu acesso, feche esta página. Nunca compartilhe o código.</p></html>';
  return new Response(html,{headers:{'Content-Type':'text/html; charset=utf-8','Set-Cookie':cookie('',0)}});
}

export async function redeem(env,body) {
  const ok=s=>typeof s==='string' && /^[A-Za-z0-9_-]{24,128}={0,2}$/.test(s);
  requireOk(ok(body?.code) && ok(body?.verifier),400);
  // A Drive reconnection must match the existing Google subject. Consume
  // the one-use code even on mismatch, without retaining a new session.
  const expected=body.expectedAccount??null;
  requireOk(expected===null || (typeof expected==='string' && /^[a-f0-9]{64}$/.test(expected)),400);
  requireOk(body.requireDrive===undefined || typeof body.requireDrive==='boolean',400);
  const secret=nonce();
  const login=[await digest(body.code),await digest(body.verifier),now()];
  // In one D1 transaction, only the first caller can redeem the code.
  const [made]=await env.DB.batch([
    env.DB.prepare('INSERT INTO sessions (id,uid,email,until,drive) SELECT ?,uid,email,?,drive FROM logins '+
      'WHERE code=? AND challenge=? AND until>? AND (? IS NULL OR uid=?) '+
      'AND (?=0 OR drive IS NOT NULL) RETURNING uid,email,drive IS NOT NULL AS granted')
      .bind(await digest(secret),now()+2592000,...login,expected,expected,body.requireDrive?1:0),
    env.DB.prepare('DELETE FROM logins WHERE code=? AND challenge=? AND until>?').bind(...login)
  ]);
  const row=made.results[0];
  requireOk(row);
  return {session:secret,account:row.uid,email:row.email,drive:!!row.granted};
}

// A demo code grants a separate local Plus profile, never a Google identity.
// Rotate or remove the server-side digest to invalidate existing demo sessions.
const demoLabel='demo@centavento.invalid';
const demoEnabled=env=>env.STAGE==='internal' && /^[a-f0-9]{64}$/.test(env.DEMO_CODE_SHA256||'');
async function demoPrefix(env) {
  return 'demo:'+await digest(env.PUBLIC_URL+':'+env.DEMO_CODE_SHA256)+':';
}

export async function demoSession(env,input) {
  requireOk(demoEnabled(env),404);
  requireOk(typeof input?.code==='string' && /^[A-Za-z0-9_-]{43}$/.test(input.code));
  const actual=await sha(input.code);
  const expected=Uint8Array.from(env.DEMO_CODE_SHA256.match(/../g),x=>parseInt(x,16));
  requireOk(crypto.subtle.timingSafeEqual(actual,expected));
  const session=nonce(), account=await demoPrefix(env)+nonce();
  const until=now()+86400;
  await env.DB.prepare('INSERT INTO sessions (id,uid,email,until,drive) VALUES (?,?,?,?,NULL)')
    .bind(await digest(session),account,demoLabel,until).run();
  return {account,session,email:demoLabel,drive:false,demo:true};
}

export async function identity(env,request) {
  const bearer=request.headers.get('Authorization')||'';
  requireOk(/^Bearer [A-Za-z0-9_-]{43}$/.test(bearer),401);
  const row=await env.DB.prepare('SELECT id,uid,email,drive,until FROM sessions WHERE id=? AND until>?')
    .bind(await digest(bearer.slice(7)),now()).first();
  requireOk(row,401);
  if (row.uid.startsWith('demo:')) {
    requireOk(demoEnabled(env) && row.email===demoLabel && row.drive===null &&
      row.uid.startsWith(await demoPrefix(env)),401);
    return {...row,demo:true};
  }
  if (await reviewAccount(env,row.email)) return {...row,review:true};
  requireOk(await testAccountAllowed(env,row.email),401);
  return row;
}

export async function driveToken(env,key,user) {
  requireOk(user.drive);
  const refresh_token=await open(key,driveLabel(env,user.uid),user.drive);
  const tokens=await exchange({...oauth(env),grant_type:'refresh_token',refresh_token});
  requireOk(tokens.scope?.split(' ').includes(driveScope));
  return {access:tokens.access_token,email:user.email};
}
