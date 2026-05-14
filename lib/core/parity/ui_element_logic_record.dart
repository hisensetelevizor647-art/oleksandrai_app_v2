class UiElementLogicRecord {
  const UiElementLogicRecord({
    required this.page,
    required this.selector,
    required this.action,
    required this.stateBefore,
    required this.stateAfter,
    required this.storageKeys,
    required this.apiCalls,
    required this.flutterTarget,
    required this.edgeCases,
  });

  final String page;
  final String selector;
  final String action;
  final String stateBefore;
  final String stateAfter;
  final List<String> storageKeys;
  final List<String> apiCalls;
  final String flutterTarget;
  final List<String> edgeCases;

  factory UiElementLogicRecord.fromJson(Map<String, dynamic> json) {
    return UiElementLogicRecord(
      page: (json['page'] ?? '').toString(),
      selector: (json['selector'] ?? '').toString(),
      action: (json['action'] ?? '').toString(),
      stateBefore: (json['stateBefore'] ?? '').toString(),
      stateAfter: (json['stateAfter'] ?? '').toString(),
      storageKeys:
          (json['storageKeys'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
      apiCalls:
          (json['apiCalls'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
      flutterTarget: (json['flutterTarget'] ?? '').toString(),
      edgeCases:
          (json['edgeCases'] as List?)
              ?.map((item) => item.toString())
              .toList(growable: false) ??
          const <String>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'page': page,
      'selector': selector,
      'action': action,
      'stateBefore': stateBefore,
      'stateAfter': stateAfter,
      'storageKeys': storageKeys,
      'apiCalls': apiCalls,
      'flutterTarget': flutterTarget,
      'edgeCases': edgeCases,
    };
  }
}
