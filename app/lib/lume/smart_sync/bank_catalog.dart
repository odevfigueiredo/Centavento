import 'notification_parser.dart';
import 'smart_models.dart';

enum SmartSupport {
  validated('Validado'),
  experimental('Experimental'),
  unverified('Sem validação');

  const SmartSupport(this.label);
  final String label;
}

/// Uma instância por aplicativo. A seleção depende exclusivamente do pacote
/// autorizado, nunca de um banco mencionado no título ou no corpo.
class SmartBank {
  const SmartBank(
    this.name,
    this.packageName,
    this.interpreter, {
    this.support = SmartSupport.experimental,
  });

  final String name;
  final String packageName;
  final SmartInterpreter interpreter;
  final SmartSupport support;
}

abstract interface class SmartInterpreter {
  SmartEvent? parse(
      String packageName, String bank, String text, DateTime postedAt);
}

/// Não inferir o produto ou o meio de pagamento a partir da marca. Especializar
/// um interpretador somente com exemplos representativos da instituição.
class PortugueseInterpreter implements SmartInterpreter {
  const PortugueseInterpreter(this.headers);
  final List<String> headers;
  @override
  SmartEvent? parse(
      String packageName, String bank, String text, DateTime postedAt) {
    final content = text.trimLeft();
    for (final header in headers) {
      if (content.length > header.length &&
          normalizedText(content.substring(0, header.length)) ==
              normalizedText(header) &&
          RegExp(r'^[\n\r:|–—-]').hasMatch(content.substring(header.length))) {
        return parseFinancialText(
            packageName, bank, content.substring(header.length + 1), postedAt);
      }
    }
    return parseFinancialText(packageName, bank, content, postedAt);
  }
}

// Pacotes e publicadores consultados na Play Store. Fontes e critérios de
// validação estão em docs/SMART_SYNC_BANCOS.md.
const smartBanks = <SmartBank>[
  SmartBank('Nubank', 'com.nu.production',
      PortugueseInterpreter(['Nubank', 'Nu Pagamentos'])),
  SmartBank('Banco Inter', 'br.com.intermedium',
      PortugueseInterpreter(['Inter', 'Banco Inter'])),
  SmartBank('Banco do Brasil', 'br.com.bb.android',
      PortugueseInterpreter(['Banco do Brasil', 'BB'])),
  SmartBank(
      'CAIXA',
      'br.gov.caixa.superapp',
      PortugueseInterpreter(
          ['Novo App CAIXA', 'CAIXA', 'Caixa Econômica Federal'])),
  SmartBank('CAIXA (app anterior)', 'br.com.gabba.Caixa',
      PortugueseInterpreter(['CAIXA', 'Caixa Econômica Federal'])),
  SmartBank(
      'CAIXA Tem', 'br.gov.caixa.tem', PortugueseInterpreter(['CAIXA Tem'])),
  SmartBank('Itaú', 'com.itau',
      PortugueseInterpreter(['Banco Itaú', 'Itaú', 'Itaú Unibanco'])),
  SmartBank('Santander', 'com.santander.app',
      PortugueseInterpreter(['Santander', 'Santander Brasil'])),
  SmartBank('Bradesco', 'com.bradesco',
      PortugueseInterpreter(['Bradesco', 'Banco Bradesco'])),
  SmartBank('Bradesco Cartões', 'br.com.bradesco.cartoes',
      PortugueseInterpreter(['Bradesco Cartões', 'Bradescard'])),
  SmartBank('C6 Bank', 'com.c6bank.app',
      PortugueseInterpreter(['C6 Bank', 'Banco C6'])),
  SmartBank('PicPay', 'com.picpay',
      PortugueseInterpreter(['Banco PicPay', 'PicPay'])),
  SmartBank('Mercado Pago', 'com.mercadopago.wallet',
      PortugueseInterpreter(['Mercado Pago'])),
  SmartBank('PagBank', 'br.com.uol.ps.myaccount',
      PortugueseInterpreter(['PagBank', 'Banco PagBank', 'PagSeguro'])),
  SmartBank('Banco PAN', 'br.com.bancopan.cartoes',
      PortugueseInterpreter(['Banco PAN'])),
  SmartBank('BTG Pactual', 'com.btg.pactual.banking',
      PortugueseInterpreter(['BTG Pactual Banking', 'BTG Pactual'])),
  SmartBank('Neon', 'br.com.neon',
      PortugueseInterpreter(['Neon', 'Neon Pagamentos'])),
  SmartBank('RecargaPay', 'com.recarga.recarga',
      PortugueseInterpreter(['RecargaPay'])),
  SmartBank('XP', 'br.com.xp.carteira',
      PortugueseInterpreter(['XP', 'XP Investimentos'])),
  SmartBank('Rico', 'br.com.rico.mobile',
      PortugueseInterpreter(['Rico', 'Rico Investimentos'])),
  SmartBank('Sofisa Direto', 'goova.sofisa.client.v2',
      PortugueseInterpreter(['Sofisa Direto', 'Banco Sofisa'])),
  SmartBank('Banco Bmg', 'br.com.bancobmg.bancodigital',
      PortugueseInterpreter(['Banco Bmg', 'Bmg'])),
  SmartBank('Will Bank', 'br.com.meupag',
      PortugueseInterpreter(['Will Bank', 'Banco Will']),
      support: SmartSupport.unverified),
];

final _byPackage = {for (final bank in smartBanks) bank.packageName: bank};

SmartBank? smartBankFor(String packageName) => _byPackage[packageName];
