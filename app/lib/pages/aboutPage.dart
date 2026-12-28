import 'package:budget/pages/centaventoGuide.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/colors.dart';
import 'package:budget/functions.dart';
import 'package:budget/lume/finance_data.dart';
import 'package:budget/lume/widget_channel.dart';
import 'package:budget/lume/smart_sync/lifecycle.dart';
import 'package:budget/lume/smart_sync/models.dart';
import 'package:budget/pages/detailedChangelogPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:budget/widgets/framework/pageFramework.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/showChangelog.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const privacy = String.fromEnvironment('PLAY_PRIVACY_URL');
    return PageFramework(
      title: 'Sobre o Centavento',
      horizontalPaddingConstrained: true,
      listWidgets: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Row(
                    children: [
                      const CentaventoLogo(size: 64),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Centavento',
                                style: theme.textTheme.headlineSmall),
                            const SizedBox(height: 3),
                            Text(centaventoDeveloper,
                                style: theme.textTheme.labelLarge
                                    ?.copyWith(color: colors.primary)),
                            const SizedBox(height: 5),
                            Text(
                              getVersionString(),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                margin: EdgeInsets.zero,
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.menu_book_outlined),
                    title: const Text('Manual do aplicativo'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => pushRoute(context, const CentaventoGuide()),
                  ),
                  ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: const Text('Novidades da versão'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showChangelogForce(context),
                  ),
                  const ListTile(
                    leading: Icon(Icons.support_agent_rounded),
                    title: Text('Suporte da Figueiredo Motion'),
                    subtitle: SelectableText('figueiredomotion@gmail.com'),
                  ),
                  if (isPlayEdition && privacy.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Política de privacidade'),
                      trailing: const Icon(Icons.open_in_new_rounded, size: 17),
                      onTap: () => openUrl(privacy),
                    ),
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('Licenças e créditos'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => openLicensesPage(context),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DistributionTerms extends StatelessWidget {
  const _DistributionTerms();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Licença e alterações')),
      body: SafeArea(
        child: FutureBuilder<String>(
          future: rootBundle.loadString('assets/legal/Centavento.txt'),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                  child:
                      Text('Abra Licenças e créditos para consultar a GPLv3.'));
            }
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            return Scrollbar(
                child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              child: SelectableText(snapshot.requireData.replaceAllMapped(
                  RegExp(r'([^\n])\n(?=[a-zà-ü])'),
                  (part) => part.group(1)! + ' ')),
            ));
          },
        ),
      ),
    );
  }
}

void showChangelogForce(BuildContext context) {
  showChangelog(
    context,
    forceShow: true,
    majorChangesOnly: true,
    extraWidget: Padding(
      padding: const EdgeInsetsDirectional.only(
        bottom: 10,
      ),
      child: Button(
        label: "view-detailed-changelog".tr(),
        onTap: () {
          popRoute(context);
          pushRoute(context, DetailedChangelogPage());
        },
      ),
    ),
  );
}

void openLicensesPage(BuildContext context) =>
    pushRoute(context, const CreditsPage());

class CreditsPage extends StatelessWidget {
  const CreditsPage({super.key});
  @override
  Widget build(BuildContext context) {
    const source = String.fromEnvironment('PLAY_SOURCE_URL');
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    return Scaffold(
        appBar: AppBar(title: const Text('Licenças e créditos')),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 30),
                        children: [
                          Card(
                              color: c.primaryContainer,
                              child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const CentaventoLogo(size: 44),
                                        const SizedBox(height: 12),
                                        Text('Centavento',
                                            style: theme.textTheme.headlineSmall
                                                ?.copyWith(
                                                    color:
                                                        c.onPrimaryContainer)),
                                        Text(
                                            'Figueiredo Motion · ' +
                                                getVersionString(),
                                            style: TextStyle(
                                                color: c.onPrimaryContainer)),
                                        const SizedBox(height: 12),
                                        Text(
                                            'A GNU GPLv3 permite usar, estudar, modificar e redistribuir o programa nos termos da licença. O Plus mantém essas liberdades.',
                                            style: TextStyle(
                                                color: c.onPrimaryContainer))
                                      ]))),
                          Card(
                              child: Column(children: [
                            ListTile(
                                leading: const Icon(Icons.description_outlined),
                                title: const Text('Licença GNU GPLv3'),
                                subtitle: const Text(
                                    'Termos, garantias e alterações'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => pushRoute(
                                    context, const _DistributionTerms())),
                            const Divider(height: 1, indent: 58),
                            ListTile(
                                leading: const Icon(Icons.layers_outlined),
                                title: const Text('Bibliotecas e fontes'),
                                subtitle: const Text(
                                    'Avisos e licenças de terceiros'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => showLicensePage(
                                    context: context,
                                    applicationName: 'Centavento',
                                    applicationVersion: getVersionString(),
                                    applicationLegalese: 'GNU GPLv3\n' +
                                        'exchange-rate-notice-description'
                                            .tr())),
                            const Divider(height: 1, indent: 58),
                            ListTile(
                                leading: const Icon(Icons.code_rounded),
                                title: const Text('Código-fonte'),
                                subtitle: Text(source.isEmpty
                                    ? 'O ZIP com as fontes acompanha esta distribuição.'
                                    : Uri.tryParse(source)?.host == 'github.com'
                                        ? 'Versão correspondente no GitHub'
                                        : 'Baixar a versão correspondente'),
                                trailing: source.isEmpty
                                    ? null
                                    : const Icon(Icons.open_in_new_rounded,
                                        size: 19),
                                onTap: source.isEmpty
                                    ? null
                                    : () => openUrl(source)),
                          ])),
                          Padding(
                              padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Créditos',
                                        style: theme.textTheme.titleMedium),
                                    const SizedBox(height: 6),
                                    const Text(
                                        'Design, adaptações e desenvolvimento da edição Centavento pela Figueiredo Motion.'),
                                    const SizedBox(height: 10),
                                    Text(
                                        'Baseado no Cashew, de James Kokoska e colaboradores. Projeto independente, sem afiliação oficial.',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                                color: c.onSurfaceVariant))
                                  ])),
                        ])))));
  }
}

