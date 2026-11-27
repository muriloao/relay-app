import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:relay_app/app/theme/relay_theme.dart';

import '../../../agent/domain/entities/agent_command.dart';
import '../../../agent/domain/entities/agent_connection_snapshot.dart';
import '../../../metrics/presentation/widgets/performance_overview.dart';
import '../../../media/presentation/pages/media_tab_page.dart';
import '../../../media/presentation/media_command_ui_state.dart';
import '../../../metrics/domain/entities/performance_sample.dart';
import '../../../system_health/presentation/widgets/system_health_overview.dart';
import '../../../pairing/domain/entities/pairing_payload.dart';
import '../../../pairing/domain/validators/ip_address_validator.dart';
import '../../domain/entities/machine_profile.dart';
import '../cubit/command_execution_state.dart';
import '../cubit/machine_cubit.dart';
import '../cubit/machine_state.dart';
import '../cubit/wake_on_lan_execution_state.dart';
import '../widgets/machine_drawer.dart';

class MachineHomePage extends StatelessWidget {
  const MachineHomePage({super.key});

  Future<void> _addMachine(BuildContext context) async {
    final raw = await context.push<String>('/pairing/scan');
    if (!context.mounted || raw == null) return;

    final PairingPayload payload;
    try {
      payload = PairingPayload.decode(raw);
    } on FormatException catch (error) {
      _showMessage(context, error.message);
      return;
    }

    final reviewedPayload = await context.push<PairingPayload>(
      '/pairing/review',
      extra: payload,
    );
    if (!context.mounted || reviewedPayload == null) return;

    final error = await context.read<MachineCubit>().addPairing(
      reviewedPayload,
    );
    if (!context.mounted || error == null) return;
    _showMessage(context, error);
  }

  Future<void> _editMachineIp(
    BuildContext context,
    MachineProfile profile,
  ) async {
    final controller = TextEditingController(text: profile.host);
    try {
      String? validationError;
      final host = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Editar IP de ${profile.name}'),
            content: TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Endereço IP',
                hintText: '192.168.1.10',
                errorText: validationError,
              ),
              onSubmitted: (_) {
                final value = normalizeIpAddress(controller.text);
                if (!isValidIpAddress(value)) {
                  setDialogState(
                    () => validationError = 'Informe um endereço IP válido.',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(value);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  final value = normalizeIpAddress(controller.text);
                  if (!isValidIpAddress(value)) {
                    setDialogState(
                      () => validationError = 'Informe um endereço IP válido.',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(value);
                },
                child: const Text('Salvar IP'),
              ),
            ],
          ),
        ),
      );
      if (!context.mounted || host == null) return;

