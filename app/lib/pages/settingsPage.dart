import 'package:budget/lume/play_access.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/lume/studio.dart';
import 'package:budget/lume/widget_channel.dart';
import 'package:budget/lume/android_widgets.dart' show WidgetSettingsPage;
import 'package:budget/lume/smart_sync/lifecycle.dart';
import 'package:budget/lume/smart_sync/smart_sync_page.dart';
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart' hide AppSettings;
import 'package:budget/pages/aboutPage.dart';
import 'package:budget/pages/addTransactionPage.dart';
import 'package:budget/pages/billSplitter.dart';
import 'package:budget/pages/editHomePage.dart';
import 'package:budget/pages/editObjectivesPage.dart';
import 'package:budget/pages/transactionsListPage.dart';
import 'package:budget/widgets/centaventoMenuRow.dart';
import 'package:budget/struct/languageMap.dart' show languageNamesJSON;
import 'package:budget/struct/navBarIconsData.dart';
import 'package:budget/widgets/animatedExpanded.dart';
import 'package:budget/widgets/destinationDirectory.dart';
import 'package:budget/pages/activityPage.dart';
import 'package:budget/pages/editAssociatedTitlesPage.dart';
import 'package:budget/pages/editBudgetPage.dart';
import 'package:budget/pages/editWalletsPage.dart';
import 'package:budget/pages/notificationsPage.dart';
import 'package:budget/widgets/navigationFramework.dart';
import 'package:budget/widgets/notificationsSettings.dart';
import 'package:budget/widgets/mobileNavigationSettings.dart';
import 'package:budget/widgets/openBottomSheet.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/radioItems.dart';
import 'package:budget/widgets/restartApp.dart';
import 'package:budget/widgets/selectAmount.dart';
import 'package:budget/widgets/settingsContainers.dart';
import 'package:budget/struct/initializeBiometrics.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:budget/widgets/textInput.dart' show centaventoSearchDecoration;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';
import 'package:provider/provider.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/motion_settings_page.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/framework/popupFramework.dart';
import 'package:app_settings/app_settings.dart';
import 'package:budget/widgets/outlinedButtonStacked.dart';

//To get SHA1 Key run
// ./gradlew signingReport
//in budget\Android
//Generate new OAuth and put JSON in budget\android\app folder

class MoreActionsPage extends StatefulWidget {
  const MoreActionsPage({super.key});

  @override
  State<MoreActionsPage> createState() => MoreActionsPageState();
}

class MoreActionsPageState extends State<MoreActionsPage> {
  final _scrollController = ScrollController();

  void refreshState() {
    if (mounted) setState(() {});
  }

  void scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DestinationDirectory(scrollController: _scrollController),
    );
  }
}

Future<String?> enterNameBottomSheet(BuildContext context,
    {bool updatePageWhenSet = true}) async {
  return await openBottomSheet(
    context,
    popupWithKeyboard: true,
    PopupFramework(
      title: "enter-name".tr(),
      child: SelectText(
        buttonLabel: "set-name".tr(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.person_outlined
            : Icons.person_rounded,
        setSelectedText: (_) {},
        nextWithInput: (text) {
          updateSettings("username", text.trim(),
              pagesNeedingRefresh: updatePageWhenSet ? [0] : [],
              updateGlobalState: false);
        },
        selectedText: appStateSettings["username"],
        placeholder: "nickname".tr(),
        autoFocus: true,
      ),
    ),
  );
}

class SettingsPageFramework extends StatefulWidget {
  const SettingsPageFramework({super.key, this.enableBackButton = true});

  final bool enableBackButton;

  @override
  State<SettingsPageFramework> createState() => SettingsPageFrameworkState();
}

class SettingsPageFrameworkState extends State<SettingsPageFramework> {
  void refreshState() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    return PageFramework(
      title: navigationCopy(context, 'Configurações', 'Settings'),
      backButton: widget.enableBackButton,
      dragDownToDismiss: false,
      expandedHeight: kToolbarHeight,
      appBarBackgroundColor: background,
      appBarBackgroundColorStart: background,
      forceBackgroundColors: true,
      capitalizeTitle: false,
      horizontalPaddingConstrained: true,
      listWidgets: const [_SettingsContent()],
    );
  }
}

class _SettingsContent extends StatefulWidget {
  const _SettingsContent();

  @override
  State<_SettingsContent> createState() => _SettingsContentState();
}

