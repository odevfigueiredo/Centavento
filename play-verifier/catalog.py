"""Read-only Google Play catalog check. Uses the server's Android Publisher identity."""
import sys
from decimal import Decimal, InvalidOperation
from main import Google, PACKAGE, SUB, LIFE, LIFE_OPTION


def valid_price(region, cents):
    if region.get('regionCode') != 'BR':
        return False
    price = region.get('price', {})
    if price.get('currencyCode') != 'BRL':
        return False
    try:
        total = Decimal(str(price.get('units', 0))) + Decimal(str(price.get('nanos', 0))) / 10**9
        return total == Decimal(cents) / 100
    except InvalidOperation:
        return False


def validate(sub, life):
    if (sub.get('packageName'), sub.get('productId')) != (PACKAGE, SUB):
        raise ValueError('Assinatura ou pacote diferente do Centavento.')
    if (life.get('packageName'), life.get('productId')) != (PACKAGE, LIFE):
        raise ValueError('Produto vitalício ou pacote diferente do Centavento.')
    checks = {}
    for key, period, cents in [('mensal','P1M',790), ('anual','P1Y',5990)]:
        checks[key] = any(
            x.get('basePlanId') == key and x.get('state') == 'ACTIVE'
            and x.get('autoRenewingBasePlanType', {}).get('billingPeriodDuration') == period
            and any(r.get('newSubscriberAvailability') is True and valid_price(r,cents)
                    for r in x.get('regionalConfigs', []))
            for x in sub.get('basePlans', []))
    active = [x for x in life.get('purchaseOptions', []) if x.get('state') == 'ACTIVE']
    checks[LIFE] = (len(active) == 1 and active[0].get('purchaseOptionId') == LIFE_OPTION
                    and isinstance(active[0].get('buyOption'), dict)
                    and active[0]['buyOption'].get('multiQuantityEnabled', False) is False
                    and any(r.get('availability') == 'AVAILABLE' and valid_price(r,12990)
                            for r in active[0].get('regionalPricingAndAvailabilityConfigs', [])))
    return checks


def fetch_catalog(play):
    base = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}'
    def fetch(route):
        res = play.get(base + '/' + route, timeout=15)
        res.raise_for_status()
        return res.json()
    return validate(fetch('subscriptions/' + SUB), fetch('oneTimeProducts/' + LIFE))


def run():
    try:
        checks = fetch_catalog(Google().play)
    except Exception as exc:
        status = getattr(getattr(exc, 'response', None), 'status_code', None)
        print('Sem comprovação do catálogo. Confira credenciais, permissões e IDs.',
              type(exc).__name__, status or '')
        return 2
    for key, ready in checks.items():
        print(key, 'OK' if ready else 'PENDENTE')
    return 0 if all(checks.values()) else 1


if __name__ == '__main__':
    sys.exit(run())
