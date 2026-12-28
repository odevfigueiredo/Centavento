import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'brand.dart';
import 'window_icon.dart';

/// A single binding above the navigator also observes restored and synced themes.
class BrandBinding extends StatefulWidget {
  const BrandBinding({required this.accent, required this.child, super.key});

  final Color accent;
  final Widget child;

  @override
  State<BrandBinding> createState() => _BrandBindingState();
}

class _BrandBindingState extends State<BrandBinding> {
  static const channel = MethodChannel('centavento/brand');
  Object? last;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(BrandBinding oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accent != widget.accent) _refresh();
  }

  Future<void> _refresh() async {
    if (kIsWeb) return;
    final Object value;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        value = launcherVariant(widget.accent).$3;
      case TargetPlatform.windows:
        value = widget.accent.value & 0xffffff;
      default:
        return;
    }
    if (value == last) return;
    last = value;
    try {
      if (defaultTargetPlatform == TargetPlatform.windows) {
        await updateWindowIcon(widget.accent);
      } else {
        await channel.invokeMethod<void>('setIcon', value);
      }
    } on MissingPluginException {
      // A runner without this channel still shows the bundled green icon.
    } on PlatformException catch (error) {
      if (last == value) last = null;
      debugPrint('Falha ao atualizar o ícone do sistema (${error.code}).');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