      final cubit = context.read<MachineCubit>();
      final isSelected = cubit.state.selectedMachineId == profile.id;
      final willReconnect =
          isSelected && profile.host != normalizeIpAddress(host);
      final error = await cubit.updateMachineHost(profile.id, host);
      if (!context.mounted) return;
      _showMessage(
        context,
        error ??
            (willReconnect
                ? 'Endereço atualizado. Reconectando à máquina…'
                : 'Endereço IP atualizado.'),
      );
    } finally {
      controller.dispose();
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _requestPowerAction(BuildContext context, String action) async {
    final command = AgentCommand.create(
      type: AgentCommandType.power,
      action: action,
    );
    if (command.requiresConfirmation) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.warning_amber_outlined),
          title: Text(
            action == 'shutdown'
                ? 'Desligar computador?'
                : 'Reiniciar computador?',
          ),
          content: Text(
            action == 'shutdown'
                ? 'O computador será desligado e ficará offline. Salve o que estiver fazendo antes de continuar.'
                : 'O computador será reiniciado e ficará temporariamente offline. Salve o que estiver fazendo antes de continuar.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(action == 'shutdown' ? 'Desligar' : 'Reiniciar'),
            ),
          ],
        ),
      );
      if (!context.mounted || confirmed != true) return;
    }
    if (!context.mounted) return;
    await context.read<MachineCubit>().executeCommand(
      command,
      confirmed: command.requiresConfirmation,
    );
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<MachineCubit, MachineState>(
    builder: (context, state) {
      return Scaffold(
        drawer: MachineDrawer(
          state: state,
          onMachineSelected: (profileId) =>
              context.read<MachineCubit>().selectMachine(profileId),
          onEditMachine: (profile) => _editMachineIp(context, profile),
          onAddMachine: () => _addMachine(context),
        ),
        body: SafeArea(
          child: Center(
            child: Builder(
              builder: (pageContext) => ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: _buildBody(pageContext, state),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _buildBody(BuildContext context, MachineState state) {
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.pageError != null) {
      return _MessagePanel(
        icon: Icons.error_outline,
        title: 'Falha ao abrir o Relay',
        description: state.pageError!,
        actionLabel: 'Tentar novamente',
        onAction: () => context.read<MachineCubit>().loadProfiles(),
      );
    }
    if (state.profiles.isEmpty) {
      return _MessagePanel(
        icon: Icons.qr_code_scanner,
        title: 'Adicione seu primeiro computador',
        description:
            'Leia o QR Code exibido pelo agente no computador para parear.',
        actionLabel: 'Ler QR Code',
        onAction: () => _addMachine(context),
      );
    }

    final selected = state.selectedProfile;
    if (selected == null) {
      return const Center(child: Text('Selecione uma máquina.'));
    }
    return _MachineWorkspace(
      profile: selected,
      connection: state.connection,
      performanceHistory: state.performanceHistory,
      isHistoryLoading: state.isHistoryLoading,
      historyError: state.historyError,
      commandExecutions: state.commandExecutions,
      wakeOnLan: state.wakeOnLan,
      onRetry: () => context.read<MachineCubit>().reconnectSelected(),
      onWake: () => context.read<MachineCubit>().wakeSelectedMachine(),
      onPowerAction: (action) =>
          unawaited(_requestPowerAction(context, action)),
      onMediaCommand: (action, value) {
        final command = AgentCommand.create(
          type: AgentCommandType.media,
          action: action,
          value: value,
        );
        unawaited(context.read<MachineCubit>().executeCommand(command));
      },
      onOpenMachines: () => Scaffold.of(context).openDrawer(),
      onEditMachine: () => _editMachineIp(context, selected),
    );
  }
}

class _MachineWorkspace extends StatefulWidget {
  const _MachineWorkspace({
    required this.profile,
    required this.connection,
    required this.performanceHistory,
    required this.isHistoryLoading,
    required this.historyError,
    required this.commandExecutions,
    required this.wakeOnLan,
    required this.onRetry,
    required this.onWake,
    required this.onPowerAction,
    required this.onMediaCommand,
    required this.onOpenMachines,
    required this.onEditMachine,
  });

  final MachineProfile profile;
  final AgentConnectionSnapshot connection;
  final List<PerformanceSample> performanceHistory;
  final bool isHistoryLoading;
  final String? historyError;
  final Map<String, CommandExecutionState> commandExecutions;
  final WakeOnLanExecutionState wakeOnLan;
  final VoidCallback onRetry;
  final VoidCallback onWake;
  final ValueChanged<String> onPowerAction;
  final void Function(String action, double? value) onMediaCommand;
  final VoidCallback onOpenMachines;
  final VoidCallback onEditMachine;

  @override
  State<_MachineWorkspace> createState() => _MachineWorkspaceState();
}

class _MachineWorkspaceState extends State<_MachineWorkspace> {
  final PageController _pageController = PageController();
  int _selectedPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectPage(int page) {
    setState(() => _selectedPage = page);
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = MediaQuery.sizeOf(context).width < 600
        ? 18.0
        : 24.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 18, horizontalPadding, 8),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: OutlinedButton(
                  onPressed: widget.onOpenMachines,
                  style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    side: const BorderSide(color: RelayPalette.border),
                  ),
                  child: const Icon(Icons.menu, size: 18),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        _MachineStatusBadge(
                          connection: widget.connection,
                          wakePending:
                              widget.wakeOnLan.status ==
                                  WakeOnLanStatus.sending ||
                              widget.wakeOnLan.status ==
                                  WakeOnLanStatus.connecting,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            widget.profile.host,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  fontFamily: 'monospace',
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (widget.connection.status != AgentConnectionStatus.online)
                IconButton(
                  tooltip: 'Conectar novamente',
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              IconButton(
                tooltip: 'Editar endereço IP',
                onPressed: widget.onEditMachine,
                icon: const Icon(Icons.tune, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 22),
          _MachineTabs(selectedPage: _selectedPage, onSelected: _selectPage),
          const SizedBox(height: 8),
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const PageScrollPhysics(),
              onPageChanged: (page) => setState(() => _selectedPage = page),
              children: [
                _OverviewTab(
                  connection: widget.connection,
                  profile: widget.profile,
                  performanceHistory: widget.performanceHistory,
                  isHistoryLoading: widget.isHistoryLoading,
                  historyError: widget.historyError,
                  commandExecutions: widget.commandExecutions,
                  wakeOnLan: widget.wakeOnLan,
                  onRetry: widget.onRetry,
                  onWake: widget.onWake,
                  onPowerAction: widget.onPowerAction,
                ),
                MediaTabPage(
                  machineId: widget.profile.id,
                  connection: widget.connection,
                  mediaState: widget.connection.latestMediaState,
                  executions: _mediaExecutions(widget.commandExecutions),
                  onCommand: widget.onMediaCommand,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _ConnectionFooter(connection: widget.connection),
          _PageIndicator(selectedPage: _selectedPage, onSelected: _selectPage),
        ],
      ),
    );
  }
}

class _ConnectionFooter extends StatelessWidget {
  const _ConnectionFooter({required this.connection});

  final AgentConnectionSnapshot connection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = connection.status == AgentConnectionStatus.online;
    final remoteMachine = connection.machineName ?? 'Computador remoto';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RelayPalette.border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        spacing: 18,
        runSpacing: 10,
        children: [
          _FooterItem(
            icon: Icons.wifi_tethering,
            label: online ? 'Agente conectado' : 'Agente desconectado',
            color: online ? theme.colorScheme.primary : null,
          ),
          const _FooterItem(
            icon: Icons.shield_outlined,
            label: 'Conexão local e segura',
          ),
          _FooterItem(
            icon: Icons.desktop_windows_outlined,
            label: remoteMachine,
          ),
        ],
      ),
    );
  }
}

class _FooterItem extends StatelessWidget {
  const _FooterItem({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: foreground),
        const SizedBox(width: 7),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: foreground),
        ),
      ],
    );
  }
}

