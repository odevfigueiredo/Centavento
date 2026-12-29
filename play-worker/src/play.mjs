import { b64, digest, exchange, google, importKey, now, open, requireOk, seal, tokenURL, un64, utf8 } from './security.mjs';

export const pkg = 'br.com.figueiredomotion.centavento';
export const subscription = 'centavento.plus';
export const lifetime = 'centavento.plus.lifetime';
const base = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+pkg+'/';
const scope = 'https://www.googleapis.com/auth/androidpublisher';
const encode = obj => b64(utf8(JSON.stringify(obj)));
let cached;

async function credentials(env) {
  const id = await digest(env.STAGE + ':' + env.PLAY_CREDENTIALS);
  if (cached?.id === id && cached.expires > now()+90) return cached;
  const account = JSON.parse(env.PLAY_CREDENTIALS);
  requireOk(account.client_email === 'centavento-play@figueiredomotion-centavento.iam.gserviceaccount.com',503);
  const raw = un64(account.private_key.replace(/-----[^-]+-----|\s+/g,''));
  const key = await crypto.subtle.importKey('pkcs8',raw,
    {name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['sign']);
  const header = encode({alg:'RS256',typ:'JWT',kid:account.private_key_id});
  const payload = encode({iss:account.client_email,scope,aud:tokenURL,iat:now(),exp:now()+600});
  const data = header+'.'+payload;
  const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,utf8(data));
  const tokens = await exchange({
    grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',
    assertion:data+'.'+b64(signature)
  });
  return cached = {id,token:tokens.access_token,expires:now()+Math.min(3600,tokens.expires_in),catalogUntil:0};
}

function brPrice(r,cents) {
  const p = r.price;
  return r.regionCode==='BR' && p?.currencyCode==='BRL' &&
    Number(p.units || 0)*1e9 + Number(p.nanos || 0) === cents*1e7;
}
export function catalogOK(sub,life) {
  if (sub.packageName!==pkg || sub.productId!==subscription ||
      life.packageName!==pkg || life.productId!==lifetime) return false;
  for (const [id,period,price] of [['mensal','P1M',790],['anual','P1Y',5990]]) {
    if (!sub.basePlans?.some(p=>p.basePlanId===id && p.state==='ACTIVE' &&
        p.autoRenewingBasePlanType?.billingPeriodDuration===period &&
        p.regionalConfigs?.some(r=>r.newSubscriberAvailability===true && brPrice(r,price)))) return false;
  }
  const opts=life.purchaseOptions?.filter(o=>o.state==='ACTIVE');
  return opts?.length===1 && opts[0].purchaseOptionId==='vitalicio' && !!opts[0].buyOption &&
    !opts[0].buyOption.multiQuantityEnabled &&
    !!opts[0].regionalPricingAndAvailabilityConfigs?.some(r=>r.availability==='AVAILABLE' && brPrice(r,12990));
}
export async function publisher(env) {
  if (env.ENABLE_BILLING!=='true' || !env.PLAY_CREDENTIALS) return null;
  const auth = await credentials(env);
  const call = async (route,ack=false) => {
    const res=await google(base+route,{
      headers:{Authorization:'Bearer '+auth.token,'Content-Type':'application/json'},
      ...(ack ? {method:'POST',body:'{}'} : {})
    });
    if (res.status===401 || res.status===403) { cached=undefined; requireOk(false,503); }
    if (!ack && route.startsWith('purchases/') && [400,404,410].includes(res.status)) return null;
    requireOk(res.ok,503);
    return ack ? true : res.json();
  };
  return {
    async ready() {
      if (auth.catalogUntil>now()) return true;
      const [s,l]=await Promise.all([call('subscriptions/'+subscription),call('oneTimeProducts/'+lifetime)]);
      if (!catalogOK(s,l)) return false;
      auth.catalogUntil=now()+300;
      return true;
    },
    get(kind,token) {
      return call('purchases/'+(kind===subscription?'subscriptionsv2':'productsv2')+'/tokens/'+encodeURIComponent(token));
    },
    ack(kind,token) {
      return call('purchases/'+(kind===subscription?'subscriptions':'products')+'/'+kind+
        '/tokens/'+encodeURIComponent(token)+':acknowledge',true);
    }
  };
}

export async function entitlement(api,stage,uid,kind,token) {
  return (await inspect(api,stage,uid,kind,token)).until;
}

