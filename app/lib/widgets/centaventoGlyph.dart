import 'package:budget/struct/iconObjects.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';

const _essentialGlyphs = <String, String>{
  'food': 'Alimentação',
  'groceries': 'Mercado',
  'home': 'Moradia',
  'transport': 'Transporte',
  'health': 'Saúde',
  'education': 'Educação',
  'shopping': 'Compras',
  'leisure': 'Lazer',
  'travel': 'Viagem',
  'utilities': 'Contas e serviços',
  'investments': 'Investimentos',
  'income': 'Receita',
  'gift': 'Presentes',
  'wallet': 'Carteira',
  'protection': 'Proteção',
  'other': 'Outros',
};

const _dailyGlyphs = <String, String>{
  'coffee': 'Café',
  'pets': 'Animais de estimação',
  'pharmacy': 'Farmácia',
  'fitness': 'Academia',
  'fuel': 'Combustível',
  'bicycle': 'Bicicleta',
  'parking': 'Estacionamento',
  'delivery': 'Entregas',
  'phone': 'Celular',
  'internet': 'Internet',
  'subscriptions': 'Assinaturas',
  'maintenance': 'Manutenção',
  'water': 'Água',
  'laundry': 'Lavanderia',
  'beauty': 'Beleza',
  'childcare': 'Cuidados infantis',
};

const _financeGlyphs = <String, String>{
  'credit-card': 'Cartão de crédito',
  'bank': 'Banco',
  'savings': 'Poupança',
  'taxes': 'Impostos',
  'loan': 'Empréstimo',
  'refund': 'Reembolso',
  'exchange': 'Câmbio',
  'charity': 'Doações',
  'freelance': 'Trabalho autônomo',
  'business': 'Negócios',
  'rent': 'Aluguel',
  'interest': 'Juros',
  'health-plan': 'Plano de saúde',
  'emergency': 'Emergências',
  'retirement': 'Aposentadoria',
  'equipment': 'Equipamentos',
};

const _lifeGlyphs = <String, String>{
  'home-key': 'Chaves',
  'giving': 'Apoio',
  'books': 'Livros',
  'sports': 'Esportes',
  'gaming': 'Jogos',
  'event-ticket': 'Eventos',
  'music': 'Música',
  'camera': 'Fotografia',
  'giftbox': 'Presentes especiais',
  'hardhat': 'Obras',
  'airplane': 'Avião',
  'carry-on': 'Bagagem',
  'coffee-hot': 'Café quente',
  'weather': 'Clima',
  'thermometer': 'Temperatura',
  'receipt-check': 'Comprovante',
};

const _equipmentGlyphs = <String, String>{
  'desktop-computer': 'Computador de mesa',
  'processor': 'Hardware',
  'sim-card': 'Chip de celular',
  'fruit': 'Frutas',
  'tram': 'Bonde e metrô',
  'coin-stack': 'Moedas',
  'money-bag': 'Reserva financeira',
  'note': 'Anotações',
  'internet-globe': 'Rede e internet',
  'ride-share': 'Transporte por aplicativo',
  'keyboard': 'Teclado',
  'snack': 'Lanches',
  'console': 'Consoles',
  'mouse': 'Periféricos',
  'charging': 'Carregadores',
  'receipt': 'Recibo',
};

const centaventoCategoryGlyphs = <String, String>{
  ..._essentialGlyphs,
  ..._dailyGlyphs,
  ..._financeGlyphs,
  ..._lifeGlyphs,
  ..._equipmentGlyphs,
};

const centaventoCategoryGlyphGroups = {
  'Essenciais': _essentialGlyphs,
  'Dia a dia': _dailyGlyphs,
  'Finanças': _financeGlyphs,
  'Estilo de vida': _lifeGlyphs,
  'Tecnologia e cidade': _equipmentGlyphs,
};

const _toolGlyphs = {
  'overview',
  'ledger',
  'budgets',
  'destinations',
  'import',
  'appearance',
  'backup',
  'new-entry',
};

const _signaturePrefix = 'centavento-';
const _coloredPrefix = 'centavento-color-';

String centaventoCategoryIconName(String name, {bool colored = false}) =>
    '${colored ? _coloredPrefix : _signaturePrefix}$name.png';

bool isColoredCategoryIcon(String? iconName) =>
    iconName?.startsWith(_coloredPrefix) ?? false;

String? explicitCentaventoGlyph(String? iconName) {
  if (iconName == null ||
      !iconName.startsWith(_signaturePrefix) ||
      !iconName.endsWith('.png')) {
    return null;
  }
  final prefix =
      isColoredCategoryIcon(iconName) ? _coloredPrefix : _signaturePrefix;
  final name = iconName.substring(prefix.length, iconName.length - 4);
  return centaventoCategoryGlyphs.containsKey(name) ? name : null;
}