Map<String, MediaCommandUiState> _mediaExecutions(
  Map<String, CommandExecutionState> executions,
) {
  const actions = [
    'play_pause',
    'previous',
    'next',
    'set_volume',
    'toggle_mute',
  ];
  final mapped = <String, MediaCommandUiState>{};
  for (final action in actions) {
    final execution = executions['media:$action'];
    if (execution == null) continue;
    final status = switch (execution.status) {
      CommandExecutionStatus.sending => MediaCommandUiStatus.sending,
      CommandExecutionStatus.accepted => MediaCommandUiStatus.accepted,
      CommandExecutionStatus.failed => MediaCommandUiStatus.failed,
      _ => null,
    };
    if (status != null) {
      mapped[action] = MediaCommandUiState(status, message: execution.message);
    }
  }
  return mapped;
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.connection,
    required this.profile,
    required this.performanceHistory,
    required this.isHistoryLoading,
    required this.historyError,
    required this.commandExecutions,
    required this.wakeOnLan,
    required this.onRetry,
    required this.onWake,
    required this.onPowerAction,
  });

  final AgentConnectionSnapshot connection;
  final MachineProfile profile;
  final List<PerformanceSample> performanceHistory;
  final bool isHistoryLoading;
  final String? historyError;
  final Map<String, CommandExecutionState> commandExecutions;
  final WakeOnLanExecutionState wakeOnLan;
  final VoidCallback onRetry;
  final VoidCallback onWake;
  final ValueChanged<String> onPowerAction;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(0, 18, 0, 22),
    children: [
      if (connection.status != AgentConnectionStatus.online) ...[
        _ConnectionCard(connection: connection, onRetry: onRetry),
        const SizedBox(height: 22),
      ],
      PerformanceOverview(
        connection: connection,
        history: performanceHistory,
        isHistoryLoading: isHistoryLoading,
        historyError: historyError,
      ),
      const SizedBox(height: 28),
      SystemHealthOverview(info: connection.systemInfo),
      const SizedBox(height: 28),
      _EnergyControlsSection(
        connection: connection,
        profile: profile,
        executions: commandExecutions,
        wakeOnLan: wakeOnLan,
        onWake: onWake,
        onPowerAction: onPowerAction,
      ),
    ],
  );
}