class _SettingsContentState extends State<_SettingsContent> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String copy(String pt, String en) => navigationCopy(context, pt, en);
    void open(Widget page) => pushRoute(context, page);
    final locale = appStateSettings['locale'].toString();
    final language = languageNamesJSON[locale] as String?;
    final groups = [
      _SettingsGroup(
        title: copy('Interface', 'Interface'),
        entries: [
          _SettingLink(
            icon: Icons.palette_outlined,
            title: copy('Aparência', 'Appearance'),
            description:
                copy('Temas, cores e ícones', 'Themes, colors and icons'),
            open: () => openLumeStudio(context, 2),
          ),
          _SettingLink(
            icon: Icons.dashboard_customize_outlined,
            title: copy('Editar início', 'Customize home'),
            description:
                copy('Cartões e gráficos do início', 'Home cards and charts'),
            open: () => open(const EditHomePage()),
          ),
          if (hasAndroidPanels)
            _SettingLink(
              icon: Icons.widgets_outlined,
              title: copy('Widgets do Android', 'Android widgets'),
              description: copy(
                  'Atalhos e informações na tela inicial',
                  'Shortcuts and information on your home screen'),
              open: () => open(const WidgetSettingsPage()),
            ),
          _SettingLink(
            icon: Icons.view_week_outlined,
            title: copy('Barra de navegação', 'Navigation bar'),
            description: getIsFullScreen(context)
                ? copy('Abas e gestos para telas compactas',
                    'Tabs and gestures for compact screens')
                : copy('Abas, rótulos, gestos e botão de criação',
                    'Tabs, labels, gestures and create button'),
            open: () => openMobileNavigationSettings(context),
          ),
          _SettingLink(
            icon: Icons.motion_photos_on_outlined,
            title: copy('Movimento e efeitos', 'Motion and effects'),
            description: copy('Transições, velocidade e destaques',
                'Transitions, speed and highlights'),
            open: () => open(const CentaventoMotionSettingsPage()),
          ),
          _SettingLink(
            icon: Icons.monitor_outlined,
            title: copy('Ajustes de exibição', 'Display options'),
            description:
                copy('Cabeçalho e legibilidade', 'Header and readability'),
            open: () => open(_SettingsDetail(
              title: copy('Ajustes de exibição', 'Display options'),
              options: [
                SettingsContainerSwitch(
                  title: copy('Cores adaptativas', 'Adaptive colors'),
                  description: 'material-you-description'.tr(),
                  icon: Icons.brush_outlined,
                  initialValue: appStateSettings['materialYou'],
                  onSwitched: (value) => updateSettings(
                    'materialYou',
                    value,
                    updateGlobalState: true,
                  ),
                ),
                const HeaderHeightSetting(),
                const OutlinedIconsSetting(),
                const CountingNumberAnimationSetting(),
                const FontPickerSetting(),
                const IncreaseTextContrastSetting(),
              ],
            )),
          ),
        ],
      ),
      _SettingsGroup(
        title: copy('Preferências', 'Preferences'),
        entries: [
          _SettingLink(
            icon: Icons.person_outline_rounded,
            title: copy('Perfil', 'Profile'),
            description:
                copy('Nome exibido no início', 'Name displayed on home'),
            open: () async {
              await enterNameBottomSheet(context);
            },
          ),
          _SettingLink(
            icon: Icons.language_outlined,
            title: copy('Idioma', 'Language'),
            description:
                language?.capitalizeFirst ?? languageDisplayFilter(locale),
            open: () => openLanguagePicker(context),
          ),
          _SettingLink(
            icon: Icons.numbers_rounded,
            title: copy('Moeda e formatos', 'Currency and formats'),
            description: copy(
                'Valores, horários e calendário', 'Amounts, time and calendar'),
            open: () => open(_SettingsDetail(
              title: copy('Moeda e formatos', 'Currency and formats'),
              options: [
                const PrimaryCurrencySetting(),
                const NumberFormattingSetting(),
                const PercentagePrecisionSetting(),
                const Time24HourFormatSetting(),
                const FirstDayOfWeekSetting(updateHomePage: true),
                const NumberPadFormatSetting(),
              ],
            )),
          ),
          _SettingLink(
            icon: Icons.tune_rounded,
            title: copy('Regras financeiras', 'Financial rules'),
            description: copy('Lançamentos, contas, orçamentos e metas',
                'Entries, accounts, budgets and goals'),
            open: () => open(_SettingsDetail(
              title: copy('Regras financeiras', 'Financial rules'),
              options: [
                SettingsHeader(title: copy('Lançamentos', 'Entries')),
                const TransactionsSettings(),
                SettingsHeader(title: 'accounts'.tr()),
                const WalletsSettings(),
                SettingsHeader(title: 'budgets'.tr()),
                const BudgetSettings(),
                SettingsHeader(title: 'goals'.tr()),
                const ObjectiveSettings(),
                SettingsHeader(
                    title: copy('Sugestões de título', 'Title suggestions')),
                const TitlesSettings(),
              ],
            )),
          ),
        ],
      ),
      _SettingsGroup(
        title: copy('Dados e segurança', 'Data and security'),
        entries: [
          _SettingLink(
            icon: Icons.cloud_outlined,
            title: copy('Backup e sincronização', 'Backup and synchronization'),
            description: copy('Cópias, restauração e exportação',
                'Backups, restore and export'),
            aliases: 'google drive servidor recuperar salvar',
            open: () => openLumeStudio(context, 3),
          ),
          _SettingLink(
            icon: Icons.file_upload_outlined,
            title: copy('Importar dados', 'Import data'),
            description: copy('CSV e pendências de um backup',
                'CSV and upcoming entries from a backup'),
            open: () => openLumeStudio(context, 1),
          ),
          if (authAvailable || appStateSettings['requireAuth'] == true)
            _SettingLink(
              icon: Icons.lock_outline_rounded,
              title: copy('Bloqueio do aplicativo', 'App lock'),
              open: () => open(_SettingsDetail(
                title: copy('Bloqueio do aplicativo', 'App lock'),
                options: const [BiometricsSettingToggle()],
              )),
            ),
          _SettingLink(
            icon: Icons.history_rounded,
            title: copy('Histórico de alterações', 'Activity history'),
            open: () => open(ActivityPage()),
          ),
        ],
      ),
      _SettingsGroup(
        title: copy('Utilitários', 'Utilities'),
        entries: [
          _SettingLink(
            icon: Icons.call_split_rounded,
            title: copy('Dividir despesas', 'Split expenses'),
            open: () => open(BillSplitter()),
          ),
          if (notificationsGlobalEnabled)
            _SettingLink(
              icon: Icons.notifications_outlined,
              title: 'notifications'.tr(),
              open: () => open(NotificationsPage()),
            ),
          if (supportsSmartSync &&
              Theme.of(context).platform == TargetPlatform.android)
            _SettingLink(
              icon: Icons.notifications_active_outlined,
              title: 'Centavento Smart Sync',
              description: copy('Revisar notificações dos bancos autorizados',
                  'Review notifications from authorized banks'),
              open: () => open(SmartSyncPage(controller: smartSync)),
            ),
        ],
      ),
      _SettingsGroup(
        title: 'Centavento',
        entries: [
          if (isPlayEdition)
            _SettingLink(
              icon: Icons.workspace_premium_outlined,
              title: 'Planos do Centavento',
              description: isPlanPreview
                  ? 'Testar Grátis e Plus sem cobrança'
                  : 'Grátis e Plus · Restaurar compras',
              aliases: 'assinatura mensal anual vitalício',
              open: () => open(const PremiumPage()),
            ),
          _SettingLink(
            icon: Icons.info_outline_rounded,
            title: copy('Sobre o Centavento', 'About Centavento'),
            open: () => open(const AboutPage()),
          ),
        ],
      ),
      _SettingsGroup(
        title: copy('Neste dispositivo', 'On this device'),
        entries: [
          _SettingLink(
            icon: Icons.delete_outline_rounded,
            title: copy('Apagar dados do dispositivo', 'Erase device data'),
            description: copy('Exclui a base local após a confirmação',
                'Erase the local database after confirmation'),
            destructive: true,
            open: () => deleteAllDataFlow(context),
          ),
        ],
      ),
    ];

    final terms = menuSearchText(_search.text.trim()).split(RegExp(r'\s+'));
    final visible = <_SettingsGroup>[];
    for (final group in groups) {
      final entries = group.entries.where((entry) {
        final label = menuSearchText([
          group.title, entry.title, entry.description ?? '', entry.aliases
        ].join(' '));
        return terms.every(label.contains);
      }).toList();
      if (entries.isNotEmpty) {
        visible.add(_SettingsGroup(title: group.title, entries: entries));
      }
    }
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 16.0;
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final width = constraints.maxWidth >= 680 * scale
              ? (constraints.maxWidth - gap) / 2
              : constraints.maxWidth;
          return FocusTraversalGroup(
            child: Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(
                  width: constraints.maxWidth,
                  child: TextField(
                    controller: _search,
                    autocorrect: false,
                    textInputAction: TextInputAction.search,
                    decoration: centaventoSearchDecoration(
                      constraints.maxWidth < 255 * scale
                          ? copy('Buscar', 'Search')
                          : copy('Buscar nas configurações', 'Search settings'),
                      onClear: _search.text.isEmpty
                          ? null
                          : () => setState(_search.clear),
                      clearLabel: copy('Limpar busca', 'Clear search'),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (visible.isEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(copy('Nenhuma configuração encontrada',
                        'No matching settings')),
                  ),
                for (final group in visible)
                  SizedBox(width: width, child: group),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SettingsDetail extends StatelessWidget {
  const _SettingsDetail({required this.title, required this.options});

  final String title;
  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).scaffoldBackgroundColor;
    return PageFramework(
      title: title,
      capitalizeTitle: false,
      expandedHeight: kToolbarHeight,
      appBarBackgroundColor: background,
      appBarBackgroundColorStart: background,
      forceBackgroundColors: true,
      horizontalPaddingConstrained: true,
      listWidgets: options,
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.entries});

  final String title;
  final List<_SettingLink> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: theme.cardTheme.shape,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 9),
            child: Semantics(
              header: true,
              child: Text(title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  )),
            ),
          ),
          for (final (index, entry) in entries.indexed) ...[
            if (index > 0)
              Divider(height: 1, indent: 66, endIndent: 16,
                  color: scheme.outlineVariant.withOpacity(.55)),
            entry,
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _SettingLink extends StatelessWidget {
  const _SettingLink({
    required this.icon,
    required this.title,
    required this.open,
    this.description,
    this.aliases = '',
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String aliases;
  final bool destructive;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = destructive ? scheme.error : scheme.primary;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () {
          FocusScope.of(context).unfocus();
          open();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withOpacity(.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall?.copyWith(
                      color: destructive ? accent : scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    )),
                    if (description != null &&
                        appStateSettings['showExtraInfoText'] != false)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(description!,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ),
                  ],
                )),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BiometricsSettingToggle extends StatefulWidget {
  const BiometricsSettingToggle({super.key});

  @override
  State<BiometricsSettingToggle> createState() =>
      _BiometricsSettingToggleState();
}

class _BiometricsSettingToggleState extends State<BiometricsSettingToggle> {
  bool isLocked = appStateSettings["requireAuth"];
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        authAvailable || isLocked
            ? SettingsContainerSwitch(
                title: "biometric-lock".tr(),
                description: "biometric-lock-description".tr(),
                onSwitched: (value) async {
                  AuthResult authResult =
                      await checkBiometrics(checkAlways: true);
                  if (authResult == AuthResult.error) {
                    openPopup(
                      context,
                      icon: appStateSettings["outlinedIcons"]
                          ? Icons.warning_outlined
                          : Icons.warning_rounded,
                      title: getPlatform() == PlatformOS.isIOS
                          ? "biometrics-disabled".tr()
                          : "biometrics-error".tr(),
                      description: getPlatform() == PlatformOS.isIOS
                          ? "biometrics-disabled-description".tr()
                          : "biometrics-error-description".tr(),
                      onCancelLabel:
                          getPlatform() == PlatformOS.isIOS ? "ok".tr() : null,
                      onCancel: () {
                        popRoute(context);
                      },
                      onSubmitLabel: getPlatform() == PlatformOS.isIOS
                          ? "open-settings".tr()
                          : "ok".tr(),
                      onSubmit: () {
                        updateSettings("requireAuth", false,
                            updateGlobalState: false);
                        setState(() {
                          isLocked = false;
                        });
                        popRoute(context);
                        // On iOS the notification app settings page also has
                        // the permission for biometrics
                        if (getPlatform() == PlatformOS.isIOS) {
                          AppSettings.openAppSettings(
                              type: AppSettingsType.notification);
                        }
                      },
                    );
                  } else if (authResult == AuthResult.authenticated) {
                    if (value) await clearWidgetData();
                    await updateSettings("requireAuth", value,
                        updateGlobalState: false);
                    panelsChanged.value++;
                    if (!mounted) return true;
                    setState(() {
                      isLocked = value;
                    });
                  }
                  return authResult == AuthResult.authenticated;
                },
                initialValue: isLocked,
                icon: isLocked
                    ? appStateSettings["outlinedIcons"]
                        ? Icons.lock_outlined
                        : Icons.lock_rounded
                    : appStateSettings["outlinedIcons"]
                        ? Icons.lock_open_outlined
                        : Icons.lock_open_rounded,
              )
            : SizedBox.shrink(),
      ],
    );
  }
}

