import {HttpError, digest, importKey, now, requireOk} from './security.mjs';
import {login,callback,redeem,demoSession,identity,driveToken} from './auth.mjs';
import {verify,pkg,publisher,renewDue} from './play.mjs';

const routes=new Set(['/demo','/session','/verify','/drive','/logout','/disconnect-drive','/delete-account']);
async function body(req) {
  requireOk(req.headers.get('Content-Type')?.split(';')[0].trim()==='application/json',415);
  requireOk(Number(req.headers.get('content-length')||0)<=24576,413);
  requireOk(req.body,400);
  const chunks=[],reader=req.body.getReader();
  let length=0;
  for (;;) {
    const {value,done}=await reader.read();
    if (done) break;
    length+=value.length;
    if (length>24576) { await reader.cancel(); throw new HttpError(413); }
    chunks.push(value);
  }
  try { return JSON.parse(await new Blob(chunks).text()); }
  catch { throw new HttpError(400); }
}
async function route(req,env) {
  const url=new URL(req.url), path=url.pathname;
  requireOk(url.protocol==='https:' && url.origin===env.PUBLIC_URL && env.DB &&
    (env.STAGE==='production' || (env.STAGE==='internal' && env.TEST_EMAIL)),503);
  const origin=req.headers.get('Origin');
  if (origin && (req.method==='POST'||req.method==='OPTIONS')) {
    requireOk(origin===env.WEB_ORIGIN && origin.startsWith('https://'));
  }
  if (req.method==='OPTIONS') return new Response(null,{status:204});
  if (path==='/exclusao') return new Response(null,{status:302,headers:{
    Location:'https://odevfigueiredo.github.io/Centavento-Play/exclusao.html'}});
  requireOk(routes.has(path) || ['/login','/callback','/health'].includes(path),404);
  requireOk(req.method===(routes.has(path)?'POST':'GET'),405);
  requireOk(env.LIMITER && env.STORAGE_KEY && env.GOOGLE_CLIENT_SECRET && env.GOOGLE_CLIENT_ID,503);
  const ip=req.headers.get('CF-Connecting-IP')||'local';
  requireOk((await env.LIMITER.limit({key:await digest(env.STAGE+':'+ip)})).success,429);
  const key=await importKey(env.STORAGE_KEY);
  if (path==='/health') {
    await env.DB.prepare('SELECT id FROM sessions LIMIT 1').first();
    await env.DB.prepare('SELECT retry_at FROM receipts LIMIT 1').first();
    const play=await publisher(env);
    const billing=!!play && await play.ready();
    requireOk(billing || env.ENABLE_BILLING==='false',503);
    // testPurchases identifies the test-only endpoint for existing Android builds.
    const sandbox=billing && env.STAGE==='production' && env.PLAY_LICENSE_SANDBOX==='true';
    return Response.json({status:'ok',package:pkg,billing,testPurchases:billing && env.STAGE==='internal',
      ...(sandbox?{licenseSandbox:true}:{})});
  }
  if (path==='/login') return login(env,key,url);
  if (path==='/callback') return callback(env,key,req,url);
  if (path==='/demo') {
    requireOk(!origin && !req.headers.has('Authorization'));
    return Response.json(await demoSession(env,await body(req)));
  }
  if (path==='/session') return Response.json(await redeem(env,await body(req)));
  const user=await identity(env,req);
  const input=await body(req);
  if (user.demo) {
    if (path==='/verify') {
      requireOk(Array.isArray(input) && input.length===0,400);
      return Response.json({account:user.uid,until:user.until,plus:true,demo:true,billing:false,subscription:false});
    }
    requireOk(path==='/logout'||path==='/delete-account');
    await env.DB.prepare('DELETE FROM sessions WHERE id=? AND uid=?').bind(user.id,user.uid).run();
    return Response.json({});
  }
  switch(path) {
    case '/verify': return Response.json(await verify(env,key,user,input));
    case '/drive': return Response.json(await driveToken(env,key,user));
    case '/disconnect-drive':
      await env.DB.prepare('UPDATE sessions SET drive=NULL WHERE id=?').bind(user.id).run();
      break;
    case '/logout':
      await env.DB.prepare('DELETE FROM sessions WHERE id=?').bind(user.id).run();
      break;
    case '/delete-account':
      await env.DB.batch(['logins','sessions','receipts'].map(t=>
        env.DB.prepare('DELETE FROM '+t+' WHERE uid=?').bind(user.uid)));
      break;
  }
  return Response.json({});
}
export default {
  async fetch(req,env) {
    let response;
    try { response=await route(req,env); }
    catch (err) {
      const status=err instanceof HttpError ? err.status : 503;
      const error=status>=500?'temporarily_unavailable':status===429?'rate_limited':
        [401,403].includes(status)?'access_denied':'invalid_request';
      response=Response.json({error},{status});
    }
    const headers=response.headers;
    headers.set('Cache-Control','private, no-store');
    headers.set('Referrer-Policy','no-referrer');
    headers.set('X-Content-Type-Options','nosniff');
    headers.set('Content-Security-Policy',"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'");
    headers.set('Vary','Origin');
    if (env.WEB_ORIGIN?.startsWith('https://') && req.headers.get('Origin')===env.WEB_ORIGIN) {
      headers.set('Access-Control-Allow-Origin',env.WEB_ORIGIN);
      headers.set('Access-Control-Allow-Methods','POST, OPTIONS');
      headers.set('Access-Control-Allow-Headers','Authorization, Content-Type');
    }
    return response;
  },
  async scheduled(_event,env) {
    const time=now();
    await env.DB.batch(['logins','sessions'].map(t=>
      env.DB.prepare('DELETE FROM '+t+' WHERE until<=?').bind(time)));
    // A renewal can have happened since the last time Android sent a receipt.
    await renewDue(env,time);
  }
};
