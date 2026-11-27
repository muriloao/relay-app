import '../../domain/entities/machine_system_info.dart';

class MachineSystemInfoModel {
  const MachineSystemInfoModel._();

  static MachineSystemInfo fromJson(
    Map<String, dynamic> json, {
    Object? envelopeStatus,
  }) {
    final statusValue = envelopeStatus ?? json['status'];
    final status = statusValue is String ? statusValue : 'error';
    if (!const {'ok', 'partial', 'error'}.contains(status)) {
      throw const FormatException('Estado das informações da máquina inválido');
    }

    final rawVolumes = json['volumes'];
    final volumes = <StorageVolumeInfo>[];
    if (rawVolumes is List) {
      for (final item in rawVolumes.take(32)) {
        final volume = _asMap(item);
        if (volume == null) continue;
        final mountpoint = volume['mountpoint'];
        final total = _optionalInteger(volume, 'total_bytes');
        final free = _optionalInteger(volume, 'free_bytes');
        final used = volume['used_percent'];
        if (mountpoint is! String ||
            mountpoint.isEmpty ||
            total == null ||
            total <= 0 ||
            free == null ||
            used is! num ||
            !used.isFinite ||
            used < 0 ||
            used > 100) {
          continue;
        }
        volumes.add(
          StorageVolumeInfo(
            mountpoint: mountpoint,
            totalBytes: total,
            freeBytes: free.clamp(0, total).toInt(),
            usedPercent: used.toDouble(),
          ),
        );
      }
    }

    TemperatureInfo? temperature;
    final rawTemperature = _asMap(json['temperature']);
    if (rawTemperature != null) {
      final label = rawTemperature['label'];
      final celsius = rawTemperature['celsius'];
      if (label is String &&
          celsius is num &&
          celsius.isFinite &&
          celsius > -20 &&
          celsius < 130) {
        temperature = TemperatureInfo(
          label: label,
          celsius: celsius.toDouble(),
        );
      }
    }

    BatteryInfo? battery;
    final rawBattery = _asMap(json['battery']);
    if (rawBattery != null) {
      final percent = _optionalInteger(rawBattery, 'percent');
      final charging = rawBattery['charging'];
      if (percent != null &&
          percent >= 0 &&
          percent <= 100 &&
          charging is bool) {
        battery = BatteryInfo(
          percent: percent,
          charging: charging,
          powerSource: _optionalString(rawBattery, 'power_source'),
        );
      }
    }

    final failures = <String>[];
    final rawFailures = json['failures'];
    if (rawFailures is List) {
      for (final item in rawFailures.take(16)) {
        final failure = _asMap(item);
        if (failure == null) continue;
        final source = failure['source'];
        final message = failure['message'];
        if (source is String && message is String) {
          failures.add('$source: $message');
        }
      }
    }

    return MachineSystemInfo(
      capturedAt:
          DateTime.tryParse(json['captured_at'] as String? ?? '') ??
          DateTime.now(),
      status: status,
      os: _optionalString(json, 'os'),
      osVersion: _optionalString(json, 'os_version'),
      architecture: _optionalString(json, 'architecture'),
      uptimeSeconds: _optionalInteger(json, 'uptime_seconds'),
      cpuModel: _optionalString(json, 'cpu_model'),
      cpuPhysicalCores: _optionalInteger(json, 'cpu_physical_cores'),
      cpuLogicalCores: _optionalInteger(json, 'cpu_logical_cores'),
      memoryTotalBytes: _optionalInteger(json, 'memory_total_bytes'),
      volumes: volumes,
      temperature: temperature,
      battery: battery,
      failures: failures,
    );
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  static int? _optionalInteger(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! num ||
        !value.isFinite ||
        value < 0 ||
        value > 9007199254740991) {
      return null;
    }
    return value.toInt();
  }
}