void deleteAllDataFlow(BuildContext context) {
  final portuguese = context.locale.languageCode == 'pt';
  openPopup(
    context,
    title: "erase-everything".tr(),
    description: portuguese
        ? 'Os backups e os dados do Servidor serão mantidos.'
        : 'Backups and data on the server will be kept.',
    icon: appStateSettings["outlinedIcons"]
        ? Icons.warning_outlined
        : Icons.warning_rounded,
    onSubmit: () async {
      popRoute(context);
      openPopup(
        context,
        title: "erase-everything-warning".tr(),
        description: portuguese
            ? 'Os lançamentos, anexos e preferências deste aparelho serão apagados e ele será desconectado do Servidor.'
            : 'This device’s entries, attachments and preferences will be erased and it will disconnect from the server.',
        icon: appStateSettings["outlinedIcons"]
            ? Icons.warning_amber_outlined
            : Icons.warning_amber_rounded,
        onSubmit: () async {
          popRoute(context);
          clearDatabase(context);
        },
        onSubmitLabel: "erase".tr(),
        onCancelLabel: "cancel".tr(),
        onCancel: () {
          popRoute(context);
        },
      );
    },
    onSubmitLabel: "erase".tr(),
    onCancelLabel: "cancel".tr(),
    onCancel: () {
      popRoute(context);
    },
  );
}

class AboutDeepLinking extends StatelessWidget {
  const AboutDeepLinking({super.key});

  @override
  Widget build(BuildContext context) {
    return AboutInfoBox(
      title: "deep-linking".tr(),
      showLink: false,
      list: [
        "deep-linking-description".tr(),
      ],
    );
  }
}

Future<void> clearDatabase(BuildContext context) async {
  final cleared = await openLoadingPopupTryCatch(() async {
    final data = FinanceDataService.instance;
    if (data != null) {
      await data.eraseLocalData(
        stopDeviceAutomation: supportsSmartSync
            ? () async {
                await smartSync.save(const SmartOptions());
                if (smartSync.error case final error?) throw StateError(error);
                await smartSync.clearHistory();
                if (smartSync.error case final error?) throw StateError(error);
              }
            : null,
      );
    } else {
      await clearWidgetData(reset: true);
      await database.deleteEverything();
      if (!await sharedPreferences.clear()) {
        throw StateError('Não foi possível apagar as preferências locais.');
      }
    }
    await database.close();
    return true;
  }, context: context);
  if (cleared == true && context.mounted) restartAppPopup(context);
}

class AboutInfoBox extends StatelessWidget {
  const AboutInfoBox({
    Key? key,
    required this.title,
    this.link,
    this.list,
    this.color,
    this.listTextColor,
    this.padding,
    this.showLink = true,
  }) : super(key: key);

  final String title;
  final String? link;
  final List<String>? list;
  final Color? color;
  final Color? listTextColor;
  final EdgeInsetsGeometry? padding;
  final bool showLink;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ??
          EdgeInsetsDirectional.symmetric(horizontal: 15, vertical: 5),
      child: Tappable(
        onTap: () async {
          if (link != null) openUrl(link ?? "");
        },
        onLongPress: () {
          if (link != null) copyToClipboard(link ?? "");
        },
        color: color ??
            (appStateSettings["materialYou"]
                ? dynamicPastel(
                    context, Theme.of(context).colorScheme.secondaryContainer,
                    amountLight: 0.2, amountDark: 0.6)
                : getColor(context, "lightDarkAccent")),
        borderRadius: getPlatform() == PlatformOS.isIOS ? 10 : 15,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 13, vertical: 15),
          child: Column(
            children: [
              TextFont(
                text: title,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                textAlign: TextAlign.center,
                maxLines: 5,
              ),
              SizedBox(height: 6),
              if (link != null && showLink)
                TextFont(
                  text: link ?? "",
                  fontSize: 14,
                  textAlign: TextAlign.center,
                  textColor: getColor(context, "textLight"),
                  maxLines: 1,
                ),
              for (String item in list ?? [])
                TextFont(
                  text: item,
                  fontSize: 14,
                  textAlign: TextAlign.center,
                  textColor: listTextColor ?? getColor(context, "textLight"),
                  maxLines: 10,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