class HeaderHeightSetting extends StatelessWidget {
  const HeaderHeightSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedExpanded(
      // Indicates if it is enabled by default per device height
      expand: MediaQuery.sizeOf(context).height > MIN_HEIGHT_FOR_HEADER &&
          getPlatform() != PlatformOS.isIOS,
      child: SettingsContainerDropdown(
        title: "header-height".tr(),
        icon: appStateSettings["outlinedIcons"]
            ? Icons.subtitles_outlined
            : Icons.subtitles_rounded,
        initial: appStateSettings["forceSmallHeader"].toString(),
        items: ["true", "false"],
        onChanged: (value) async {
          bool boolValue = false;
          if (value == "true") {
            boolValue = true;
          } else if (value == "false") {
            boolValue = false;
          }
          await updateSettings(
            "forceSmallHeader",
            boolValue,
            updateGlobalState: false,
            setStateAllPageFrameworks: true,
            pagesNeedingRefresh: [0],
          );
        },
        getLabel: (item) {
          if (item == "true") return "short".tr();
          if (item == "false") return "tall".tr();
        },
      ),
    );
  }
}

// Changing this setting needs to update the UI, that's not something that happens when setting global state
class OutlinedIconsSetting extends StatelessWidget {
  const OutlinedIconsSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      items: ["rounded", "outlined"],
      onChanged: (value) async {
        if (value == "rounded") {
          await updateSettings("outlinedIcons", false,
              updateGlobalState: false);
        } else {
          await updateSettings(
            "outlinedIcons",
            true,
            updateGlobalState: false,
          );
        }
        navBarIconsData = getNavBarIconsData();
        RestartApp.restartApp(context);
      },
      getLabel: (value) {
        return value.tr();
      },
      initial:
          appStateSettings["outlinedIcons"] == true ? "outlined" : "rounded",
      title: "icon-style".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.star_outline
          : Icons.star_rounded,
    );
  }
}

