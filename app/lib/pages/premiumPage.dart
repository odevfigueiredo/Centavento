import 'dart:math' as math;
import 'package:budget/lume/motion_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:budget/lume/play_charts.dart';
import 'package:budget/lume/play_categories.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:flutter/material.dart';

Future<void> showPlans(BuildContext context, String reason) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => PremiumPage(reason: reason),
  ));
}

Future<bool> _checkLimit(BuildContext context, int? limit, String what,
    Future<int> Function() count) async {
  if (limit == null) return true;
  if (limit == 0) {
    if (context.mounted) {
      await showPlans(
          context,
          'Crie categorias próprias com Plus. '
          'As cinco categorias iniciais continuam disponíveis no Grátis.');
    }
    return false;
  }
  if (await count() < limit) return context.mounted;
  if (context.mounted) {
    await showPlans(
        context,
        'Você atingiu o limite de $what do plano ' +
            playAccess.plan.title +
            '. Seus dados e o rascunho continuam disponíveis.');
  }
  return false;
}

Future<bool> checkBudgetLimit(BuildContext context) => _checkLimit(
    context,
    playAccess.plan.budgets,
    'orçamentos',
    () async => (await database.getAllBudgets()).length);

Future<bool> checkGoalLimit(BuildContext context) => _checkLimit(
    context,
    playAccess.plan.goals,
    'metas',
    () async =>
        (await database.getAllObjectives(objectiveType: ObjectiveType.goal))
            .length);

Future<bool> checkCategoryLimit(BuildContext context, bool sub) {
  final plan = playAccess.plan;
  return _checkLimit(context, sub ? plan.subcategories : plan.categories,
      sub ? 'subcategorias' : 'categorias personalizadas', () async {
    final items = await database.getAllCategories(includeSubCategories: true);
    return items
        .where((item) =>
            !isIncludedCategory(item.categoryPk) &&
            (item.mainCategoryPk != null) == sub)
        .length;
  });
}

class PremiumPage extends StatefulWidget {
  const PremiumPage({super.key, this.reason, this.access});
  final String? reason;
  final PlayAccess? access;

  @override
  State<PremiumPage> createState() => _PremiumPageState();
}

class _PremiumPageState extends State<PremiumPage> {
  PlayAccess get store => widget.access ?? playAccess;

  @override
  void initState() {
    super.initState();
    if (!store.busy && store.plan != Plan.plus) store.refresh();
  }

