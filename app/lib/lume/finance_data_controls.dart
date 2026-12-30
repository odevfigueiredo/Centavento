import 'play_access.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';
import 'dart:io';

import 'package:budget/lume/android_backup_export.dart';
import 'package:budget/lume/finance_data.dart';
import 'package:budget/lume/data_storage.dart' show exportDataSnapshot;
import 'package:budget/lume/investment_book.dart';
import 'package:budget/lume/nas_sync.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum _BackupAction { restore, export, delete }

typedef _BackupSelection = ({DataBackup backup, _BackupAction action});

class FinanceDataControls extends StatefulWidget {
  const FinanceDataControls({super.key});

  @override
  State<FinanceDataControls> createState() => _FinanceDataControlsState();
}

class _FinanceDataControlsState extends State<FinanceDataControls> {
  Future<void> _act(Future<void> Function() action, {String? success}) async {
    try {
      await action();
      if (mounted && success != null) _message(success);
    } on NasSyncConflict {
      // The review action appears below the synchronization status.
    } catch (error) {
      if (mounted) _message(dataErrorMessage(error));
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pair(FinanceDataService data) async {
    final setting = await showDialog<NasConnection>(
        context: context, builder: (_) => _NasSettings(data.connection));
    if (setting != null && mounted) {
      await _act(() => data.connectNas(setting),
          success: 'Servidor conectado.');
    }
  }

  Future<void> _connectDrive(FinanceDataService data) async {
    await _act(() async {
      String? config;
      if (data.drive.usesAccount) {
        if (!playAccess.configured)
          throw StateError(
              'Use Salvar via Android e escolha o Drive na lista de destinos.');
        if (playAccess.demo) {
          _message(
              'Para conectar sua própria conta do Drive, encerre a demonstração em Planos do Centavento.');
          return;
        }
        await playAccess.signIn(context, drive: true);
        if (!mounted) return;
        if (!playAccess.driveGranted) {
          if (playAccess.message != null) _message(playAccess.message!);
          return;
        }
      } else {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        final path = result?.files.single.path;
        if (path == null) return;
        final file = File(path);
        if (await file.length() > 16384) {
          throw const FormatException(
              'Selecione o arquivo JSON do cliente OAuth.');
        }
        config = await file.readAsString();
      }
      await data.connectDrive(desktopClientJson: config);
      if (mounted && data.drive.usesAccount && data.drive.account != null) {
        _message(
            'Google Drive conectado. Toque em Criar backup para salvar uma cópia.');
      }
    });
  }

  Future<void> _confirmRestore(
      String source, Future<void> Function() action) async {
    final accepted = await _confirm(
        'Restaurar esta cópia?',
        '$source\n\n'
            'A cópia será carregada ao reabrir o Centavento. '
            'O banco atual ficará guardado neste dispositivo e a automação será pausada.',
        'Preparar restauração');
    if (!accepted || !mounted) return;
    await _act(action,
        success:
            'Restauração preparada. Feche e reabra o Centavento para concluir.');
  }

  Future<bool> _confirm(String title, String message, String button) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            actionsAlignment: MainAxisAlignment.center,
            actionsOverflowAlignment: OverflowBarAlignment.center,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            scrollable: true,
            title: Text(title),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Text(message),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Cancelar', textAlign: TextAlign.center)),
              FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(button, textAlign: TextAlign.center)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _restoreFile(FinanceDataService data) async {
    await _act(() async {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Importar backup do Centavento',
        // Android document providers may label SQLite as generic binary.
        type: FileType.any,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      final path = file.path;
      if (path == null || path.isEmpty) {
        throw const FormatException(
            'Não foi possível abrir o arquivo escolhido.');
      }
      await _confirmRestore(file.name, () => data.restoreFile(File(path)));
    });
  }

  Future<bool> _saveFile(
      FinanceDataService data, File source, String name) async {
    if (!mounted) return false;
    if (Platform.isAndroid) return saveAndroidBackup(source, name);
    final destination = await FilePicker.platform.saveFile(
      dialogTitle: 'Salvar cópia do Centavento',
      fileName: name,
      type: FileType.custom,
      allowedExtensions: ['sqlite'],
    );
    if (destination == null) return false;
    await exportDataSnapshot(source, data.root, File(destination));
    return true;
  }

  Future<void> _saveAs(FinanceDataService data) => _act(() async {
        final saved =
            await data.saveLocalAs((file, name) => _saveFile(data, file, name));
        if (saved && mounted) _message('Backup salvo no local escolhido.');
      });

  Future<void> _openBackups(
      FinanceDataService data, BackupDestination destination) async {
    await _act(() async {
      final backups = await data.listBackups(destination);
      if (!mounted) return;
      final selected = await showDialog<_BackupSelection>(
        context: context,
        builder: (dialog) => _BackupHistory(
          destination: destination,
          backups: backups,
        ),
      );
      if (selected == null || !mounted) return;
      final (:backup, :action) = selected;
      switch (action) {
        case _BackupAction.restore:
          await _confirmRestore(
            '${destination.label} · ${_date(backup.createdAt)}',
            () => data.restore(destination, backup),
          );
        case _BackupAction.export:
          final saved =
              await _saveFile(data, data.localFile(backup.name), backup.name);
          if (saved && mounted) _message('Cópia salva.');
        case _BackupAction.delete:
          final accepted = await _confirm(
            'Excluir esta cópia?',
            '${destination.label} · ${_date(backup.createdAt)}\n\n'
                'O backup será removido deste destino.',
            'Excluir cópia',
          );
          if (accepted && mounted) {
            await _act(() => data.deleteBackup(destination, backup),
                success: 'Cópia excluída.');
          }
      }
    });
  }

  Future<void> _runSync(FinanceDataService data,
      {NasConflictChoice? choice}) async {
    await _act(() async {
      final result = await data.sync(choice: choice);
      if (mounted) {
        _message('Sincronizado · ' +
            result.downloaded.toString() +
            ' recebidos · ' +
            result.uploaded.toString() +
            ' enviados');
      }
    });
  }

  Future<void> _review(FinanceDataService data) async {
    final conflict = data.conflict;
    if (conflict == null) return;
    final choice = await showDialog<NasConflictChoice>(
        context: context, builder: (_) => _ConflictReview(conflict.conflicts));
    if (choice != null && mounted) await _runSync(data, choice: choice);
  }

  Future<void> _setAcceptServerConflicts(
      FinanceDataService data, bool enabled) async {
    if (enabled) {
      final accepted = await _confirm(
        'Aceitar a versão do Servidor em conflitos?',
        'Esta preferência vale neste dispositivo e para a conexão atual. '
            'Quando houver versões incompatíveis de um registro, a versão do '
            'Servidor substituirá a local. Se ele tiver sido excluído no Servidor, '
            'será removido deste dispositivo também. Alterações independentes '
            'continuam sendo combinadas.',
        'Aceitar versão do Servidor',
      );
      if (!accepted || !mounted) return;
    }
    await _act(() => data.setAcceptServerConflicts(enabled));
  }

  @override
  Widget build(BuildContext context) {
    final data = FinanceDataService.instance;
    if (data == null) {
      return const Text(
          'Os controles de backup e sincronização estão disponíveis no aplicativo instalado.');
    }
    return AnimatedBuilder(
      animation: Listenable.merge([data, playAccess]),
      builder: (context, _) {
        final disabled = data.busy || data.restorePending || playAccess.busy;
        final config = data.connection;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (data.restorePending)
              Semantics(
                liveRegion: true,
                child: const Card(
                  child: ListTile(
                    leading: Icon(Icons.pending_actions_rounded),
                    title: Text('Restauração preparada'),
                    subtitle: Text(
                        'Feche completamente e reabra o Centavento para carregar a cópia.'),
                  ),
                ),
              ),
            if (data.busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(
                    semanticsLabel: 'Processando dados'),
              ),
            if (data.error != null)
              Semantics(
                liveRegion: true,
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.error_outline_rounded),
                    title: Text(data.error!),
                  ),
                ),
              ),
            _DataPanels(children: [
              _DataPanel(
                icon: Icons.folder_open_rounded,
                title: 'No dispositivo',
                details:
                    'Importe um arquivo ou salve uma cópia em outra pasta. O histórico interno é apagado se você desinstalar o app.',
                children: [
                  _Actions([
                    FilledButton.icon(
                      onPressed: disabled ? null : () => _saveAs(data),
                      icon: const Icon(Icons.drive_file_move_outlined),
                      label: const Text('Salvar em outra pasta', textAlign: TextAlign.center),
                    ),
                    OutlinedButton.icon(
                      onPressed: disabled ? null : () => _restoreFile(data),
                      icon: const Icon(Icons.file_open_outlined),
                      label: const Text('Importar backup', textAlign: TextAlign.center),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  _backupActions(data, BackupDestination.local, disabled),
                ],
              ),
              _DataPanel(
                icon: Icons.cloud_outlined,
                title: 'Google Drive',
                details: Platform.isAndroid
                    ? 'Para salvar ou importar, abra o menu de pastas do Android e escolha Drive. Mantenha o Google Drive instalado e conectado. Confira se o envio terminou no Drive.'
                    : data.drive.account ??
                        (playAccess.configured
                            ? 'Use sua conta Google para guardar cópias privadas.'
                            : 'Selecione o JSON de um cliente OAuth para computador.'),
                children: [
                  if (Platform.isAndroid) ...[
                    Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: [
                      FilledButton.tonalIcon(
                          onPressed: disabled ? null : () => _saveAs(data),
                          icon: const Icon(Icons.cloud_upload_outlined),
                          label: const Text('Salvar via Android', textAlign: TextAlign.center)),
                      OutlinedButton.icon(
                          onPressed: disabled ? null : () => _restoreFile(data),
                          icon: const Icon(Icons.cloud_download_outlined),
                          label: const Text('Importar do Drive', textAlign: TextAlign.center)),
                    ]),
                    const SizedBox(height: 8),
                    Text(playAccess.configured
                        ? (data.drive.account ??
                            'Autorize a pasta privada para backups automáticos.')
                        : 'Nesta prévia, use o seletor de arquivos. A pasta privada automática depende da configuração do serviço.'),
                  ],
                  if ((!Platform.isAndroid || playAccess.configured) &&
                      (data.drive.account == null ||
                          (data.drive.usesAccount &&
                              (!playAccess.driveGranted ||
                                  playAccess.email != data.drive.account))))
                    Align(
                      alignment: Alignment.center,
                      child: FilledButton.tonalIcon(
                        icon: const Icon(Icons.cloud_outlined),
                        onPressed: disabled ? null : () => _connectDrive(data),
                        label: const Text('Conectar ao Google Drive', textAlign: TextAlign.center),
                      ),
                    )
                  else if (data.drive.account != null) ...[
                    const Text(
                        'Para recuperar os dados em outro aparelho, conecte a mesma conta e abra Ver cópias.'),
                    const SizedBox(height: 10),
                    _backupActions(data, BackupDestination.drive, disabled),
                    Align(
                      alignment: Alignment.center,
                      child: TextButton(
                        onPressed:
                            disabled ? null : () => _act(data.disconnectDrive),
                        child: const Text('Desconectar conta Google', textAlign: TextAlign.center),
                      ),
                    ),
                  ],
                ],
              ),
            ]),
            _DataPanels(children: [
              _DataPanel(
                icon: Icons.schedule_rounded,
                title: 'Backup automático',
                details:
                    'Com o app aberto, cria uma cópia a cada 24 horas e mantém as sete últimas deste aparelho. Conecte o Drive ou o servidor para liberar esse destino.',
                children: [
                  DropdownButtonFormField<String>(
                    decoration:
                        const InputDecoration(labelText: 'Destino automático'),
                    key: ValueKey(data.automaticBackup),
                    value: data.automaticBackup?.name ?? 'off',
                    isExpanded: true,
                    onChanged: disabled
                        ? null
                        : (value) => data.setAutomaticBackup(
                            value == 'off' || value == null
                                ? null
                                : BackupDestination.values.byName(value)),
                    items: [
                      const DropdownMenuItem(
                          value: 'off', child: Text('Desativado')),
                      for (final destination in BackupDestination.values)
                        DropdownMenuItem(
                          value: destination.name,
                          enabled: data.available(destination),
                          child: Text(destination.label),
                        ),
                    ],
                  ),
                ],
              ),
              _DataPanel(
                icon: Icons.sync_rounded,
                title: 'Sincronização pela rede local',
                details: config == null
                    ? 'Conecte seu servidor para unir as alterações de todos os dispositivos pela rede local.'
                    : config.endpoint.toString(),
                children: [
                  if (data.lastSync != null)
                    Text('Última sincronização · ' + _date(data.lastSync!)),
                  if (config != null && data.lastRevision != null)
                    Text('Revisão ' +
                        data.lastRevision.toString() +
                        ' · ' +
                        data.lastReceived.toString() +
                        ' recebidos' +
                        ' · ' +
                        data.lastSent.toString() +
                        ' enviados'),
                  if (data.lastSync != null && data.lastResolvedConflicts > 0)
                    Text(data.lastResolvedConflicts == 1
                        ? '1 conflito resolvido com a versão do Servidor'
                        : '${data.lastResolvedConflicts} conflitos resolvidos com a versão do Servidor'),
                  if (config != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Sincronizar automaticamente'),
                      subtitle: const Text(
                          'Ao abrir, após alterações e a cada 30 segundos enquanto o app estiver em uso.'),
                      value: data.automaticSync,
                      onChanged: disabled ? null : data.setAutomaticSync,
                    ),
                  if (config != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title:
                          const Text('Aceitar versão do Servidor em conflitos'),
                      subtitle: const Text(
                          'Vale na sincronização manual e automática deste dispositivo.'),
                      value: data.acceptServerConflicts,
                      onChanged: disabled
                          ? null
                          : (enabled) =>
                              _setAcceptServerConflicts(data, enabled),
                    ),
                  if (data.conflict != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.compare_arrows_rounded),
                      title: Text(data.conflict!.conflicts.length == 1
                          ? '1 registro para revisar'
                          : '${data.conflict!.conflicts.length} registros para revisar'),
                      subtitle: Text(data.acceptServerConflicts
                          ? 'A versão do Servidor será aplicada na próxima sincronização.'
                          : 'As duas versões ficam preservadas até você escolher.'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: disabled ? null : () => _review(data),
                    ),
                  _Actions([
                    if (config != null)
                      FilledButton.icon(
                        onPressed: disabled ? null : () => _runSync(data),
                        icon: const Icon(Icons.sync_rounded),
                        label: const Text('Sincronizar agora', textAlign: TextAlign.center),
                      ),
                    OutlinedButton.icon(
                      onPressed: disabled ? null : () => _pair(data),
                      icon: const Icon(Icons.dns_outlined),
                      label: Text(config == null
                          ? 'Conectar servidor'
                          : 'Editar conexão', textAlign: TextAlign.center),
                    ),
                    if (config != null)
                      TextButton.icon(
                        icon: const Icon(Icons.open_in_browser_rounded),
                        label: const Text('Abrir no navegador', textAlign: TextAlign.center),
                        onPressed: disabled
                            ? null
                            : () => _act(() async {
                                  final opened = await launchUrl(
                                    config.endpoint.replace(path: '/'),
                                    mode: LaunchMode.externalApplication,
                                  );
                                  if (!opened)
                                    throw StateError(
                                        'Não foi possível abrir o servidor no navegador.');
                                }),
                      ),
                    if (config != null)
                      TextButton(
                        onPressed:
                            disabled ? null : () => _act(data.disconnectNas),
                        child: const Text('Desconectar', textAlign: TextAlign.center),
                      ),
                  ]),
                ],
              ),
            ]),
            if (config != null)
              _DataPanel(
                icon: Icons.dns_outlined,
                title: 'Servidor',
                details: 'Guarde cópias no seu servidor da rede local.',
                children: [
                  _backupActions(data, BackupDestination.nas, disabled),
                ],
              ),
            Text(
              'As cópias incluem os anexos. Guarde os arquivos SQLite em um local protegido.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }

  Widget _backupActions(
      FinanceDataService data, BackupDestination destination, bool disabled) {
    final backupDate = data.lastBackup(destination);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (backupDate != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Último backup · ' + _date(backupDate)),
          ),
        _Actions([
          FilledButton.tonalIcon(
            onPressed: disabled
                ? null
                : () => _act(() async {
                      await data.makeBackup(destination);
                    }, success: 'Backup criado.'),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Criar backup', textAlign: TextAlign.center),
          ),
          OutlinedButton.icon(
            onPressed: disabled ? null : () => _openBackups(data, destination),
            icon: const Icon(Icons.history_rounded),
            label: const Text('Ver cópias', textAlign: TextAlign.center),
          ),
        ]),
      ],
    );
  }
}

class _BackupHistory extends StatelessWidget {
  const _BackupHistory({required this.destination, required this.backups});

  final BackupDestination destination;
  final List<DataBackup> backups;

  void _select(BuildContext context, DataBackup backup, _BackupAction action) {
    Navigator.pop(context, (backup: backup, action: action));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    actionsAlignment: MainAxisAlignment.center,
    actionsOverflowAlignment: OverflowBarAlignment.center,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        title: Text('Cópias · ${destination.label}'),
        content: SizedBox(
          width: 480,
          child: backups.isEmpty
              ? const Text('Nenhuma cópia disponível neste destino.')
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 430),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: backups.length,
                    separatorBuilder: (context, index) => const Divider(),
                    itemBuilder: (context, index) {
                      final backup = backups[index];
                      final date = _date(backup.createdAt);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(date,
                              style: Theme.of(context).textTheme.titleSmall),
                          Text(_size(backup.size)),
                          _Actions([
                            TextButton.icon(
                              onPressed: () => _select(
                                  context, backup, _BackupAction.restore),
                              icon: const Icon(Icons.restore_rounded),
                              label: const Text('Restaurar', textAlign: TextAlign.center),
                            ),
                            PopupMenuButton<_BackupAction>(
                              tooltip: 'Opções da cópia',
                              onSelected: (action) =>
                                  _select(context, backup, action),
                              itemBuilder: (context) => [
                                if (destination == BackupDestination.local)
                                  const PopupMenuItem(
                                    value: _BackupAction.export,
                                    child: Text('Exportar arquivo'),
                                  ),
                                const PopupMenuItem(
                                  value: _BackupAction.delete,
                                  child: Text('Excluir cópia'),
                                ),
                              ],
                            ),
                          ]),
                        ],
                      );
                    },
                  ),
                ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar', textAlign: TextAlign.center)),
        ],
      );
}

