"""Centavento • service for Google login, Drive consent and Play entitlement.

Place behind HTTPS with request-query logging disabled. SQLite must be persistent.
Only server-side receipts or administrator-confirmed sales grant access. No ledger is transmitted here.
"""
import hashlib
import os
import re
import secrets
import sqlite3
import time
from contextlib import contextmanager
from datetime import datetime
from urllib.parse import quote, urlencode, urlsplit

import google.auth
import requests
from cryptography.fernet import Fernet
from flask import Flask, abort, jsonify, redirect, request, session, render_template_string
from google.auth import impersonated_credentials
from google.auth.transport.requests import AuthorizedSession, Request
from google.oauth2 import id_token

PACKAGE = 'br.com.figueiredomotion.centavento'
LIFE = 'centavento.plus.lifetime'
LIFE_OPTION = 'vitalicio'
SUB = 'centavento.plus'
PUBLISHER = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}/purchases'
DRIVE_SCOPE = 'https://www.googleapis.com/auth/drive.appdata'
app = Flask(__name__)
app.config.update(MAX_CONTENT_LENGTH=24576, SESSION_COOKIE_SECURE=True,
                  SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE='Lax',
                  SECRET_KEY=os.getenv('SESSION_SECRET'), DATABASE=os.getenv('DB_PATH'),
                  PUBLIC_URL=os.getenv('PUBLIC_URL','').rstrip('/'),
                  WEB_ORIGIN=os.getenv('WEB_ORIGIN',''),
                  CLIENT_ID=os.getenv('GOOGLE_CLIENT_ID'), CLIENT_SECRET=os.getenv('GOOGLE_CLIENT_SECRET'),
                  KEY=os.getenv('RECEIPT_KEY'), PLAY=os.getenv('ENABLE_BILLING')=='true')

def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()

def now():
    return int(time.time())

def ready():
    c=app.config
    return (all(c.get(k) for k in ('SECRET_KEY','DATABASE','CLIENT_ID','CLIENT_SECRET','KEY')) and
            len(c['SECRET_KEY']) >= 32 and c['PUBLIC_URL'].startswith('https://')
            and urlsplit(c['PUBLIC_URL']).netloc and not urlsplit(c['PUBLIC_URL']).path
            and os.path.isabs(c['DATABASE']))

def box():
    return Fernet(app.config['KEY'])

@contextmanager
def database():
    db=sqlite3.connect(app.config['DATABASE'], timeout=5)
    db.row_factory=sqlite3.Row
    try:
        with db:
            db.executescript("""
            CREATE TABLE IF NOT EXISTS logins(code TEXT PRIMARY KEY,challenge TEXT,uid TEXT,email TEXT,
              until INTEGER,drive TEXT);
            CREATE TABLE IF NOT EXISTS sessions(id TEXT PRIMARY KEY,uid TEXT,email TEXT,until INTEGER,drive TEXT);
            CREATE TABLE IF NOT EXISTS receipts(id TEXT PRIMARY KEY,uid TEXT,kind TEXT,token TEXT,until INTEGER);
            CREATE TABLE IF NOT EXISTS sales(uid TEXT PRIMARY KEY,until INTEGER);
            CREATE INDEX IF NOT EXISTS owners ON receipts(uid);
            """)
            for table in ('logins','sessions'):
                db.execute('DELETE FROM '+table+' WHERE until<=?',(now(),))
            yield db
    finally:
        db.close()

@app.before_request
def before():
    if request.method=='OPTIONS':
        return '',204
    if not ready():
        return jsonify(error='not_configured'),503
    if request.method=='POST' and not request.is_json:
        abort(415)

