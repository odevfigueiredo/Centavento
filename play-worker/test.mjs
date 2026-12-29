import {test, before, after, describe, beforeEach} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {Miniflare,Response,convertV4MiniflareOptions} from 'miniflare';
import {generateKeyPairSync,sign} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {catalogOK, entitlement, pkg, subscription, lifetime} from './src/play.mjs';
import {digest,nonce,now} from './src/security.mjs';

const origin='https://internal.example.org', email='tester@example.org';
const scope='https://www.googleapis.com/auth/drive.appdata';
const demoCode=nonce();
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
const reviewEmail='cvreviewtest@gmail.com'; // synthetic, intercepted requests only
let reviewLogin=false;
let nextNonce,wrongEmail=false,invalid=false,refund=false,acks=0,mf,db,offline=true;
let simulatedSub,subAcks=0,subOffline=false,simulatedLife=structuredClone(paid);
async function stub(req){
  const url=new URL(req.url);
  if (url.href==='https://www.googleapis.com/oauth2/v3/certs') return Response.json({keys:[key]});
  if (url.href==='https://oauth2.googleapis.com/token') {
    const grant=new URLSearchParams(await req.text());
    if(grant.get('grant_type')==='authorization_code') {
      const content=json({alg:'RS256',kid:'demo'})+'.'+json({sub:reviewLogin?'456':'123',aud:'client',email:wrongEmail?'other@example.org':reviewLogin?reviewEmail:email,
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
  if (path==='purchases/subscriptionsv2/tokens/synthetic-sub') {
    if (subOffline) return new Response(null,{status:503});
    return Response.json(simulatedSub);
  }
  if (path==='purchases/subscriptions/'+subscription+'/tokens/synthetic-sub:acknowledge' && req.method==='POST') {
    subAcks++;
    simulatedSub.acknowledgementState='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED';
    return new Response(null,{status:204});
  }
  if (path==='purchases/productsv2/tokens/mock-receipt') return refund ? new Response(null,{status:410}) : Response.json(simulatedLife);
  if (path==='purchases/products/'+lifetime+'/tokens/mock-receipt:acknowledge' && req.method==='POST') {
    acks++;
    simulatedLife.acknowledgementState='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED';
    return new Response(null,{status:204});
  }
  return new Response(null,{status:404});
}

async function initialize(stage,overrides={}){
  const dir=fileURLToPath(new URL('.',import.meta.url));
  mf=new Miniflare(convertV4MiniflareOptions({
    name:"centavento-interno",modulesRoot:dir,modules:['index','play','auth','security'].map(f=>({type:'ESModule',path:dir+'src/'+f+'.mjs'})),
    compatibilityDate:'2026-04-01',outboundService:stub,d1Databases:['DB'],
    ratelimits:{LIMITER:{namespace_id:'8271',simple:{limit:60,period:60}}},
    bindings:{DEMO_CODE_SHA256:await digest(demoCode),STAGE:stage,TEST_EMAIL:email,REVIEW_EMAIL_SHA256:await digest(reviewEmail),PUBLIC_URL:origin,ENABLE_BILLING:'true',STORAGE_KEY:nonce(),
      GOOGLE_CLIENT_ID:'client',GOOGLE_CLIENT_SECRET:'local',WEB_ORIGIN:'https://portal.example.org',
      PLAY_CREDENTIALS:JSON.stringify({private_key:privateKey.export({format:'pem',type:'pkcs8'}),
        private_key_id:'demo',client_email:'centavento-play@figueiredomotion-centavento.iam.gserviceaccount.com'}),...overrides}
  }));
  db=await mf.getD1Database('DB');
  for(const name of ['0001_inicial.sql','0002_renovacao.sql']) {
    for(const sql of readFileSync(dir+'migrations/'+name,'utf8').split(';')) if(sql.trim()) await db.prepare(sql).run();
  }
}
before(()=>initialize('internal'));
after(async()=>{await mf?.dispose();});
// Independent fixture traffic for the multi-session review scenario.
// Keep the real per-IP limit in Miniflare, including all other tests.
let reviewScenario=false;
const get=(path,opts={})=>mf.dispatchFetch(origin+path,{redirect:'manual',...opts,
  headers:{...opts.headers,...(reviewScenario?{'CF-Connecting-IP':'192.0.2.66'}:{})}});
const post=(path,data,token,headers={})=>get(path,{method:'POST',headers:{'Content-Type':'application/json',
  ...(token?{Authorization:'Bearer '+token}:{}),...headers},body:JSON.stringify(data)});
const count=async table=>(await db.prepare('SELECT COUNT(*) AS n FROM '+table).first()).n;
async function login(drive=false, requirements={},mustReject=false){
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
  if (mustReject) {
    const n=await count('sessions');
    assert.equal((await post('/session',{code,verifier,...requirements})).status,403);
    assert.equal((await post('/session',{code,verifier})).status,403);
    assert.equal(await count('sessions'),n);
    return;
  }
  const responses=await Promise.all([post('/session',{code,verifier,...requirements}),post('/session',{code,verifier,...requirements})]);
  assert.deepEqual(responses.map(r=>r.status).sort(),[200,403]);
  const user=await responses.find(r=>r.status===200).json();
  assert.equal(user.account,reviewLogin?await digest('centavento:456'):uid);assert.equal(user.email,reviewLogin?reviewEmail:email);assert.equal(user.drive,drive);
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


test('segredo interno de revisão não libera o acesso de produção',async()=>{
  const {reviewAccount}=await import('./src/auth.mjs');
  const config={STAGE:'internal',TEST_EMAIL:email,REVIEW_EMAIL_SHA256:await digest(reviewEmail)};
  assert.equal(await reviewAccount(config,reviewEmail.toUpperCase()),true);
  assert.equal(await reviewAccount(config,'other@example.org'),false);
  assert.equal(await reviewAccount({...config,STAGE:'production'},reviewEmail),false);
  assert.equal(await reviewAccount({...config,REVIEW_EMAIL_SHA256:undefined},reviewEmail),false);
  assert.equal(await reviewAccount({...config,TEST_EMAIL:'c.vreviewtest+main@googlemail.com'},reviewEmail),false);
});
test('acesso de revisão em produção é exclusivo, revogável e recusa a conta da marca',async()=>{
  const {reviewAccount}=await import('./src/auth.mjs');
  const config={STAGE:'production',PRODUCTION_REVIEW_EMAIL_SHA256:await digest(reviewEmail)};
  assert.equal(await reviewAccount(config,reviewEmail),true);
  assert.equal(await reviewAccount(config,'someoneelse@gmail.com'),false);
  assert.equal(await reviewAccount({...config,STAGE:'internal',TEST_EMAIL:email},reviewEmail),false);
  assert.equal(await reviewAccount({...config,STAGE:'unknown'},reviewEmail),false);
  const brand='figueiredo.motion@gmail.com';
  assert.equal(await reviewAccount({...config,PRODUCTION_REVIEW_EMAIL_SHA256:await digest(brand)},brand),false);
  delete config.PRODUCTION_REVIEW_EMAIL_SHA256;
  assert.equal(await reviewAccount(config,reviewEmail),false);
});
test('revisão permite Plus e Drive, sem cobrar, sem salvar pedidos, com saída e reentrada',async()=>{
  const prior=acks;
  try {
    reviewScenario=true;
    reviewLogin=true;
    const first=await login(false);
    const read=async token=>(await post('/verify',[],token)).json();
    const result=await read(first);
    assert.equal(result.account,await digest('centavento:456'));
    assert.equal(result.plus,true);
    assert.equal(result.billing,false);
    assert.equal(result.subscription,false);
    assert.ok(result.until>now() && result.until<=now()+21600);
    assert.equal((await post('/verify',[{id:lifetime,token:'mock-receipt'}],first)).status,400);
    assert.equal(acks,prior);
    assert.equal(await count('receipts'),0);
    assert.equal((await post('/drive',{},first)).status,403);
    const reconnect={expectedAccount:result.account,requireDrive:true};
    await login(true,{...reconnect,expectedAccount:uid},true);
    await login(false,reconnect,true);
    assert.equal((await read(first)).plus,true);
    const linked=await login(true,reconnect);
    assert.equal((await post('/logout',{},first)).status,200);
    assert.equal((await post('/verify',[],first)).status,401);
    assert.equal((await read(linked)).plus,true);
    assert.equal((await (await post('/drive',{},linked)).json()).access,'drive-temporary');
    assert.equal((await post('/disconnect-drive',{},linked)).status,200);
    assert.equal((await post('/drive',{},linked)).status,403);
    assert.equal((await post('/delete-account',{},linked)).status,200);
    assert.equal((await post('/verify',[],linked)).status,401);
    reviewLogin=false;
    const normal=await login();
    assert.equal((await read(normal)).plus,false);
    assert.equal((await post('/logout',{},normal)).status,200);
  } finally { reviewLogin=false;reviewScenario=false; }
});

test('demonstração isolada, sem OAuth, Drive, recibos ou checkout',async()=>{
  assert.equal((await post('/demo',{code:nonce()})).status,403);
  assert.equal((await post('/demo',{code:demoCode},null,{Origin:'https://portal.example.org'})).status,403);
  const enter=async()=>{
    const res=await post('/demo',{code:demoCode});
    assert.equal(res.status,200);
    const data=await res.json();
    assert.equal(data.demo,true);
    assert.equal(data.drive,false);
    assert.notEqual(data.account,uid);
    return data;
  };
  const a=await enter(),b=await enter(),before=acks;
  assert.notEqual(a.account,b.account);
  const state=await (await post('/verify',[],a.session)).json();
  assert.equal(state.plus,true);
  assert.equal(state.demo,true);
  assert.equal(state.billing,false);
  assert.ok(state.until>now() && state.until<=now()+86400);
  assert.equal((await post('/verify',[{id:lifetime,token:'mock-receipt'}],a.session)).status,400);
  assert.equal(acks,before);
  assert.equal(await count('receipts'),0);
  assert.equal((await post('/drive',{},a.session)).status,403);
  assert.equal((await post('/disconnect-drive',{},a.session)).status,403);
  assert.equal((await post('/delete-account',{},a.session)).status,200);
  assert.equal((await post('/verify',[],a.session)).status,401);
  assert.equal((await post('/verify',[],b.session)).status,200);
  await post('/logout',{},b.session);
  assert.equal(await count('sessions'),0);
});
test('código de demonstração inativo por padrão e fora de teste interno',async()=>{
  const {demoSession}=await import('./src/auth.mjs');
  for (const env of [{STAGE:'internal'},{STAGE:'production',DEMO_CODE_SHA256:await digest(demoCode)}]) {
    await assert.rejects(demoSession(env,{code:demoCode}),e=>e.status===404);
  }
});

test('lista opcional de testadores não admite contatos não selecionados',async()=>{
  const {testAccountAllowed}=await import('./src/auth.mjs');
  const env={STAGE:'internal',TEST_EMAIL:email};
  assert.equal(await testAccountAllowed(env,'new@example.org'),false);
  env.TESTER_EMAIL_HASHES=await digest('new@example.org');
  assert.equal(await testAccountAllowed(env,'NEW@example.org'),true);
  assert.equal(await testAccountAllowed(env,email),true);
  assert.equal(await testAccountAllowed(env,'any@example.org'),false);
  delete env.TESTER_EMAIL_HASHES;
  assert.equal(await testAccountAllowed(env,'new@example.org'),false);
});

// Separate local database, generated keys and intercepted Google APIs only.
const order=[{id:subscription,token:'synthetic-sub'}];
const loadAccount=async(session,posts=[])=>{
  const reply=await post('/verify',posts,session);
  assert.equal(reply.status,200);
  return reply.json();
};
const expireCachedPeriod=()=>db.prepare('UPDATE receipts SET until=1,retry_at=0').run();
const cleanup=async()=>{
  const result=await (await mf.getWorker()).scheduled({cron:'7,22,37,52 * * * *'});
  assert.equal(result.outcome,'ok');
};
async function activatePlan(plan) {
  simulatedSub=structuredClone(subscribed);
  delete simulatedSub.testPurchase;
  simulatedSub.acknowledgementState='ACKNOWLEDGEMENT_STATE_PENDING';
  simulatedSub.lineItems[0].offerDetails.basePlanId=plan;
  const session=await login(),before=subAcks;
  const initial=await loadAccount(session,order);
  assert.ok(initial.plus && initial.subscription && initial.billing);
  assert.equal(subAcks,before+1);
  return session;
}
describe('vendas sem acesso à rede',()=>{
  beforeEach(async()=>{
    await mf.dispose();
    offline=false;
    subAcks=0;
    refund=false;
    simulatedLife=structuredClone(paid);
    subOffline=false;
    await initialize('production');
  });
  test('vitalício em produção emulada, pendência, aprovação, restauração e revogação',async()=>{
    const session=await login();
    const life=[{id:lifetime,token:'mock-receipt'}];
    const before=acks;
    assert.equal((await loadAccount(session,life)).plus,false);
    delete simulatedLife.testPurchaseContext;
    simulatedLife.purchaseStateContext.purchaseState='PENDING';
    assert.equal((await loadAccount(session,life)).plus,false);
    assert.equal(acks,before);
    simulatedLife.purchaseStateContext.purchaseState='PURCHASED';
    const awarded=await loadAccount(session,life);
    assert.ok(awarded.plus && !awarded.subscription);
    await cleanup();
    const second=await login();
    assert.ok((await loadAccount(second)).plus);
    assert.equal(acks,before+1);
    simulatedLife.productLineItem[0].productOfferDetails.refundableQuantity=0;
    assert.equal((await loadAccount(second)).plus,false);
    assert.equal(await count('receipts'),0);
  });
  test('assinatura em outra conta ou pendente não é confirmada pelo verificador',async()=>{
    const session=await login();
    simulatedSub=structuredClone(subscribed);
    delete simulatedSub.testPurchase;
    simulatedSub.acknowledgementState='ACKNOWLEDGEMENT_STATE_PENDING';
    simulatedSub.externalAccountIdentifiers.obfuscatedExternalAccountId='different';
    assert.equal((await loadAccount(session,order)).plus,false);
    simulatedSub.externalAccountIdentifiers.obfuscatedExternalAccountId=uid;
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_PENDING';
    assert.equal((await loadAccount(session,order)).plus,false);
    assert.equal(subAcks,0);
    assert.equal(await count('receipts'),0);
  });
  test('Alpha confirma testes Google da mesma conta por até cinco minutos, sem persistir',async()=>{
    await mf.dispose();
    await initialize('production',{PLAY_LICENSE_SANDBOX:'true'});
    assert.deepEqual(await (await get('/health')).json(),
      {package:pkg,status:'ok',billing:true,testPurchases:false,licenseSandbox:true});
    const s=await login();
    simulatedSub=structuredClone(subscribed);
    simulatedSub.acknowledgementState='ACKNOWLEDGEMENT_STATE_PENDING';
    simulatedSub.externalAccountIdentifiers.obfuscatedExternalAccountId='another';
    assert.equal((await loadAccount(s,order)).purchaseStatus,'account');
    simulatedSub.externalAccountIdentifiers.obfuscatedExternalAccountId=uid;
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_PENDING';
    assert.equal((await loadAccount(s,order)).plus,false);
    assert.equal(subAcks,0);
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_ACTIVE';
    const grant=await loadAccount(s,order);
    assert.ok(grant.plus && grant.subscription && grant.licenseTest);
    assert.ok(grant.until>now() && grant.until<=now()+300);
    assert.equal(subAcks,1);
    assert.equal((await loadAccount(s)).plus,false);
    simulatedSub.lineItems[0].offerDetails.basePlanId='anual';
    const end=now()+92;
    simulatedSub.lineItems[0].expiryTime=new Date(end*1000).toISOString();
    assert.equal((await loadAccount(s,order)).until,end);
    assert.equal(subAcks,1);
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_EXPIRED';
    const expired=await loadAccount(s,order);
    assert.ok(expired.billing && !expired.plus && expired.purchaseStatus==='expired');
    assert.equal(await count('receipts'),0);
  });
  test('Alpha separa teste vitalício de vendas e não confunde um recibo inválido com expiração',async()=>{
    await mf.dispose();
    await initialize('production',{PLAY_LICENSE_SANDBOX:'true'});
    const s=await login(),life=[{id:lifetime,token:'mock-receipt'}];
    const before=acks;
    const simulated=await loadAccount(s,life);
    assert.ok(simulated.plus && simulated.licenseTest && !simulated.subscription);
    assert.ok(simulated.until<=now()+300 && simulated.until>now());
    assert.equal(acks,before+1);
    assert.equal(await count('receipts'),0);
    simulatedSub=structuredClone(subscribed);
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_EXPIRED';
    refund=true;
    const mixed=await loadAccount(s,[...life,...order]);
    assert.ok(!mixed.plus && mixed.purchaseStatus==='unconfirmed');
    refund=false;
    const real=await activatePlan('mensal');
    const active=await loadAccount(real,life);
    assert.ok(active.plus && !active.licenseTest && active.subscription && active.until>now()+300);
    assert.equal(await count('receipts'),1);
  });
  test('modo produção emulado recusa recibo de teste e convite mesmo com configuração indevida',async()=>{
    const health=await (await get('/health')).json();
    assert.deepEqual(health,{package:pkg,status:'ok',billing:true,testPurchases:false});
    assert.equal((await post('/demo',{code:demoCode})).status,404);
    const session=await login();
    simulatedSub=structuredClone(subscribed);
    assert.equal((await loadAccount(session,order)).plus,false);
    assert.equal(subAcks,0);
    assert.equal(await count('receipts'),0);
  });
  test('revisor em produção acessa Plus e Drive sem pedidos e sem alterar outros usuários',async()=>{
    await mf.dispose();
    await initialize('production',{TEST_EMAIL:'',PRODUCTION_REVIEW_EMAIL_SHA256:await digest(reviewEmail)});
    const before=acks;
    try {
      reviewLogin=true;
      const session=await login(true);
      const result=await loadAccount(session);
      assert.equal(result.plus,true);
      assert.equal(result.billing,false);
      assert.equal(result.subscription,false);
      assert.ok(result.until<=now()+21600 && result.until>now());
      assert.equal((await post('/verify',[{id:lifetime,token:'mock-receipt'}],session)).status,400);
      assert.equal((await (await post('/drive',{},session)).json()).access,'drive-temporary');
      assert.equal((await post('/logout',{},session)).status,200);
      assert.equal((await post('/verify',[],session)).status,401);
      assert.equal((await loadAccount(await login(false))).plus,true);
    } finally { reviewLogin=false; }
    const regular=await loadAccount(await login());
    assert.equal(regular.plus,false);
    assert.equal(regular.billing,true);
    assert.equal(await count('receipts'),0);
    assert.equal(acks,before);
  });
  for (const plan of ['mensal','anual']) test('produção emulada, renovação '+plan+' sem reabrir o Android',async()=>{
    const session=await activatePlan(plan);
    const before=subAcks;
    await expireCachedPeriod();
    const expiry=now()+(plan==='mensal'?30:365)*86400;
    simulatedSub.lineItems[0].expiryTime=new Date(expiry*1000).toISOString();
    await cleanup();
    assert.equal((await db.prepare('SELECT until FROM receipts').first()).until,expiry);
    const second=await login();
    const restored=await loadAccount(second);
    assert.ok(restored.plus && restored.subscription);
    assert.equal(restored.until,expiry);
    assert.equal(subAcks,before);
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_CANCELED';
    assert.ok((await loadAccount(session)).plus);
    simulatedSub.subscriptionState='SUBSCRIPTION_STATE_EXPIRED';
    await expireCachedPeriod();
    await cleanup();
    assert.equal(await count('receipts'),0);
    assert.equal((await loadAccount(second)).plus,false);
  });
  test('falha transitória preserva vínculo sem prorrogar o Plus, nova consulta recupera',async()=>{
    const session=await activatePlan('mensal');
    await expireCachedPeriod();
    try {
      subOffline=true;
      await cleanup();
      const row=await db.prepare('SELECT until,retry_at FROM receipts').first();
      assert.equal(row.until,1);
      assert.ok(row.retry_at>now());
      assert.equal((await post('/verify',[],session)).status,503);
    } finally { subOffline=false; }
    assert.ok((await loadAccount(session)).plus);
    assert.equal((await db.prepare('SELECT retry_at FROM receipts').first()).retry_at,0);
    assert.equal((await post('/delete-account',{},session)).status,200);
    assert.equal(await count('receipts'),0);
  });
  test('pagamento suspenso ou pausado retira o Plus e impede nova venda até a recuperação',async()=>{
    const session=await activatePlan('mensal');
    for (const state of ['ON_HOLD','PAUSED']) {
      await expireCachedPeriod();
      simulatedSub.subscriptionState='SUBSCRIPTION_STATE_'+state;
      await cleanup();
      const row=await db.prepare('SELECT until,retry_at FROM receipts').first();
      assert.equal(row.until,0);
      assert.ok(row.retry_at>now());
      const suspended=await loadAccount(session);
      assert.equal(suspended.plus,false);
      assert.equal(suspended.billing,false);
      simulatedSub.subscriptionState='SUBSCRIPTION_STATE_ACTIVE';
      assert.ok((await loadAccount(session)).plus);
    }
    assert.equal((await post('/delete-account',{},session)).status,200);
    await cleanup();
    assert.equal(await count('receipts'),0);
  });
});
