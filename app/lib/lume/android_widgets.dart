import 'package:budget/lume/play_access.dart'
    show appearanceValue, playAccess, Plan;
import 'package:budget/pages/premiumPage.dart' show showPlans;
import 'package:budget/pages/objectivePage.dart';
import 'package:budget/pages/objectivesListPage.dart';
import 'widget_style.dart';
import 'widget_grid.dart';
import 'widget_designer.dart';
import 'dart:async';
import 'dart:convert';

import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart' show pushRoute;
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/addWalletPage.dart';
import 'package:budget/pages/budgetPage.dart';
import 'package:budget/pages/budgetsListPage.dart';
import 'package:budget/pages/transactionFilters.dart';
import 'package:budget/pages/transactionsSearchPage.dart';
import 'package:budget/pages/upcomingOverdueTransactionsPage.dart';
import 'package:budget/pages/walletDetailsPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/navigationFramework.dart' show entireAppLoaded;
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/openPopup.dart' show RoutesToPopAfterDelete;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'scheduled_period.dart';
import 'smart_sync/lifecycle.dart';
import 'smart_sync/models.dart';
import 'smart_sync/smart_sync_page.dart';
import 'widget_channel.dart';
import 'widget_data.dart';

part 'widget_settings.dart';

class _Panel {
  _Panel(Map value)
      : id = value['id'] as int,
        kind = PanelKind.values.byName(value['kind'] as String),
        grid = value['grid'] as String? ?? '',
        style = value['style'] is Map && (value['style'] as Map).isNotEmpty
            ? WidgetStyle.from(value['style'])
            : (WidgetStyle()
              ..palette = defaultPanelPalette(
                  PanelKind.values.byName(value['kind'] as String))),
        show = value['show'] == true,
        configured = value['configured'] == true,
        ref = value['ref'] as String,
        quick = value['quick'] as String;
  final int id;
  final PanelKind kind;
  final WidgetStyle style;
  final bool show, configured;
  final String ref, quick, grid;
  bool get allowed =>
      grid.isEmpty ? _allowed(kind) : canPinGrid(kind, grid, plus: _hasPlus);
}

Future<List<_Panel>> _installed() async {
  final values = await panelChannel.invokeListMethod<Map>('list');
  return [for (final value in values ?? const <Map>[]) _Panel(value)];
}

bool get _hasPlus => playAccess.plan == Plan.plus;
bool _allowed(PanelKind kind) => !kind.requiresPlus || _hasPlus;
Future<void> _plans(BuildContext context) => showPlans(
    context,
    _copy(
        context,
        'Com o Plus, personalize o Saldo e use todos os widgets na tela inicial.',
        'Get Plus to customize Balance and use every home screen widget.'));

bool get _locked => appStateSettings['requireAuth'] == true;
bool _canTransfer(AllWallets wallets) =>
    wallets.list.length > 1 &&
    appStateSettings['showTransactionsBalanceTransferTab'] != false;

Map<String, Object> widgetPalette(BuildContext context) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final seed = getSettingConstants(appStateSettings)['accentColor'] as Color;
  final base = theme.colorScheme.surface;
  final tint = Color.alphaBlend(seed.withOpacity(dark ? .14 : .08), base);
  final contrast = appStateSettings['increaseTextContrast'] == true ? 7.0 : 4.5;
  int readable(Color c) => readableForeground(c, tint, contrast).value;
  return {
    'en': Localizations.localeOf(context).languageCode == 'en',
    'base': base.value,
    'tint': tint.value,
    'seed': seed.value,
    'onSeed': seed.computeLuminance() > .179
        ? Colors.black.value
        : Colors.white.value,
    'accent': readable(seed),
    'ink': readable(theme.colorScheme.onSurface),
    'soft': readable(theme.colorScheme.onSurfaceVariant),
    'in': readable(getColor(context, 'incomeAmount')),
    'out': readable(getColor(context, 'expenseAmount')),
    'border': appearanceValue(appStateSettings, 'lumeSurfaceLines') != false,
  };
}

/// Lives under the authentication and onboarding gates, inside the app navigator.
class AndroidPanels extends StatefulWidget {
  const AndroidPanels({required this.child, super.key});
  final Widget child;
  @override
  State<AndroidPanels> createState() => _AndroidPanelsState();
}

