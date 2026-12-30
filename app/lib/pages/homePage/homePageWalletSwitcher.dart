import 'package:budget/lume/play_access.dart' show appearanceValue;
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/pages/editWalletsPage.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/struct/currencyFunctions.dart' show getCurrencyString;
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/util/keepAliveClientMixin.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/selectItems.dart';
import 'package:budget/widgets/walletEntry.dart';
import 'package:budget/lume/account_flow.dart';
import 'package:drift/drift.dart' show Value;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:budget/pages/addButton.dart';

class HomePageWalletSwitcher extends StatefulWidget {
  const HomePageWalletSwitcher({super.key});

  @override
  State<HomePageWalletSwitcher> createState() => _HomePageWalletSwitcherState();
}

enum _WalletAction { edit, organize }

class _HomePageWalletSwitcherState extends State<HomePageWalletSwitcher> {
  late final _wallets = database.watchAllWalletsWithDetails(
    homePageWidgetDisplay: HomePageWidgetDisplay.WalletSwitcher,
  );

  Future<void> _organize() => openBottomSheet(
        context,
        const EditHomePagePinnedWalletsPopup(
          homePageWidgetDisplay: HomePageWidgetDisplay.WalletSwitcher,
        ),
        useCustomController: true,
      );

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final allWallets = context.watch<AllWallets>();
    final selectedPk = context.watch<SelectedWalletPk>().selectedWalletPk;
    return KeepAliveClientMixin(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(13, 0, 13, 20),
        child: StreamBuilder<List<WalletWithDetails>>(
          stream: _wallets,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _FinancialSurface(
                child: Text(portuguese
                    ? 'Não foi possível carregar as contas.'
                    : 'Unable to load accounts.'),
              );
            }
            if (!snapshot.hasData) {
              return const _FinancialSurface(
                child: LinearProgressIndicator(),
              );
            }
            final pinned = snapshot.data!;
            if (pinned.isEmpty) {
              return _FinancialSurface(
                child: Align(
                  alignment: Alignment.center,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: Text('select-accounts'.tr(), textAlign: TextAlign.center),
                    onPressed: _organize,
                  ),
                ),
              );
            }
            final active = pinned.firstWhere(
              (detail) => detail.wallet.walletPk == selectedPk,
              orElse: () => pinned.first,
            );
            final wallet = active.wallet;
            return _AccountBalance(
              wallet: wallet,
              amount: active.totalSpent ?? 0,
              accountChoices: pinned,
              onSelect: (pk) => setPrimaryWallet(pk, allWallets: allWallets),
              onOrganize: _organize,
            );
          },
        ),
      ),
    );
  }
}

class _FinancialSurface extends StatelessWidget {
  const _FinancialSurface({required this.child, this.featured = false});

