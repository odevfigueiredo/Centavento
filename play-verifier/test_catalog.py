import unittest
from unittest.mock import Mock
from catalog import fetch_catalog, validate
from main import SUB, LIFE, PACKAGE


class CatalogTest(unittest.TestCase):
    def setUp(self):
        def regional(units):
            return {'regionCode':'BR', 'newSubscriberAvailability':True,
                    'availability':'AVAILABLE', 'price':{'currencyCode':'BRL',
                    'units':str(units), 'nanos':900000000}}
        self.sub={'productId':SUB,'packageName':PACKAGE,'basePlans':[
            {'basePlanId':plan, 'autoRenewingBasePlanType':{'billingPeriodDuration':period},
             'state':'ACTIVE', 'regionalConfigs':[regional(price)]}
            for plan,period,price in [('mensal','P1M',7),('anual','P1Y',59)]]}
        self.life={'productId':LIFE, 'packageName':PACKAGE,'purchaseOptions':[
            {'purchaseOptionId':'vitalicio','buyOption':{},'state':'ACTIVE','regionalPricingAndAvailabilityConfigs':[regional(129)]}]}

    def test_correct_catalog_uses_only_get(self):
        play=Mock()
        play.get.return_value.json.side_effect=[self.sub,self.life]
        self.assertTrue(all(fetch_catalog(play).values()))
        self.assertEqual(play.get.call_count,2)
        play.post.assert_not_called()
        self.assertTrue(play.get.call_args_list[0].args[0].endswith('/subscriptions/'+SUB))
        self.assertTrue(play.get.call_args_list[1].args[0].endswith('/oneTimeProducts/'+LIFE))

    def test_inactive_and_wrong_price(self):
        self.sub['basePlans'][1]['state']='DRAFT'
        self.life['purchaseOptions'][0]['regionalPricingAndAvailabilityConfigs'][0]['price']['units']='59'
        self.assertEqual(validate(self.sub,self.life),{'mensal':True,'anual':False,LIFE:False})

    def test_wrong_period_and_no_brazil(self):
        self.sub['basePlans'][0]['autoRenewingBasePlanType']['billingPeriodDuration']='P3M'
        self.sub['basePlans'][1]['regionalConfigs'][0]['regionCode']='PT'
        self.assertEqual(validate(self.sub,self.life),{'mensal':False,'anual':False,LIFE:True})

    def test_wrong_lifetime_option_or_multi_quantity(self):
        option = self.life['purchaseOptions'][0]
        option['purchaseOptionId'] = 'outro'
        self.assertFalse(validate(self.sub,self.life)[LIFE])
        option['purchaseOptionId'] = 'vitalicio'
        option['buyOption']['multiQuantityEnabled'] = True
        self.assertFalse(validate(self.sub,self.life)[LIFE])

    def test_wrong_app_rejected(self):
        self.life['packageName'] += '.previa'
        with self.assertRaises(ValueError):
            validate(self.sub,self.life)
