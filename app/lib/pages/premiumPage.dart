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
    if (!store.busy) store.refresh();
  }

  Future<void> _demo() async {
    var invite = '';
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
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
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, invite),
              child: const Text('Iniciar')),
        ],
      ),
    );
    if (mounted && code != null && code.isNotEmpty) await store.startDemo(code);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Excluir conta Centavento?'),
                content: const Text(
                    'Remove o acesso de todos os aparelhos e os vínculos de compras. O extrato local e as cópias do Drive permanecem. Excluir a conta não cancela a assinatura no Google Play.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Voltar')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Excluir conta'))
                ]));
    if (yes == true) await store.disconnect(delete: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Scaffold(
        appBar: AppBar(title: LayoutBuilder(builder: (ctx, constraints) {
          const title = 'Planos do Centavento';
          final style = DefaultTextStyle.of(ctx).style;
          final painter = TextPainter(
              text: TextSpan(text: title, style: style),
              textDirection: Directionality.of(ctx),
              textScaler: MediaQuery.textScalerOf(ctx),
              maxLines: 1)
            ..layout();
          final compact = painter.width > constraints.maxWidth;
          painter.dispose();
          return Text(compact ? 'Planos' : title, semanticsLabel: title);
        })),
        body: SafeArea(
            child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ListenableBuilder(
                        listenable: store,
                        builder: (ctx, _) {
                          final paid = store.plan == Plan.plus;
                          return ListView(
                              padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                              children: [
                                if (widget.reason != null && !paid)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 14),
                                      child: Text(widget.reason!)),
                                Text(centaventoDeveloper,
                                    style: theme.textTheme.labelLarge
                                        ?.copyWith(color: c.primary)),
                                AnimatedSwitcher(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                            ? Duration.zero
                                            : const Duration(milliseconds: 240),
                                    child: Align(
                                        key: ValueKey(store.plan),
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                            'Seu plano é ' + store.plan.title,
                                            style: theme
                                                .textTheme.headlineSmall))),
                                const SizedBox(height: 10),
                                if (store.canSimulate) ...[
                                  const Text(
                                      'Prévia sem cobrança. Experimente os dois planos até reiniciar o aplicativo.'),
                                  Wrap(spacing: 8, children: [
                                    for (final p in Plan.values)
                                      ChoiceChip(
                                          key: ValueKey('preview-' + p.name),
                                          label: Text(p.title),
                                          selected: store.plan == p,
                                          onSelected: (_) => store.simulate(p))
                                  ])
                                ],
                                if (store.configured) ...[
                                  if (store.connected && !store.demo)
                                    Text(store.email!),
                                  if (store.busy)
                                    const LinearProgressIndicator(),
                                  if (store.message != null)
                                    Text(store.message!),
                                  if (!store.connected) ...[
                                    FilledButton.icon(
                                        onPressed: store.busy
                                            ? null
                                            : () => store.signIn(context),
                                        icon: const Icon(
                                            Icons.account_circle_outlined),
                                        label: const Text('Entrar com Google')),
                                    if (licenseTest && store.billing)
                                      TextButton(
                                          onPressed: store.busy ? null : _demo,
                                          child: const Text(
                                              'Demonstração com convite')),
                                  ] else if (store.demo)
                                    OutlinedButton(
                                        onPressed: store.busy
                                            ? null
                                            : () => store.disconnect(),
                                        child:
                                            const Text('Encerrar demonstração'))
                                  else
                                    Wrap(spacing: 8, children: [
                                      OutlinedButton(
                                          onPressed:
                                              store.busy ? null : store.refresh,
                                          child: Text(store.billing
                                              ? 'Restaurar compras'
                                              : 'Atualizar plano')),
                                      TextButton(
                                          onPressed: store.busy
                                              ? null
                                              : () => store.disconnect(),
                                          child: const Text('Sair')),
                                      TextButton(
                                          onPressed:
                                              store.busy ? null : _delete,
                                          child: const Text('Excluir conta'))
                                    ]),
                                  const SizedBox(height: 8),
                                  if (!store.demo)
                                    const Text(
                                        'A mesma conta libera o Plus em dispositivos compatíveis. A conexão não sincroniza o extrato.'),
                                ],
                                const SizedBox(height: 14),
                                Card.outlined(
                                    margin: EdgeInsets.zero,
                                    child: Padding(
                                        padding: const EdgeInsets.all(18),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Text('Grátis',
                                                  style: theme
                                                      .textTheme.titleLarge),
                                              const Text(
                                                  'Lançamentos, histórico e backup. Cinco categorias e quatro subcategorias prontas, uma subcategoria própria, um orçamento e duas metas.'),
                                              const SizedBox(height: 6),
                                              Text(Plan.free.chartCount
                                                      .toString() +
                                                  ' gráficos personalizáveis, 3 regras do Smart Sync e simulações de até 3 meses.'),
                                            ]))),
                                const SizedBox(height: 14),
                                Card(
                                    margin: EdgeInsets.zero,
                                    color: c.primaryContainer,
                                    child: Padding(
                                        padding: const EdgeInsets.all(18),
                                        child: DefaultTextStyle(
                                            style: theme.textTheme.bodyMedium!
                                                .copyWith(
                                                    color:
                                                        c.onPrimaryContainer),
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  Text('Centavento Plus',
                                                      style: theme.textTheme
                                                          .headlineSmall
                                                          ?.copyWith(
                                                              color: c
                                                                  .onPrimaryContainer)),
                                                  for (final label in [
                                                    'Categorias, subcategorias, orçamentos e metas sem limite comercial',
                                                    'Smart Sync automático, regras ilimitadas e confirmação em lote',
                                                    'Todos os ' +
                                                        Plan.plus.chartCount
                                                            .toString() +
                                                        ' gráficos e simulações de até 120 meses',
                                                    'Temas, fontes, cartões, transições, cores, ícones e emojis'
                                                  ])
                                                    Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(top: 12),
                                                        child: Row(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Icon(
                                                                  Icons
                                                                      .check_circle_outline,
                                                                  size: 20,
                                                                  color: c
                                                                      .onPrimaryContainer),
                                                              const SizedBox(
                                                                  width: 10),
                                                              Expanded(
                                                                  child: Text(
                                                                      label))
                                                            ]))
                                                ])))),
                                if (store.subscribed && store.billing)
                                  OutlinedButton(
                                      onPressed: () => launchUrl(Uri.https(
                                          'play.google.com',
                                          '/store/account/subscriptions')),
                                      child: const Text(
                                          'Gerenciar assinatura no Google Play')),
                                if (!paid &&
                                    !store.demo &&
                                    (store.canSimulate || store.billing)) ...[
                                  const SizedBox(height: 20),
                                  Text('Escolha como pagar',
                                      style: theme.textTheme.titleLarge),
                                  const Text(
                                      'Os três formatos dão acesso aos mesmos recursos. As assinaturas se renovam automaticamente até o cancelamento no Google Play.'),
                                  if (licenseTest && store.billing) ...[
                                    const SizedBox(height: 12),
                                    Card(
                                      color: c.tertiaryContainer,
                                      margin: EdgeInsets.zero,
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Text(
                                          'Teste de licença • Use somente um cartão de teste do Google Play. Se aparecer uma forma de pagamento real, cancele.',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                  color: c.onTertiaryContainer),
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (!store.canSimulate &&
                                      !store.connected) ...[
                                    const SizedBox(height: 12),
                                    const Text(
                                        'Entre com Google para ver os preços ou restaurar suas compras.'),
                                  ],
                                  for (final key in products)
                                    _Offer(store, key),
                                  if (store.canSimulate)
                                    const Text(
                                        'Preços de referência para o Brasil. As compras estão desativadas nesta prévia.'),
                                ],
                                const SizedBox(height: 16),
                                const Text(
                                    'Os registros continuam disponíveis se o plano mudar. Consulte os termos de distribuição em Licenças e créditos.'),
                              ]);
                        })))));
  }
}