  Future<void> _demo() async {
    var invite = '';
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowAlignment: OverflowBarAlignment.center,
        actionsOverflowButtonSpacing: 8,
        title: const Text('Demonstração do Plus'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Use um aparelho de teste com dados fictícios. A demonstração usa o extrato local e termina ao fechar o app. Compras e Drive ficam desconectados.'),
            const SizedBox(height: 14),
            TextField(
              onChanged: (value) => invite = value.trim(),
              autocorrect: false,
              enableSuggestions: false,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Código do convite'),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, invite),
              child: const Text('Iniciar', textAlign: TextAlign.center)),
        ],
      ),
    );
    if (mounted && code != null && code.isNotEmpty) await store.startDemo(code);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                actionsAlignment: MainAxisAlignment.center,
                actionsOverflowAlignment: OverflowBarAlignment.center,
                actionsOverflowButtonSpacing: 8,
                title: const Text('Excluir conta Centavento?'),
                content: const Text(
                    'Remove o acesso de todos os aparelhos e os vínculos de compras. O extrato local e as cópias do Drive permanecem. Excluir a conta não cancela a assinatura no Google Play.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Voltar', textAlign: TextAlign.center)),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Excluir conta', textAlign: TextAlign.center))
                ]));
    if (yes == true) await store.disconnect(delete: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final animate = CentaventoMotion.effectsEnabled(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
        backgroundColor: Color.alphaBlend(
            c.primary.withOpacity(dark ? .035 : .025), c.surface),
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            centerTitle: true,
            title: LayoutBuilder(builder: (ctx, size) {
              const title = 'Planos do Centavento';
              final p = TextPainter(
                  text: TextSpan(
                      text: title, style: DefaultTextStyle.of(ctx).style),
                  textDirection: Directionality.of(ctx),
                  textScaler: MediaQuery.textScalerOf(ctx),
                  maxLines: 1)
                ..layout();
              final short = p.width > size.maxWidth;
              p.dispose();
              return Text(short ? 'Planos' : title, semanticsLabel: title);
            })),
        body: SafeArea(
            child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 564),
                    child: ListenableBuilder(
                        listenable: store,
                        builder: (ctx, _) {
                          final paid = store.plan == Plan.plus;
                          final offers = !paid &&
                              !store.demo &&
                              (store.canSimulate || store.billing);
                          final saving = _saving(store);
                          final loggedOut =
                              store.configured && !store.connected;
                          return SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    PlusCover(paid: paid, animate: animate),
                                    if (widget.reason != null && !paid)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(top: 14),
                                          child: Text(widget.reason!)),
                                    if (store.canSimulate) ...[
                                      const SizedBox(height: 10),
                                      const Text(
                                          'Prévia sem cobrança. Escolha um plano para testar neste aparelho.'),
                                      Wrap(
                                          alignment: WrapAlignment.center,
                                          spacing: 8,
                                          children: [
                                            for (final p in Plan.values)
                                              ChoiceChip(
                                                  key: ValueKey(
                                                      'preview-' + p.name),
                                                  label: Text(p.title, textAlign: TextAlign.center),
                                                  selected: store.plan == p,
                                                  onSelected: (_) =>
                                                      store.simulate(p))
                                          ])
                                    ],
                                    if (store.configured) ...[
                                      const SizedBox(height: 12),
                                      if (store.showProgress)
                                        const LinearProgressIndicator(),
                                      if (store.message != null &&
                                          store.message !=
                                              'Conta conectada ao plano Grátis.' &&
                                          store.message != 'Plus confirmado.')
                                        Semantics(
                                            liveRegion: true,
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 8),
                                                child: Text(store.message!,
                                                    textAlign:
                                                        TextAlign.center))),
                                      if (store.canRecheck)
                                        _PlanButton(
                                          label: store.checkingPurchase
                                              ? 'Verificar compra'
                                              : 'Atualizar planos',
                                          icon: Icons.refresh_rounded,
                                          onPressed:
                                              store.busy ? null : store.recheck,
                                        ),
                                      if (loggedOut) ...[
                                        if (offers)
                                          const Padding(
                                              padding:
                                                  EdgeInsets.only(bottom: 10),
                                              child: Text(
                                                  'Entre com Google para ver os preços ou restaurar suas compras.',
                                                  textAlign: TextAlign.center)),
                                        _PlanButton(
                                          label: 'Entrar com Google',
                                          icon: Icons.account_circle_outlined,
                                          primary: true,
                                          onPressed: store.busy
                                              ? null
                                              : () => store.signIn(context),
                                        ),
                                        if (licenseTest && store.billing)
                                          TextButton(
                                              onPressed:
                                                  store.busy ? null : _demo,
                                              child: const Text(
                                                  'Demonstração com convite',
                                                  textAlign: TextAlign.center)),
                                      ],
                                      if (store.demo)
                                        _PlanButton(
                                            label: 'Encerrar demonstração',
                                            icon: Icons.logout_rounded,
                                            onPressed: store.busy
                                                ? null
                                                : () => store.disconnect()),
                                      if ((store.subscribed ||
                                              store.checkingPurchase) &&
                                          store.billing)
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(top: 10),
                                            child: _PlanButton(
                                                label:
                                                    'Gerenciar assinatura no Google Play',
                                                icon: Icons.open_in_new_rounded,
                                                onPressed: () => launchUrl(
                                                    Uri.https('play.google.com',
                                                        '/store/account/subscriptions')))),
                                    ],
                                    if (offers) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                          store.checkingPurchase
                                              ? 'Planos do Plus'
                                              : 'Escolha seu plano',
                                          textAlign: TextAlign.center,
                                          style: _display(c.onSurface, 22)),
                                      const SizedBox(height: 4),
                                      Text(
                                          store.checkingPurchase
                                              ? 'Novas compras ficam pausadas até a verificação do pedido.'
                                              : 'Mesmo acesso ao Plus em todas as opções.',
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                  color: c.onSurfaceVariant)),
                                      if (licenseTest && store.billing)
                                        Container(
                                            margin:
                                                const EdgeInsets.only(top: 12),
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                                color: c.tertiaryContainer,
                                                borderRadius:
                                                    BorderRadius.circular(16)),
                                            child: Text(
                                                'Teste de licença • Use somente um cartão de teste do Google Play. Se aparecer uma forma de pagamento real, cancele. Na simulação, 5 minutos equivalem a um mês e 30 minutos a um ano.',
                                                style: theme
                                                    .textTheme.bodyMedium
                                                    ?.copyWith(
                                                        color: c
                                                            .onTertiaryContainer))),
                                      for (final (i, key) in products.indexed)
                                        _Entrance(
                                            index: i,
                                            enabled: animate,
                                            child: _Offer(store, key,
                                                saving: saving)),
                                      const SizedBox(height: 14),
                                      Text(
                                          store.canSimulate
                                              ? 'Preços de referência para o Brasil. As compras estão desativadas nesta prévia.'
                                              : 'As assinaturas mensal e anual se renovam automaticamente até o cancelamento no Google Play. O acesso vitalício é pago uma única vez.',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color: c.onSurfaceVariant,
                                                  height: 1.5)),
                                    ],
                                    const SizedBox(height: 24),
                                    Text(
                                        paid
                                            ? 'Seu Plus'
                                            : 'O que o Plus inclui',
                                        style: _display(c.onSurface, 22)),
                                    const SizedBox(height: 8),
                                    for (final (icon, title, description) in [
                                      (
                                        Icons.widgets_outlined,
                                        'Widgets personalizados',
                                        'Tenha Metas, Por vir, Orçamento e mais na tela inicial. Compare três tamanhos por widget e escolha ícones, fontes e cores.'
                                      ),
                                      (
                                        Icons.category_outlined,
                                        'Organização sem limites',
                                        'Crie categorias, subcategorias, orçamentos e metas à vontade.'
                                      ),
                                      (
                                        Icons.auto_awesome_outlined,
                                        'Smart Sync automático',
                                        'Use regras ilimitadas e confirme os lançamentos em lote.'
                                      ),
                                      (
                                        Icons.stacked_line_chart_rounded,
                                        'Todos os ' +
                                            Plan.plus.chartCount.toString() +
                                            ' gráficos',
                                        'Compare cenários e simule até 120 meses.'
                                      ),
                                      (
                                        Icons.palette_outlined,
                                        'Seu estilo',
                                        'Personalize cores, temas, fontes, cartões, transições, ícones e emojis.'
                                      )
                                    ])
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 9),
                                          child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Icon(icon,
                                                    size: 22, color: c.primary),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                    child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                      Text(title,
                                                          style: theme.textTheme
                                                              .titleSmall
                                                              ?.copyWith(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold)),
                                                      Text(description,
                                                          style: theme.textTheme
                                                              .bodyMedium
                                                              ?.copyWith(
                                                                  color: c
                                                                      .onSurfaceVariant))
                                                    ]))
                                              ])),
                                    const Divider(height: 32),
                                    Text('Grátis',
                                        style: theme.textTheme.titleMedium),
                                    Text(
                                        'Lançamentos, histórico e backup. Cinco categorias e quatro subcategorias prontas, uma subcategoria própria, um orçamento e duas metas. ' +
                                            Plan.free.chartCount.toString() +
                                            ' gráficos personalizáveis, 3 regras do Smart Sync e simulações de até 3 meses.',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                color: c.onSurfaceVariant)),
                                    if (store.configured && !store.demo) ...[
                                      const Divider(height: 32),
                                      if (store.connected) ...[
                                        Container(
                                            padding: const EdgeInsets.fromLTRB(
                                                16, 18, 16, 8),
                                            decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                                color: c.surfaceContainerLow,
                                                border: Border.all(
                                                    color: c.outlineVariant
                                                        .withOpacity(.65))),
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  Icon(
                                                      Icons
                                                          .account_circle_outlined,
                                                      size: 30,
                                                      color: c.primary),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                      store.email ??
                                                          'Conta Centavento',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: theme.textTheme
                                                          .titleSmall),
                                                  const SizedBox(height: 14),
                                                  _PlanButton(
                                                      label: store.billing
                                                          ? 'Restaurar compras'
                                                          : 'Atualizar plano',
                                                      icon:
                                                          Icons.restore_rounded,
                                                      onPressed: store.busy
                                                          ? null
                                                          : store.recheck),
                                                  const SizedBox(height: 6),
                                                  Wrap(
                                                      alignment:
                                                          WrapAlignment.center,
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      spacing: 8,
                                                      children: [
                                                        TextButton.icon(
                                                            onPressed: store
                                                                    .busy
                                                                ? null
                                                                : () => store
                                                                    .disconnect(),
                                                            icon: const Icon(
                                                                Icons
                                                                    .logout_rounded,
                                                                size: 18),
                                                            label: const Text(
                                                                'Sair',
                                                                textAlign:
                                                                    TextAlign
                                                                        .center)),
                                                        TextButton.icon(
                                                            onPressed:
                                                                store.busy
                                                                    ? null
                                                                    : _delete,
                                                            style: TextButton
                                                                .styleFrom(
                                                                    foregroundColor: c
                                                                        .error),
                                                            icon: const Icon(
                                                                Icons
                                                                    .delete_outline_rounded,
                                                                size: 18),
                                                            label: const Text(
                                                                'Excluir conta',
                                                                textAlign:
                                                                    TextAlign
                                                                        .center)),
                                                      ]),
                                                ])),
                                        const SizedBox(height: 12),
                                      ],
                                      const Text(
                                          'A mesma conta libera o Plus em dispositivos compatíveis. A conexão não sincroniza o extrato.'),
                                    ],
                                    const SizedBox(height: 16),
                                    Text(
                                        'Os registros continuam disponíveis se o plano mudar. Consulte os termos de distribuição em Licenças e créditos.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                                color: c.onSurfaceVariant)),
                                    const SizedBox(height: 12),
                                    Text(centaventoDeveloper,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                                color: c.onSurfaceVariant))
                                  ]));
                        })))));
  }
}

