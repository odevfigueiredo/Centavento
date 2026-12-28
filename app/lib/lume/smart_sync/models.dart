import 'engine.dart';

enum SmartState {
  pending,
  automatic,
  confirmed,
  linked,
  duplicate,
  ignored,
  undone
}

class SmartOptions {
  const SmartOptions({
    this.enabled = false,
    this.notifyDetected = false,
    this.notifyPosted = false,
    this.hideAmounts = true,
    this.categorize = true,
    this.packages = const {},
    this.autoPackages = const {},
    this.allowed = const {},
    this.mode = SmartMode.assisted,
    this.bindings = const [],
    this.rules = const [],
    this.retentionDays = 30,
    this.windowMinutes = 15,
    this.autoThreshold = 95,
    this.quickThreshold = 75,
    this.reviewThreshold = 50,
  });

  final bool enabled, notifyDetected, notifyPosted, hideAmounts, categorize;
  final Set<String> packages, autoPackages;
  final Set<SmartOperation> allowed;
  final SmartMode mode;
  final List<SmartBinding> bindings;
  final List<SmartRule> rules;
  final int retentionDays,
      windowMinutes,
      autoThreshold,
      quickThreshold,
      reviewThreshold;

  void validate() {
    if (autoThreshold < 75 ||
        autoThreshold > 100 ||
        reviewThreshold < 0 ||
        quickThreshold <= reviewThreshold ||
        autoThreshold <= quickThreshold ||
        retentionDays < 1 ||
        retentionDays > 90 ||
        windowMinutes < 1 ||
        windowMinutes > 1440) {
      throw const FormatException(
          'Confira os limites de confiança, a retenção e a janela de duplicidade.');
    }
    if (enabled && packages.isEmpty) {
      throw const FormatException(
          'Escolha pelo menos um aplicativo financeiro.');
    }
    if (packages.contains('br.com.jonatha.lume') ||
        packages.contains('br.com.figueiredomotion.centavento') ||
        packages.any((p) => p.isEmpty || p.length > 255) ||
        bindings.any((b) =>
            b.cardLast4 != null &&
            !RegExp(r'^\d{4}$').hasMatch(b.cardLast4!)) ||
        rules.any((r) => r.term.trim().isEmpty || r.term.length > 100)) {
      throw const FormatException(
          'Confira os aplicativos, as regras e os quatro últimos dígitos do cartão.');
    }
  }

  SmartOptions copyWith({
    bool? enabled,
    bool? notifyDetected,
    bool? notifyPosted,
    bool? hideAmounts,
    bool? categorize,
    Set<String>? packages,
    Set<String>? autoPackages,
    Set<SmartOperation>? allowed,
    SmartMode? mode,
    List<SmartBinding>? bindings,
    List<SmartRule>? rules,
    int? retentionDays,
    int? windowMinutes,
    int? autoThreshold,
    int? quickThreshold,
    int? reviewThreshold,
  }) =>
      SmartOptions(
        enabled: enabled ?? this.enabled,
        notifyDetected: notifyDetected ?? this.notifyDetected,
        notifyPosted: notifyPosted ?? this.notifyPosted,
        hideAmounts: hideAmounts ?? this.hideAmounts,
        categorize: categorize ?? this.categorize,
        packages: packages ?? this.packages,
        autoPackages: autoPackages ?? this.autoPackages,
        allowed: allowed ?? this.allowed,
        mode: mode ?? this.mode,
        bindings: bindings ?? this.bindings,
        rules: rules ?? this.rules,
        retentionDays: retentionDays ?? this.retentionDays,
        windowMinutes: windowMinutes ?? this.windowMinutes,
        autoThreshold: autoThreshold ?? this.autoThreshold,
        quickThreshold: quickThreshold ?? this.quickThreshold,
        reviewThreshold: reviewThreshold ?? this.reviewThreshold,
      );

  Map<String, dynamic> get native => {
        'enabled': enabled,
        'packages': packages.toList(),
        'retentionDays': retentionDays,
        'notifyDetected': notifyDetected,
        'notifyPosted': notifyPosted,
        'hideAmounts': hideAmounts,
      };
  Map<String, dynamic> toJson() => {
        ...native,
        'mode': mode.name,
        'categorize': categorize,
        'autoPackages': autoPackages.toList(),
        'allowed': allowed.map((v) => v.name).toList(),
        'windowMinutes': windowMinutes,
        'autoThreshold': autoThreshold,
        'quickThreshold': quickThreshold,
        'reviewThreshold': reviewThreshold,
        'bindings': bindings.map((v) => v.toJson()).toList(),
        'rules': rules.map((v) => v.toJson()).toList(),
      };