class _MachineStatusBadge extends StatelessWidget {
  const _MachineStatusBadge({
    required this.connection,
    this.wakePending = false,
  });

  final AgentConnectionSnapshot connection;
  final bool wakePending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = connection.status == AgentConnectionStatus.online;
    final connecting =
        wakePending ||
        connection.status == AgentConnectionStatus.connecting ||
        connection.status == AgentConnectionStatus.authenticating;
    final label = online
        ? 'Online'
        : wakePending
        ? 'Iniciando'
        : connecting
        ? 'Conectando'
        : 'Offline';
    final color = online
        ? theme.colorScheme.primary
        : wakePending
        ? theme.colorScheme.primary
        : connection.status == AgentConnectionStatus.error
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        border: Border.all(color: color.withValues(alpha: .25)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (connecting) ...[
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
            ),
            const SizedBox(width: 7),
          ] else ...[
            Icon(Icons.circle, size: 7, color: color),
            const SizedBox(width: 7),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _MachineTabs extends StatelessWidget {
  const _MachineTabs({required this.selectedPage, required this.onSelected});

  final int selectedPage;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.tune_rounded, 'Visão geral', '01'),
      (Icons.headphones_rounded, 'Mídia', '02'),
    ];
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: RelayPalette.border)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < items.length; index++)
            _MachineTab(
              icon: items[index].$1,
              label: items[index].$2,
              number: items[index].$3,
              selected: selectedPage == index,
              onPressed: () => onSelected(index),
            ),
        ],
      ),
    );
  }
}

