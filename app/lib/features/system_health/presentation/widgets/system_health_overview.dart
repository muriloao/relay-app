import 'package:material_ui/material_ui.dart';
import 'package:relay_app/app/theme/relay_theme.dart';

import '../../domain/entities/machine_system_info.dart';

class SystemHealthOverview extends StatelessWidget {
  const SystemHealthOverview({required this.info, super.key});

  final MachineSystemInfo? info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 600;
    final gap = compact ? 10.0 : 16.0;
    final width =
        (MediaQuery.sizeOf(context).width - (compact ? 56 : 80)) *
        (compact ? .5 : .31);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Saúde da máquina',
                style: theme.textTheme.titleMedium?.copyWith(fontSize: 13),
              ),
            ),
            if (info != null)
              Text(
                info!.status == 'ok'
                    ? 'Atualizada ${_time(info!.capturedAt)}'
                    : info!.status == 'error'
                    ? 'Falha na coleta'
                    : 'Dados parciais',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  color: info!.isPartial
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (info == null)
          _InfoCard(
            icon: Icons.devices_outlined,
            title: 'Informações do sistema',
            detail: 'Aguardando dados do agente conectado.',
            width: double.infinity,
          )
        else ...[
          Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              _InfoCard(
                icon: Icons.desktop_windows_outlined,
                title: info!.os ?? 'Sistema operacional',
                detail: _joinDetails([
                  info!.osVersion,
                  info!.architecture,
                  if (info!.uptimeSeconds != null)
                    'Ligado há ${_duration(info!.uptimeSeconds!)}',
                ]),
                width: width,
              ),
              _InfoCard(
                icon: Icons.memory_outlined,
                title: info!.cpuModel ?? 'Processador',
                detail: _joinDetails([
                  if (info!.cpuPhysicalCores != null)
                    '${info!.cpuPhysicalCores} núcleos físicos',
                  if (info!.cpuLogicalCores != null)
                    '${info!.cpuLogicalCores} processadores lógicos',
                  if (info!.memoryTotalBytes != null)
                    '${_gib(info!.memoryTotalBytes!)} GB de RAM',
                ]),
                width: width,
              ),
              if (info!.temperature != null)
                _InfoCard(
                  icon: Icons.device_thermostat_outlined,
                  title: 'Temperatura',
                  detail:
                      '${info!.temperature!.celsius.toStringAsFixed(0)} °C · ${info!.temperature!.label}',
                  width: width,
                ),
              if (info!.battery != null)
                _InfoCard(
                  icon: info!.battery!.charging
                      ? Icons.battery_charging_full_outlined
                      : Icons.battery_std_outlined,
                  title: 'Bateria · ${info!.battery!.percent}%',
                  detail: _joinDetails([
                    info!.battery!.charging ? 'Carregando' : null,
                    info!.battery!.powerSource,
                  ]),
                  width: width,
                ),
            ],
          ),
          if (info!.volumes.isNotEmpty) ...[
            const SizedBox(height: 14),
            _StorageCard(volumes: info!.volumes),
          ],
          if (info!.failures.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Alguns dados não puderam ser coletados: ${info!.failures.map((failure) => failure.split(':').first).join(', ')}.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.width,
  });

  final IconData icon;
  final String title;
  final String detail;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      constraints: const BoxConstraints(minHeight: 94),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RelayPalette.surface,
        border: Border.all(color: RelayPalette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                ),
                const SizedBox(height: 7),
                Text(
                  detail.isEmpty ? 'Não informado' : detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.volumes});

  final List<StorageVolumeInfo> volumes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 13),
      decoration: BoxDecoration(
        color: RelayPalette.surface,
        border: Border.all(color: RelayPalette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.storage_outlined,
                size: 17,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 9),
              Text('Armazenamento', style: theme.textTheme.bodyMedium),
            ],
          ),
          const SizedBox(height: 14),
          for (var index = 0; index < volumes.length; index++) ...[
            if (index > 0) const SizedBox(height: 14),
            _VolumeRow(volume: volumes[index]),
          ],
        ],
      ),
    );
  }
}

class _VolumeRow extends StatelessWidget {
  const _VolumeRow({required this.volume});

  final StorageVolumeInfo volume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final used = (volume.usedPercent / 100).clamp(0.0, 1.0);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                volume.mountpoint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ),
            Text(
              '${_gib(volume.freeBytes)} GB livres de ${_gib(volume.totalBytes)} GB',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            minHeight: 4,
            value: used,
            backgroundColor: const Color(0xFF283A30),
            valueColor: AlwaysStoppedAnimation<Color>(
              used >= .9 ? theme.colorScheme.error : theme.colorScheme.primary,
            ),
          ),
        ),
      ],
    );
  }
}

String _joinDetails(List<String?> values) =>
    values.whereType<String>().where((value) => value.isNotEmpty).join(' · ');

String _gib(int bytes) =>
    (bytes / (1024 * 1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',');

String _duration(int seconds) {
  final duration = Duration(seconds: seconds);
  final days = duration.inDays;
  final hours = duration.inHours.remainder(24);
  final minutes = duration.inMinutes.remainder(60);
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${minutes}min';
  return '${minutes}min';
}

String _time(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
