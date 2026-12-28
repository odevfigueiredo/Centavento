import { b64, digest, exchange, google, now, open, requireOk, seal, tokenURL, un64, utf8 } from './security.mjs';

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
  const data=await api.get(kind,token);
  if (!data) return 0;
  const test=data.testPurchase!=null || data.testPurchaseContext!=null;
  if (test !== (stage==='internal')) return 0;
  let until=0;
  if (kind===subscription) {
    if (data.externalAccountIdentifiers?.obfuscatedExternalAccountId!==uid ||
        !['SUBSCRIPTION_STATE_ACTIVE','SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
          'SUBSCRIPTION_STATE_CANCELED'].includes(data.subscriptionState)) return 0;
    for (const item of data.lineItems || []) {
      if (item.productId!==subscription || !['mensal','anual'].includes(item.offerDetails?.basePlanId)) continue;
      const expiry=Math.floor(Date.parse(item.expiryTime)/1000);
      if (Number.isFinite(expiry)) until=Math.max(until,expiry);
    }
  } else if (kind===lifetime) {
    if (data.obfuscatedExternalAccountId!==uid || data.purchaseStateContext?.purchaseState!=='PURCHASED' ||
        data.productLineItem?.length!==1 || data.productLineItem[0]?.productId!==lifetime) return 0;
    const offer=data.productLineItem[0].productOfferDetails;
    if (!offer || offer.purchaseOptionId!=='vitalicio' || (offer.quantity??1)!==1 ||
        (offer.refundableQuantity??1)!==1 || offer.consumptionState==='CONSUMPTION_STATE_CONSUMED') return 0;
    until=253402300799;
  }
  if (until<=now()) return 0;
  if (data.acknowledgementState==='ACKNOWLEDGEMENT_STATE_PENDING') await api.ack(kind,token);
  else if (data.acknowledgementState!=='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED') return 0;
  return until;
}

export async function verify(env,key,user,rows) {
  requireOk(Array.isArray(rows) && rows.length<=3,400);
  const {uid,email}=user;
  const response={account:uid,email,until:0,plus:false,subscription:false,billing:false};
  const receipts=new Map();
  const label=(id,kind)=>[env.STAGE,'play',uid,kind,id].join(':');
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
  const saved=await db.prepare('SELECT id,kind,token,until FROM receipts WHERE uid=? ORDER BY until DESC LIMIT 6')
    .bind(uid).all();
  for (const old of saved.results) {
    requireOk(!receipts.has(old.id) || receipts.get(old.id).kind===old.kind,400);
    const token=await open(key,label(old.id,old.kind),old.token);
    receipts.set(old.id,{kind:old.kind,token,previous:old.until});
  }
  // A catalog outage must block checkout while allowing previously paid accounts to revalidate.
  try { response.billing=await api.ready(); } catch { response.billing=false; }
  const checked=await Promise.all([...receipts].map(async([id,r])=>({
    ...r,id,until:await entitlement(api,env.STAGE,uid,r.kind,r.token)
  })));
  const updates=[];
  for (const {id,kind,token,previous,until} of checked) {
    if (!until) {
      if (previous) updates.push(db.prepare('DELETE FROM receipts WHERE id=? AND uid=?').bind(id,uid));
      continue;
    }
    if (previous!==until) {
      const encrypted=await seal(key,label(id,kind),token);
      updates.push(db.prepare(
        'INSERT INTO receipts (id,uid,kind,token,until) SELECT ?,?,?,?,? '+
        'WHERE EXISTS(SELECT 1 FROM sessions WHERE id=? AND uid=? AND until>?) '+
        'ON CONFLICT(id) DO UPDATE SET until=excluded.until WHERE receipts.uid=excluded.uid AND receipts.kind=excluded.kind'
      ).bind(id,uid,kind,encrypted,until,user.id,uid,now()));
    }
    response.until=Math.max(response.until,until);
    response.subscription ||= kind===subscription;
  }
  if (updates.length) {
    const changes=await db.batch(updates);
    requireOk(changes.every(r=>r.meta.changes>0));
  }
  response.plus=response.until>now();
  return response;
}
