import os
import tempfile
import unittest
from pathlib import Path
from datetime import datetime, timezone
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit
from cryptography.fernet import Fernet
import main as m

class Purchases(unittest.TestCase):
    def setUp(self):
        d=tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        m.app.config.update(TESTING=True,SECRET_KEY='x'*40,DATABASE=str(Path(d.name)/'t.db'),
            PUBLIC_URL='https://account.example',CLIENT_ID='test',CLIENT_SECRET='private',
            KEY=Fernet.generate_key(),PLAY=True,WEB_ORIGIN='https://portal.example')
        self.client=m.app.test_client()
        self.token='short-lived-test-session'
        self.headers={'Authorization':'Bearer '+self.token}
        self.uid=m.digest('centavento:42')
        with m.database() as db:
            db.execute('INSERT INTO sessions VALUES (?,?,?,?,?)',
                (m.digest(self.token),self.uid,'me@example.com',m.now()+1800,None))
        engine=patch.object(m,'Google',autospec=True)
        self.google=engine.start().return_value
        self.addCleanup(engine.stop)
        self.life={'productLineItem':[{'productId':m.LIFE}],'purchaseStateContext':{'purchaseState':'PURCHASED'},
                   'obfuscatedExternalAccountId':self.uid,'acknowledgementState':'ACKNOWLEDGEMENT_STATE_PENDING'}
        self.sub={'externalAccountIdentifiers':{'obfuscatedExternalAccountId':self.uid},
                  'subscriptionState':'SUBSCRIPTION_STATE_ACTIVE','acknowledgementState':'ACKNOWLEDGEMENT_STATE_PENDING',
                  'lineItems':[{'productId':m.SUB,'offerDetails':{'basePlanId':'mensal'},
                     'expiryTime':datetime.fromtimestamp(m.now()+300,timezone.utc).isoformat()}]}

    def post(self,path,data=None):
        return self.client.post(path,json={} if data is None else data,headers=self.headers,base_url='https://account.example')

    def check(self,kind,token='demo'):
        result=self.post('/verify',[dict(id=kind,token=token)] if kind else [])
        self.assertEqual(result.status_code,200)
        return result.json['plus']

    def test_lifetime_restore_and_refund(self):
        self.google.get.return_value=self.life
        self.assertTrue(self.check(m.LIFE))
        self.google.acknowledge.assert_called_once_with(m.LIFE,'demo')
        self.life['acknowledgementState']='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED'
        self.assertTrue(self.check(None))
        self.life['purchaseStateContext']['purchaseState']='CANCELLED'
        self.assertFalse(self.check(None))
        self.google.acknowledge.assert_called_once()

    def test_lifetime_rejects_other_option_refund_and_multiple_units(self):
        self.google.get.return_value = self.life
        item = self.life['productLineItem'][0]
        for changes in ({'purchaseOptionId':'outro'}, {'quantity':2}, {'refundableQuantity':0},
                        {'consumptionState':'CONSUMPTION_STATE_CONSUMED'}):
            item['productOfferDetails'] = {'purchaseOptionId':'vitalicio', **changes}
            self.assertFalse(self.check(m.LIFE))
        self.google.acknowledge.assert_not_called()
        item['productOfferDetails'] = {'purchaseOptionId':'vitalicio', 'quantity':1, 'refundableQuantity':1}
        self.assertTrue(self.check(m.LIFE))

    def test_wrong_user_and_pending(self):
        self.google.get.return_value=dict(self.life,obfuscatedExternalAccountId='other')
        self.assertFalse(self.check(m.LIFE))
        self.google.get.return_value=dict(self.life,purchaseStateContext={'purchaseState':'PENDING'})
        self.assertFalse(self.check(m.LIFE))
        self.google.acknowledge.assert_not_called()

    def test_subscription_periods(self):
        self.google.get.return_value=self.sub
        for period in ('mensal','anual','desconhecido'):
            self.sub['lineItems'][0]['offerDetails']['basePlanId']=period
            self.assertEqual(self.check(m.SUB),period!='desconhecido')

    def test_lifecycle(self):
        self.google.get.return_value=self.sub
        for state in ('ACTIVE','IN_GRACE_PERIOD','CANCELED','EXPIRED','ON_HOLD','PAUSED','PENDING'):
            self.sub['subscriptionState']='SUBSCRIPTION_STATE_'+state
            self.assertEqual(self.check(m.SUB),state in ('ACTIVE','IN_GRACE_PERIOD','CANCELED'))
        self.sub['subscriptionState']='SUBSCRIPTION_STATE_CANCELED'
        self.sub['lineItems'][0]['expiryTime']='2022-01-01T00:00:00Z'
        self.assertFalse(self.check(m.SUB))

    def test_scope_and_expired_session(self):
        self.assertEqual(self.post('/drive').status_code,403)
        self.assertEqual(self.post('/logout').status_code,200)
        self.assertEqual(self.post('/verify',[]).status_code,401)

    def test_wrong_sku(self):
        self.assertEqual(self.post('/verify',[{'id':'pro','token':'fake'}]).status_code,400)
        self.assertEqual(self.post('/verify',[{'id':m.SUB,'token':''}]).status_code,400)
        self.google.get.assert_not_called()

    def test_account_delete(self):
        self.google.get.return_value=self.life
        self.assertTrue(self.check(m.LIFE))
        self.assertEqual(self.post('/delete-account').status_code,200)
        with m.database() as db:
            for table in ['sessions','receipts']:
                self.assertEqual(db.execute('SELECT count(*) FROM '+table).fetchone()[0],0)

    def test_official_account_cross_device_expiry_and_removal(self):
        m.app.config.update(PLAY=False)
        with m.database() as db:
            db.execute('INSERT INTO sales VALUES(?,?)',(self.uid,m.now()+3600))
            db.execute('INSERT INTO sessions VALUES(?,?,?,?,?)',(m.digest('second'),self.uid,'me@example.com',m.now()+60,None))
        self.assertTrue(self.check(None))
        self.headers={'Authorization':'Bearer second'}
        self.assertTrue(self.check(None))
        with m.database() as db:
            db.execute('UPDATE sales SET until=?',(m.now()-1,))
        self.assertFalse(self.check(None))
        self.assertEqual(self.post('/delete-account').status_code,200)
        with m.database() as db:
            self.assertEqual(db.execute('SELECT count(*) FROM sales').fetchone()[0],0)

    def test_checkout_disabled_when_verifier_is_login_only(self):
        m.app.config.update(PLAY=False)
        self.assertFalse(self.post('/verify',[]).json['billing'])
        m.app.config.update(PLAY=True)
        self.assertTrue(self.post('/verify',[]).json['billing'])

    def test_billing_health_identifies_package_and_test_environment(self):
        for flag in ('true', 'false'):
            with patch.dict(os.environ, ALLOW_TEST_PURCHASES=flag):
                health=self.client.get('/health').json
                self.assertEqual(health['package'],m.PACKAGE)
                self.assertTrue(health['billing'])
                self.assertEqual(health['testPurchases'],flag=='true')

    def test_license_tester_receipts_are_never_granted_in_production(self):
        for kind, receipt, key in [(m.LIFE,self.life,'testPurchaseContext'),(m.SUB,self.sub,'testPurchase')]:
            self.google.get.return_value={**receipt,key:{}}
            self.google.acknowledge.reset_mock()
            with patch.dict(os.environ, ALLOW_TEST_PURCHASES='false'):
                self.assertFalse(self.check(kind,kind))
                self.google.acknowledge.assert_not_called()
            with patch.dict(os.environ, ALLOW_TEST_PURCHASES='true'):
                self.assertTrue(self.check(kind,kind))
                self.google.acknowledge.assert_called_once_with(kind,kind)
            with m.database() as db:
                db.execute('DELETE FROM receipts')

    def test_no_billing(self):
        m.app.config.update(PLAY=False)
        self.assertFalse(self.check(None))
        self.assertEqual(self.post('/verify',[{'id':m.LIFE,'token':'a'}]).status_code,403)
        self.google.get.assert_not_called()

    def test_one_use_and_verifier(self):
        code='a'*32
        with m.database() as db:
            db.execute('INSERT INTO logins VALUES (?,?,?,?,?,?)',
              (m.digest(code),m.digest('b'*32),self.uid,'me@example.com',m.now()+60,None))
        self.assertEqual(self.post('/session',dict(code=code,verifier='c'*32)).status_code,403)
        self.assertEqual(self.post('/session',dict(code=code,verifier='b'*32)).status_code,200)
        self.assertEqual(self.post('/session',dict(code=code,verifier='b'*32)).status_code,403)

    @patch.object(m.id_token,'verify_oauth2_token')
    @patch.object(m,'exchange')
    def test_google_login(self,exchange,verify):
        challenge=m.digest('test')
        launch=self.client.get('/login?challenge='+challenge,base_url='https://account.example')
        q=parse_qs(urlsplit(launch.location).query)
        self.assertEqual(q['scope'],['openid email'])
        verify.return_value={'sub':'42','email':'me@example.com','email_verified':True,'nonce':q['nonce'][0]}
        exchange.return_value={'id_token':'signed'}
        cb=self.client.get('/callback?code=c&state='+q['state'][0],base_url='https://account.example')
        self.assertEqual(cb.status_code,200)
        self.assertEqual(cb.headers['Cache-Control'],'no-store')
        self.assertNotIn(b'signed',cb.data)

    def test_cors(self):
        r=self.client.options('/verify',headers={'Origin':'https://portal.example'})
        self.assertEqual(r.headers['Access-Control-Allow-Origin'],'https://portal.example')
        r=self.client.options('/verify',headers={'Origin':'https://other.example'})
        self.assertNotIn('Access-Control-Allow-Origin',r.headers)

    def test_network_problem_preserves_record(self):
        self.google.get.return_value=self.life
        self.assertTrue(self.check(m.LIFE))
        self.google.get.side_effect=TimeoutError
        self.assertEqual(self.post('/verify',[]).status_code,503)
        self.google.get.side_effect=None
        self.assertTrue(self.check(None))