const _ink = Color(0xff072920);
const _mint = Color(0xff80f8bd);
TextStyle _display(Color color, double size) => TextStyle(
    fontFamily: 'DMSans',
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: -size * .035,
    height: 1.14,
    color: color);

String? _price(PlayAccess store, String product) => store.canSimulate
    ? const {
        'mensal': r'R$ 7,90',
        'anual': r'R$ 59,90',
        lifeSku: r'R$ 129,90'
      }[product]
    : store.prices[product];

// Só compara valores com formato e moeda reconhecíveis. A loja controla o preço exibido.
int? _saving(PlayAccess store) {
  int? cents(String id) {
    final raw = _price(store, id);
    if (raw == null) return null;
    final match = RegExp(r'^R\$\s*(\d{1,6}),(\d{2})$').firstMatch(raw.trim());
    return match == null
        ? null
        : int.parse(match[1]!) * 100 + int.parse(match[2]!);
  }

  final month = cents('mensal'), year = cents('anual');
  if (month == null ||
      year == null ||
      month <= 0 ||
      year <= 0 ||
      year >= month * 12) return null;
  final percentage = (month * 12 - year) * 100 ~/ (month * 12);
  return percentage > 0 ? percentage : null;
}

class _Entrance extends StatelessWidget {
  const _Entrance(
      {required this.index, required this.enabled, required this.child});
  final int index;
  final bool enabled;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 410 + index * 75),
        child: child,
        builder: (_, t, body) {
          final progress =
              Interval(.09 * index, 1, curve: Curves.easeOutCubic).transform(t);
          return Opacity(
              opacity: progress,
              child: Transform.translate(
                  offset: Offset(0, 14 * (1 - progress)), child: body));
        });
  }
}