@app.after_request
def headers(r):
    r.headers.update({'Cache-Control':'no-store','Referrer-Policy':'no-referrer',
        'X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'"})
    origin=request.headers.get('Origin')
    if origin and origin==app.config['WEB_ORIGIN'] and origin.startswith('https://'):
        r.headers.update({'Access-Control-Allow-Origin':origin,'Vary':'Origin',
          'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'Authorization, Content-Type'})
    return r

@app.errorhandler(Exception)
def failed(exc):
    from werkzeug.exceptions import HTTPException
    if isinstance(exc, HTTPException):
        return jsonify(error='access_denied' if exc.code in (401,403) else 'invalid_request'),exc.code
    app.logger.warning('Upstream or configuration error %s',type(exc).__name__)
    return jsonify(error='temporarily_unavailable'),503

@app.get('/health')
def health():
    box()
    with database() as db:
        db.execute('SELECT 1')
    return dict(status='ok', billing=app.config['PLAY'], package=PACKAGE,
                testPurchases=app.config['PLAY'] and os.getenv('ALLOW_TEST_PURCHASES')=='true')

def exchange(**params):
    r=requests.post('https://oauth2.googleapis.com/token',data=dict(
        client_id=app.config['CLIENT_ID'],client_secret=app.config['CLIENT_SECRET'],**params),timeout=10)
    if r.status_code==400:
        abort(403)
    r.raise_for_status()
    return r.json()

@app.get('/login')
def login():
    challenge=request.args.get('challenge','')
    if not re.fullmatch('[a-f0-9]{64}',challenge):
        abort(400)
    session.clear()
    session.update(challenge=challenge, state=secrets.token_urlsafe(32),nonce=secrets.token_urlsafe(32),
                   drive=request.args.get('drive')=='1', until=now()+480)
    params=dict(response_type='code',client_id=app.config['CLIENT_ID'],
                redirect_uri=app.config['PUBLIC_URL']+'/callback',state=session['state'], nonce=session['nonce'],
                scope='openid email',prompt='select_account')
    if session['drive']:
        params.update(scope='openid email '+DRIVE_SCOPE,access_type='offline',prompt='consent select_account')
    return redirect('https://accounts.google.com/o/oauth2/v2/auth?'+urlencode(params))

@app.get('/callback')
def callback():
    data=dict(session)
    session.clear()
    if (data.get('until',0)<=now() or not request.args.get('code') or
            not secrets.compare_digest(request.args.get('state',''),data['state'])):
        abort(403)
    tokens=exchange(grant_type='authorization_code',code=request.args['code'],
                    redirect_uri=app.config['PUBLIC_URL']+'/callback')
    try:
        user=id_token.verify_oauth2_token(tokens['id_token'],Request(),app.config['CLIENT_ID'])
    except (KeyError,ValueError):
        abort(403)
    if (user.get('nonce')!=data['nonce'] or user.get('email_verified') is not True or
            not user.get('sub') or not user.get('email')):
        abort(403)
    drive=None
    if data['drive']:
        if DRIVE_SCOPE not in tokens.get('scope','').split() or not tokens.get('refresh_token'):
            abort(403)
        drive=box().encrypt(tokens['refresh_token'].encode()).decode()
    code=secrets.token_urlsafe(24)
    with database() as db:
        db.execute('INSERT INTO logins VALUES (?,?,?,?,?,?)',
            (digest(code),data['challenge'],digest('centavento:'+user['sub']),user['email'],now()+180,drive))
    return render_template_string("""<!doctype html><html lang="pt-BR"><meta name="viewport" content="width=device-width">
    <title>Centavento</title><style>body{margin:10vh auto;max-width:34rem;padding:24px;font:18px/1.55 system-ui;color:#183f36}
    code{display:block;overflow-wrap:anywhere;padding:12px;background:#def5e9;border-radius:12px;user-select:all}</style>
    <h1>Volte ao Centavento</h1><p>{{email}}</p><p>Copie o código e cole apenas no Centavento que iniciou a conexão.
    Ele vale por três minutos e só funciona uma vez.</p><code>{{code}}</code>
    <p>Não envie o código a ninguém. Se você não iniciou a conexão, feche a página.</p></html>""",
        code=code,email=user['email'])

@app.post('/session')
def redeem():
    body=request.get_json()
    if not isinstance(body,dict) or not all(isinstance(body.get(k),str) and 24<=len(body[k])<=128 for k in ('code','verifier')):
        abort(400)
    with database() as db:
        row=db.execute('DELETE FROM logins WHERE code=? AND challenge=? AND until>? RETURNING *',
                       (digest(body['code']),digest(body['verifier']),now())).fetchone()
        if not row:
            abort(403)
        token=secrets.token_urlsafe(36)
        db.execute('INSERT INTO sessions VALUES (?,?,?,?,?)',
                   (digest(token),row['uid'],row['email'],now()+86400*30,row['drive']))
    return dict(session=token,account=row['uid'],email=row['email'],drive=bool(row['drive']))

def identity():
    auth=request.headers.get('Authorization','')
    if not auth.startswith('Bearer '):
        abort(401)
    with database() as db:
        row=db.execute('SELECT * FROM sessions WHERE id=? AND until>?',
                       (digest(auth[7:]),now())).fetchone()
    if row is None:
        abort(401)
    return row

@app.post('/logout')
def logout():
    user=identity()
    with database() as db:
        db.execute('DELETE FROM sessions WHERE id=?',(user['id'],))
    return {}

@app.post('/delete-account')
def delete():
    user=identity()
    with database() as db:
        for table in ('sessions','logins','receipts','sales'):
            db.execute('DELETE FROM '+table+' WHERE uid=?',(user['uid'],))
    return {}

@app.post('/disconnect-drive')
def disconnect_drive():
    user=identity()
    with database() as db:
        db.execute('UPDATE sessions SET drive=NULL WHERE id=?',(user['id'],))
    return {}

@app.post('/drive')
def drive_token():
    user=identity()
    if not user['drive']:
        abort(403)
    data=exchange(grant_type='refresh_token',refresh_token=box().decrypt(user['drive']).decode())
    return dict(access=data['access_token'],email=user['email'])

class Google:
    def __init__(self):
        scope=['https://www.googleapis.com/auth/androidpublisher']
        if os.getenv('PLAY_SERVICE_ACCOUNT'):
            source,_=google.auth.default(scopes=['https://www.googleapis.com/auth/cloud-platform'])
            credentials=impersonated_credentials.Credentials(source_credentials=source,
                    target_principal=os.environ['PLAY_SERVICE_ACCOUNT'],target_scopes=scope,lifetime=600)
        else:
            credentials,_=google.auth.default(scopes=scope)
        self.play=AuthorizedSession(credentials)

    def get(self, kind, token):
        prefix='subscriptionsv2' if kind==SUB else 'productsv2'
        r=self.play.get(f"{PUBLISHER}/{prefix}/tokens/{quote(token,safe='')}",timeout=9)
        if r.status_code in (400,404,410):
            return None
        r.raise_for_status()
        return r.json()

    def acknowledge(self,kind,token):
        method='subscriptions' if kind==SUB else 'products'
        self.play.post(f"{PUBLISHER}/{method}/{kind}/tokens/{quote(token,safe='')}:acknowledge",
                       json={},timeout=9).raise_for_status()

def check_purchase(google,uid,kind,token):
    data=google.get(kind,token)
    if not data:
        return 0
    if data.get('testPurchase') is not None or data.get('testPurchaseContext') is not None:
        if os.getenv('ALLOW_TEST_PURCHASES')!='true':
            return 0
    if kind==SUB:
        match=data.get('externalAccountIdentifiers',{}).get('obfuscatedExternalAccountId')
        if match!=uid or data.get('subscriptionState') not in (
            'SUBSCRIPTION_STATE_ACTIVE','SUBSCRIPTION_STATE_IN_GRACE_PERIOD','SUBSCRIPTION_STATE_CANCELED'):
            return 0
        valid=[int(datetime.fromisoformat(x['expiryTime'].replace('Z','+00:00')).timestamp())
               for x in data.get('lineItems',[]) if x.get('productId')==SUB and
               x.get('offerDetails',{}).get('basePlanId') in ('mensal','anual')]
        until=max(valid,default=0)
    else:
        if data.get('obfuscatedExternalAccountId')!=uid or data.get('purchaseStateContext',{}).get('purchaseState')!='PURCHASED':
            return 0
        items=data.get('productLineItem',[])
        if len(items)!=1 or items[0].get('productId')!=LIFE:
            return 0
        offer=items[0].get('productOfferDetails',{})
        if (offer.get('purchaseOptionId', LIFE_OPTION) != LIFE_OPTION
                or offer.get('quantity',1)!=1 or offer.get('refundableQuantity',1)!=1
                or offer.get('consumptionState')=='CONSUMPTION_STATE_CONSUMED'):
            return 0
        until=253402300799
    if until<=now():
        return 0
    state=data.get('acknowledgementState')
    if state=='ACKNOWLEDGEMENT_STATE_PENDING':
        google.acknowledge(kind,token)
    elif state!='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED':
        return 0
    return until

@app.post('/verify')
def verify():
    user=identity()
    rows=request.get_json()
    if not isinstance(rows,list) or len(rows)>3:
        abort(400)
    uid=user['uid']
    receipts={}
    with database() as db:
        sale=db.execute('SELECT until FROM sales WHERE uid=?',(uid,)).fetchone()
        manual=sale['until'] if sale and sale['until']>now() else 0
        for old in db.execute('SELECT * FROM receipts WHERE uid=?',(uid,)):
            receipts[old['id']]=(old['kind'],box().decrypt(old['token']).decode())
    for row in rows:
        if not isinstance(row,dict) or row.get('id') not in (SUB,LIFE):
            abort(400)
        token=row.get('token')
        if not isinstance(token,str) or not 1<=len(token)<=4096 or token in ('.','..') or not token.isprintable():
            abort(400)
        key=digest(token)
        if key in receipts and receipts[key][0]!=row['id']:
            abort(400)
        receipts[key]=(row['id'],token)
    if not app.config['PLAY']:
        if rows:
            abort(403)
        return dict(plus=bool(manual),until=manual,account=uid,email=user['email'],subscription=False,billing=False)
    google=Google() if receipts else None
    best=manual
    subscription=False
    for key,(kind,token) in receipts.items():
        until=check_purchase(google,uid,kind,token)
        with database() as db:
            if not until:
                db.execute('DELETE FROM receipts WHERE id=? AND uid=?',(key,uid))
                continue
            if not db.execute('SELECT 1 FROM sessions WHERE id=?',(user['id'],)).fetchone():
                abort(401)
            changed=db.execute("""INSERT INTO receipts VALUES(?,?,?,?,?)
                ON CONFLICT(id) DO UPDATE SET until=excluded.until WHERE receipts.uid=excluded.uid""",
                (key,uid,kind,box().encrypt(token.encode()).decode(),until))
            if not changed.rowcount:
                abort(403)
        best=max(best,until)
        subscription |= kind==SUB
    return dict(plus=best>now(),until=best,account=uid,email=user['email'],subscription=subscription,billing=True)

@app.get('/exclusao')
def deletion_instructions():
    return render_template_string('''<!doctype html><html lang="pt-BR"><meta name="viewport" content="width=device-width">
      <title>Excluir conta do Centavento</title><style>body{margin:6vh auto;max-width:36rem;padding:24px;font:18px/1.55 system-ui;color:#183f36}</style>
      <h1>Excluir conta do Centavento</h1><p>Figueiredo Motion</p>
      <p>Em Mais → Planos do Centavento, entre com a conta Google vinculada e toque em Excluir conta.</p>
      <p>Sem acesso ao app, envie a solicitação do email vinculado para
      <a href="mailto:figueiredomotion@gmail.com?subject=Excluir%20conta%20Centavento">figueiredomotion@gmail.com</a>.
      Confirme a titularidade quando solicitado. Nunca envie senhas nem códigos.</p>
      <p>A exclusão remove as sessões, as autorizações armazenadas e os vínculos de compras do serviço.
      Backups no Drive, extratos locais e registros da loja permanecem sob seu controle ou do respectivo provedor.
      Cancele assinaturas separadamente no Google Play.</p></html>''')
