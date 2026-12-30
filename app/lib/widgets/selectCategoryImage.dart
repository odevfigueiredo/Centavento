import 'package:budget/lume/play_access.dart';
import 'package:budget/lume/plan_style.dart';
import 'package:budget/widgets/categoryIcon.dart' show CacheCategoryIcon;
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/struct/iconObjects.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' hide TextInput;

const deviceEmojiChannel = MethodChannel('centavento/emoji');

class SelectCategoryImage extends StatefulWidget {
  SelectCategoryImage({
    Key? key,
    required this.setSelectedImage,
    this.selectedImage,
    this.selectedEmoji,
    required this.setSelectedTitle,
    required this.setSelectedEmoji,
    this.next,
  }) : super(key: key);

  final Function(String?) setSelectedImage;
  final String? selectedImage;
  final String? selectedEmoji;
  final Function(String?) setSelectedTitle;
  final Function(String?) setSelectedEmoji;
  final VoidCallback? next;

  @override
  _SelectCategoryImageState createState() => _SelectCategoryImageState();
}

enum _IconPack {
  line('Linhas'),
  colored('Coloridos'),
  device('Emoji');

  const _IconPack(this.text);
  final String text;
}

class _SelectCategoryImageState extends State<SelectCategoryImage> {
  late final String? selectedImage =
      widget.selectedImage?.replaceAll('assets/categories/', '');
  late _IconPack _pack = !playAccess.plan.fullStyle
      ? _IconPack.line
      : widget.selectedEmoji?.isNotEmpty == true
          ? _IconPack.device
          : isColoredCategoryIcon(selectedImage)
              ? _IconPack.colored
              : _IconPack.line;
  late final _emojiController =
      TextEditingController(text: widget.selectedEmoji);
  String searchTerm = '';
  String? _collection;
  bool _showEmojiError = false;
  final _emojiFocus = FocusNode();
  bool _picking = false;
  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    playAccess.addListener(_planChanged);
  }

  void _planChanged() {
    if (!mounted) return;
    if (!playAccess.plan.fullStyle) _emojiFocus.unfocus();
    setState(() {
      if (!playAccess.plan.fullStyle) _pack = _IconPack.line;
    });
  }

  @override
  void dispose() {
    playAccess.removeListener(_planChanged);
    _emojiFocus.dispose();
    _emojiController.dispose();
    super.dispose();
  }

  void _changePack(_IconPack pack) {
    FocusScope.of(context).unfocus();
    if (pack != _IconPack.line && !playAccess.plan.fullStyle) {
      showStylePlans(context);
      return;
    }
    setState(() {
      _pack = pack;
      _collection = null;
      _showEmojiError = false;
    });
    if (pack == _IconPack.device) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pack == _IconPack.device) _openEmojiPicker();
      });
    }
  }

  void _selectExistingEmoji() {
    _emojiController.selection = TextSelection(
        baseOffset: 0, extentOffset: _emojiController.text.length);
  }

  Future<void> _openEmojiPicker() async {
    if (_picking || !playAccess.plan.fullStyle) return;
    if (_android) {
      _emojiFocus.unfocus();
      _picking = true;
      try {
        final result = await deviceEmojiChannel.invokeMethod<String>('pick', {
          'dark': Theme.of(context).brightness == Brightness.dark,
          'locale': Localizations.localeOf(context).toLanguageTag(),
        });
        if (!mounted || !playAccess.plan.fullStyle || _pack != _IconPack.device)
          return;
        if (result?.isNotEmpty == true) {
          _emojiController.text = result!;
          _selectExistingEmoji();
          setState(() => _showEmojiError = false);
        }
        return;
      } on MissingPluginException {
        // The regular text field also accepts emoji from the device keyboard.
      } on PlatformException {
        // Some Android installations may not have a working native picker.
      } finally {
        _picking = false;
      }
    }
    if (!mounted || _pack != _IconPack.device || !playAccess.plan.fullStyle)
      return;
    _selectExistingEmoji();
    _emojiFocus.requestFocus();
  }

  void _chooseEmoji() {
    if (!playAccess.plan.fullStyle) {
      showStylePlans(context);
      return;
    }
    final emoji = _emojiController.text.trim();
    // Accept Unicode emoji, including flags, skin tones and joined sequences.
    final pictograph = RegExp(
      r'[\u00a9\u00ae\u203c\u2049\u2122\u2139\u2190-\u27ff\u2b00-\u2bff\u3030\u303d\u3297\u3299\u{1f000}-\u{1faff}\u20e3]',
      unicode: true,
    );
    if (emoji.characters.length != 1 || !pictograph.hasMatch(emoji)) {
      setState(() => _showEmojiError = true);
      return;
    }
    widget.setSelectedEmoji(emoji);
    Navigator.of(context).pop();
    widget.next?.call();
  }

  String _searchKey(String value) {
    const groups = {
      'a': 'àáâãä',
      'e': 'èéêë',
      'i': 'ìíîï',
      'o': 'òóôõö',
      'u': 'ùúûü',
      'c': 'ç',
    };
    var result = value.toLowerCase().trim();
    for (final group in groups.entries) {
      result = result.replaceAll(RegExp('[' + group.value + ']'), group.key);
    }
    return result;
  }

  void _select(String name, {String? suggestedTitle}) {
    if (!playAccess.plan.fullStyle && isColoredCategoryIcon(name)) {
      showStylePlans(context);
      return;
    }
    widget.setSelectedImage(name);
    if (suggestedTitle != null) widget.setSelectedTitle(suggestedTitle);
    Navigator.of(context).pop();
    widget.next?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final query = _searchKey(searchTerm);
    final collection = _collection;
    final source = query.isEmpty && collection != null
        ? centaventoCategoryGlyphGroups[collection]!
        : centaventoCategoryGlyphs;
    final glyphs = source.entries.where((glyph) =>
        _searchKey(glyph.value).contains(query) || glyph.key.contains(query));
    final illustrated = _pack == _IconPack.line
        ? iconObjects.where((icon) =>
            _searchKey(icon.icon).contains(query) ||
            icon.tags.any((tag) => _searchKey(tag).contains(query)))
        : iconObjects.take(0);
    final fullStyle = playAccess.plan.fullStyle;
    final colored = fullStyle && _pack == _IconPack.colored;
    final lineColor = fullStyle ? scheme.primary : scheme.onSurface;
    final tileWidth = (82 * MediaQuery.textScalerOf(context).scale(14) / 14)
        .clamp(82.0, 132.0)
        .toDouble();
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final pack in _IconPack.values)
                ChoiceChip(
                  avatar: !fullStyle && pack != _IconPack.line
                      ? const Icon(Icons.lock_outline, size: 16)
                      : null,
                  label: Text(pack.text, textAlign: TextAlign.center),
                  selected: _pack == pack,
                  onSelected: (_) => _changePack(pack),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_pack == _IconPack.device) ...[
            Text('Emoji do dispositivo', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            if (_android)
              OutlinedButton.icon(
                onPressed: _openEmojiPicker,
                icon: const Icon(Icons.emoji_emotions_outlined),
                label: const Text('Abrir painel de emojis', textAlign: TextAlign.center),
              ),
            const Text('Toque no campo para usar o teclado ou cole um emoji.'),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('category-device-emoji'),
              controller: _emojiController,
              focusNode: _emojiFocus,
              onTap: _selectExistingEmoji,
              keyboardType: TextInputType.text,
              style: theme.textTheme.headlineSmall,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: true,
              maxLength: 1,
              maxLengthEnforcement:
                  MaxLengthEnforcement.truncateAfterCompositionEnds,
              decoration: InputDecoration(
                labelText: 'Emoji',
                hintText: '😀',
                counterText: '',
                errorText: _showEmojiError ? 'Escolha um emoji.' : null,
              ),
              onChanged: (_) {
                if (_showEmojiError) setState(() => _showEmojiError = false);
              },
              onSubmitted: (_) => _chooseEmoji(),
            ),
            FilledButton.icon(
              onPressed: _chooseEmoji,
              icon: const Icon(Icons.emoji_emotions_outlined),
              label: const Text('Usar emoji', textAlign: TextAlign.center),
            ),
          ] else ...[
            TextInput(
              labelText: 'search-placeholder'.tr(),
              icon: Icons.search_rounded,
              onSubmitted: (_) {},
              onChanged: (value) => setState(() => searchTerm = value),
              padding: EdgeInsetsDirectional.zero,
              autoFocus: kIsWeb,
            ),
            const SizedBox(height: 12),
            if (glyphs.isNotEmpty) ...[
              if (query.isEmpty) ...[
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final group in [
                      null,
                      ...centaventoCategoryGlyphGroups.keys,
                    ])
                      ChoiceChip(
                        label: Text(group ?? 'Todos', textAlign: TextAlign.center),
                        selected: _collection == group,
                        onSelected: (_) => setState(() => _collection = group),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final glyph in glyphs)
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(72, 56),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 6),
                      ),
                      onPressed: () => _select(
                        centaventoCategoryIconName(glyph.key, colored: colored),
                        suggestedTitle: context.locale.languageCode == 'pt'
                            ? glyph.value
                            : null,
                      ),
                      child: SizedBox(
                        width: tileWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CentaventoIconBadge(
                              color: lineColor,
                              selected: selectedImage ==
                                  centaventoCategoryIconName(glyph.key,
                                      colored: colored),
                              child: CentaventoGlyph(
                                name: glyph.key,
                                colored: colored,
                                fallback: Icons.category_outlined,
                                color: lineColor,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              glyph.value,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            if (illustrated.isNotEmpty)
              ExpansionTile(
                key: ValueKey(query.isEmpty),
                tilePadding: EdgeInsets.zero,
                initiallyExpanded: query.isNotEmpty,
                title: const Text('Nomes da biblioteca'),
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      for (final icon in illustrated)
                        Tooltip(
                          message: icon.mostLikelyCategoryName,
                          child: ImageIcon(
                            sizePadding: 8,
                            margin: const EdgeInsetsDirectional.all(5),
                            color: Colors.transparent,
                            size: 52,
                            iconPath: 'assets/categories/' + icon.icon,
                            outline: selectedImage == icon.icon,
                            onTap: () => _select(
                              icon.icon,
                              suggestedTitle:
                                  context.locale.languageCode == 'en'
                                      ? icon.mostLikelyCategoryName
                                      : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            if (glyphs.isEmpty && illustrated.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Nenhum ícone encontrado.'),
              ),
          ],
        ],
      ),
    );
  }
}

class ImageIcon extends StatelessWidget {
  ImageIcon({
    Key? key,
    required this.color,
    required this.size,
    this.onTap,
    this.margin,
    this.sizePadding = 20,
    this.outline = false,
    this.iconPath,
  }) : super(key: key);

  final Color color;
  final double size;
  final VoidCallback? onTap;
  final EdgeInsetsDirectional? margin;
  final double sizePadding;
  final bool outline;
  final String? iconPath;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = centaventoIconRadius(size);
    final border =
        centaventoIconBorder(scheme, scheme.primary, selected: outline);
    final path = iconPath ?? '';
    return Container(
      margin: margin ??
          const EdgeInsetsDirectional.only(start: 8, end: 8, top: 8, bottom: 8),
      height: size,
      width: size,
      decoration: ShapeDecoration(
        color: color,
        shape: RoundedRectangleBorder(
          side: border,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      child: Tappable(
        color: Colors.transparent,
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: EdgeInsetsDirectional.all(sizePadding),
          child: path.isEmpty
              ? const SizedBox.shrink()
              : path.startsWith('assets/categories/')
                  ? CacheCategoryIcon(
                      iconName: path.substring('assets/categories/'.length),
                      size: size - 2 * sizePadding,
                    )
                  : Image.asset(path,
                      errorBuilder: (_, __, ___) =>
                          const Icon(Icons.category_outlined)),
        ),
      ),
    );
  }
}