class PlusCover extends StatelessWidget {
  const PlusCover({super.key, required this.paid, required this.animate});
  final bool paid, animate;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, bounds) {
      final compact = bounds.maxWidth < 312 ||
          MediaQuery.textScalerOf(context).scale(18) > 22;
      final height = compact ? 88.0 : 134.0;
      return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xff061d1c),
                    Color(0xff073c34),
                    Color(0xff05624e)
                  ])),
          child: Stack(alignment: Alignment.centerLeft, children: [
            Positioned.fill(
                child: ExcludeSemantics(
                    child: RepaintBoundary(
                        child: !animate
                            ? CustomPaint(
                                painter: _OrbitPainter(1, compact, height))
                            : TweenAnimationBuilder<double>(
                                key: ValueKey(paid),
                                tween: Tween(begin: 0, end: 1),
                                duration: const Duration(milliseconds: 1650),
                                builder: (_, progress, child) => CustomPaint(
                                    painter: _OrbitPainter(
                                        progress, compact, height)))))),
            Padding(
                padding: EdgeInsets.fromLTRB(20, 18, compact ? 16 : 126, 18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                          padding: EdgeInsets.only(right: compact ? 58 : 0),
                          child: Text(
                              paid ? 'Seu plano é Plus' : 'Seu plano é Grátis',
                              style: const TextStyle(
                                  color: _mint,
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: .15))),
                      const SizedBox(height: 8),
                      Padding(
                          padding: EdgeInsets.only(right: compact ? 58 : 0),
                          child: Text('Centavento',
                              style:
                                  _display(Colors.white, compact ? 22 : 26))),
                      const Text('Plus',
                          style: TextStyle(
                              fontFamily: 'InstrumentSerif',
                              color: _mint,
                              fontSize: 54,
                              height: 1.02,
                              letterSpacing: -1.6)),
                      const SizedBox(height: 8),
                      Text(
                          paid
                              ? 'Todos os recursos liberados.'
                              : 'Mais gráficos, automações e personalização.',
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              height: 1.36,
                              color: Color(0xffdaf7ed)))
                    ]))
          ]));
    });
  }
}