async function inspect(api,stage,uid,kind,token,allowSandbox=false) {
  requireOk(stage==='internal' || stage==='production',503);
  const data=await api.get(kind,token);
  const result={until:0,retryAt:0,status:'unconfirmed'};
  if (!data) return result;
  const test=data.testPurchase!=null || data.testPurchaseContext!=null;
  // This decision uses only Android Publisher's response, never client flags.
  const sandbox=test && stage==='production' && allowSandbox;
  if (test !== (stage==='internal') && !sandbox) return {...result,status:test?'test':'live'};
  let until=0;
  if (kind===subscription) {
    const account=data.externalAccountIdentifiers?.obfuscatedExternalAccountId;
    if (account!==uid) return {...result,status:account?'account':'unconfirmed'};
    const items=(data.lineItems || []).filter(item=>item.productId===subscription &&
      ['mensal','anual'].includes(item.offerDetails?.basePlanId));
    if (!items.length) return result;
    if (['SUBSCRIPTION_STATE_ON_HOLD','SUBSCRIPTION_STATE_PAUSED'].includes(data.subscriptionState)) {
      return {...result,status:'paused',retryAt:sandbox?0:now()+86400};
    }
    if (data.subscriptionState==='SUBSCRIPTION_STATE_EXPIRED') return {...result,status:'expired'};
    if (!['SUBSCRIPTION_STATE_ACTIVE','SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
          'SUBSCRIPTION_STATE_CANCELED'].includes(data.subscriptionState)) return result;
    for (const item of items) {
      const expiry=Math.floor(Date.parse(item.expiryTime)/1000);
      if (Number.isFinite(expiry)) until=Math.max(until,expiry);
    }
  } else if (kind===lifetime) {
    if (data.obfuscatedExternalAccountId!==uid)
      return {...result,status:data.obfuscatedExternalAccountId?'account':'unconfirmed'};
    if (data.purchaseStateContext?.purchaseState!=='PURCHASED' ||
        data.productLineItem?.length!==1 || data.productLineItem[0]?.productId!==lifetime) return result;
    const offer=data.productLineItem[0].productOfferDetails;
    if (!offer || offer.purchaseOptionId!=='vitalicio' || (offer.quantity??1)!==1 ||
        (offer.refundableQuantity??1)!==1 || offer.consumptionState==='CONSUMPTION_STATE_CONSUMED') return result;
    until=253402300799;
  }
  if (until<=now()) return until>0 && data.subscriptionState==='SUBSCRIPTION_STATE_CANCELED'
    ? {...result,status:'expired'} : result;
  if (data.acknowledgementState==='ACKNOWLEDGEMENT_STATE_PENDING') await api.ack(kind,token);
  else if (data.acknowledgementState!=='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED') return result;
  return {...result,status:'active',sandbox,until:sandbox?Math.min(now()+300,until):until};
}

const receiptLabel=(stage,uid,id,kind)=>[stage,'play',uid,kind,id].join(':');

// Only touch the exact row we read. A concurrent restore or deletion wins.
function existingUpdate(db,row,until,retryAt) {
  const where=' WHERE id=? AND uid=? AND kind=? AND until=? AND retry_at=? AND token=?';
  const args=[row.id,row.uid,row.kind,row.until,row.retry_at,row.token];
  if (!until && !retryAt) return db.prepare('DELETE FROM receipts'+where).bind(...args);
  return db.prepare('UPDATE receipts SET until=?,retry_at=?'+where).bind(until,retryAt,...args);
}

export async function renewDue(env,time) {
  if (env.ENABLE_BILLING!=='true') return;
  const db=env.DB;
  const due=await db.prepare("SELECT * FROM receipts WHERE kind='centavento.plus' "+
    'AND max(until,retry_at)<=? ORDER BY max(until,retry_at) LIMIT 5').bind(time).all();
  if (!due.results.length) return;
  const api=await publisher(env);
  requireOk(api,503);
  const key=await importKey(env.STORAGE_KEY);
  const updates=[];
  for (const row of due.results) {
    try {
      const token=await open(key,receiptLabel(env.STAGE,row.uid,row.id,row.kind),row.token);
      const {until,retryAt}=await inspect(api,env.STAGE,row.uid,row.kind,token);
      updates.push(existingUpdate(db,row,until,retryAt));
    } catch {
      // A temporary error neither grants time nor discards proof of purchase.
      updates.push(existingUpdate(db,row,row.until,time+3600));
    }
  }
  await db.batch(updates);
}