class CountingNumberAnimationSetting extends StatelessWidget {
  const CountingNumberAnimationSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      title: "number-animation".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.pin_outlined
          : Icons.pin_rounded,
      initial: appStateSettings["numberCountUpAnimation"] == true
          ? "count-up"
          : "disabled",
      items: ["count-up", "disabled"],
      onChanged: (value) async {
        await updateSettings(
          "numberCountUpAnimation",
          value == "count-up" ? true : false,
          updateGlobalState: false,
        );
      },
      getLabel: (item) {
        return item.tr();
      },
    );
  }
}

class IncreaseTextContrastSetting extends StatelessWidget {
  const IncreaseTextContrastSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerSwitch(
      title: "increase-text-contrast".tr(),
      description: "increase-text-contrast-description".tr(),
      onSwitched: (value) async {
        await updateSettings("increaseTextContrast", value,
            updateGlobalState: true);
      },
      initialValue: appStateSettings["increaseTextContrast"],
      icon: appStateSettings["outlinedIcons"]
          ? Icons.exposure_outlined
          : Icons.exposure_rounded,
      descriptionColor: appStateSettings["increaseTextContrast"]
          ? getColor(context, "black").withOpacity(0.84)
          : Theme.of(context).colorScheme.secondary.withOpacity(0.45),
    );
  }
}