// Medalhão vetorial da marca. O brilho percorre a borda uma única vez.
class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.progress, this.compact, this.diameter);
  final double progress, diameter;
  final bool compact;
  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(progress);
    final center = Offset(
        size.width - (compact ? 44 : 73), compact ? 60 : size.height * .46);
    final radius = diameter * .36;
    final glow = Paint()
      ..shader = const RadialGradient(
              colors: [Color(0x8047eaaf), Color(0x0000ad83)])
          .createShader(Rect.fromCircle(center: center, radius: radius * 2.4));
    canvas.drawCircle(center, radius * 2.4, glow);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.46 + .13 * t);
    for (int n = 0; n < 7; n++) {
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset.zero,
              width: radius * (3.6 + n * .42),
              height: radius * (1.85 + n * .24)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .8
            ..color = _mint.withOpacity(.26 - n * .029));
    }
    canvas.restore();
    canvas.save();
    canvas.translate(center.dx, center.dy + (1 - t) * 12);
    canvas.rotate(-.12 - (1 - t) * .28);
    canvas.scale(radius / 50 * (.78 + .22 * t));
    const rim = Rect.fromLTWH(-50, -50, 100, 100);
    canvas.drawCircle(
        const Offset(0, 6), 50, Paint()..color = const Color(0xff026553));
    canvas.drawCircle(
        Offset.zero,
        50,
        Paint()
          ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xfffeffdc),
                Color(0xff90ffd1),
                Color(0xff2ece97),
                Color(0xffcfffc8)
              ]).createShader(rim));
    canvas.drawCircle(
        Offset.zero,
        44,
        Paint()
          ..color = const Color(0xff12775c)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .9);
    canvas.drawCircle(
        Offset.zero,
        42,
        Paint()
          ..color = Colors.white.withOpacity(.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    canvas.save();
    canvas.translate(-35, -35);
    canvas.scale(.7);
    final mark = Path()
      ..moveTo(48, 94)
      ..cubicTo(24, 92, 7, 74, 7, 50)
      ..cubicTo(7, 25, 27, 6, 52, 6)
      ..cubicTo(65, 6, 77, 11, 85, 20)
      ..lineTo(72, 34)
      ..cubicTo(67, 29, 60, 25, 52, 25)
      ..cubicTo(37, 25, 27, 36, 27, 50)
      ..cubicTo(27, 59, 31, 66, 38, 71)
      ..lineTo(38, 64)
      ..quadraticBezierTo(38, 62, 40, 62)
      ..lineTo(48, 62)
      ..close()
      ..moveTo(53, 94)
      ..lineTo(53, 54)
      ..quadraticBezierTo(53, 52, 55, 52)
      ..lineTo(65, 52)
      ..quadraticBezierTo(67, 52, 67, 54)
      ..lineTo(67, 91)
      ..cubicTo(62, 93, 58, 94, 53, 94)
      ..close()
      ..moveTo(72, 89)
      ..lineTo(72, 43)
      ..quadraticBezierTo(72, 41, 74, 41)
      ..lineTo(85, 41)
      ..quadraticBezierTo(87, 41, 87, 43)
      ..lineTo(87, 76)
      ..cubicTo(83, 81, 78, 86, 72, 89)
      ..close();
    canvas.drawPath(mark, Paint()..color = const Color(0xff064d38));
    canvas.restore();
    canvas.save();
    canvas.clipPath(Path()..addOval(rim));
    final x = progress * 260 - 130;
    canvas.drawRect(
        rim,
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withOpacity(0),
            Colors.white.withOpacity(.48),
            Colors.white.withOpacity(0)
          ], begin: Alignment.topLeft, end: Alignment.bottomRight)
              .createShader(Rect.fromLTWH(x - 27, -27, 54, 54)));
    canvas.restore();
    canvas.restore();
    for (final (dx, dy, r) in [
      (-.86, -1.03, 7.0),
      (.9, -.85, 4.0),
      (.61, 1.25, 6.0),
      (-1.15, .66, 3.0)
    ]) {
      canvas.save();
      canvas.translate(center.dx + dx * radius, center.dy + dy * radius);
      canvas.scale(r * (1 + .38 * math.sin(progress * math.pi)));
      final sparkle = Path()
        ..moveTo(0, -1.3)
        ..quadraticBezierTo(.1, -.12, 1, 0)
        ..quadraticBezierTo(.1, .12, 0, 1.3)
        ..quadraticBezierTo(-.1, .12, -1, 0)
        ..quadraticBezierTo(-.1, -.12, 0, -1.3)
        ..close();
      canvas.drawPath(sparkle, Paint()..color = const Color(0xffffffdb));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.progress != progress ||
      old.compact != compact ||
      old.diameter != diameter;
}

