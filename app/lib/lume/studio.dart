import 'package:budget/lume/duplicate_review.dart';
import 'package:budget/widgets/exportCSV.dart';
import 'package:budget/lume/first_run.dart';
import 'package:budget/lume/tour_installation.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/watchAllWallets.dart'
    show selectedWalletPkController;
import 'dart:convert';
import 'dart:io';
import 'package:budget/database/initializeDefaultDatabase.dart';
import 'package:budget/database/tables.dart' show SelectedWalletPk;
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/importDB.dart';
import 'package:budget/lume/finance_data_controls.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'appearance_page.dart';
import 'ledger_csv.dart';
import 'import_service.dart';
import 'pending_backup_import.dart';

void openLumeStudio(BuildContext context, [int tab = 1]) {
  Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => LumeStudio(initialTab: tab)));
}

class LumeWelcome extends StatefulWidget {
  const LumeWelcome({super.key});
  @override
  State<LumeWelcome> createState() => _LumeWelcomeState();
}

class _LumeWelcomeState extends State<LumeWelcome> {
  bool busy = false;
  Future<void> start(String currency) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await initializeDefaultDatabase(currency: currency);
      await finishTour();
      await updateSettings('hasOnboarded', true,
          updateGlobalState: true,
          additionalSettings: {
            'lastLoginVersion': packageInfoGlobal?.version ?? ''
          });
    } catch (_) {
      if (!mounted) return;
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Não foi possível preparar a conta. Tente novamente.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) => FirstRunTour(
        busy: busy,
        onFinish: start,
        onRestore: () => openLumeStudio(context, 3),
      );
}

class LumeStudio extends StatelessWidget {
  const LumeStudio({super.key, this.initialTab = 1});
  final int initialTab;

  static const _sections = [
    ('Importar', 'import', Icons.file_upload_outlined),
    ('Aparência', 'appearance', Icons.palette_outlined),
    ('Seus dados', 'backup', Icons.storage_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DefaultTabController(
      length: _sections.length,
      // Route IDs 1–3 remain valid after removing the first tool.
      initialIndex: (initialTab - 1).clamp(0, _sections.length - 1),
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 920;
        final tabHeight = MediaQuery.textScalerOf(context).scale(14) + 42;
        final controller = DefaultTabController.of(context);
        const content = TabBarView(children: [
          MigrationPage(),
          AppearancePage(),
          DataPage(),
        ]);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Ferramentas'),
            bottom: wide
                ? null
                : PreferredSize(
                    preferredSize: Size.fromHeight(tabHeight),
                    child: SizedBox(
                      height: tabHeight,
                      child: TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        labelPadding:
                            const EdgeInsets.symmetric(horizontal: 16),
                        tabs: [
                          for (final (label, name, fallback) in _sections)
                            Tab(
                              height: tabHeight,
                              icon: CentaventoGlyph(
                                  name: name, fallback: fallback, size: 18),
                              text: label,
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 210,
                      child: AnimatedBuilder(
                        animation: controller,
                        builder: (_, __) => ListView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                          children: [
                            for (final (index, (label, name, fallback))
                                in _sections.indexed)
                              ListTile(
                                leading: CentaventoGlyph(
                                  name: name,
                                  fallback: fallback,
                                  size: 20,
                                  color: controller.index == index
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                                title: Text(label,
                                    style: theme.textTheme.titleSmall),
                                selected: controller.index == index,
                                selectedTileColor: colors.primaryContainer,
                                onTap: () => controller.animateTo(index),
                              ),
                          ],
                        ),
                      ),
                    ),
                    VerticalDivider(width: 1, color: colors.outlineVariant),
                    const Expanded(child: content),
                  ],
                )
              : content,
        );
      }),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: box.maxWidth >= 720 ? 34 : 18,
            vertical: 24,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      );
}

Widget _heading(
    BuildContext context, IconData icon, String title, String detail,
    {required String glyph}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CentaventoIconBadge(
          color: colors.primary,
          size: 44,
          child: CentaventoGlyph(
            name: glyph,
            fallback: icon,
            color: colors.primary,
            size: 23,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(detail,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  )),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = error ? colors.onErrorContainer : colors.onSurface;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: error ? colors.errorContainer : colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
              size: 17, color: error ? foreground : colors.primary),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: foreground, fontSize: 13, height: 1.45))),
        ],
      ),
    );
  }
}

class MigrationPage extends StatefulWidget {
  const MigrationPage({super.key});
  @override
  State<MigrationPage> createState() => _MigrationPageState();
}