class _MachineTab extends StatelessWidget {
  const _MachineTab({
    required this.icon,
    required this.label,
    required this.number,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String number;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.only(right: 22),
      child: InkWell(
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 13),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
              const SizedBox(width: 12),
              Text(
                number,
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.selectedPage, required this.onSelected});

  final int selectedPage;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Visão geral',
          onPressed: selectedPage == 0 ? null : () => onSelected(0),
          icon: const Icon(Icons.chevron_left),
          visualDensity: VisualDensity.compact,
        ),
        for (var index = 0; index < 2; index++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: selectedPage == index ? 18 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: selectedPage == index
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: .5),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        IconButton(
          tooltip: 'Mídia',
          onPressed: selectedPage == 1 ? null : () => onSelected(1),
          icon: const Icon(Icons.chevron_right),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

class _EnergyControlsSection extends StatelessWidget {
  const _EnergyControlsSection({
    required this.connection,
    required this.profile,
    required this.executions,
    required this.wakeOnLan,
    required this.onWake,
    required this.onPowerAction,
  });

  final AgentConnectionSnapshot connection;
  final MachineProfile? profile;
  final Map<String, CommandExecutionState> executions;
  final WakeOnLanExecutionState wakeOnLan;
  final VoidCallback onWake;
  final ValueChanged<String> onPowerAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = connection.status == AgentConnectionStatus.online;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Controle de energia',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Text(
              'Ações no computador',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final columns = compact ? 2 : 5;
            final spacing = compact ? 10.0 : 14.0;
            final tileWidth =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: _powerActions
                  .map((action) {
                    final execution = executions['power:${action.id}'];
                    final supported = connection.supportsPowerAction(action.id);
                    final wake = action.id == 'wake';
                    final wakeSupported =
                        RegExp(r'^(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$')
                            .hasMatch(profile?.mac ?? '') &&
                        !kIsWeb;
                    final wakeBusy =
                        wakeOnLan.status == WakeOnLanStatus.sending ||
                        wakeOnLan.status == WakeOnLanStatus.connecting;
                    final sending = wake
                        ? wakeBusy
                        : execution?.status == CommandExecutionStatus.sending;
                    return _EnergyActionItem(
                      width: wake && compact ? constraints.maxWidth : tileWidth,
                      height: wake && compact
                          ? 85
                          : compact
                          ? 95
                          : 115,
                      horizontal: wake && compact,
                      action: action,
                      online: online,
                      supported: wake ? wakeSupported : supported,
                      enabled: wake
                          ? !online && wakeSupported && !wakeBusy
                          : online && supported,
                      busy: sending,
                      execution: execution,
                      wakeOnLan: wake ? wakeOnLan : null,
                      onPressed: wake ? onWake : () => onPowerAction(action.id),
                    );
                  })
                  .toList(growable: false),
            );
          },
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(
              Icons.shield_outlined,
              size: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 7),
            Text(
              'Desligar e reiniciar exigem confirmação.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (!online) ...[
          const SizedBox(height: 12),
          Text(
            'As demais ações de energia exigem conexão com a máquina.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _EnergyActionItem extends StatelessWidget {
  const _EnergyActionItem({
    required this.width,
    required this.height,
    required this.horizontal,
    required this.action,
    required this.online,
    required this.supported,
    required this.enabled,
    required this.busy,
    required this.execution,
    this.wakeOnLan,
    required this.onPressed,
  });

  final double width;
  final double height;
  final bool horizontal;
  final _PowerAction action;
  final bool online;
  final bool supported;
  final bool enabled;
  final bool busy;
  final CommandExecutionState? execution;
  final WakeOnLanExecutionState? wakeOnLan;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = wakeOnLan == null
        ? switch (execution?.status) {
            CommandExecutionStatus.accepted => 'Aceito pelo agente.',
            CommandExecutionStatus.transitionUnconfirmed =>
              'Transição não confirmada. Verifique a máquina.',
            CommandExecutionStatus.failed => execution?.message,
            _ => null,
          }
        : switch (wakeOnLan!.status) {
            WakeOnLanStatus.connecting => wakeOnLan!.message,
            WakeOnLanStatus.connected => wakeOnLan!.message,
            WakeOnLanStatus.timedOut => wakeOnLan!.message,
            WakeOnLanStatus.failed => wakeOnLan!.message,
            _ => null,
          };
    final statusColor =
        execution?.status == CommandExecutionStatus.failed ||
            wakeOnLan?.status == WakeOnLanStatus.failed ||
            wakeOnLan?.status == WakeOnLanStatus.timedOut
        ? theme.colorScheme.error
        : wakeOnLan?.status == WakeOnLanStatus.connected
        ? theme.colorScheme.primary
        : execution?.status == CommandExecutionStatus.transitionUnconfirmed
        ? theme.colorScheme.secondary
        : theme.colorScheme.onSurfaceVariant;

    return SizedBox(
      width: width,
      child: Column(
        children: [
          _EnergyActionTile(
            width: width,
            height: height,
            enabled: enabled,
            busy: busy,
            highlight: action.id == 'wake',
            horizontal: horizontal,
            icon: action.icon,
            label: busy
                ? wakeOnLan?.status == WakeOnLanStatus.connecting
                      ? 'Conectando…'
                      : 'Enviando…'
                : action.label,
            subtitle: action.subtitle,
            onPressed: onPressed,
          ),
          if (status != null) ...[
            const SizedBox(height: 8),
            Text(
              status,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(color: statusColor),
            ),
          ] else if ((action.id == 'wake' && !supported) ||
              action.id == 'sleep' ||
              (online && !supported)) ...[
            const SizedBox(height: 8),
            Text(
              action.id == 'wake'
                  ? kIsWeb
                        ? 'Wake-on-LAN está disponível apenas no app instalado'
                        : 'Endereço MAC inválido no cadastro'
                  : 'Indisponível neste agente',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PowerAction {
  const _PowerAction(this.id, this.label, this.icon, {this.subtitle});

  final String id;
  final String label;
  final IconData icon;
  final String? subtitle;
}

const _powerActions = [
  _PowerAction(
    'wake',
    'Ligar',
    Icons.power_settings_new_outlined,
    subtitle: 'Wake-on-LAN',
  ),
  _PowerAction('shutdown', 'Desligar', Icons.power_settings_new_outlined),
  _PowerAction('sleep', 'Suspender', Icons.dark_mode_outlined),
  _PowerAction('lock', 'Bloquear', Icons.lock_outline),
  _PowerAction('restart', 'Reiniciar', Icons.restart_alt),
];

class _EnergyActionTile extends StatelessWidget {
  const _EnergyActionTile({
    required this.width,
    required this.height,
    required this.enabled,
    required this.busy,
    required this.highlight,
    required this.horizontal,
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onPressed,
  });

  final double width;
  final double height;
  final bool enabled;
  final bool busy;
  final bool highlight;
  final bool horizontal;
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const iconForeground = RelayPalette.mutedForeground;
    final highlighted = enabled && highlight;

    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: highlighted
            ? Color.lerp(RelayPalette.surface, RelayPalette.primary, .07)
            : RelayPalette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: highlighted
                ? RelayPalette.primary.withValues(alpha: .28)
                : RelayPalette.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Opacity(
          opacity: enabled ? 1 : .55,
          child: InkWell(
            onTap: enabled && !busy ? onPressed : null,
            child: horizontal
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildIcon(iconForeground, highlighted),
                      const SizedBox(width: 12),
                      Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: highlighted
                              ? RelayPalette.primary
                              : RelayPalette.foreground,
                          fontSize: 13,
                        ),
                      ),
                      if (subtitle case final subtitle?) ...[
                        const SizedBox(width: 6),
                        Text(
                          subtitle,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildIcon(iconForeground, highlighted),
                      const SizedBox(height: 14),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: highlighted
                              ? RelayPalette.primary
                              : RelayPalette.foreground,
                          fontSize: 13,
                        ),
                      ),
                      if (subtitle case final subtitle?) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildIcon(Color iconForeground, bool highlighted) => busy
      ? SizedBox(
          width: 23,
          height: 23,
          child: CircularProgressIndicator(
            strokeWidth: 1.6,
            color: iconForeground,
          ),
        )
      : Icon(
          icon,
          size: 24,
          color: highlighted ? RelayPalette.primary : iconForeground,
        );
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.connection, required this.onRetry});

  final AgentConnectionSnapshot connection;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = connection.status;
    final (label, icon, color) = switch (status) {
      AgentConnectionStatus.online => (
        'Conectado e autenticado',
        Icons.check_circle_outline,
        theme.colorScheme.primary,
      ),
      AgentConnectionStatus.connecting => (
        'Conectando ao agente…',
        Icons.sync,
        theme.colorScheme.secondary,
      ),
      AgentConnectionStatus.authenticating => (
        'Autenticando…',
        Icons.lock_outline,
        theme.colorScheme.secondary,
      ),
      AgentConnectionStatus.error => (
        'Não foi possível conectar',
        Icons.error_outline,
        theme.colorScheme.error,
      ),
      AgentConnectionStatus.disconnected => (
        'Desconectado',
        Icons.cloud_off_outlined,
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label, style: theme.textTheme.titleMedium),
                ),
                if (status == AgentConnectionStatus.connecting ||
                    status == AgentConnectionStatus.authenticating)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            if (connection.machineName != null) ...[
              const SizedBox(height: 12),
              Text('Agente: ${connection.machineName}'),
            ],
            if (connection.statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                connection.statusMessage!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: status == AgentConnectionStatus.error
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (status == AgentConnectionStatus.error ||
                status == AgentConnectionStatus.disconnected) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Conectar novamente'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({
    required this.icon,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 44, color: theme.colorScheme.primary),
              const SizedBox(height: 20),
              Text(
                title,
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.qr_code_scanner),
                label: Text(actionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
