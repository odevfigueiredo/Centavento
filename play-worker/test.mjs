import {test, before, after} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Miniflare,Response,convertV4MiniflareOptions} from 'miniflare';
import {generateKeyPairSync,sign} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {catalogOK, entitlement, pkg, subscription, lifetime} from './src/play.mjs';
import {digest,nonce,now} from './src/security.mjs';

const origin='https://internal.example.org', email='tester@example.org';
const scope='https://www.googleapis.com/auth/drive.appdata';
const uid=await digest('centavento:123');
const plans={packageName:pkg,productId:subscription,basePlans:['mensal','anual'].map((basePlanId,i)=>({
  basePlanId,state:'ACTIVE',autoRenewingBasePlanType:{billingPeriodDuration:i?'P1Y':'P1M'},
  regionalConfigs:[{regionCode:'BR',newSubscriberAvailability:true,price:{currencyCode:'BRL',units:i?'59':'7',nanos:900000000}}]
}))};
const permanent={packageName:pkg,productId:lifetime,purchaseOptions:[{state:'ACTIVE',purchaseOptionId:'vitalicio',
  buyOption:{},regionalPricingAndAvailabilityConfigs:[{regionCode:'BR',availability:'AVAILABLE',
    price:{currencyCode:'BRL',units:'129',nanos:900000000}}]}]};
const paid={testPurchaseContext:{},purchaseStateContext:{purchaseState:'PURCHASED'},obfuscatedExternalAccountId:uid,
  productLineItem:[{productId:lifetime,productOfferDetails:{purchaseOptionId:'vitalicio',quantity:1,refundableQuantity:1}}],
  acknowledgementState:'ACKNOWLEDGEMENT_STATE_PENDING'};
const subscribed={testPurchase:{},externalAccountIdentifiers:{obfuscatedExternalAccountId:uid},
  subscriptionState:'SUBSCRIPTION_STATE_ACTIVE',acknowledgementState:'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
  lineItems:[{productId:subscription,offerDetails:{basePlanId:'mensal'},expiryTime:new Date(Date.now()+86400000).toISOString()}]};

test('catálogo confere três preços, região, periodicidade e opção única',()=>{
  assert.ok(catalogOK(plans,permanent));
  for (const k of ['state','basePlanId','autoRenewingBasePlanType','regionalConfigs']) {
    const variant=structuredClone(plans); delete variant.basePlans[1][k];
    assert.ok(!catalogOK(variant,permanent));
  }
  const variant=structuredClone(permanent);
  variant.purchaseOptions[0].regionalPricingAndAvailabilityConfigs[0].price.nanos=100;
  assert.ok(!catalogOK(plans,variant));
});

const check=(data,stage='internal',kind=subscription,owner=uid)=>entitlement({get:async()=>data,
  ack:async()=>{throw Error('unexpected acknowledgment');}},stage,owner,kind,'test');
for (const id of ['mensal','anual']) test('assinatura '+id+' e cancelamento ainda vigente',async()=>{
  const data=structuredClone(subscribed); data.lineItems[0].offerDetails.basePlanId=id;
  for(const state of ['ACTIVE','CANCELED','IN_GRACE_PERIOD']){
    data.subscriptionState='SUBSCRIPTION_STATE_'+state;
    assert.ok(await check(data)>now());
  }
  data.lineItems[0].expiryTime='2001-01-01T00:00:00Z';
  assert.equal(await check(data),0);
});
test('separa teste e produção, conta, plano e suspensão',async()=>{
  const live=structuredClone(subscribed); delete live.testPurchase;
  assert.equal(await check(live),0);
  assert.equal(await check(subscribed,'production'),0);
  assert.ok(await check(live,'production')>now());
  assert.equal(await check(subscribed,'internal',subscription,'wrong'),0);
  assert.equal(await check({...subscribed,subscriptionState:'SUBSCRIPTION_STATE_ON_HOLD'}),0);
  live.lineItems[0].offerDetails.basePlanId='other';
  assert.equal(await check(live,'production'),0);
});
test('recusa compra pendente, estornada, consumida ou de opção diferente',async()=>{
  for(const delta of [{purchaseOptionId:'wrong'},{refundableQuantity:0},{quantity:2},
      {consumptionState:'CONSUMPTION_STATE_CONSUMED'}]) {
    const copy=structuredClone(paid);
    Object.assign(copy.productLineItem[0].productOfferDetails,delta);
    assert.equal(await check(copy,'internal',lifetime),0);
  }
  assert.equal(await check({...paid,purchaseStateContext:{purchaseState:'PENDING'}},'internal',lifetime),0);
  assert.equal(await check(paid,'production',lifetime),0);
});

