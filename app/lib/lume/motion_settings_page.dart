import 'play_access.dart';
import 'package:budget/pages/premiumPage.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/settings.dart';
import 'package:flutter/material.dart';

import 'motion_preferences.dart';

class CentaventoMotionSettingsPage extends StatefulWidget {
  const CentaventoMotionSettingsPage({super.key});

  @override
  State<CentaventoMotionSettingsPage> createState() =>
      _CentaventoMotionSettingsPageState();
}

class _CentaventoMotionSettingsPageState
    extends State<CentaventoMotionSettingsPage> {
  int _preview = 0;
  String _sample = 'lumePageTransition';

  Future<void> _change(String key, Object value) async {
    if (key.endsWith('Transition') ||
        key == 'lumeMotionSpeed' ||
        key == 'lumeTouchEffect') {
      if (!playAccess.plan.fullStyle) {
        await showPlans(context, 'Personalize o movimento com o Plus.');
        return;
      }
      if (key.endsWith('Transition')) _sample = key;
    }
    await updateSettings(key, value, updateGlobalState: true);
    if (mounted) setState(() => _preview++);
  }

  @override
  Widget build(BuildContext context) {
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    String choose(String pt, String en) => portuguese ? pt : en;
    final scheme = Theme.of(context).colorScheme;
    final mode = AppAnimations.values.firstWhere(
      (value) => value.index == appStateSettings['appAnimations'],
      orElse: () => AppAnimations.all,
    );
    final labels = {
      'rise': choose('Elevação suave', 'Gentle rise'),
      'slide': choose('Deslizar', 'Slide'),
      'fade': choose('Dissolver', 'Fade'),
      'scale': choose('Aproximar', 'Scale'),
      'depth': choose('Profundidade', 'Depth'),
      'drift': choose('Diagonal', 'Diagonal'),
      'spring': choose('Impulso', 'Spring'),
      'curtain': choose('Cortina', 'Curtain'),
      'none': choose('Instantânea', 'Instant'),
    };
    final preview = CentaventoMotion.resolve(
      context,
      preference: _sample,
      fallback: CentaventoTransition.rise,
      milliseconds: 300,
    );

    Widget setting(
        String key, String name, String fallback, Map<String, String> options) {
      final saved = appStateSettings[key];
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: DropdownButtonFormField<String>(
          value: options.containsKey(saved) ? saved as String : fallback,
          isExpanded: true,
          decoration: InputDecoration(labelText: name),
          items: [
            for (final option in options.entries)
              DropdownMenuItem(value: option.key, child: Text(option.value)),
          ],
          onChanged: (value) async {
            if (value != null) await _change(key, value);
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
          title: Text(choose('Movimento e efeitos', 'Motion and effects'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<AppAnimations>(
                        value: mode,
                        isExpanded: true,
                        decoration: InputDecoration(
                            labelText:
                                choose('Nível de movimento', 'Motion level')),
                        items: [
                          DropdownMenuItem(
                              value: AppAnimations.all,
                              child: Text(choose('Completo', 'Full'))),
                          DropdownMenuItem(
                              value: AppAnimations.minimal,
                              child: Text(choose('Reduzido', 'Reduced'))),
                          DropdownMenuItem(
                              value: AppAnimations.disabled,
                              child: Text(choose('Desativado', 'Off'))),
                        ],
                        onChanged: (value) async {
                          if (value != null)
                            await _change('appAnimations', value.index);
                        },
                      ),
                      if (!playAccess.plan.fullStyle)
                        ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.lock_outline),
                            title: const Text('Transições do Plus'),
                            subtitle: const Text(
                                'Movimentos diferentes para telas, abas e painéis.'),
                            onTap: () async {
                              await showPlans(context,
                                  'Personalize as transições com Plus.');
                              if (mounted) setState(() {});
                            })
                      else ...[
                        setting(
                            'lumeTouchEffect',
                            choose('Resposta ao toque', 'Touch feedback'),
                            'standard', {
                          'standard': choose('Padrão', 'Default'),
                          'ripple': choose('Ondas', 'Ripples'),
                          'sparkle': choose('Brilho', 'Sparkle'),
                          'quiet': choose('Sem onda', 'No splash'),
                        }),
                        setting(
                            'lumePageTransition',
                            choose(
                                'Transição ao abrir telas', 'Page transition'),
                            'rise',
                            labels),
                        setting(
                            'lumeTabTransition',
                            choose('Transição entre abas', 'Tab transition'),
                            'slide',
                            labels),
                        setting(
                            'lumePanelTransition',
                            choose('Diálogos e painéis', 'Dialogs and sheets'),
                            'default', {
                          'default': choose('Padrão', 'Default'),
                          ...labels
                        }),
                        setting('lumeMotionSpeed',
                            choose('Velocidade', 'Speed'), 'balanced', {
                          'fast': choose('Rápida', 'Fast'),
                          'balanced': choose('Equilibrada', 'Balanced'),
                          'slow': choose('Suave', 'Slow'),
                        }),
                      ],
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(choose('Animação de diálogos e painéis',
                            'Dialog and panel animation')),
                        value: appStateSettings['lumeOverlayMotion'] != false,
                        onChanged: (value) =>
                            _change('lumeOverlayMotion', value),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            choose('Efeitos de destaque', 'Highlight effects')),
                        subtitle: Text(choose('Botões e lançamentos recentes',
                            'Buttons and recent entries')),
                        value:
                            appStateSettings['lumeDecorativeMotion'] != false,
                        onChanged: (value) =>
                            _change('lumeDecorativeMotion', value),
                      ),
                      if (CentaventoMotion.reducedBySystem(context))
                        Text(choose(
                            'O sistema ou a economia de bateria reduziu o movimento.',
                            'System settings or battery saver reduced motion.')),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: preview.duration,
                transitionBuilder: (child, animation) =>
                    preview.build(animation, child),
                child: Card(
                  key: ValueKey(_preview),
                  child: ListTile(
                    leading:
                        Icon(Icons.insights_rounded, color: scheme.primary),
                    title: Text(
                        choose('Prévia da transição', 'Transition preview')),
                    trailing: IconButton(
                      tooltip: choose('Reproduzir prévia', 'Replay preview'),
                      icon: const Icon(Icons.replay_rounded),
                      onPressed: () => setState(() => _preview++),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