// Equal insets keep the text optically centered even with a trailing icon.
class _PlanButton extends StatelessWidget {
  const _PlanButton(
      {required this.label,
      required this.icon,
      required this.onPressed,
      this.primary = false,
      this.featured = false});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary, featured;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final foreground = featured
        ? _mint
        : primary
            ? c.onPrimaryContainer
            : c.primary;
    final background = featured
        ? _ink
        : primary
            ? c.primaryContainer
            : c.primary.withOpacity(.055);
    final disabled = featured ? _ink.withOpacity(.7) : c.onSurfaceVariant;
    return SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            elevation: 0,
            backgroundColor: background,
            foregroundColor: foreground,
            disabledForegroundColor: disabled,
            disabledBackgroundColor:
                (featured ? _ink : c.onSurface).withOpacity(.08),
            minimumSize: const Size(48, 54),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
            side:
                primary ? null : BorderSide(color: c.primary.withOpacity(.25)),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          onPressed: onPressed,
          child: LayoutBuilder(builder: (ctx, box) {
            final mark = box.maxWidth >= 230 &&
                MediaQuery.textScalerOf(ctx).scale(15) <= 20;
            return Stack(alignment: Alignment.center, children: [
              Padding(
                  padding: EdgeInsets.symmetric(horizontal: mark ? 36 : 4),
                  child: SizedBox(
                      width: double.infinity,
                      child: Text(label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontFamily: 'DMSans',
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              height: 1.22,
                              letterSpacing: -.22)))),
              if (mark)
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: (onPressed == null ? disabled : foreground)
                                .withOpacity(featured ? .16 : .09)),
                        child: Padding(
                            padding: const EdgeInsets.all(7),
                            child: Icon(icon, size: 19)))),
            ]);
          }),
        ));
  }
}

class _Offer extends StatelessWidget {
  const _Offer(this.store, this.product, {required this.saving});
  final int? saving;
  final PlayAccess store;
  final String product;