const {privateKey,publicKey}=generateKeyPairSync('rsa',{modulusLength:2048});
const json=o=>Buffer.from(JSON.stringify(o)).toString('base64url');
const key={...publicKey.export({format:'jwk'}),kid:'demo',alg:'RS256',use:'sig'};
let nextNonce,wrongEmail=false,invalid=false,refund=false,acks=0,mf,db,offline=true;
async function stub(req){
  const url=new URL(req.url);
  if (url.href==='https://www.googleapis.com/oauth2/v3/certs') return Response.json({keys:[key]});
  if (url.href==='https://oauth2.googleapis.com/token') {
    const grant=new URLSearchParams(await req.text());
    if(grant.get('grant_type')==='authorization_code') {
      const content=json({alg:'RS256',kid:'demo'})+'.'+json({sub:'123',aud:'client',email:wrongEmail?'other@example.org':email,
        nonce:nextNonce,email_verified:true,exp:now()+3600,iat:now(),iss:'https://accounts.google.com'});
      return Response.json({id_token:content+'.'+sign('sha256',Buffer.from(content+(invalid?'x':'')),privateKey).toString('base64url'),
        access_token:'google',scope,refresh_token:'private-refresh'});
    }
    if (grant.get('grant_type')==='refresh_token') {
      assert.equal(grant.get('refresh_token'),'private-refresh');
      return Response.json({access_token:'drive-temporary',scope});
    }
    assert.ok(grant.get('assertion'));
    return Response.json({access_token:'play',expires_in:3600});
  }
  const base='https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+pkg+'/';
  assert.ok(req.url.startsWith(base));
  assert.equal(req.headers.get('authorization'),'Bearer play');
  const path=req.url.slice(base.length);
  if (path==='subscriptions/'+subscription) return offline?new Response(null,{status:403}):Response.json(plans);
  if (path==='oneTimeProducts/'+lifetime) return Response.json(permanent);
  if (path==='purchases/productsv2/tokens/mock-receipt') return refund ? new Response(null,{status:410}) : Response.json(paid);
  if (path==='purchases/products/'+lifetime+'/tokens/mock-receipt:acknowledge' && req.method==='POST') {
    acks++;return new Response(null,{status:204});
  }
  return new Response(null,{status:404});
}

before(async()=>{
  const dir=fileURLToPath(new URL('.',import.meta.url));
  mf=new Miniflare(convertV4MiniflareOptions({
    name:"centavento-interno",modulesRoot:dir,modules:['index','play','auth','security'].map(f=>({type:'ESModule',path:dir+'src/'+f+'.mjs'})),
    compatibilityDate:'2026-04-01',outboundService:stub,d1Databases:['DB'],
    ratelimits:{LIMITER:{namespace_id:'8271',simple:{limit:60,period:60}}},
    bindings:{STAGE:'internal',TEST_EMAIL:email,PUBLIC_URL:origin,ENABLE_BILLING:'true',STORAGE_KEY:nonce(),
      GOOGLE_CLIENT_ID:'client',GOOGLE_CLIENT_SECRET:'local',WEB_ORIGIN:'https://portal.example.org',
      PLAY_CREDENTIALS:JSON.stringify({private_key:privateKey.export({format:'pem',type:'pkcs8'}),
        private_key_id:'demo',client_email:'centavento-play@figueiredomotion-centavento.iam.gserviceaccount.com'})}
  }));
  db=await mf.getD1Database('DB');
  for(const sql of readFileSync(dir+'migrations/0001_inicial.sql','utf8').split(';')) if(sql.trim()) await db.prepare(sql).run();
});
after(async()=>{await mf?.dispose();});
const get=(path,opts={})=>mf.dispatchFetch(origin+path,{redirect:'manual',...opts});
const post=(path,data,token,headers={})=>get(path,{method:'POST',headers:{'Content-Type':'application/json',
  ...(token?{Authorization:'Bearer '+token}:{}),...headers},body:JSON.stringify(data)});
