
enum SimulationStatus {
  stopped,
  running,
  paused,
  error,
}

class SimulationModel {
  final String id;
  final String projectId;
  final String microcontroller;
  final SimulationStatus status;

  final Map<String, String> registers;

  final int programCounter;
  final int cycleCount;

  final DateTime startedAt;
  final DateTime? lastUpdatedAt;

  final String? errorMessage;

  const SimulationModel({
    required this.id,
    required this.projectId,
    required this.microcontroller,
    required this.status,
    this.registers = const {},
    this.programCounter = 0,
    this.cycleCount = 0,
    required this.startedAt,
    this.lastUpdatedAt,
    this.errorMessage,
  });

  // Create a SimulationModel from JSON data.
  factory SimulationModel.fromJson(Map<String, dynamic> json) {
    return SimulationModel(
      id: json['id'] as String,
      projectId: json['projectId'] as String,
      microcontroller: json['microcontroller'] as String,
      status: SimulationStatus.values.firstWhere(
        (value) => value.name == json['status'],
        orElse: () => SimulationStatus.stopped,
      ),
      registers: Map<String, String>.from(
        json['registers'] ?? {},
      ),
      programCounter: json['programCounter'] as int? ?? 0,
      cycleCount: json['cycleCount'] as int? ?? 0,
      startedAt: DateTime.parse(json['startedAt'] as String),
      lastUpdatedAt: json['lastUpdatedAt'] != null
          ? DateTime.parse(json['lastUpdatedAt'] as String)
          : null,
      errorMessage: json['errorMessage'] as String?,
    );
  }

  // Convert SimulationModel to JSON data.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'projectId': projectId,
      'microcontroller': microcontroller,
      'status': status.name,
      'registers': registers,
      'programCounter': programCounter,
      'cycleCount': cycleCount,
      'startedAt': startedAt.toIso8601String(),
      'lastUpdatedAt': lastUpdatedAt?.toIso8601String(),
      'errorMessage': errorMessage,
    };
  }

  // Create a copy with updated values.
  SimulationModel copyWith({
    String? id,
    String? projectId,
    String? microcontroller,
    SimulationStatus? status,
    Map<String, String>? registers,
    int? programCounter,
    int? cycleCount,
    DateTime? startedAt,
    DateTime? lastUpdatedAt,
    String? errorMessage,
  }) {
    return SimulationModel(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      microcontroller: microcontroller ?? this.microcontroller,
      status: status ?? this.status,
      registers: registers ?? this.registers,
      programCounter: programCounter ?? this.programCounter,
      cycleCount: cycleCount ?? this.cycleCount,
      startedAt: startedAt ?? this.startedAt,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}
