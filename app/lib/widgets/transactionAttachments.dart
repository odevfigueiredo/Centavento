import 'package:budget/database/generatePreviewData.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/struct/uploadAttachment.dart';
import 'package:budget/widgets/util/saveFile.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class TransactionAttachmentDraft extends ChangeNotifier {
  TransactionAttachmentDraft(this.store, this.transactionId);

  final AttachmentStore store;
  final String? transactionId;
  final List<AttachmentFile> _added = [];
  final Set<String> _removed = {};
  late Future<List<StoredAttachment>> saved = _loadSaved();
  bool _picking = false;
  bool _saving = false;
  bool _disposed = false;

  bool get changed => _added.isNotEmpty || _removed.isNotEmpty;
  bool get busy => _picking || _saving;

  Future<List<StoredAttachment>> _loadSaved() {
    final id = transactionId;
    return id == null ? Future.value(const []) : store.list(id);
  }

  Future<int> pick(Future<AttachmentSelection> Function(int) picker) async {
    if (busy) return 0;
    _picking = true;
    notifyListeners();
    try {
      final used = _added.fold(0, (total, file) => total + file.info.size);
      final result = await picker(attachmentDraftSizeLimit - used);
      if (!_disposed) _added.addAll(result.files);
      return result.skipped;
    } finally {
      _picking = false;
      if (!_disposed) notifyListeners();
    }
  }

  void remove(String id) {
    if (busy) return;
    final index = _added.indexWhere((attachment) => attachment.info.id == id);
    if (index < 0) {
      _removed.add(id);
    } else {
      _added.removeAt(index);
    }
    notifyListeners();
  }

  void _restoreRemoval(String id) {
    if (_disposed || busy || !_removed.remove(id)) return;
    notifyListeners();
  }

  void _retrySaved() {
    saved = _loadSaved();
    notifyListeners();
  }

  bool startSaving() {
    if (busy) return false;
    _saving = true;
    notifyListeners();
    return true;
  }

  Future<void> persist(String id) =>
      store.apply(id, added: _added, removed: _removed);

  void finishSaving({required bool committed}) {
    if (_disposed) return;
    if (committed && changed) {
      _added.clear();
      _removed.clear();
      saved = _loadSaved();
    }
    _saving = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

enum _AttachmentAction { preview, download, remove }

class TransactionAttachments extends StatelessWidget {
  const TransactionAttachments(
      {super.key, required this.draft, this.readOnly = false});

  final TransactionAttachmentDraft draft;
  final bool readOnly;

  String _text(BuildContext context, String pt, String en) =>
      context.locale.languageCode == 'pt' ? pt : en;

  void _message(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pick(
    BuildContext context,
    Future<AttachmentSelection> Function(int) picker,
  ) async {
    if (!await checkLockedFeatureIfInDemoMode(context) || !context.mounted) {
      return;
    }
    try {
      final skipped = await draft.pick(picker);
      if (!context.mounted || skipped == 0) return;
      _message(
        context,
        _text(
          context,
          'Arquivos ignorados por falha de leitura ou limite de tamanho. '
              'Até 16 MiB por arquivo e 32 MiB por vez.',
          'Some files could not be read or exceeded the size limit. '
              'Up to 16 MiB per file and 32 MiB at a time.',
        ),
      );
    } catch (_) {
      if (context.mounted) _message(context, 'error-attaching-file'.tr());
    }
  }

  Future<void> _access(
    BuildContext context,
    StoredAttachment file,
    Future<Uint8List> Function() read, {
    required bool preview,
  }) async {
    final title = _text(context, 'Salvar cópia', 'Save a copy');
    try {
      final content = await read();
      if (!context.mounted) return;
      if (preview) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            actionsAlignment: MainAxisAlignment.center,
            actionsOverflowAlignment: OverflowBarAlignment.center,
            title: Text(
              file.fileName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640, maxHeight: 480),
              child: InteractiveViewer(
                  maxScale: 5,
                  child: Image.memory(
                    content,
                    fit: BoxFit.contain,
                    cacheWidth: 1280,
                    errorBuilder: (_, __, ___) => Text(_text(
                        dialogContext,
                        'Não foi possível exibir a imagem.',
                        'Could not preview the image.')),
                  )),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text('close'.tr(), textAlign: TextAlign.center),
              ),
            ],
          ),
        );
        return;
      }
      final success = kIsWeb
          ? await saveFile(
              boxContext: context,
              dataStore: content,
              dataString: null,
              fileName: safeAttachmentName(file.fileName),
              successMessage: _text(context, 'Cópia salva', 'Copy saved'),
              errorMessage: _text(
                  context, 'Falha ao salvar a cópia', 'Could not save a copy'),
            )
          : await saveTransactionFile(
              fileName: file.fileName, content: content, dialogTitle: title);
      if (success && !kIsWeb && context.mounted) {
        _message(context, _text(context, 'Cópia salva', 'Copy saved'));
      }
    } catch (_) {
      if (context.mounted) {
        _message(
          context,
          _text(context, 'Não foi possível abrir ou salvar este anexo.',
              'Could not open or save this attachment.'),
        );
      }
    }
  }

  Widget _row(
    BuildContext context,
    StoredAttachment file,
    Future<Uint8List> Function() read, {
    bool pending = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isImage = RegExp(r'\.(png|jpe?g|gif|webp|bmp)$', caseSensitive: false)
        .hasMatch(file.fileName);
    final size = file.size < 1024
        ? '${file.size} B'
        : file.size < 1024 * 1024
            ? '${(file.size / 1024).toStringAsFixed(1)} KiB'
            : '${(file.size / (1024 * 1024)).toStringAsFixed(1)} MiB';
    final extension = RegExp(r'\.([a-zA-Z0-9]{1,8})$')
        .firstMatch(file.fileName)
        ?.group(1)
        ?.toUpperCase();
    final metadata = [if (extension != null) extension, size].join(' · ');
    final details = pending
        ? metadata +
            ' · ' +
            _text(context, 'Pendente até salvar', 'Pending until saved')
        : metadata;
    return Row(
      key: ValueKey(file.id),
      children: [
        Icon(
          isImage ? Icons.image_outlined : Icons.description_outlined,
          size: 20,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: isImage || readOnly
                ? () => _access(context, file, read, preview: isImage)
                : null,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: file.fileName,
                    excludeFromSemantics: true,
                    child: Text(
                      file.fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (readOnly)
          IconButton(
              tooltip: 'Salvar cópia',
              icon: const Icon(Icons.download_rounded),
              onPressed: () => _access(context, file, read, preview: false))
        else
          PopupMenuButton<_AttachmentAction>(
            tooltip: _text(context, 'Ações do anexo', 'Attachment actions'),
            enabled: !draft.busy,
            onSelected: (action) {
              switch (action) {
                case _AttachmentAction.preview:
                  _access(context, file, read, preview: true);
                case _AttachmentAction.download:
                  _access(context, file, read, preview: false);
                case _AttachmentAction.remove:
                  draft.remove(file.id);
                  if (pending) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                      content: Text(_text(
                        context,
                        'O anexo será removido ao salvar.',
                        'The attachment will be removed when you save.',
                      )),
                      action: SnackBarAction(
                        label: _text(context, 'Desfazer', 'Undo'),
                        onPressed: () => draft._restoreRemoval(file.id),
                      ),
                    ));
              }
            },
            itemBuilder: (context) => [
              if (isImage)
                PopupMenuItem(
                  value: _AttachmentAction.preview,
                  child:
                      Text(_text(context, 'Prévia da imagem', 'Preview image')),
                ),
              PopupMenuItem(
                value: _AttachmentAction.download,
                child: Text(_text(context, 'Salvar cópia', 'Save a copy')),
              ),
              PopupMenuItem(
                value: _AttachmentAction.remove,
                child: Text('remove'.tr()),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buttons(BuildContext context, {required bool camera}) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          onPressed:
              draft.busy ? null : () => _pick(context, pickTransactionFiles),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.attach_file_outlined, size: 20),
              const SizedBox(width: 8),
              Flexible(child: Text('add-attachment'.tr())),
            ],
          ),
        ),
        if (camera)
          IconButton(
            tooltip: 'take-photo'.tr(),
            onPressed:
                draft.busy ? null : () => _pick(context, takeTransactionPhoto),
            icon: const Icon(Icons.camera_alt_outlined),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final camera = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) => Padding(
        padding: readOnly
            ? EdgeInsets.zero
            : const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!readOnly) _buttons(context, camera: camera),
            if (draft._picking) const LinearProgressIndicator(),
            FutureBuilder<List<StoredAttachment>>(
              future: draft.saved,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_text(context, 'Falha ao listar anexos.',
                        'Could not list attachments.')),
                    subtitle: Align(
                      alignment: Alignment.center,
                      child: TextButton(
                        onPressed: draft._retrySaved,
                        child: Text(
                            _text(context, 'Tentar novamente', 'Try again'),
                            textAlign: TextAlign.center),
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState != ConnectionState.done &&
                    draft.transactionId != null) {
                  return const LinearProgressIndicator();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (readOnly && (snapshot.data?.isNotEmpty ?? false))
                      Text('Anexos (${snapshot.data!.length})',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                    for (final file in snapshot.data ?? const [])
                      if (!draft._removed.contains(file.id))
                        _row(context, file,
                            () => draft.store.read(draft.transactionId!, file)),
                  ],
                );
              },
            ),
            for (final file in draft._added)
              _row(context, file.info, () async => file.content, pending: true),
          ],
        ),
      ),
    );
  }
}
