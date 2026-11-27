import '../../../metrics/domain/entities/metrics_collection_failure.dart';
import '../../../metrics/domain/entities/performance_sample.dart';
import '../../../media/domain/entities/media_state.dart';
import '../../../system_health/domain/entities/machine_system_info.dart';

enum AgentConnectionStatus {
  disconnected,
  connecting,
  authenticating,
  online,
  error,
}

class AgentConnectionSnapshot {
  const AgentConnectionSnapshot({
    required this.status,
    this.statusMessage,
    this.machineName,
    this.capabilities = const [],
    this.latestMetrics,
    this.metricsFailure,
    this.latestMediaState,
    this.systemInfo,
  });

  final AgentConnectionStatus status;
  final String? statusMessage;
  final String? machineName;
  final List<String> capabilities;
  final PerformanceSample? latestMetrics;
  final MetricsCollectionFailure? metricsFailure;
  final MediaState? latestMediaState;
  final MachineSystemInfo? systemInfo;

  bool supportsPowerAction(String action) =>
      capabilities.contains('power.$action') ||
      (capabilities.contains('power') &&
          const {'lock', 'shutdown', 'restart'}.contains(action));

  bool get supportsMedia => capabilities.contains('media');

  static const initial = AgentConnectionSnapshot(
    status: AgentConnectionStatus.disconnected,
  );
}
