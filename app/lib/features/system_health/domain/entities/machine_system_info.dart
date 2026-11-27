class MachineSystemInfo {
  const MachineSystemInfo({
    required this.capturedAt,
    required this.status,
    this.os,
    this.osVersion,
    this.architecture,
    this.uptimeSeconds,
    this.cpuModel,
    this.cpuPhysicalCores,
    this.cpuLogicalCores,
    this.memoryTotalBytes,
    this.volumes = const [],
    this.temperature,
    this.battery,
    this.failures = const [],
  });

  final DateTime capturedAt;
  final String status;
  final String? os;
  final String? osVersion;
  final String? architecture;
  final int? uptimeSeconds;
  final String? cpuModel;
  final int? cpuPhysicalCores;
  final int? cpuLogicalCores;
  final int? memoryTotalBytes;
  final List<StorageVolumeInfo> volumes;
  final TemperatureInfo? temperature;
  final BatteryInfo? battery;
  final List<String> failures;

  bool get isPartial => status == 'partial' || status == 'error';
}

class StorageVolumeInfo {
  const StorageVolumeInfo({
    required this.mountpoint,
    required this.totalBytes,
    required this.freeBytes,
    required this.usedPercent,
  });

  final String mountpoint;
  final int totalBytes;
  final int freeBytes;
  final double usedPercent;
}

class TemperatureInfo {
  const TemperatureInfo({required this.label, required this.celsius});

  final String label;
  final double celsius;
}

class BatteryInfo {
  const BatteryInfo({
    required this.percent,
    required this.charging,
    this.powerSource,
  });

  final int percent;
  final bool charging;
  final String? powerSource;
}