class FontPickerSetting extends StatelessWidget {
  const FontPickerSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainer(
      title: "font".tr().capitalizeFirst,
      icon: appStateSettings["outlinedIcons"]
          ? Icons.font_download_outlined
          : Icons.font_download_rounded,
      afterWidget: Tappable(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: 10,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 16, vertical: 10),
          child: Builder(builder: (context) {
            String displayFontName =
                fontNameDisplayFilter(appStateSettings["font"].toString());
            return TextFont(
              text: displayFontName,
              fontSize: 14,
            );
          }),
        ),
      ),
      onTap: () {
        openFontPicker(context);
      },
    );
  }
}

void openFontPicker(BuildContext context) {
  if(!playAccess.plan.fullStyle){
    showPlans(context,'Escolha a fonte e o estilo dos títulos com Plus.');
    return;
  }
  openBottomSheet(
    context,
    PopupFramework(
      title: "font".tr(),
      child: RadioItems(
        itemsAreFonts: true,
        items: [
          // These values match that of pubspec font family
          "Inter",
          "DMSans",
          // SF Pro removed - users on iOS can just select Platform font
          // Inter is the font family fallback
          "RobotoCondensed",
          "Inconsolata",
          "(Platform)",
        ],
        initial: appStateSettings["font"].toString(),
        displayFilter: fontNameDisplayFilter,
        onChanged: (value) async {
          updateSettings("font", value, updateGlobalState: true);
          await Future.delayed(Duration(milliseconds: 50));
          popRoute(context);
        },
      ),
    ),
  );
}

String fontNameDisplayFilter(String value) {
  if (value == "(Platform)") {
    return "platform".tr().capitalizeFirst;
  } else if (value == "DMSans") {
    return "DM Sans";
  } else if (value == "RobotoCondensed") {
    return "Roboto Condensed";
  } else if (value == "Inconsolata") {
    return "Inconsolata Monospace";
  }
  return value.toString();
}

class NumberFormattingSetting extends StatelessWidget {
  const NumberFormattingSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainer(
      title: "number-format".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.one_x_mobiledata_outlined
          : Icons.one_x_mobiledata_rounded,
      afterWidget: IgnorePointer(
        child: Tappable(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: 10,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 16, vertical: 10),
            child: TextFont(
              text: convertToMoney(
                Provider.of<AllWallets>(context, listen: true),
                1234.56,
              ),
              fontSize: 14,
            ),
          ),
        ),
      ),
      onTap: () async {
        String originalSetting =
            appStateSettings["customNumberFormat"].toString() +
                appStateSettings["numberFormatDelimiter"].toString() +
                appStateSettings["numberFormatDecimal"].toString() +
                appStateSettings["numberFormatCurrencyFirst"].toString();
        await openBottomSheet(
          context,
          fullSnap: true,
          SetNumberFormatPopup(),
        );
        String newSetting = appStateSettings["customNumberFormat"].toString() +
            appStateSettings["numberFormatDelimiter"].toString() +
            appStateSettings["numberFormatDecimal"].toString() +
            appStateSettings["numberFormatCurrencyFirst"].toString();
        await updateSettings(
          "customNumberFormat",
          appStateSettings["customNumberFormat"],
          updateGlobalState: true,
          forceGlobalStateUpdate: originalSetting != newSetting,
        );
      },
    );
  }
}