const count=async table=>(await db.prepare('SELECT COUNT(*) AS n FROM '+table).first()).n;
async function login(drive=false){
  const verifier=nonce()+'=';
  const initial=await get('/login?challenge='+await digest(verifier)+(drive?'&drive=1':''));
  assert.equal(initial.status,302);
  const query=new URL(initial.headers.get('Location')).searchParams;
  assert.equal(query.get('scope').includes(scope),drive);
  assert.equal(query.get('code_challenge_method'),'S256');
  nextNonce=query.get('nonce');
  const headers={Cookie:initial.headers.get('set-cookie').split(';')[0]};
  assert.equal((await get('/callback?state=no&code=bad',{headers})).status,403);
  const result=await get('/callback?code=valid&state='+query.get('state'),{headers});
  if(wrongEmail || invalid){assert.equal(result.status,403);return;}
  assert.equal(result.status,200);
  const code=(await result.text()).match(/<code>([^<]+)<\/code>/)[1];
  assert.equal((await post('/session',{code,verifier:nonce()})).status,403);
  const responses=await Promise.all([post('/session',{code,verifier}),post('/session',{code,verifier})]);
  assert.deepEqual(responses.map(r=>r.status).sort(),[200,403]);
  const user=await responses.find(r=>r.status===200).json();
  assert.equal(user.account,uid);assert.equal(user.email,email);assert.equal(user.drive,drive);
  return user.session;
}

test('D1 e Worker recusam pedidos inválidos e origem web desconhecida',async()=>{
  assert.equal((await get('/login?challenge=short')).status,400);
  assert.equal((await post('/verify',[])).status,401);
  assert.equal((await post('/session',{},null,{Origin:'https://invalid.example.org'})).status,403);
  assert.equal((await post('/session','x'.repeat(24577))).status,413);
  const cors=await get('/verify',{method:'OPTIONS',headers:{Origin:'https://portal.example.org'}});
  assert.equal(cors.headers.get('access-control-allow-origin'),'https://portal.example.org');
});
test('OAuth exige assinatura válida e e-mail autorizado para teste',async()=>{
  try{wrongEmail=true;await login();wrongEmail=false;invalid=true;await login();}
  finally{wrongEmail=false;invalid=false;}
  assert.equal(await count('sessions'),0);
});
test('sessão de uso único, Drive opcional, sigilo, desconexão e logout',async()=>{
  const token=await login(true);
  const row=await db.prepare('SELECT * FROM sessions').first();
  assert.notEqual(row.id,token);assert.ok(!row.drive.includes('private-refresh'));
  assert.equal((await (await post('/drive',{},token)).json()).access,'drive-temporary');
  assert.equal((await post('/disconnect-drive',{},token)).status,200);
  assert.equal((await post('/drive',{},token)).status,403);
  await post('/logout',{},token);
  assert.equal((await post('/verify',[],token)).status,401);
});
test('sem acesso ao catálogo, o app não inicia cobrança e health falha',async()=>{
  assert.equal((await get('/health')).status,503);
  const token=await login();
  const r=await (await post('/verify',[],token)).json();
  assert.equal(r.billing,false);assert.equal(r.plus,false);
  offline=false;
  const info=await (await get('/health')).json();
  assert.deepEqual(info,{package:pkg,status:'ok',billing:true,testPurchases:true});
});
test('vitalício, confirmação, restauração em outro dispositivo, estorno e exclusão',async()=>{
  const token=await login();
  const receipt=[{id:lifetime,token:'mock-receipt'}];
  assert.equal((await post('/verify',[{id:lifetime,token:'..'}],token)).status,400);
  const r=await (await post('/verify',receipt,token)).json();
  assert.equal(r.plus,true);assert.equal(r.subscription,false);assert.equal(acks,1);
  assert.ok(!(await db.prepare('SELECT token FROM receipts').first()).token.includes('mock-receipt'));
  const second=await login();
  assert.equal((await (await post('/verify',[],second)).json()).plus,true);
  refund=true;
  assert.equal((await (await post('/verify',[],token)).json()).plus,false);
  assert.equal(await count('receipts'),0);
  refund=false;await post('/verify',receipt,token);
  assert.equal(await count('receipts'),1);
  assert.equal((await post('/delete-account',{},token)).status,200);
  assert.equal((await post('/verify',[],second)).status,401);
  for(const name of ['logins','sessions','receipts']) assert.equal(await count(name),0);
});
