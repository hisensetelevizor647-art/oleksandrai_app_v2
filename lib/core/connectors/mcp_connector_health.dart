enum McpConnectorHealthState {
  unknown,
  connected,
  tokenMissing,
  expired,
  error,
}

extension McpConnectorHealthStateX on McpConnectorHealthState {
  String get storageValue {
    switch (this) {
      case McpConnectorHealthState.unknown:
        return 'unknown';
      case McpConnectorHealthState.connected:
        return 'connected';
      case McpConnectorHealthState.tokenMissing:
        return 'token_missing';
      case McpConnectorHealthState.expired:
        return 'expired';
      case McpConnectorHealthState.error:
        return 'error';
    }
  }

  String get label {
    switch (this) {
      case McpConnectorHealthState.unknown:
        return 'Unknown';
      case McpConnectorHealthState.connected:
        return 'Connected';
      case McpConnectorHealthState.tokenMissing:
        return 'Token missing';
      case McpConnectorHealthState.expired:
        return 'Expired';
      case McpConnectorHealthState.error:
        return 'Error';
    }
  }
}

McpConnectorHealthState parseMcpConnectorHealthState(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'connected':
      return McpConnectorHealthState.connected;
    case 'token_missing':
      return McpConnectorHealthState.tokenMissing;
    case 'expired':
      return McpConnectorHealthState.expired;
    case 'error':
      return McpConnectorHealthState.error;
    case 'unknown':
    default:
      return McpConnectorHealthState.unknown;
  }
}

class McpConnectorHealthRecord {
  const McpConnectorHealthRecord({
    required this.state,
    required this.checkedAt,
    required this.message,
  });

  final McpConnectorHealthState state;
  final DateTime checkedAt;
  final String message;

  factory McpConnectorHealthRecord.fromJson(Map<String, dynamic> json) {
    return McpConnectorHealthRecord(
      state: parseMcpConnectorHealthState((json['state'] ?? '').toString()),
      checkedAt:
          DateTime.tryParse((json['checkedAt'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      message: (json['message'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'state': state.storageValue,
      'checkedAt': checkedAt.toIso8601String(),
      'message': message,
    };
  }
}
