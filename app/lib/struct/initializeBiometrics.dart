import 'package:budget/struct/settings.dart';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

enum AuthResult {
  waiting,
  authenticated,
  unauthenticated,
  error,
}

bool authAvailable = false;

Future<AuthResult> checkBiometrics({
  bool checkAlways = false,
}) async {
  final requireAuth = checkAlways || appStateSettings["requireAuth"] == true;
  try {
    if (kIsWeb) {
      authAvailable = false;
      return requireAuth ? AuthResult.error : AuthResult.authenticated;
    }

    final LocalAuthentication auth = LocalAuthentication();
    authAvailable =
        await auth.isDeviceSupported() || await auth.canCheckBiometrics;

    if (requireAuth == false) return AuthResult.authenticated;

    await auth.stopAuthentication();

    if (authAvailable) {
      //bool biometricsOnly = (await auth.canCheckBiometrics);
      return (await auth.authenticate(
        localizedReason: "verify-identity".tr(),
        options: AuthenticationOptions(biometricOnly: false),
      ))
          ? AuthResult.authenticated
          : AuthResult.unauthenticated;
    }

    return AuthResult.error;
  } catch (_) {
    return AuthResult.error;
  }
}

class InitializeBiometrics extends StatefulWidget {
  const InitializeBiometrics({
    required this.child,
    this.authenticate = checkBiometrics,
    super.key,
  });

  final Widget child;
  final Future<AuthResult> Function() authenticate;

  @override
  State<InitializeBiometrics> createState() => _InitializeBiometricsState();
}

class _InitializeBiometricsState extends State<InitializeBiometrics> {
  AuthResult _result = AuthResult.waiting;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _attempt();
    });
  }

  Future<void> _attempt() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _result = AuthResult.waiting;
    });
    AuthResult result;
    try {
      result = await widget.authenticate();
    } catch (_) {
      result = AuthResult.error;
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (appStateSettings['requireAuth'] != true) return widget.child;
    final motion = !MediaQuery.disableAnimationsOf(context) &&
        appStateSettings['batterySaver'] != true;
    final unlocked = _result == AuthResult.authenticated;
    return AnimatedSwitcher(
      duration: motion ? const Duration(milliseconds: 420) : Duration.zero,
      reverseDuration:
          motion ? const Duration(milliseconds: 300) : Duration.zero,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: .97, end: 1).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          if (current != null) current,
          for (final outgoing in previous)
            IgnorePointer(child: ExcludeSemantics(child: outgoing)),
        ],
      ),
      child: unlocked
          ? KeyedSubtree(key: const ValueKey('unlocked'), child: widget.child)
          : _CentaventoLock(
              key: const ValueKey('locked'),
              motion: motion,
              result: _result,
              onUnlock: _attempt,
            ),
    );
  }
}

class _CentaventoLock extends StatelessWidget {
  const _CentaventoLock({
    required this.motion,
    required this.result,
    required this.onUnlock,
    super.key,
  });

  final bool motion;
  final AuthResult result;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final portuguese = Localizations.localeOf(context).languageCode == 'pt';
    final waiting = result == AuthResult.waiting;
    final error = result == AuthResult.error;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -.23),
            radius: .68,
            colors: [
              Color.alphaBlend(scheme.primary.withOpacity(.12),
                  theme.scaffoldBackgroundColor),
              theme.scaffoldBackgroundColor,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: .88, end: 1),
                      curve: Curves.easeOutCubic,
                      duration: motion
                          ? const Duration(milliseconds: 460)
                          : Duration.zero,
                      builder: (context, value, child) => Opacity(
                        opacity: ((value - .88) / .12).clamp(.0, 1.0),
                        child: Transform.scale(scale: value, child: child),
                      ),
                      child: const CentaventoLogo(size: 88),
                    ),
                    const SizedBox(height: 23),
                    Text('Centavento', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error
                            ? "biometrics-error-description".tr()
                            : waiting
                                ? (portuguese
                                    ? 'Confirmando sua identidade…'
                                    : 'Verifying your identity…')
                                : (portuguese
                                    ? 'Aplicativo bloqueado'
                                    : 'App locked'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (waiting)
                      SizedBox(
                        width: 80,
                        child:
                            LinearProgressIndicator(value: motion ? null : .55),
                      )
                    else
                      FilledButton.icon(
                        onPressed: onUnlock,
                        icon: const Icon(Icons.lock_open_rounded),
                        label: Text(portuguese ? 'Desbloquear' : 'Unlock', textAlign: TextAlign.center),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
