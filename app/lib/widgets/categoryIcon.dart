import 'package:budget/lume/plan_style.dart' show canPickColor;
import 'package:budget/lume/play_access.dart';
import 'package:budget/colors.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/functions.dart';
import 'package:budget/pages/addCategoryPage.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/centaventoGlyph.dart';
import 'package:budget/widgets/tappable.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:flutter/material.dart';

class CategoryIcon extends StatelessWidget {
  CategoryIcon({
    Key? key,
    this.categoryPk,
    required this.size,
    this.onTap,
    this.label = false,
    this.labelSize = 10,
    this.labelLines = 1,
    this.margin,
    this.sizePadding = 20,
    this.outline = false,
    this.noBackground = false,
    this.category, //pass this in to not look it up again
    this.borderRadius = 18,
    this.canEditByLongPress = true,
    this.onLongPress,
    this.tintColor,
    this.tintEnabled = true,
    this.cacheImage = false,
    this.enableTooltip = false,
    this.correctionEmojiPaddingBottom = 0,
    this.emojiSize,
    this.emojiScale = 1,
  }) : super(key: key);

  final String? categoryPk;
  final double size;
  final VoidCallback? onTap;
  final bool label;
  final double labelSize;
  final int labelLines;
  final EdgeInsetsDirectional? margin;
  final double sizePadding;
  final bool outline;
  final bool noBackground;
  final TransactionCategory? category;
  final double borderRadius;
  final bool canEditByLongPress;
  final VoidCallback? onLongPress;
  final Color? tintColor;
  final bool tintEnabled;
  final bool cacheImage;
  final bool enableTooltip;
  final double? correctionEmojiPaddingBottom;
  final double? emojiSize;
  final double emojiScale;

  Widget categoryIconWidget(
      BuildContext context, TransactionCategory? category) {
    final scheme = Theme.of(context).colorScheme;
    final side = size + sizePadding;
    final radius = centaventoIconRadius(side, fallback: borderRadius)
        .clamp(0.0, side / 2)
        .toDouble();
    final originalTint = category == null
        ? scheme.primary
        : categoryIdentityColor(category.categoryPk, category.colour);
    final tint = !playAccess.plan.fullStyle
        ? (category?.colour != null && canPickColor(originalTint)
            ? originalTint
            : scheme.onSurfaceVariant)
        : appStateSettings['colorTintCategoryIcon'] == true && tintEnabled
            ? tintColor ?? scheme.primary
            : originalTint;
    final fill = category == null
        ? scheme.surfaceContainerHigh
        : noBackground
            ? Colors.transparent
            : centaventoIconFill(scheme, tint);
    final background = Color.alphaBlend(fill, scheme.surface);
    final foreground = readableForeground(tint, background, 3);
    final border = noBackground && !outline
        ? BorderSide.none
        : centaventoIconBorder(scheme, foreground, selected: outline);

    final icon = category == null
        ? const SizedBox.shrink()
        : CacheCategoryIcon(
            iconName: category.iconName ?? '',
            categoryName: category.name,
            size: size,
            tint: foreground,
            emojiIconName: category.emojiIconName,
            emojiSize: emojiSize,
            emojiScale: emojiScale,
            correctionPaddingBottom: correctionEmojiPaddingBottom,
          );

    final body = Column(
      children: [
        Container(
          width: side,
          height: side,
          margin: margin ??
              EdgeInsetsDirectional.only(
                start: 8,
                end: 8,
                top: 8,
                bottom: label ? 2 : 8,
              ),
          decoration: ShapeDecoration(
            color: fill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: border,
            ),
          ),
          child: Tappable(
            color: Colors.transparent,
            borderRadius: radius,
            onTap: onTap,
            onLongPress: onLongPress == null && !canEditByLongPress
                ? null
                : () {
                    onLongPress?.call();
                    if (canEditByLongPress) {
                      pushRoute(
                        context,
                        AddCategoryPage(
                          category: category,
                          routesToPopAfterDelete: RoutesToPopAfterDelete.One,
                        ),
                      );
                    }
                  },
            child: Center(child: icon),
          ),
        ),
        if (label)
          Container(
            margin: const EdgeInsetsDirectional.only(top: 3),
            width: labelLines > 1 ? 90 : 60,
            child: Center(
              child: TextFont(
                textAlign: TextAlign.center,
                text: category?.name ?? '',
                fontSize: labelSize,
                maxLines: labelLines,
              ),
            ),
          ),
      ],
    );
    if (enableTooltip && category != null) {
      return Tooltip(
        waitDuration: const Duration(milliseconds: 100),
        message: category.name,
        triggerMode: TooltipTriggerMode.manual,
        child: body,
      );
    }
    return body;
  }

  @override
  Widget build(BuildContext context) {
    if (category != null) {
      return categoryIconWidget(context, category);
    } else if (categoryPk != null) {
      return StreamBuilder<TransactionCategory>(
        stream: database.getCategory(categoryPk!).$1,
        builder: (context, snapshot) {
          return categoryIconWidget(context, snapshot.data);
        },
      );
    } else {
      return categoryIconWidget(context, null);
    }
  }
}

class CacheCategoryIcon extends StatelessWidget {
  const CacheCategoryIcon({
    required this.iconName,
    required this.size,
    this.tint,
    this.categoryName,
    this.tintClassic = false,
    this.emojiIconName,
    this.emojiSize,
    this.emojiScale = 1,
    this.correctionPaddingBottom = 0,
    super.key,
  });

  final String iconName;
  final String? categoryName;
  final double size;
  final Color? tint;
  final bool tintClassic;
  final String? emojiIconName;
  final double? emojiSize, correctionPaddingBottom;
  final double emojiScale;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: playAccess,
        builder: (context, _) {
          final fullStyle = playAccess.plan.fullStyle;
          if (fullStyle && emojiIconName?.isNotEmpty == true) {
            return EmojiIcon(
                emojiIconName: emojiIconName,
                size: emojiSize ?? size,
                emojiScale: emojiScale,
                correctionPaddingBottom: correctionPaddingBottom);
          }
          final neutral = Theme.of(context).colorScheme.onSurface;
          return CentaventoGlyph(
            name: centaventoGlyphForCategory(iconName,
                    categoryName: categoryName) ??
                'other',
            colored: fullStyle && isColoredCategoryIcon(iconName),
            fallback: Icons.category_outlined,
            size: size,
            color: fullStyle ? tint ?? neutral : neutral,
          );
        },
      );
}

class EmojiIcon extends StatelessWidget {
  const EmojiIcon({
    required this.emojiIconName,
    required this.size,
    this.correctionPaddingBottom,
    this.emojiScale = 1,
    super.key,
  });
  final String? emojiIconName;
  final double size;
  final double? correctionPaddingBottom;
  final double emojiScale;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQueryData(textScaleFactor: 1),
      child: IgnorePointer(
        child: Padding(
          padding: EdgeInsetsDirectional.only(
              bottom: size * 0.185 - (correctionPaddingBottom ?? 0)),
          child: Transform.scale(
            scale: emojiScale,
            child: TextFont(
              text: emojiIconName ?? "",
              textAlign: TextAlign.center,
              fontSize: size,
            ),
          ),
        ),
      ),
    );
  }
}
