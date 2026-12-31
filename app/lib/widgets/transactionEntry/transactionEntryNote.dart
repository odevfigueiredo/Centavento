import 'package:budget/database/tables.dart';
import 'package:budget/lume/attachment_store.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/widgets/transactionAttachments.dart';
import 'package:budget/widgets/transactionLedgerPresentation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

Future<void> showTransactionDetails(
    BuildContext context, Transaction transaction,
    {VoidCallback? onEdit, String? category, bool skipEmpty = false}) async {
  final draft = TransactionAttachmentDraft(
      AttachmentStore(database), transaction.transactionPk);
  try {
    final description = transaction.note.trim();
    if (skipEmpty && description.isEmpty) {
      try {
        if ((await draft.saved).isEmpty) {
          if (context.mounted) onEdit?.call();
          return;
        }
      } catch (_) {
        // Keep the dialog accessible so the reader can retry the attachment list.
      }
    }
    if (!context.mounted) return;
    final wallets = Provider.of<AllWallets>(context, listen: false);
    final wallet = wallets.indexedByPk[transaction.walletFk];
    final amount = wallet == null
        ? null
        : ledgerMoney(wallets, transaction.amount, wallet,
            displayLocale: Localizations.localeOf(context).toString());
    final edit = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        constraints: const BoxConstraints(maxWidth: 620),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        clipBehavior: Clip.antiAlias,
        builder: (sheet) {
          final theme = Theme.of(sheet);
          final colors = theme.colorScheme;
          final title = transaction.name.trim();
          final status = transaction.skipPaid
              ? 'Ignorado'
              : transaction.paid
                  ? (transaction.income ? 'Recebido' : 'Pago')
                  : 'Pendente';
          return SafeArea(
              top: false,
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(sheet).height * .89),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                            child: Container(
                                width: 42,
                                height: 4,
                                margin: const EdgeInsets.only(top: 10),
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    color: colors.outlineVariant))),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(20, 4, 10, 4),
                            child: Row(children: [
                              Expanded(
                                  child: Text('Detalhes do lançamento',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold))),
                              IconButton(
                                  tooltip: 'Fechar',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => Navigator.pop(sheet)),
                            ])),
                        Flexible(
                            child: Scrollbar(
                                child: SingleChildScrollView(
                                    key: const ValueKey(
                                        'transaction-detail-scroll'),
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 4, 20, 20),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Container(
                                              decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  gradient: LinearGradient(
                                                      begin: Alignment.topLeft,
                                                      end:
                                                          Alignment.bottomRight,
                                                      colors: [
                                                        colors.primary
                                                            .withOpacity(.18),
                                                        colors.primary
                                                            .withOpacity(.045)
                                                      ])),
                                              padding: const EdgeInsets.all(16),
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                        title.isEmpty
                                                            ? category ??
                                                                'Lançamento'
                                                            : title,
                                                        style: theme.textTheme
                                                            .titleMedium
                                                            ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700)),
                                                    if (amount != null)
                                                      Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 6),
                                                          child: Text(amount,
                                                              style: theme
                                                                  .textTheme
                                                                  .titleLarge
                                                                  ?.copyWith(
                                                                      fontSize:
                                                                          26,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w800))),
                                                    Text(
                                                        '$status · ${DateFormat('dd/MM/yyyy').format(transaction.dateCreated)}'),
                                                    if (wallet != null ||
                                                        category != null)
                                                      Text(
                                                          [
                                                            if (wallet != null)
                                                              wallet.name,
                                                            if (category !=
                                                                    null &&
                                                                title
                                                                    .isNotEmpty)
                                                              category
                                                          ].join(' · '),
                                                          style: theme.textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                                  color: colors
                                                                      .onSurfaceVariant))
                                                  ])),
                                          const SizedBox(height: 14),
                                          TransactionAttachments(
                                              draft: draft, readOnly: true),
                                          if (description.isNotEmpty) ...[
                                            const SizedBox(height: 12),
                                            Row(children: [
                                              Icon(Icons.notes_rounded,
                                                  color: colors.primary,
                                                  size: 22),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                  child: Text('Descrição',
                                                      style: theme
                                                          .textTheme.titleMedium
                                                          ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold)))
                                            ]),
                                            const SizedBox(height: 8),
                                            SelectableText(description,
                                                style: theme.textTheme.bodyLarge
                                                    ?.copyWith(height: 1.5)),
                                          ],
                                        ])))),
                        if (onEdit != null)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                              child: FilledButton.icon(
                                  onPressed: () => Navigator.pop(sheet, true),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Editar lançamento',
                                      textAlign: TextAlign.center))),
                      ])));
        });
    if (edit == true && context.mounted) onEdit?.call();
  } finally {
    draft.dispose();
  }
}

class TransactionEntryNote extends StatelessWidget {
  const TransactionEntryNote(
      {required this.transaction,
      required this.iconColor,
      this.onEdit,
      this.category,
      this.padding = const EdgeInsetsDirectional.only(
          start: 5, end: 3, top: 10, bottom: 10),
      super.key});
  final Transaction transaction;
  final Color iconColor;
  final EdgeInsetsDirectional padding;
  final VoidCallback? onEdit;
  final String? category;

  @override
  Widget build(BuildContext context) {
    if (transaction.note.trim().isEmpty) return const SizedBox.shrink();
    return Semantics(
        button: true,
        label: 'Ver descrição e anexos',
        child: InkResponse(
            onTap: () => showTransactionDetails(context, transaction,
                onEdit: onEdit, category: category),
            child: Padding(
                padding: padding,
                child: Icon(Icons.sticky_note_2_outlined,
                    size: 22, color: iconColor))));
  }
}