class _DataPanels extends StatelessWidget {
  const _DataPanels({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          const gap = 12.0;
          final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final minimumWidth = 270 * textScale;
          final columns = ((box.maxWidth + gap) / (minimumWidth + gap))
              .floor()
              .clamp(1, children.length);
          final width = (box.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            alignment: WrapAlignment.center,
            spacing: gap,
            children: [
              for (final child in children)
                SizedBox(width: width, child: child),
            ],
          );
        },
      );
}

class _DataPanel extends StatelessWidget {
  const _DataPanel({
    required this.icon,
    required this.title,
    required this.details,
    required this.children,
  });

  final IconData icon;
  final String title;
  final String details;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            ]),
            const SizedBox(height: 6),
            Text(details, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions(this.actions);
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions);
}

class _NasSettings extends StatefulWidget {
  const _NasSettings(this.connection);
  final NasConnection? connection;

  @override
  State<_NasSettings> createState() => _NasSettingsState();
}

class _NasSettingsState extends State<_NasSettings> {
  late final _address =
      TextEditingController(text: widget.connection?.endpoint.toString());
  late final _token = TextEditingController(text: widget.connection?.token);
  late final _fingerprint =
      TextEditingController(text: widget.connection?.fingerprint);
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    _fingerprint.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final connection = NasConnection(Uri.parse(_address.text.trim()),
          token: _token.text.trim(), fingerprint: _fingerprint.text);
      Navigator.pop(context, connection);
    } catch (error) {
      setState(() => _error = dataErrorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    actionsAlignment: MainAxisAlignment.center,
    actionsOverflowAlignment: OverflowBarAlignment.center,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        scrollable: true,
        title: const Text('Conectar ao servidor'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                  'Use o endereço da rede local e os dados gerados no servidor.'),
              const SizedBox(height: 18),
              TextField(
                controller: _address,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Endereço HTTPS',
                  hintText: 'https://servidor.local:8843',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _token,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration:
                    const InputDecoration(labelText: 'Token do servidor'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _fingerprint,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'SHA-256 do servidor',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar', textAlign: TextAlign.center)),
          FilledButton(onPressed: _submit, child: const Text('Conectar', textAlign: TextAlign.center)),
        ],
      );
}

const _tableNames = {
  'wallets': 'Conta',
  'categories': 'Categoria',
  'budgets': 'Orçamento',
  'objectives': 'Meta',
  'transactions': 'Lançamento',
  'category_budget_limits': 'Limite por categoria',
  'associated_titles': 'Regra de classificação',
  'scanner_templates': 'Regra de captura',
  'delete_logs': 'Exclusão',
  'centavento_attachments': 'Anexo',
  'centavento_portable_preferences': 'Preferência do aplicativo',
};

class _ConflictReview extends StatelessWidget {
  const _ConflictReview(this.conflicts);
  final List<NasRowConflict> conflicts;

  String _preview(NasRow? row, NasRow? other) {
    if (row == null) return 'Excluído';
    final key = row['pref_key'];
    final json = row['value_json'];
    if (key is String &&
        isInvestmentPositionPreferenceKey(key) &&
        json is String) {
      final position = InvestmentPosition.fromJson(jsonDecode(json));
      if (position != null) {
        final format = NumberFormat.simpleCurrency(
            locale: 'pt_BR',
            name: position.currency,
            decimalDigits: position.decimals);
        return '${position.name}\n'
            'Valor aplicado · ${format.format(position.invested)}\n'
            'Valor atual · ${format.format(position.value)}';
      }
    }
    const fields = {
      'name': 'Nome',
      'title': 'Título',
      'file_name': 'Arquivo',
      'amount': 'Valor',
      'note': 'Observação',
      'date_created': 'Data',
      'paid': 'Situação',
      'category_fk': 'Categoria',
      'wallet_fk': 'Conta',
      'value_json': 'Preferência',
    };
    final values = <String>[];
    for (final field in fields.entries) {
      final value = row[field.key];
      if (other?[field.key] == value &&
          !const {'name', 'title', 'file_name'}.contains(field.key)) {
        continue;
      }
      final text = switch ((field.key, value)) {
        ('date_created', int seconds) => _date(
            DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true)),
        ('paid', 1) => 'Pago',
        ('paid', 0) => 'Pendente',
        (_, null) => 'Sem valor',
        _ => value.toString(),
      };
      if (text.isEmpty || (value == null && other?[field.key] == null))
        continue;
      final displayed = text.length > 120 ? text.substring(0, 120) + '…' : text;
      values.add(field.value + ' · ' + displayed);
    }
    return values.isEmpty ? 'Registro alterado' : values.join(' / ');
  }

  Widget _compare(BuildContext context, NasRowConflict conflict) {
    final theme = Theme.of(context);
    Widget version(String label, NasRow? first, NasRow? other) => DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Text(_preview(first, other)),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
            isInvestmentPositionPreferenceKey(conflict.id) &&
                    conflict.table == 'centavento_portable_preferences'
                ? 'Aplicação financeira'
                : _tableNames[conflict.table] ?? 'Registro',
            style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (context, box) {
          final local =
              version('Neste aparelho', conflict.local, conflict.remote);
          final remote =
              version('No servidor', conflict.remote, conflict.local);
          return box.maxWidth >= MediaQuery.textScalerOf(context).scale(440)
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: local),
                    const SizedBox(width: 8),
                    Expanded(child: remote),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [local, const SizedBox(height: 8), remote],
                );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    actionsAlignment: MainAxisAlignment.center,
    actionsOverflowAlignment: OverflowBarAlignment.center,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        title: const Text('Revisar alterações simultâneas'),
        content: SizedBox(
          width: 550,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 410),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: conflicts.length + 1,
              separatorBuilder: (context, index) => const SizedBox(height: 14),
              itemBuilder: (context, index) => index == 0
                  ? const Text('A sua escolha vale para os registros abaixo. '
                      'Os demais dados serão unidos normalmente.')
                  : _compare(context, conflicts[index - 1]),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Agora não', textAlign: TextAlign.center)),
          OutlinedButton(
            onPressed: () =>
                Navigator.pop(context, NasConflictChoice.keepLocal),
            child: const Text('Manter neste aparelho', textAlign: TextAlign.center),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, NasConflictChoice.useServer),
            child: const Text('Usar versão do servidor', textAlign: TextAlign.center),
          ),
        ],
      );
}

String _date(DateTime date) =>
    DateFormat('dd/MM/yyyy HH:mm').format(date.toLocal());

String _size(int bytes) => bytes >= 1024 * 1024
    ? (bytes / (1024 * 1024)).toStringAsFixed(1) + ' MiB'
    : (bytes / 1024).ceil().toString() + ' KiB';