class Time24HourFormatSetting extends StatelessWidget {
  const Time24HourFormatSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      title: "clock-format".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.history_toggle_off_outlined
          : Icons.history_toggle_off_rounded,
      initial: appStateSettings["use24HourFormat"].toString(),
      items: ["system", "12-hour", "24-hour"],
      onChanged: (value) async {
        await updateSettings("use24HourFormat", value, updateGlobalState: true);
      },
      getLabel: (item) {
        return item.tr();
      },
    );
  }
}

class SetNumberFormatPopup extends StatefulWidget {
  const SetNumberFormatPopup({super.key});

  @override
  State<SetNumberFormatPopup> createState() => _SetNumberFormatPopupState();
}

class _SetNumberFormatPopupState extends State<SetNumberFormatPopup> {
  bool customNumberFormat = appStateSettings["customNumberFormat"] == true;

  @override
  Widget build(BuildContext context) {
    AllWallets allWallets = Provider.of<AllWallets>(context);
    return PopupFramework(
      title: "number-format".tr(),
      child: Column(
        children: [
          SettingsContainerSwitch(
            title: "short-number-format".tr(),
            onSwitched: (value) {
              updateSettings(
                "shortNumberFormat",
                value ? "compact" : null,
                updateGlobalState: true,
              );
            },
            initialValue: appStateSettings["shortNumberFormat"] == "compact",
            enableBorderRadius: true,
            icon: appStateSettings["outlinedIcons"]
                ? Icons.one_k_outlined
                : Icons.one_k_rounded,
          ),
          const SizedBox(height: 12),
          for (final custom in [false, true])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: CentaventoMenuRow(
                frame: true,
                label: (custom ? 'custom' : 'default').tr(),
                selected: custom == customNumberFormat,
                icon: custom == customNumberFormat
                    ? Icons.check_circle_outline_rounded
                    : Icons.circle_outlined,
                details: convertToMoney(allWallets, -1234.56,
                    forceCustomNumberFormat: custom,
                    forceNonCustomNumberFormat: !custom,
                    forceDefaultNumberFormatter: true),
                onTap: () {
                  if (custom == customNumberFormat) return;
                  updateSettings('customNumberFormat', custom,
                      updateGlobalState: false);
                  setState(() => customNumberFormat = custom);
                },
              ),
            ),
          if (customNumberFormat)
            CustomNumberFormatPopup(onChangeAnyOption: () => setState(() {})),
          SizedBox(height: 5),
          Tappable(
            borderRadius: 10,
            color: Colors.transparent,
            onTap: () {
              popRoute(context);
              pushRoute(context, EditWalletsPage());
            },
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                  start: 8, end: 8, top: 5, bottom: 5),
              child: TextFont(
                text: "decimal-precision-edit-account-info".tr(),
                fontSize: 14,
                maxLines: 10,
                textColor: getColor(context, "textLight"),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CustomNumberFormatPopup extends StatefulWidget {
  const CustomNumberFormatPopup({super.key, this.onChangeAnyOption});
  final VoidCallback? onChangeAnyOption;

  @override
  State<CustomNumberFormatPopup> createState() =>
      _CustomNumberFormatPopupState();
}

class _CustomNumberFormatPopupState extends State<CustomNumberFormatPopup> {
  String customDelimiter = appStateSettings["numberFormatDelimiter"];
  String customDecimal = appStateSettings["numberFormatDecimal"];
  bool numberFormatCurrencyFirst =
      appStateSettings["numberFormatCurrencyFirst"];
  @override
  Widget build(BuildContext context) {
    final pt = Localizations.localeOf(context).languageCode == 'pt';
    String symbolName(String value) => switch (value) {
          '' => 'none'.tr(),
          '.' => pt ? 'Ponto (.)' : 'Point (.)',
          ',' => pt ? 'Vírgula (,)' : 'Comma (,)',
          _ => value.trim().isEmpty ? (pt ? 'Espaço' : 'Space') : value,
        };

    Future<void> changeSeparator(bool decimal) async {
      final current = decimal ? customDecimal : customDelimiter;
      final other = decimal ? customDelimiter : customDecimal;
      final key = GlobalKey<FormState>();
      String value = current;
      final result = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          actionsAlignment: MainAxisAlignment.center,
          actionsOverflowAlignment: OverflowBarAlignment.center,
          scrollable: true,
          title: Text((decimal ? 'set-decimal' : 'set-delimiter').tr()),
          content: Form(
            key: key,
            child: TextFormField(
              initialValue: current,
              autofocus: true,
              maxLength: 5,
              onChanged: (text) => value = text,
              decoration: InputDecoration(
                labelText:
                    (decimal ? 'decimal-symbol' : 'delimiter-symbol').tr(),
              ),
              validator: (input) {
                if ((decimal && value.trim().isEmpty) ||
                    RegExp(r'[0-9+−-]').hasMatch(value)) {
                  return pt
                      ? 'Use um separador válido.'
                      : 'Enter a valid separator.';
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text('cancel'.tr(), textAlign: TextAlign.center)),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(dialog, value);
              },
              child: Text('apply'.tr(), textAlign: TextAlign.center),
            ),
          ],
        ),
      );
      if (!mounted || result == null || result == current) return;
      // Swap comma and point together when changing regional conventions.
      if (result == other && !decimal && current.trim().isEmpty) {
        customDecimal = result == ',' ? '.' : ',';
      } else if (result == other) {
        if (decimal) {
          customDelimiter = current;
        } else {
          customDecimal = current;
        }
      }
      if (decimal) {
        customDecimal = result;
      } else {
        customDelimiter = result;
      }
      updateSettings('numberFormatDelimiter', customDelimiter,
          updateGlobalState: false);
      updateSettings('numberFormatDecimal', customDecimal,
          updateGlobalState: false);
      setState(() {});
      widget.onChangeAnyOption?.call();
    }

    return Column(children: [
      CentaventoMenuRow(
        label: 'delimiter-symbol'.tr(),
        icon: Icons.space_bar_rounded,
        details: symbolName(customDelimiter),
        onTap: () => changeSeparator(false),
      ),
      CentaventoMenuRow(
        label: 'decimal-symbol'.tr(),
        icon: Icons.calculate_outlined,
        details: symbolName(customDecimal),
        onTap: () => changeSeparator(true),
      ),
      CentaventoMenuRow(
        label: 'symbol'.tr(),
        icon: Icons.payments_outlined,
        details: (numberFormatCurrencyFirst ? 'before' : 'after').tr(),
        onTap: () {
          setState(
              () => numberFormatCurrencyFirst = !numberFormatCurrencyFirst);
          updateSettings('numberFormatCurrencyFirst', numberFormatCurrencyFirst,
              updateGlobalState: false);
          widget.onChangeAnyOption?.call();
        },
      ),
    ]);
  }
}

class NumberPadFormatSetting extends StatelessWidget {
  const NumberPadFormatSetting({super.key});

  @override
  Widget build(BuildContext context) {
    return SettingsContainer(
      title: "number-pad-format".tr(),
      onTap: () {
        openBottomSheet(
          context,
          NumberPadFormatSettingPopup(),
        );
      },
      icon: appStateSettings["outlinedIcons"]
          ? Icons.dialpad_sharp
          : Icons.dialpad_rounded,
    );
  }
}

class NumberPadFormatSettingPopup extends StatefulWidget {
  const NumberPadFormatSettingPopup({super.key});

  @override
  State<NumberPadFormatSettingPopup> createState() =>
      _NumberPadFormatSettingPopupState();
}

class _NumberPadFormatSettingPopupState
    extends State<NumberPadFormatSettingPopup> {
  @override
  Widget build(BuildContext context) {
    return PopupFramework(
      title: "number-pad-format".tr(),
      child: Column(
        children: [
          ExtraZerosButtonSetting(
            enableBorderRadius: true,
            onChange: () {
              setState(() {});
            },
          ),
          NumberPadHapticFeedbackSetting(
            enableBorderRadius: true,
          ),
          HorizontalBreak(),
          SizedBox(height: 10),
          NumberPadFormatPicker(),
        ],
      ),
    );
  }
}

class NumberPadFormatPicker extends StatefulWidget {
  const NumberPadFormatPicker({super.key});

  @override
  State<NumberPadFormatPicker> createState() => _NumberPadFormatPickerState();
}

class _NumberPadFormatPickerState extends State<NumberPadFormatPicker> {
  NumberPadFormat selectedNumberPadFormat = getNumberPadFormat();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: AnimatedOpacity(
                duration: Duration(milliseconds: 500),
                opacity: selectedNumberPadFormat == NumberPadFormat.format123
                    ? 1
                    : 0.5,
                child: OutlinedButtonStacked(
                  filled: selectedNumberPadFormat == NumberPadFormat.format123,
                  alignStart: true,
                  alignBeside: true,
                  text: null,
                  afterWidget: IgnorePointer(
                    child: NumberPadAmount(
                      extraWidgetAboveNumbers: null,
                      addToAmount: (_) {},
                      enableDecimal: true,
                      removeToAmount: () {},
                      removeAll: () {},
                      canChange: () => true,
                      enableCalculator: true,
                      padding: EdgeInsetsDirectional.zero,
                      setState: () {},
                      format: NumberPadFormat.format123,
                    ),
                  ),
                  padding: EdgeInsetsDirectional.only(
                      start: 20, end: 15, top: 10, bottom: 15),
                  iconData: null,
                  onTap: () {
                    setState(() {
                      selectedNumberPadFormat = NumberPadFormat.format123;
                    });
                    updateSettings(
                        "numberPadFormat", NumberPadFormat.format123.index,
                        updateGlobalState: false);
                  },
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: AnimatedOpacity(
                duration: Duration(milliseconds: 500),
                opacity: selectedNumberPadFormat == NumberPadFormat.format789
                    ? 1
                    : 0.5,
                child: OutlinedButtonStacked(
                  filled: selectedNumberPadFormat == NumberPadFormat.format789,
                  alignStart: true,
                  alignBeside: true,
                  text: null,
                  afterWidget: IgnorePointer(
                    child: NumberPadAmount(
                      extraWidgetAboveNumbers: null,
                      addToAmount: (_) {},
                      enableDecimal: true,
                      removeToAmount: () {},
                      removeAll: () {},
                      canChange: () => true,
                      enableCalculator: true,
                      padding: EdgeInsetsDirectional.zero,
                      setState: () {},
                      format: NumberPadFormat.format789,
                    ),
                  ),
                  padding: EdgeInsetsDirectional.only(
                      start: 20, end: 15, top: 10, bottom: 15),
                  iconData: null,
                  onTap: () {
                    setState(() {
                      selectedNumberPadFormat = NumberPadFormat.format789;
                    });
                    updateSettings(
                        "numberPadFormat", NumberPadFormat.format789.index,
                        updateGlobalState: false);
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class ExtraZerosButtonSetting extends StatelessWidget {
  const ExtraZerosButtonSetting(
      {this.onChange, this.enableBorderRadius = false, super.key});
  final bool enableBorderRadius;
  final VoidCallback? onChange;
  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      enableBorderRadius: enableBorderRadius,
      title: "extra-zeros-button".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Symbols.counter_0_sharp
          : Symbols.counter_0_rounded,
      initial: appStateSettings["extraZerosButton"].toString(),
      items: ["", "00", "000"],
      onChanged: (value) async {
        await updateSettings(
          "extraZerosButton",
          value == "" ? null : value,
          updateGlobalState: false,
        );
        if (onChange != null) onChange!();
      },
      getLabel: (item) {
        if (item == "") return "none".tr().capitalizeFirst;
        return item;
      },
    );
  }
}

class NumberPadHapticFeedbackSetting extends StatelessWidget {
  const NumberPadHapticFeedbackSetting(
      {this.enableBorderRadius = false, super.key});
  final bool enableBorderRadius;
  @override
  Widget build(BuildContext context) {
    return SettingsContainerSwitch(
      enableBorderRadius: enableBorderRadius,
      title: "haptic-feedback".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.vibration_outlined
          : Symbols.vibration_rounded,
      initialValue: appStateSettings["numberPadHapticFeedback"] == true,
      onSwitched: (value) async {
        if (value == true) HapticFeedback.heavyImpact();
        await updateSettings(
          "numberPadHapticFeedback",
          value,
          updateGlobalState: false,
        );
      },
    );
  }
}

class PercentagePrecisionSetting extends StatelessWidget {
  const PercentagePrecisionSetting({super.key});
  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      title: "percentage-precision".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.percent_outlined
          : Icons.percent_rounded,
      initial: appStateSettings["percentagePrecision"] == 2
          ? "2-decimals"
          : appStateSettings["percentagePrecision"] == 1
              ? "1-decimal"
              : "0-decimals",
      items: ["0-decimals", "1-decimal", "2-decimals"],
      onChanged: (value) async {
        updateSettings(
          "percentagePrecision",
          value == "2-decimals"
              ? 2
              : value == "1-decimal"
                  ? 1
                  : 0,
          updateGlobalState: true,
        );
      },
      getLabel: (item) {
        return item.tr();
      },
    );
  }
}

void savingHapticFeedback() {
  if (appStateSettings["savingHapticFeedback"] == true) {
    HapticFeedback.lightImpact();
  }
}

class FirstDayOfWeekSetting extends StatelessWidget {
  const FirstDayOfWeekSetting({required this.updateHomePage, super.key});
  final bool updateHomePage;
  @override
  Widget build(BuildContext context) {
    return SettingsContainerDropdown(
      title: "first-weekday".tr(),
      icon: appStateSettings["outlinedIcons"]
          ? Icons.calendar_month_outlined
          : Icons.calendar_month_rounded,
      initial: appStateSettings["firstDayOfWeek"].toString(),
      items: ["-1", "0", "1"],
      onChanged: (value) async {
        int intValue = int.tryParse(value) ?? -1;
        await updateSettings(
          "firstDayOfWeek",
          intValue,
          updateGlobalState: false,
          pagesNeedingRefresh: updateHomePage ? [0] : [],
        );
      },
      getLabel: (item) {
        List<String> weekDayNames = getWeekdayNames();
        if (item == "-1") return "default".tr();
        if (item == "0") return weekDayNames[0];
        if (item == "1") return weekDayNames[1];
      },
    );
  }
}

List<String> getWeekdayNames() {
  List<String> localizedWeekdayNames = [];
  final String? locale = navigatorKey.currentContext?.locale.toString();

  // Use a fixed date that is not affected by daylight saving time.
  // December 31st, 2023, is a Sunday
  final DateTime baseDate = DateTime.utc(2023, 12, 31, 12, 0, 0);

  for (int i = 0; i < 7; i++) {
    final DateTime date = baseDate.add(Duration(days: i));
    final String weekdayName = DateFormat.EEEE(locale).format(date);
    localizedWeekdayNames.add(weekdayName);
  }

  return localizedWeekdayNames;
}
