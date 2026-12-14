enum LogLevel {
  debug,
  info,
  warning,
  error,
}

class LogEventModel {
  final String id;
  final String message;
  final LogLevel level;
  final String source;
  final DateTime timestamp;
  final String? details;

  const LogEventModel({
    required this.id,
    required this.message,
    required this.level,
    required this.source,
    required this.timestamp,
    this.details,
  });

  factory LogEventModel.fromJson(Map<String, dynamic> json) {
    return LogEventModel(
      id: json['id'] as String,
      message: json['message'] as String,
      level: LogLevel.values.firstWhere(
        (value) => value.name == json['level'],
        orElse: () => LogLevel.info,
      ),
      source: json['source'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      details: json['details'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'message': message,
      'level': level.name,
      'source': source,
      'timestamp': timestamp.toIso8601String(),
      'details': details,
    };
  }

  LogEventModel copyWith({
    String? id,
    String? message,
    LogLevel? level,
    String? source,
    DateTime? timestamp,
    String? details,
  }) {
    return LogEventModel(
      id: id ?? this.id,
      message: message ?? this.message,
      level: level ?? this.level,
      source: source ?? this.source,
      timestamp: timestamp ?? this.timestamp,
      details: details ?? this.details,
    );
  }
}