const _categoryAliases = <String, String>{
  'image': 'other',
  'cutlery': 'food',
  'fast-food': 'food',
  'restaurant': 'food',
  'pizza': 'food',
  'food-tray': 'food',
  'coffee-cup': 'food',
  'groceries': 'groceries',
  'shopping-cart': 'groceries',
  'shopping-basket': 'groceries',
  'supermarket': 'groceries',
  'house': 'home',
  'home': 'home',
  'cottage': 'home',
  'real-estate': 'home',
  'car': 'transport',
  'car(1)': 'transport',
  'car(2)': 'transport',
  'train': 'transport',
  'bus': 'transport',
  'bicycle': 'transport',
  'fuel': 'transport',
  'medical': 'health',
  'medicine': 'health',
  'first-aid-kit': 'health',
  'hospital': 'health',
  'graduation': 'education',
  'book': 'education',
  'bookshelf': 'education',
  'graduation-cap': 'education',
  'shopping': 'shopping',
  'shopping-bag': 'shopping',
  'clothes-hanger': 'shopping',
  'dress': 'shopping',
  'popcorn': 'leisure',
  'movie-ticket': 'leisure',
  'ticket': 'leisure',
  'gamepad': 'leisure',
  'plane': 'travel',
  'suitcase': 'travel',
  'airplane': 'travel',
  'passport': 'travel',
  'electricity': 'utilities',
  'light-bulb': 'utilities',
  'bill': 'utilities',
  'bills': 'utilities',
  'charts': 'investments',
  'increase': 'investments',
  'investment': 'investments',
  'crypto': 'investments',
  'salary': 'income',
  'cash-bill-dollar': 'income',
  'dollar-coin': 'coin-stack',
  'coin': 'coin-stack',
  'money': 'income',
  'tickets': 'event-ticket',
  'gift': 'gift',
  'present': 'gift',
  'wallet': 'wallet',
  'credit-card': 'credit-card',
  'bank': 'bank',
  'shield': 'protection',
  'insurance': 'protection',
};

final _legacyIconLabels = <String, String>{
  for (final item in iconObjects)
    item.icon.toLowerCase(): item.mostLikelyCategoryName?.toLowerCase() ?? '',
};

String? centaventoGlyphForCategory(String? iconName,
    {String? categoryName, bool? signature}) {
  if (iconName == null || iconName.isEmpty) {
    return _centaventoGlyphForLabel(categoryName);
  }
  if (iconName.startsWith(_signaturePrefix)) {
    return explicitCentaventoGlyph(iconName) ??
        (categoryName == null ? null : _centaventoGlyphForLabel(categoryName));
  }
  final slug = iconName.toLowerCase().replaceFirst(RegExp(r'\.png$'), '');
  if (centaventoCategoryGlyphs.containsKey(slug)) return slug;
  if (_categoryAliases[slug] case final glyph?) return glyph;
  final words = slug + ' ' + (_legacyIconLabels[iconName.toLowerCase()] ?? '');
  final specialty = <String, String>{
    r'game|joystick|controller|xbox|playstation': 'gaming',
    r'soccer|football|basketball|sport|hockey': 'sports',
    r'camera|photo|lens': 'camera',
    r'music|guitar|piano|headphone|microphone|audio': 'music',
    r'concert|cinema|movie|popcorn|ticket': 'event-ticket',
    r'airplane|flight|\bplane\b': 'airplane',
    r'luggage|suitcase|baggage': 'carry-on',
    r'coffee|espresso': 'coffee-hot',
    r'book|library': 'books',
    r'construct|builder|helmet': 'hardhat',
    r'thermometer|fever': 'thermometer',
    r'receipt|invoice|voucher': 'receipt-check',
    r'\bweather\b|rain|cloud': 'weather',
    r'gift|present': 'giftbox',
    r'charity|donation|volunteer': 'giving',
    r'home.?key|\bkey\b': 'home-key',
  };
  for (final item in specialty.entries) {
    if (RegExp(item.key).hasMatch(slug)) return item.value;
  }
  const associations = <String, String>{
    'travel|vacation|tourism': 'travel',
    'market|grocery|groceries|vegetable': 'groceries',
    'food|restaurant|dining|meal': 'food',
    'transport|automotive|vehicle|car|bus': 'transport',
    'health|medical|doctor|dent|hospital': 'health',
    'educat|school|student': 'education',
    'technology|computer|electronic|office': 'equipment',
    'beauty|salon|cosmetic': 'beauty',
    'dog|cat|animal|pet': 'pets',
    'work|business|employment': 'business',
    'finance|bank|broker|invest': 'bank',
    'entertain|leisure|relax': 'leisure',
    'house|living|home|furniture': 'home',
    'clothes|shop|fashion': 'shopping',
    'utility|utilities|electric|energy': 'utilities',
    'phone|mobile': 'phone',
    'sport|fitness|gym': 'fitness',
    'child|baby|family': 'childcare',
  };
  for (final item in associations.entries) {
    if (RegExp(item.key).hasMatch(words)) return item.value;
  }
  return _centaventoGlyphForLabel(categoryName);
}