class _Offer extends StatelessWidget {
  const _Offer(this.store, this.product);
  final PlayAccess store;
  final String product;

  Future<void> _checkout(BuildContext context, String price) async {
    if (licenseTest) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Compra de teste'),
          content: const Text(
              'Continue apenas se você foi cadastrado no teste de licença. '
              'Na próxima tela, escolha um cartão de teste do Google Play. '
              'Se aparecer um meio de pagamento real, cancele para evitar uma cobrança.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Abrir Google Play')),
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
    final (name, reference, period) = switch (product) {
      'mensal' => ('Mensal', r'R$ 7,90', 'por mês'),
      'anual' => ('Anual', r'R$ 59,90', 'por ano'),
      _ => ('Vitalício', r'R$ 129,90', 'pagamento único'),
    };
    final price = store.canSimulate ? reference : store.prices[product];
    return Card.outlined(
        margin: const EdgeInsets.only(top: 12, bottom: 4),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(name, style: Theme.of(context).textTheme.titleMedium),
                  if (price != null)
                    Text(price + ' · ' + period)
                  else if (!store.connected)
                    Text(product == lifeSku
                        ? 'Pagamento único'
                        : product == 'anual'
                            ? 'Renovação anual'
                            : 'Renovação mensal')
                  else
                    Text(store.busy
                        ? 'Consultando o Google Play…'
                        : store.pending
                            ? 'Aguardando confirmação do pagamento'
                            : 'Indisponível no Google Play no momento.'),
                  if (!store.canSimulate && price != null)
                    FilledButton(
                        onPressed: store.canBuy(product)
                            ? () => _checkout(context, price)
                            : null,
                        child: Text(product == lifeSku
                            ? 'Comprar acesso vitalício'
                            : 'Assinar plano ' + name.toLowerCase()))
                ])));
  }
}
