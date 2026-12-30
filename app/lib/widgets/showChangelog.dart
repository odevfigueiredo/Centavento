import 'package:budget/lume/smart_sync/lifecycle.dart' show supportsSmartSync;
import 'package:budget/lume/widget_channel.dart' show hasAndroidPanels;
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

bool showChangelog(
  BuildContext context, {
  bool forceShow = false,
  bool majorChangesOnly = false,
  Widget? extraWidget,
}) {
  final version = packageInfoGlobal?.version;
  if (version == null) return false;
  final changes = getChangelogPointsWidgets(context,
      forceShow: forceShow, majorChangesOnly: majorChangesOnly);
  if (changes == null ||
      (!forceShow && (appStateSettings['numLogins'] as int? ?? 0) < 2)) {
    return false;
  }
  updateSettings('lastLoginVersion', version, updateGlobalState: false);
  openBottomSheet(
    context,
    PopupFramework(
      title: 'changelog'.tr(),
      subtitle: getVersionString(),
      showCloseButton: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [if (extraWidget != null) extraWidget, ...changes],
      ),
    ),
    showScrollbar: true,
  );
  return true;
}

List<Widget>? getChangelogPointsWidgets(
  BuildContext context, {
  bool forceShow = false,
  bool majorChangesOnly = false,
}) {
  final version = packageInfoGlobal?.version;
  if (!forceShow && version == appStateSettings['lastLoginVersion'])
    return null;
  final portuguese = Localizations.localeOf(context).languageCode == 'pt';
  String copy(String pt, String en) => portuguese ? pt : en;
  final changes = [
    if (hasAndroidPanels)
      (
        Icons.widgets_outlined,
        copy('Widgets da tela inicial', 'Home screen widgets'),
        copy(
          'Acompanhe o Saldo no Grátis. No Plus, dê dois toques no widget para editar o fundo, os ícones e a posição dos textos. Você também pode editar em Configurações → Utilitários → Widgets do Android.',
          'Track your balance for free. With Plus, double-tap a widget to edit its background, icons and text layout. You can also edit widgets in Settings → Utilities → Android widgets.',
        ),
      ),
    if (supportsSmartSync &&
        Theme.of(context).platform == TargetPlatform.android)
      (
        Icons.notifications_active_outlined,
        'Centavento Smart Sync',
        copy(
          'Revise notificações financeiras autorizadas nas configurações do Android.',
          'Review authorized financial notifications in Settings on Android.',
        ),
      ),
    (
      Icons.event_available_outlined,
      copy('Pagamentos agendados', 'Scheduled payments'),
      copy(
        'Consulte o próximo mês, o ano atual ou todos os vencimentos.',
        'Show next month, the current year, or all due dates.',
      ),
    ),
    (
      Icons.dashboard_customize_outlined,
      copy('Painel e extrato', 'Dashboard and ledger'),
      copy(
        'Configure Por vir e Atrasado separadamente. O extrato destaca as subcategorias.',
        'Configure Upcoming and Overdue separately. The ledger highlights subcategories.',
      ),
    ),
    if (!majorChangesOnly) ...[
      (
        Icons.motion_photos_on_outlined,
        copy('Movimento e efeitos', 'Motion and effects'),
        copy(
          'Ajuste o estilo e a velocidade das transições nas configurações.',
          'Adjust transition style and speed in Settings.',
        ),
      ),
      (
        Icons.palette_outlined,
        copy('Ícones de categoria', 'Category icons'),
        copy(
          'Escolha ícones de linha, opções coloridas ou um emoji do dispositivo.',
          'Choose line icons, colored icons, or an emoji from your device.',
        ),
      ),
    ],
  ];
  return [
    for (final (icon, title, detail) in changes)
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(detail),
      ),
  ];
}

String getVersionString() {
  final info = packageInfoGlobal;
  return info == null ? 'Centavento' : 'v${info.version}+${info.buildNumber}';
}