export async function verify(env,key,user,rows) {
  requireOk(Array.isArray(rows) && rows.length<=3,400);
  const {uid,email}=user;
  const response={account:uid,email,until:0,plus:false,subscription:false,billing:false};
  // Review is a non-billable account grant, never a Play receipt. Grant at
  // most six hours at a time, renewed by the existing authenticated refresh.
  if (user.review && (env.STAGE==='internal' ||
      (env.STAGE==='production' && env.PRODUCTION_REVIEW_EMAIL_SHA256))) {
    requireOk(rows.length===0,400);
    response.until=Math.min(user.until,now()+21600);
    response.plus=response.until>now();
    return response;
  }
  const receipts=new Map();
  const label=(id,kind)=>receiptLabel(env.STAGE,uid,id,kind);
  for (const row of rows) {
    requireOk([subscription,lifetime].includes(row?.id) && typeof row.token==='string' &&
      /^[\x21-\x7e]{1,4096}$/.test(row.token) && !['.','..'].includes(row.token),400);
    const id=await digest(row.token);
    requireOk(!receipts.has(id) || receipts.get(id).kind===row.id,400);
    receipts.set(id,{kind:row.id,token:row.token});
  }
  const api=await publisher(env);
  if (!api) { requireOk(!rows.length); return response; }
  const db=env.DB;
  const saved=await db.prepare('SELECT * FROM receipts WHERE uid=? ORDER BY until DESC LIMIT 6')
    .bind(uid).all();
  for (const old of saved.results) {
    requireOk(!receipts.has(old.id) || receipts.get(old.id).kind===old.kind,400);
    const token=await open(key,label(old.id,old.kind),old.token);
    receipts.set(old.id,{kind:old.kind,token,previous:old});
  }
  // A catalog outage must block checkout while allowing previously paid accounts to revalidate.
  try { response.billing=await api.ready(); } catch { response.billing=false; }
  const checked=await Promise.all([...receipts].map(async([id,r])=>({
    ...r,id,...await inspect(api,env.STAGE,uid,r.kind,r.token,
      !r.previous && env.PLAY_LICENSE_SANDBOX==='true')
  })));
  // Terminal receipts may linger in the Play cache after a test expires.
  // Never clear an unresolved purchase just because an older one expired.
  const statuses=checked.filter(r=>!r.previous).map(r=>r.status);
  if (statuses.length) response.purchaseStatus=
    statuses.find(s=>s!=='expired' && s!=='active') || (statuses.includes('active')?'active':'expired');
  const updates=[];
  let sandboxGrant;
  for (const {id,kind,token,previous,until,retryAt,sandbox,status} of checked) {
    if (status==='paused') response.purchaseStatus='paused';
    if (retryAt) response.billing=false;
    // A timed test grant requires the device to submit proof each time.
    // It must never reach commercial storage, renewal jobs or other sessions.
    if (sandbox) {
      if (!sandboxGrant || until> sandboxGrant.until) sandboxGrant={until,kind};
      continue;
    }
    if (previous && (!until || until!==previous.until || previous.retry_at)) {
      updates.push(existingUpdate(db,previous,until,retryAt));
    }
    if (!until) continue;
    if (!previous) {
      const encrypted=await seal(key,label(id,kind),token);
      updates.push(db.prepare(
        'INSERT INTO receipts (id,uid,kind,token,until) SELECT ?,?,?,?,? '+
        'WHERE EXISTS(SELECT 1 FROM sessions WHERE id=? AND uid=? AND until>?) '+
        'ON CONFLICT(id) DO NOTHING'
      ).bind(id,uid,kind,encrypted,until,user.id,uid,now()));
    }
    response.until=Math.max(response.until,until);
    response.subscription ||= kind===subscription;
  }
  if (updates.length) {
    const changes=await db.batch(updates);
    // A concurrent update calls for a retry, not an authentication failure.
    requireOk(changes.every(r=>r.meta.changes>0),503);
  }
  if (!response.until && sandboxGrant && sandboxGrant.until>now()) {
    response.until=Math.min(sandboxGrant.until,user.until);
    response.subscription=sandboxGrant.kind===subscription;
    response.licenseTest=true;
  }
  response.plus=response.until>now();
  return response;
}