String _centaventoGlyphForLabel(String? category) {
  if (category == null || category.isEmpty) return 'other';
  var normalized = category.toLowerCase();
  const groups = {
    'a': 'àáâãä',
    'e': 'èéêë',
    'i': 'ìíîï',
    'o': 'òóôõö',
    'u': 'ùúûü',
    'c': 'ç'
  };
  for (final group in groups.entries) {
    normalized = normalized.replaceAll(RegExp('[${group.value}]'), group.key);
  }
  const iconsByName = <String, String>{
    'uber|99pop|aplicativo|taxi': 'ride-share',
    'periferic|mouse': 'mouse',
    'teclado': 'keyboard',
    'hardware|processador|placa.mae': 'processor',
    'pc |desktop|computador|eletronic': 'desktop-computer',
    'sim.card|chip|telefonia': 'sim-card',
    'console|videogame': 'console',
    'skin|jogo': 'gaming',
    'lanche|hamburguer|doce': 'snack',
    'estetic|beleza|cosmetic': 'beauty',
    'exercito|militar|seguranca': 'protection',
    'pessoal|saude|farmac': 'health',
    'fruta|hortifruti': 'fruit',
    'evento|show|ingresso|entretenimento': 'event-ticket',
    'bilhete|metro|trem|bonde|vt ': 'tram',
    'presente|lembranca': 'giftbox',
    'assinatura': 'subscriptions',
    'utilitari|energia|luz|eletric': 'utilities',
    'transporte|onibus': 'transport',
    'internet|fibra|wifi': 'internet-globe',
    'compra|roupa': 'shopping',
    'alimentacao|restaurante': 'food',
    'mercado': 'groceries',
  };
  for (final icon in iconsByName.entries) {
    if (RegExp(icon.key).hasMatch(normalized)) return icon.value;
  }
  return 'other';
}

double centaventoIconRadius(double size, {double? fallback}) =>
    switch (appStateSettings['lumeIconShape']) {
      'circle' => size / 2,
      'square' => 3,
      'rounded' => size * .28,
      _ => fallback ?? size * .28,
    };

BorderSide centaventoIconBorder(ColorScheme scheme, Color tint,
    {bool selected = false}) {
  if (selected) return BorderSide(color: scheme.primary, width: 2);
  return switch (appStateSettings['lumeIconBorder']) {
    'none' => BorderSide.none,
    'accent' => BorderSide(color: tint, width: 1.3),
    _ => BorderSide(color: scheme.outlineVariant),
  };
}

Color centaventoIconFill(ColorScheme scheme, Color tint) =>
    switch (appStateSettings['lumeIconFill']) {
      'bare' => Colors.transparent,
      'neutral' => scheme.surfaceContainerHigh,
      _ => Color.alphaBlend(tint.withOpacity(.14), scheme.surface),
    };

class CentaventoGlyph extends StatelessWidget {
  const CentaventoGlyph({
    super.key,
    required this.name,
    required this.fallback,
    this.size = 24,
    this.color,
    this.colored = false,
  });

  final String name;
  final IconData fallback;
  final double size;
  final Color? color;
  final bool colored;

  @override
  Widget build(BuildContext context) {
    final foreground = color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    final defaultIcon = Icon(fallback, color: foreground, size: size);
    if (!centaventoCategoryGlyphs.containsKey(name) &&
        !_toolGlyphs.contains(name)) {
      return defaultIcon;
    }
    return Image.asset(
      'assets/branding/${colored ? 'glyphs-color' : 'glyphs'}/$name.png',
      width: size,
      height: size,
      color: colored ? null : foreground,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => defaultIcon,
    );
  }
}

class CentaventoIconBadge extends StatelessWidget {
  const CentaventoIconBadge({
    super.key,
    required this.child,
    required this.color,
    this.size = 40,
    this.selected = false,
  });

  final Widget child;
  final Color color;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: centaventoIconFill(scheme, color),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(centaventoIconRadius(size)),
          side: centaventoIconBorder(scheme, color, selected: selected),
        ),
      ),
      child: child,
    );
  }
}