class _MigrationPageState extends State<MigrationPage> {
  LedgerImportPlan? plan;
  String csv = '', fileName = '';
  String? error, result;
  bool busy = false, accepted = false;
  bool _skipExactExisting = true;
  bool _repairLegacyPending = false;
  bool _fromBackup = false;

  Future<void> choose({bool fromBackup = false}) async {
    setState(() => busy = true);
    try {
      final selected = fromBackup
          ? await FilePicker.platform.pickFiles()
          : await FilePicker.platform.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['csv'],
              withData: true);

      if (selected == null || !mounted) return;
      setState(() {
        error = null;
        result = null;
        plan = null;
        accepted = false;
        _repairLegacyPending = false;
        _fromBackup = fromBackup;
      });
      final file = selected.files.single;
      late final LedgerImportPlan parsed;
      if (fromBackup) {
        final path = file.path;
        if (path == null) {
          throw const FormatException(
              'Não foi possível abrir o backup selecionado.');
        }
        csv = '';
        parsed = await readPendingBackup(File(path));
      } else {
        if (file.size > 20 * 1024 * 1024) {
          throw const FormatException('Limite de 20 MB por CSV.');
        }
        final bytes = file.bytes ?? await File(file.path!).readAsBytes();
        csv = utf8.decode(bytes);
        parsed = LedgerCsvParser().parse(csv);
      }
      if (mounted)
        setState(() {
          plan = parsed;
          fileName = file.name;
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> commit() async {
    final batch = plan;
    if (batch == null || !accepted) return;
    final confirmation = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          actionsAlignment: MainAxisAlignment.center,
          actionsOverflowAlignment: OverflowBarAlignment.center,
                scrollable: true,
                title: Text(_fromBackup
                    ? 'Importar pendências?'
                    : 'Importar este histórico?'),
                content: Text(_fromBackup
                    ? '${batch.pendingCount} lançamentos Por vir serão conferidos. O histórico atual será mantido.'
                    : '${batch.rows.length} linhas serão conferidas. A situação e o vencimento serão usados quando existirem. Lançamentos reconhecidos são conferidos para evitar repetições.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Voltar', textAlign: TextAlign.center)),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Importar', textAlign: TextAlign.center))
                ]));
    if (confirmation != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final service = LumeImportService(database);
      final imported = _fromBackup
          ? await service.importPendingBackup(batch,
              skipExactExisting: _skipExactExisting)
          : await service.import(batch, csv,
              skipExactExisting: _skipExactExisting,
              repairLegacyPending: _repairLegacyPending);
      if (!_fromBackup && batch.rows.isNotEmpty) {
        final first = batch.rows.first;
        final accounts = await database.getAllWallets();
        for (final a in accounts) {
          if (a.name == first.account &&
              (a.currency ?? '').toUpperCase() == first.currency) {
            await updateSettings('selectedWalletPk', a.walletPk,
                updateGlobalState: true);
            selectedWalletPkController
                .add(SelectedWalletPk(selectedWalletPk: a.walletPk));
            break;
          }
        }
      }
      homePageStateKey.currentState?.refreshState();
      transactionsListPageStateKey.currentState?.refreshState();
      if (mounted)
        setState(() {
          result =
              '${imported.inserted} lançamentos importados. ${imported.skipped} já existentes foram ignorados.'
              ' Coincidências exatas em outro registro · ${imported.exactMatches}.'
              '${imported.repairedPending == 0 ? '' : ' Pendências corrigidas · ${imported.repairedPending}.'}';
          accepted = false;
        });
    } catch (e) {
      if (mounted)
        setState(() => error =
            'A importação foi cancelada e as alterações no banco foram revertidas. $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Page(children: [
        _heading(context, Icons.file_upload_outlined, 'Importar histórico',
            'Abra um CSV para conferir os lançamentos e as contas antes de importar.',
            glyph: 'import'),
        Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
          FilledButton.icon(
              onPressed: busy ? null : choose,
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('Selecionar CSV', textAlign: TextAlign.center)),
          OutlinedButton.icon(
              onPressed: busy ? null : () => choose(fromBackup: true),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Importar Por vir de um backup', textAlign: TextAlign.center)),
          OutlinedButton.icon(
              onPressed: busy ? null : () => importDB(context),
              icon: const Icon(Icons.storage_outlined),
              label: const Text('Restaurar backup SQLite', textAlign: TextAlign.center)),
        ]),
        const SizedBox(height: 20),
        _Notice(
            'O CSV e a importação de pendências acrescentam lançamentos ao histórico. Para transferir o banco inteiro, use Restaurar backup SQLite.'),
        if (busy)
          const Padding(
              padding: EdgeInsets.all(20), child: LinearProgressIndicator()),
        if (error != null) _Notice(error!, error: true),
        if (result != null) _Notice(result!),
        if (plan != null) ...[
          Semantics(
            header: true,
            child:
                Text(fileName, style: Theme.of(context).textTheme.titleMedium),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _Stat('Lançamentos', '${plan!.rows.length}'),
            _Stat('Contas', '${plan!.accounts.length}'),
            _Stat('Categorias', '${plan!.categories.length}'),
            _Stat('Pendentes', plan!.pendingCount.toString()),
            if (plan!.lastDate case final latest?)
              _Stat('Última data', DateFormat('dd/MM/yyyy').format(latest)),
            if (plan!.errors.isNotEmpty)
              _Stat('Erros', '${plan!.errors.length}'),
          ]),
          if (!_fromBackup && plan!.missingStatusCount > 0) ...[
            const SizedBox(height: 12),
            _Notice(
              '${plan!.missingStatusCount} lançamentos neste CSV não informam a situação. Esses registros entram como pagos. '
              'Para recuperar lançamentos em aberto, selecione um backup SQLite completo (.sql ou .sqlite) em Importar Por vir de um backup.',
            ),
          ],
          const SizedBox(height: 20),
          if (plan!.totals.isNotEmpty) ...[
            Text('Totais por moeda',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final entry in plan!.totals.entries)
              _currencyTotals(context, entry.key, entry.value),
            const Text('Os totais correspondem aos lançamentos deste arquivo.'),
          ],
          const SizedBox(height: 20),
          if (plan!.warnings.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                  _fromBackup ? 'Dados incluídos' : 'Detalhes do formato CSV'),
              children: [
                for (final warning in plan!.warnings) _Notice(warning),
              ],
            ),
          for (final e in plan!.errors.take(20)) _Notice(e, error: true),
          if (plan!.errors.length > 20)
            Text(
                'Mais ${plan!.errors.length - 20} erros. Corrija o arquivo antes de importar.'),
          if (plan!.canImport) ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Pular coincidências exatas já registradas'),
              subtitle: const Text(
                  'Compara conta, classificação, valor, data, nota e situação.'),
              value: _skipExactExisting,
              onChanged: busy
                  ? null
                  : (value) =>
                      setState(() => _skipExactExisting = value ?? false),
            ),
            if (!_fromBackup && plan!.pendingCount > 0)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Corrigir pendências importadas como pagas'),
                subtitle: const Text(
                    'Atualiza somente registros de CSV que ainda coincidem com a importação original.'),
                value: _repairLegacyPending,
                onChanged: busy
                    ? null
                    : (value) =>
                        setState(() => _repairLegacyPending = value ?? false),
              ),
            CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                    'Conferi os lançamentos e as situações da prévia.'),
                value: accepted,
                onChanged:
                    busy ? null : (v) => setState(() => accepted = v ?? false)),
            FilledButton.icon(
                onPressed: !busy && accepted ? commit : null,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Conferir e importar', textAlign: TextAlign.center)),
          ] else if (_fromBackup && plan!.errors.isEmpty)
            const Text('Nenhum lançamento Por vir em aberto neste backup.')
          else
            Text(_fromBackup
                ? 'Selecione um backup SQLite compatível.'
                : 'Corrija o CSV e selecione o arquivo novamente.'),
        ]
      ]);
  Widget _currencyTotals(
      BuildContext context, String key, Map<String, int> totals) {
    final [currency, precision] = key.split(':');
    final decimals = int.parse(precision);
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(currency, style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 18,
              runSpacing: 4,
              children: [
                Text('Receitas · ${_amountText(totals['income']!, decimals)}'),
                Text('Despesas · ${_amountText(totals['expense']!, decimals)}'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _amountText(int units, int decimals) {
    var divisor = 1;
    for (var i = 0; i < decimals; i++) {
      divisor *= 10;
    }
    return NumberFormat.decimalPattern('pt_BR').format(units / divisor);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12))
      ]));
}

class DataPage extends StatelessWidget {
  const DataPage({super.key});
  @override
  Widget build(BuildContext context) => _Page(children: [
        _heading(context, Icons.storage_rounded, 'Backups e sincronização',
            'Salve ou recupere seus dados pelo dispositivo, Google Drive ou servidor.',
            glyph: 'backup'),
        const FinanceDataControls(),
        const SizedBox(height: 16),
        const ExportCSV(),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.center,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const DuplicateReviewPage())),
            icon: const Icon(Icons.rule_rounded),
            label: const Text('Revisar coincidências', textAlign: TextAlign.center),
          ),
        ),
      ]);
}