  final Widget child;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = (appearanceValue(appStateSettings,'lumeRadius') as num? ?? 22).toDouble();
    final compact = appearanceValue(appStateSettings,'lumeCompact') == true;
    final dark = theme.brightness == Brightness.dark;
    final showBorder = appearanceValue(appStateSettings,'lumeSurfaceLines') != false;
    final background = featured
        ? Color.alphaBlend(
            colors.primary.withOpacity(dark ? .09 : .06), colors.surface)
        : colors.surface;
    final borderCurve = BorderRadius.circular(radius);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderCurve,
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: showBorder
              ? [
                  colors.primary.withOpacity(featured ? .72 : .37),
                  colors.outlineVariant,
                  colors.primary.withOpacity(featured ? .39 : .23),
                ]
              : [background, background],
        ),
        boxShadow: showBorder && featured && dark
            ? [
                BoxShadow(
                    color: colors.primary.withOpacity(.06), blurRadius: 20)
              ]
            : null,
      ),
      child: Padding(
        padding: EdgeInsets.all(showBorder ? 1 : 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(
              (radius - (showBorder ? 1 : 0)).clamp(0, 30).toDouble(),
            ),
            gradient: featured && appStateSettings['lumeCardTone'] != 'pure'
                ? LinearGradient(
                    begin: AlignmentDirectional.topEnd,
                    end: AlignmentDirectional.bottomStart,
                    colors: [
                      Color.alphaBlend(
                          colors.primary.withOpacity(dark ? .16 : .08),
                          background),
                      background,
                      colors.surface,
                    ],
                  )
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.all(compact ? 13 : 18),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _AccountBalance extends StatelessWidget {
  const _AccountBalance({
    required this.wallet,
    required this.amount,
    required this.accountChoices,
    required this.onSelect,
    required this.onOrganize,
  });

  final TransactionWallet wallet;
  final double amount;
  final List<WalletWithDetails> accountChoices;
  final ValueChanged<String> onSelect;
  final VoidCallback onOrganize;

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = wallet.currency?.toUpperCase();
    final symbol = currency == null
        ? ''
        : NumberFormat.simpleCurrency(
                locale: Localizations.localeOf(context).toString(),
                name: currency)
            .currencySymbol;
    final balance = _formatAccountMoney(context, wallet, amount,
        showCurrency: symbol.isNotEmpty, symbolOverride: symbol);
    final currencyLabel = currency != symbol ? currency : null;
    final accountName = Text(
      wallet.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
    return _FinancialSurface(
      featured: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CentaventoGlyph(
                  name: 'wallet',
                  fallback: Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: accountChoices.length == 1
                    ? accountName
                    : PopupMenuButton<String>(
                        tooltip: 'select-accounts'.tr(),
                        initialValue: wallet.walletPk,
                        onSelected: onSelect,
                        itemBuilder: (context) => [
                          for (final item in accountChoices)
                            PopupMenuItem(
                              value: item.wallet.walletPk,
                              child: Text(item.wallet.name),
                            ),
                        ],
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            children: [
                              Flexible(child: accountName),
                              const Icon(Icons.expand_more_rounded, size: 18),
                            ],
                          ),
                        ),
                      ),
              ),
              PopupMenuButton<_WalletAction>(
                tooltip: portuguese ? 'Opções da conta' : 'Account options',
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (action) {
                  switch (action) {
                    case _WalletAction.edit:
                      pushRoute(
                        context,
                        AddWalletPage(
                          wallet: wallet,
                          routesToPopAfterDelete: RoutesToPopAfterDelete.All,
                        ),
                      );
                    case _WalletAction.organize:
                      onOrganize();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _WalletAction.edit,
                    child: Text(portuguese ? 'Editar conta' : 'Edit account'),
                  ),
                  PopupMenuItem(
                    value: _WalletAction.organize,
                    child: Text(
                        portuguese ? 'Contas do painel' : 'Dashboard accounts'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            portuguese ? 'Saldo registrado' : 'Recorded balance',
            style: theme.textTheme.labelLarge
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 3),
          Semantics(
            label: [balance, currencyLabel].whereType<String>().join(' '),
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(balance,
                        style: financialAmountStyle(context, fontSize: 40)),
                    if (currencyLabel != null) ...[
                      const SizedBox(width: 10),
                      Text(currencyLabel,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                            letterSpacing: .5,
                          )),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              icon: const Icon(Icons.arrow_outward_rounded, size: 16),
              label: Text(portuguese ? 'Ver extrato' : 'View statement', textAlign: TextAlign.center),
              onPressed: () => pushRoute(
                context,
                WatchedWalletDetailsPage(walletPk: wallet.walletPk),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatAccountMoney(
  BuildContext context,
  TransactionWallet wallet,
  double amount, {
  bool signed = false,
  bool showCurrency = true,
  String? symbolOverride,
}) {
  final locale = Localizations.localeOf(context).toString();
  final allWallets = context.read<AllWallets>();
  final formatted = convertToMoney(
    allWallets,
    amount,
    currencyKey: wallet.currency?.toLowerCase(),
    customSymbol: !showCurrency || wallet.currency == null
        ? ''
        : symbolOverride ??
            getCurrencyString(allWallets,
                currencyKey: wallet.currency?.toLowerCase()),
    forceHideCurrencyName: !showCurrency || symbolOverride?.isNotEmpty == true,
    decimals: wallet.decimals,
    forceAllDecimals: true,
    forceDefaultNumberFormatter: true,
    getCustomNumberFormat: (digits, systemLocale, symbol) =>
        NumberFormat.currency(
      locale: appStateSettings['customNumberFormat'] == true
          ? systemLocale
          : locale,
      decimalDigits: digits,
      symbol: symbol,
    ),
  );
  return signed &&
          absoluteZero(double.parse(amount.toStringAsFixed(wallet.decimals))) >
              0
      ? '+$formatted'
      : formatted;
}

class HomeMonthlyFlow extends StatelessWidget {
  const HomeMonthlyFlow({this.showAccount = false, super.key});

  final bool showAccount;

  @override
  Widget build(BuildContext context) {
    final selected = context.watch<SelectedWalletPk>().selectedWalletPk;
    final wallets = context.watch<AllWallets>();
    if (wallets.list.isEmpty) return const SizedBox.shrink();
    final pinned = wallets.list
        .where((wallet) =>
            wallet.homePageWidgetDisplay
                ?.contains(HomePageWidgetDisplay.WalletSwitcher) ==
            true)
        .toList();
    final accounts = showAccount || pinned.isEmpty ? wallets.list : pinned;
    final wallet = accounts.firstWhere(
      (candidate) => candidate.walletPk == selected,
      orElse: () => accounts.first,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(13, 0, 13, 20),
      child: _AccountPeriodSummary(
          key: ValueKey(wallet.walletPk),
          wallet: wallet,
          showAccount: showAccount),
    );
  }
}

class _AccountPeriodSummary extends StatefulWidget {
  const _AccountPeriodSummary(
      {required this.wallet, required this.showAccount, super.key});

  final TransactionWallet wallet;
  final bool showAccount;

  @override
  State<_AccountPeriodSummary> createState() => _AccountPeriodSummaryState();
}

class _AccountPeriodSummaryState extends State<_AccountPeriodSummary> {
  bool _previousMonth = false;
  late DateTime _start;
  late Stream<({double income, double expense})> _totals;

  @override
  void initState() {
    super.initState();
    _trackPeriod();
  }

  @override
  void didUpdateWidget(covariant _AccountPeriodSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wallet.walletPk != widget.wallet.walletPk) _trackPeriod();
  }

  void _trackPeriod() {
    final now = DateTime.now();
    _start = DateTime(now.year, now.month - (_previousMonth ? 1 : 0));
    final next = DateTime(_start.year, _start.month + 1);
    _totals = watchAccountFlow(database, widget.wallet.walletPk, _start, next);
  }

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateLabel =
        DateFormat.yMMM(Localizations.localeOf(context).toString())
            .format(_start);
    return _FinancialSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            children: [
              Text(
                portuguese ? 'Fluxo do mês' : 'Monthly cash flow',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              PopupMenuButton<bool>(
                tooltip: portuguese ? 'Selecionar período' : 'Select period',
                initialValue: _previousMonth,
                onSelected: (value) => setState(() {
                  _previousMonth = value;
                  _trackPeriod();
                }),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: false,
                    child: Text(portuguese ? 'Mês atual' : 'This month'),
                  ),
                  PopupMenuItem(
                    value: true,
                    child: Text(portuguese ? 'Mês anterior' : 'Last month'),
                  ),
                ],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(dateLabel, style: theme.textTheme.labelLarge),
                      const Icon(Icons.expand_more_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Text(
            [
              portuguese
                  ? 'Receitas e despesas pagas'
                  : 'Settled income and expenses',
              if (widget.showAccount) widget.wallet.name,
            ].join(' · '),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          StreamBuilder<({double income, double expense})>(
            key: ValueKey(_totals),
            stream: _totals,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(portuguese
                    ? 'Fluxo indisponível'
                    : 'Cash flow unavailable');
              }
              final values = snapshot.data;
              final income = values?.income;
              final expense = values?.expense;
              return Column(
                children: [
                  _amountRow(
                    context,
                    portuguese ? 'Entradas' : 'Inflow',
                    income,
                    getColor(context, 'incomeAmount'),
                  ),
                  _amountRow(
                    context,
                    portuguese ? 'Saídas' : 'Outflow',
                    expense,
                    getColor(context, 'expenseAmount'),
                  ),
                  Divider(height: 12, color: colors.outlineVariant),
                  _amountRow(
                    context,
                    portuguese ? 'Líquido' : 'Net flow',
                    values == null ? null : values.income + values.expense,
                    colors.onSurface,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _amountRow(
    BuildContext context,
    String label,
    double? amount,
    Color color,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                amount == null
                    ? '—'
                    : _formatAccountMoney(context, widget.wallet, amount,
                        signed: true),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EditHomePagePinnedWalletsPopup extends StatelessWidget {
  const EditHomePagePinnedWalletsPopup({
    super.key,
    required this.homePageWidgetDisplay,
    this.includeFramework = true,
    this.highlightSelected = false,
    this.useCheckMarks = false,
    this.onAnySelected,
    this.allSelected = false,
    this.showCyclePicker = false,
  });

  final HomePageWidgetDisplay homePageWidgetDisplay;
  final bool includeFramework;
  final bool highlightSelected;
  final bool useCheckMarks;
  final Function? onAnySelected;
  final bool allSelected;
  final bool showCyclePicker;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TransactionWallet>>(
      stream: database.getAllPinnedWallets(homePageWidgetDisplay).$1,
      builder: (context, snapshot2) {
        Map<String, TransactionWallet> walletsIndexedByPk =
            Provider.of<AllWallets>(context).indexedByPk;
        List<String> allWalletsPks = walletsIndexedByPk.keys.toList();
        List<TransactionWallet> allPinnedWallets = snapshot2.data ?? [];
        Widget child = Column(
          children: [
            if (allWalletsPks.length <= 0)
              NoResultsCreate(
                message: "no-accounts-found".tr(),
                buttonLabel: "create-account".tr(),
                route: AddWalletPage(
                  routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                ),
              ),
            if (snapshot2.hasData)
              SelectItems(
                allSelected: allSelected,
                highlightSelected: highlightSelected,
                syncWithInitial: true,
                checkboxCustomIconSelected:
                    useCheckMarks ? null : Icons.push_pin_rounded,
                checkboxCustomIconUnselected:
                    useCheckMarks ? null : Icons.push_pin_outlined,
                items: allWalletsPks,
                getColor: (walletPk, selected) {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  return HexColor(wallet?.colour,
                          defaultColor: Theme.of(context).colorScheme.primary)
                      .withOpacity(selected == true ? 0.7 : 0.5);
                },
                displayFilter: (walletPk) {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  return wallet?.name;
                },
                initialItems: [
                  for (TransactionWallet wallet in allPinnedWallets)
                    wallet.walletPk.toString()
                ],
                onChangedSingleItem: (walletPk) async {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  if (wallet != null) {
                    List<HomePageWidgetDisplay> currentList =
                        wallet.homePageWidgetDisplay ?? [];
                    if (currentList.contains(homePageWidgetDisplay)) {
                      currentList.remove(homePageWidgetDisplay);
                    } else {
                      currentList.add(homePageWidgetDisplay);
                    }
                    await database.createOrUpdateWallet(
                      wallet.copyWith(
                          homePageWidgetDisplay: Value(currentList)),
                    );
                  }
                  if (onAnySelected != null) onAnySelected!();
                },
                onLongPress: (String walletPk) async {
                  TransactionWallet? wallet = walletsIndexedByPk[walletPk];
                  pushRoute(
                    context,
                    AddWalletPage(
                      routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                      wallet: wallet,
                    ),
                  );
                },
              ),
            if (allWalletsPks.length > 0 && includeFramework == true)
              AddButton(
                onTap: () {},
                height: 50,
                width: null,
                margin: const EdgeInsetsDirectional.only(
                  start: 13,
                  end: 13,
                  bottom: 13,
                  top: 13,
                ),
                openPage: AddWalletPage(
                  routesToPopAfterDelete: RoutesToPopAfterDelete.None,
                ),
                afterOpenPage: () {
                  Future.delayed(Duration(milliseconds: 100), () {
                    bottomSheetControllerGlobalCustomAssigned?.snapToExtent(0);
                  });
                },
              ),
            if (homePageWidgetDisplay == HomePageWidgetDisplay.WalletList &&
                Provider.of<AllWallets>(context).allContainSameCurrency() ==
                    false &&
                Provider.of<AllWallets>(context)
                        .containsMultipleAccountsWithSameCurrency() ==
                    true)
              HorizontalBreakAbove(
                enabled: true,
                child: SettingsContainerSwitch(
                  enableBorderRadius: true,
                  title: "currency-total".tr(),
                  description: "currency-total-description".tr(),
                  onSwitched: (value) {
                    updateSettings("walletsListCurrencyBreakdown", value,
                        updateGlobalState: false, pagesNeedingRefresh: [1]);
                  },
                  initialValue:
                      appStateSettings["walletsListCurrencyBreakdown"],
                  icon: appStateSettings["outlinedIcons"]
                      ? Icons.view_list_outlined
                      : Icons.view_list_rounded,
                ),
              ),
            // if (showCyclePicker &&
            //         homePageWidgetDisplay ==
            //             HomePageWidgetDisplay.WalletSwitcher ||
            //     homePageWidgetDisplay == HomePageWidgetDisplay.WalletList)
            //   HorizontalBreakAbove(
            //     enabled: true,
            //     child: Column(
            //       children: [
            //         Padding(
            //           padding: const EdgeInsetsDirectional.only(
            //               bottom: 10, start: 15, end: 15, top: 4),
            //           child: TextFont(
            //             text: "customize-period-for-account-totals".tr(),
            //             textAlign: TextAlign.center,
            //             fontSize: 16,
            //             textColor: getColor(context, "black").withOpacity(0.8),
            //           ),
            //         ),
            //         PeriodCyclePicker(
            //           cycleSettingsExtension: homePageWidgetDisplay ==
            //                   HomePageWidgetDisplay.WalletSwitcher
            //               ? "Wallets"
            //               : homePageWidgetDisplay ==
            //                       HomePageWidgetDisplay.WalletList
            //                   ? "WalletsList"
            //                   : "",
            //         ),
            //       ],
            //     ),
            //   ),
          ],
        );
        if (includeFramework) {
          return PopupFramework(
            title: "select-accounts".tr(),
            outsideExtraWidget: OutsideExtraWidgetIconButton(
              iconData: appStateSettings["outlinedIcons"]
                  ? Icons.edit_outlined
                  : Icons.edit_rounded,
              onPressed: () async {
                pushRoute(context, EditWalletsPage());
              },
            ),
            child: child,
          );
        } else {
          return child;
        }
      },
    );
  }
}
