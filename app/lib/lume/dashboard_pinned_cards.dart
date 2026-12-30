import 'package:budget/lume/dashboard_card_row.dart';
import 'package:budget/lume/motion_preferences.dart';
import 'package:expandable_page_view/expandable_page_view.dart';
import 'package:flutter/material.dart';

/// The panel owns the visible surface. Pages report their natural height even
/// when the dashboard gives the panel extra space to align it with its peer.
class DashboardPinnedCards extends StatelessWidget {
  const DashboardPinnedCards({
    super.key,
    required this.title,
    required this.icon,
    required this.emptyMessage,
    required this.selectLabel,
    required this.previousLabel,
    required this.nextLabel,
    required this.onManage,
    this.loading = false,
    this.error,
    this.cards = const [],
  });

  final String title;
  final IconData icon;
  final String emptyMessage;
  final String selectLabel;
  final String previousLabel;
  final String nextLabel;
  final VoidCallback onManage;
  final bool loading;
  final String? error;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: DashboardCardRow.cardMargin,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 174),
        child: cards.isEmpty
            ? Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Icon(icon, color: theme.colorScheme.primary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(title, style: theme.textTheme.titleMedium),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    if (loading && error == null)
                      const LinearProgressIndicator()
                    else
                      Text(
                        error ?? emptyMessage,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (!loading && error == null)
                      Align(
                        alignment: Alignment.center,
                        child: TextButton.icon(
                          onPressed: onManage,
                          icon: const Icon(Icons.push_pin_outlined, size: 18),
                          label: Text(selectLabel, textAlign: TextAlign.center),
                        ),
                      ),
                  ],
                ),
              )
            : _PinnedPager(
                key: ValueKey(cards.length),
                label: title,
                previousLabel: previousLabel,
                nextLabel: nextLabel,
                onManage: onManage,
                cards: cards,
              ),
      ),
    );
  }
}

class _PinnedPager extends StatefulWidget {
  const _PinnedPager({
    super.key,
    required this.label,
    required this.previousLabel,
    required this.nextLabel,
    required this.onManage,
    required this.cards,
  });

  final String label;
  final String previousLabel;
  final String nextLabel;
  final VoidCallback onManage;
  final List<Widget> cards;

  @override
  State<_PinnedPager> createState() => _PinnedPagerState();
}

class _PinnedPagerState extends State<_PinnedPager> {
  final _controller = PageController(keepPage: false);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Duration _duration(int milliseconds) => CentaventoMotion.resolve(
        context,
        fallback: CentaventoTransition.slide,
        milliseconds: milliseconds,
      ).duration;

  void _show(int index) {
    if (!_controller.hasClients) return;
    final duration = _duration(220);
    if (duration == Duration.zero) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.cards.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (count == 1)
          widget.cards.single
        else
          ExpandablePageView(
            controller: _controller,
            estimatedPageSize: 183,
            animationDuration: _duration(180),
            onPageChanged: (page) => setState(() => _page = page),
            children: widget.cards,
          ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (count > 1) ...[
                IconButton(
                  tooltip: widget.previousLabel,
                  icon: const BackButtonIcon(),
                  onPressed: _page > 0 ? () => _show(_page - 1) : null,
                ),
                Flexible(
                  child: Text(
                    '${_page + 1} / $count',
                    style: Theme.of(context).textTheme.labelMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: widget.nextLabel,
                  icon: const Icon(Icons.navigate_next_rounded),
                  onPressed: _page + 1 < count ? () => _show(_page + 1) : null,
                ),
              ],
              IconButton(
                tooltip: widget.label,
                icon: const Icon(Icons.tune_rounded),
                onPressed: widget.onManage,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