  Future<void> _checkout(BuildContext context, String price) async {
    if (licenseTest) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          actionsAlignment: MainAxisAlignment.center,
          actionsOverflowAlignment: OverflowBarAlignment.center,
          actionsOverflowButtonSpacing: 8,
          scrollable: true,
          title: const Text('Compra de teste'),
          content: const Text(
              'Continue apenas se você foi cadastrado no teste de licença. '
              'Na próxima tela, escolha um cartão de teste do Google Play. '
              'Se aparecer um meio de pagamento real, cancele para evitar uma cobrança.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar', textAlign: TextAlign.center)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Abrir Google Play', textAlign: TextAlign.center)),
          ],
        ),
      );
      if (proceed != true ||
          !context.mounted ||
          store.prices[product] != price) {
        return;
      }
    }
    await store.buy(product);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final annual = product == 'anual', life = product == lifeSku;
    final name = life
        ? 'Vitalício'
        : annual
            ? 'Anual'
            : 'Mensal';
    final period = life
        ? 'pagamento único'
        : annual
            ? 'por ano'
            : 'por mês';
    final action = life
        ? 'Comprar acesso vitalício'
        : 'Assinar plano ' + name.toLowerCase();
    final label = life
        ? 'Pagamento único'
        : annual
            ? 'Renovação anual'
            : 'Renovação mensal';
    final icon = life
        ? Icons.all_inclusive_rounded
        : annual
            ? Icons.auto_awesome_rounded
            : Icons.today_rounded;
    final price = _price(store, product);
    final canOrder =
        price != null && !store.canSimulate && store.canBuy(product);
    final fg = annual ? _ink : c.onSurface;
    final accent = annual ? const Color(0xff084c39) : c.primary;
    final secondary = annual ? const Color(0xff15523f) : c.onSurfaceVariant;
    final shape = BorderRadius.circular(22);
    return Container(
        key: ValueKey('plus-' + product),
        margin: const EdgeInsets.only(top: 12),
        decoration: BoxDecoration(
            borderRadius: shape,
            boxShadow: annual
                ? [
                    BoxShadow(
                        color: const Color(0xff19b681).withOpacity(.17),
                        offset: const Offset(0, 6),
                        blurRadius: 16)
                  ]
                : null),
        child: Material(
            color: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            borderRadius: shape,
            child: Ink(
                decoration: BoxDecoration(
                    borderRadius: shape,
                    color: annual ? null : c.surfaceContainerLow,
                    gradient: annual
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                                Color(0xffcbfadc),
                                Color(0xff89f2c0),
                                Color(0xff62dfb2)
                              ])
                        : null,
                    border: Border.all(
                        color: annual
                            ? const Color(0xff4ed9a4)
                            : c.outlineVariant.withOpacity(.82),
                        width: 1.2)),
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(icon, color: accent, size: 21),
                                  const SizedBox(width: 8),
                                  Flexible(
                                      child:
                                          Text(name, style: _display(fg, 18))),
                                ]),
                                if (annual && saving != null)
                                  Semantics(
                                      label:
                                          'Economize $saving% em comparação com doze mensalidades',
                                      excludeSemantics: true,
                                      child: DecoratedBox(
                                          decoration: BoxDecoration(
                                              color: _ink,
                                              borderRadius:
                                                  BorderRadius.circular(30)),
                                          child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 5),
                                              child: Text('Economize $saving%',
                                                  style: const TextStyle(
                                                      fontFamily: 'Inter',
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 12,
                                                      color: _mint))))),
                              ]),
                          const SizedBox(height: 9),
                          if (price != null) ...[
                            Wrap(
                                spacing: 8,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(price,
                                      style: _display(fg, annual ? 36 : 32)
                                          .copyWith(fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ])),
                                  Text(period,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                              color: secondary,
                                              fontWeight: FontWeight.w600)),
                                ]),
                            if (annual && saving != null)
                              Text('Em relação a 12 mensalidades.',
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: secondary)),
                            if (!store.checkingPurchase &&
                                !store.canSimulate) ...[
                              const SizedBox(height: 12),
                              _PlanButton(
                                label: action,
                                icon: Icons.arrow_forward_rounded,
                                primary: true,
                                featured: annual,
                                onPressed: canOrder
                                    ? () => _checkout(context, price)
                                    : null,
                              ),
                            ],
                          ] else
                            Text(
                                !store.connected
                                    ? label
                                    : store.busy
                                        ? 'Consultando o Google Play…'
                                        : store.checkingPurchase
                                            ? 'Verifique o pedido antes de comprar.'
                                            : store.verified
                                                ? 'Preço não informado pelo Google Play.'
                                                : 'Atualize os planos para consultar o preço.',
                                style: theme.textTheme.bodyMedium
                                    ?.copyWith(color: secondary)),
                        ])))));
  }
}