class _AndroidPanelsState extends State<AndroidPanels>
    with WidgetsBindingObserver {
  late final bool enabled = hasAndroidPanels && !isDatabaseCorrupted;
  Timer? timer;
  StreamSubscription? changes;
  bool working = false, queued = false;
  String? lastAppearance;

  @override
  void initState() {
    super.initState();
    if (!enabled) return;
    WidgetsBinding.instance.addObserver(this);
    panelsChanged.addListener(_queue);
    panelChannel.setMethodCallHandler((call) async {
      if (call.method == 'changed') panelsChanged.value++;
    });
    smartSync.addListener(_queue);
    playAccess.addListener(_queue);
    final tables = {
      database.transactions.actualTableName,
      database.wallets.actualTableName,
      database.budgets.actualTableName,
      database.objectives.actualTableName,
      database.categories.actualTableName
    };
    changes = database.tableUpdates().listen((events) {
      if (events.any((e) => tables.contains(e.table))) _queue();
    });
  }

  void _queue() {
    if (!mounted || !enabled) return;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 120), _sync);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      timer?.cancel();
      unawaited(_sync());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (enabled) {
      final locale = Localizations.localeOf(context);
      final wallet = context.watch<SelectedWalletPk>();
      context.watch<AllWallets>();
      final appearance = jsonEncode([
        widgetPalette(context),
        _locked,
        locale.toString(),
        wallet.selectedWalletPk,
        widgetDate(DateTime.now())
      ]);
      if (appearance != lastAppearance) {
        lastAppearance = appearance;
        _queue();
      }
    }
    return widget.child;
  }

  @override
  void dispose() {
    if (enabled) {
      timer?.cancel();
      changes?.cancel();
      panelsChanged.removeListener(_queue);
      smartSync.removeListener(_queue);
      playAccess.removeListener(_queue);
      WidgetsBinding.instance.removeObserver(this);
      panelChannel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  Future<void> _sync() async {
    // Keep the native tap queued during the first verification on an upgrade.
    // Sending zero here would also erase the widget snapshot and its binding.
    if (!mounted ||
        !entireAppLoaded ||
        isDatabaseCorrupted ||
        playAccess.resolvingPlan) return;
    if (working) {
      queued = true;
      return;
    }
    working = true;
    try {
      final locale = Localizations.localeOf(context).toString();
      final theme = widgetPalette(context);
      await panelChannel.invokeMethod<void>('theme', {
        'theme': jsonEncode(theme),
        'locked': _locked,
        'plusUntil': playAccess.widgetPlusUntil,
        'primary': appStateSettings['selectedWalletPk']
      });
      final panels = await _installed();
      if (!mounted || panels.isEmpty) return;
      final wallets = await database.watchAllWalletsIndexed().first;
      if (!mounted || wallets.list.isEmpty) return;
      final data = WidgetData(database, wallets, DateTime.now(), locale);
      if (playAccess.resolvingPlan) return;
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        final action =
            await panelChannel.invokeMapMethod<String, dynamic>('take');
        if (action != null && mounted)
          await _open(_Panel(action), action, data);
      }
      final cache = <(PanelKind, String), PanelData>{};
      for (final p in panels) {
        if (!mounted) return;
        if (!p.allowed) continue;
        if (p.kind != PanelKind.Quick && (_locked || !p.show)) continue;
        final key = (p.kind, p.ref);
        PanelData summary;
        try {
          summary = cache[key] ??= await _snapshot(data, p);
        } catch (_) {
          // Never leave the previous account's figures after an invalid binding.
          summary = {'missing': true};
        }
        if (!mounted || _locked && p.kind != PanelKind.Quick) continue;
        await panelChannel.invokeMethod<void>(
            'publish', {'id': p.id, 'ref': p.ref, 'data': jsonEncode(summary)});
      }
    } on MissingPluginException {
      // Desktop runners and tests do not register an Android channel.
    } on PlatformException catch (e) {
      debugPrint('Atualização dos widgets indisponível (${e.code}).');
    } catch (_) {
      debugPrint('Não foi possível atualizar os widgets do Centavento.');
    } finally {
      working = false;
      if (queued) {
        queued = false;
        _queue();
      }
    }
  }

  Future<PanelData> _snapshot(WidgetData data, _Panel p) async {
    switch (p.kind) {
      case PanelKind.Quick:
        return {'transfer': _canTransfer(data.wallets)};
      case PanelKind.Review:
        final count =
            smartSync.items.where((e) => e.state == SmartState.pending).length;
        final available = smartSync.options.enabled && smartSync.status.granted;
        return {
          'title': 'Smart Sync',
          'value': !available
              ? data.tr('Configurar', 'Set up')
              : smartSync.error != null
                  ? data.tr('Revisar no app', 'Open in app')
                  : count == 0
                      ? data.tr('Tudo revisado', 'All reviewed')
                      : count == 1
                          ? data.tr('1 sugestão', '1 suggestion')
                          : data.tr('$count sugestões', '$count suggestions'),
          'note': data.tr('Revisar', 'Review') + ' · ' + data.updated,
          'until': widgetDate(data.tomorrow)
        };
      case PanelKind.Upcoming:
      case PanelKind.Next:
      case PanelKind.Late:
      case PanelKind.Due:
        return data.schedule(p.kind);
      case PanelKind.Budget:
        return data.budget(p.ref);
      case PanelKind.Goal:
        return data.goal(p.ref);
      default:
        return data.account(p.kind, p.ref);
    }
  }

  Future<void> _open(_Panel p, Map action, WidgetData data) async {
    if (!p.allowed) {
      unawaited(_plans(context));
      return;
    }
    final tap = action['tap'] as String;
    final wallets = data.wallets;
    final wallet = wallets.indexedByPk[
        p.ref.isEmpty ? appStateSettings['selectedWalletPk'] : p.ref];
    void open(Widget page) {
      if (mounted) unawaited(pushRoute(context, page));
    }

    void settings() => open(_ConfigurePanel(panel: p));
    if (tap == 'settings' ||
        (!p.configured && p.kind != PanelKind.Quick) ||
        (p.kind.account && wallet == null)) {
      settings();
      return;
    }
    switch (p.kind) {
      case PanelKind.Quick:
        if (tap == 'transfer' && _canTransfer(wallets)) {
          openBottomSheet(
              context,
              fullSnap: true,
              TransferBalancePopup(
                  wallet: wallet,
                  allowEditWallet: true,
                  showAllEditDetails: true));
        } else {
          open(AddTransactionPage(
              selectedIncome: tap == 'income',
              selectedWallet: wallet,
              routesToPopAfterDelete: RoutesToPopAfterDelete.None));
        }
      case PanelKind.Balance:
        open(WatchedWalletDetailsPage(walletPk: wallet!.walletPk));
      case PanelKind.Review:
        open(SmartSyncPage(controller: smartSync));
      case PanelKind.Budget:
        if (!(await data.budgets)
            .any((e) => !e.income && e.budgetPk == p.ref)) {
          settings();
          return;
        }
        open(BudgetPage(budgetPk: p.ref, dateForRange: data.now));
      case PanelKind.Goal:
        if (!(await data.goals).any((g) => g.objectivePk == p.ref)) {
          settings();
          return;
        }
        open(ObjectivePage(objectivePk: p.ref));
      case PanelKind.Upcoming:
      case PanelKind.Next:
      case PanelKind.Late:
      case PanelKind.Due:
        final pk = action['item'];
        if (pk is String && pk.isNotEmpty && p.show && !_locked) {
          final row = (await widgetSchedule(database, p.kind, data.now))
              .where((e) => e.transactionPk == pk)
              .firstOrNull;
          if (row != null) {
            open(AddTransactionPage(
                transaction: row,
                routesToPopAfterDelete: RoutesToPopAfterDelete.None));
            return;
          }
        }
        open(UpcomingOverdueTransactions(
            billsDue: p.kind == PanelKind.Due,
            overdueTransactions:
                p.kind == PanelKind.Due ? null : p.kind == PanelKind.Late,
            initialPeriod: p.kind == PanelKind.Next
                ? ScheduledPeriod.monthly
                : ScheduledPeriod.total));
      case PanelKind.WeekChart:
      case PanelKind.MonthChart:
        final day=data.now;
        open(TransactionsSearchPage(initialFilters:SearchFilters(
          walletPks:[wallet!.walletPk],
          dateTimeRange:DateTimeRange(
            start:chartBoundary(p.kind,day,0),
            end:p.kind==PanelKind.WeekChart?DateUtils.dateOnly(day):DateTime(day.year,day.month+1,0)),
          settledOnly:true,
          expenseIncome:[action['chartIncome']==true?ExpenseIncome.income:ExpenseIncome.expense],
        )));
      case PanelKind.Flow:
      case PanelKind.Today:
        final today = p.kind == PanelKind.Today;
        final day = data.now;
        final period = DateTimeRange(
            start: DateTime(day.year, day.month, today ? day.day : 1),
            end: today
                ? DateTime(day.year, day.month, day.day)
                : DateTime(day.year, day.month + 1, 0));
        open(TransactionsSearchPage(
            initialFilters: SearchFilters(
                walletPks: [wallet!.walletPk],
                dateTimeRange: period,
                settledOnly: true,
                expenseIncome: today || tap == 'row1'
                    ? [ExpenseIncome.expense]
                    : tap == 'row0'
                        ? [ExpenseIncome.income]
                        : [ExpenseIncome.income, ExpenseIncome.expense])));
    }
  }
}