  factory SmartOptions.fromJson(Map<String, dynamic> m) => SmartOptions(
        enabled: m['enabled'] == true,
        notifyDetected: m['notifyDetected'] == true,
        notifyPosted: m['notifyPosted'] == true,
        hideAmounts: m['hideAmounts'] != false,
        categorize: m['categorize'] != false,
        packages: Set<String>.from(m['packages'] ?? []),
        autoPackages: Set<String>.from(m['autoPackages'] ?? []),
        allowed: {
          for (final name in m['allowed'] ?? [])
            SmartOperation.values.byName(name)
        },
        mode: SmartMode.values.byName(m['mode'] ?? 'assisted'),
        bindings: [
          for (final v in m['bindings'] ?? []) SmartBinding.fromJson(v)
        ],
        rules: [for (final v in m['rules'] ?? []) SmartRule.fromJson(v)],
        retentionDays: m['retentionDays'] ?? 30,
        windowMinutes: m['windowMinutes'] ?? 15,
        autoThreshold: m['autoThreshold'] ?? 95,
        quickThreshold: m['quickThreshold'] ?? 75,
        reviewThreshold: m['reviewThreshold'] ?? 50,
      )..validate();
}

class SmartService {
  const SmartService(
      {this.untrusted = const {},
      this.granted = false,
      this.enabled = false,
      this.connected = false,
      this.canNotify = false,
      this.pending = 0,
      this.discarded = 0,
      this.duplicates = 0,
      this.lastReceivedAt});
  final Set<String> untrusted;
  final bool granted, enabled, connected, canNotify;
  final int pending, discarded, duplicates;
  final DateTime? lastReceivedAt;
  factory SmartService.fromMap(Map m,
          {int discarded = 0, int duplicates = 0}) =>
      SmartService(
        untrusted: Set<String>.from(m['untrusted'] ?? []),
        granted: m['granted'] == true,
        enabled: m['enabled'] == true,
        connected: m['connected'] == true,
        canNotify: m['canNotify'] == true,
        pending: m['pending'] ?? 0,
        discarded: (m['discarded'] as int? ?? 0) + discarded,
        duplicates: (m['duplicates'] as int? ?? 0) + duplicates,
        lastReceivedAt: m['lastReceivedAt'] is int && m['lastReceivedAt'] > 0
            ? DateTime.fromMillisecondsSinceEpoch(m['lastReceivedAt'])
            : null,
      );
}

class SmartItem {
  const SmartItem(
      {required this.id,
      required this.event,
      required this.decision,
      this.state = SmartState.pending,
      this.transactionId,
      this.keyHash = '',
      this.digest = '',
      this.snapshot,
      this.conflict = false,
      this.receivedAt});
  final String id, keyHash, digest;
  final SmartEvent event;
  final SmartDecision decision;
  final SmartState state;
  final String? transactionId, snapshot;
  final bool conflict;
  final DateTime? receivedAt;
  bool get canUndo =>
      state == SmartState.automatic &&
      transactionId != null &&
      snapshot != null;

  SmartItem copyWith(
          {SmartEvent? event,
          SmartDecision? decision,
          SmartState? state,
          String? transactionId,
          String? snapshot,
          bool? conflict}) =>
      SmartItem(
          id: id,
          keyHash: keyHash,
          digest: digest,
          event: event ?? this.event,
          decision: decision ?? this.decision,
          state: state ?? this.state,
          transactionId: transactionId ?? this.transactionId,
          snapshot: snapshot ?? this.snapshot,
          conflict: conflict ?? this.conflict,
          receivedAt: receivedAt);
  Map<String, dynamic> toJson() => {
        'id': id,
        'keyHash': keyHash,
        'digest': digest,
        'event': event.toJson(),
        'decision': decision.toJson(),
        'state': state.name,
        'transactionId': transactionId,
        'snapshot': snapshot,
        'conflict': conflict,
        'receivedAt': receivedAt?.millisecondsSinceEpoch,
      };
  factory SmartItem.fromJson(Map<String, dynamic> m) => SmartItem(
        id: m['id'],
        keyHash: m['keyHash'],
        digest: m['digest'],
        event: SmartEvent.fromJson(m['event']),
        decision: SmartDecision.fromJson(m['decision']),
        state: SmartState.values.byName(m['state']),
        transactionId: m['transactionId'],
        snapshot: m['snapshot'],
        conflict: m['conflict'] == true,
        receivedAt: m['receivedAt'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['receivedAt']),
      );
}

class SmartMatch {
  const SmartMatch(
      {required this.id,
      required this.title,
      required this.walletId,
      required this.currency,
      required this.cents,
      required this.at});
  final String id, title, walletId, currency;
  final int cents;
  final DateTime at;
}
