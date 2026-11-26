import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../agent/domain/entities/agent_command.dart';
import '../../../agent/domain/entities/agent_command_result.dart';
import '../../../agent/domain/entities/agent_connection_snapshot.dart';
import '../../../agent/domain/repositories/agent_gateway.dart';
import '../../../agent/domain/usecases/execute_agent_command.dart';
import '../../../metrics/domain/usecases/load_performance_history.dart';
import '../../../metrics/domain/usecases/save_performance_sample.dart';
import '../../../pairing/domain/entities/pairing_payload.dart';
import '../../domain/entities/machine_profile.dart';
import '../../domain/usecases/load_machine_profiles.dart';
import '../../domain/usecases/read_machine_token.dart';
import '../../domain/usecases/save_machine_pairing.dart';
import '../../domain/usecases/update_machine_profile.dart';
import '../../../wake_on_lan/domain/usecases/wake_machine.dart';
import 'command_execution_state.dart';
import 'machine_state.dart';
import 'wake_on_lan_execution_state.dart';

class MachineCubit extends Cubit<MachineState> {
  static const _wakeConnectionTimeout = Duration(seconds: 90);
  static const _wakeRetryInterval = Duration(seconds: 3);

  MachineCubit({
    required LoadMachineProfiles loadMachineProfiles,
    required SaveMachinePairing saveMachinePairing,
    required UpdateMachineProfile updateMachineProfile,
    required ReadMachineToken readMachineToken,
    required ExecuteAgentCommand executeAgentCommand,
    required LoadPerformanceHistory loadPerformanceHistory,
    required SavePerformanceSample savePerformanceSample,
    required AgentGateway agentGateway,
    required WakeMachine wakeMachine,
  }) : this._(
         loadMachineProfiles,
         saveMachinePairing,
         updateMachineProfile,
         readMachineToken,
         executeAgentCommand,
         loadPerformanceHistory,
         savePerformanceSample,
         agentGateway,
         wakeMachine,
       );

  MachineCubit._(
    this._loadMachineProfiles,
    this._saveMachinePairing,
    this._updateMachineProfile,
    this._readMachineToken,
    this._executeAgentCommand,
    this._loadPerformanceHistory,
    this._savePerformanceSample,
    this._agentGateway,
    this._wakeMachine,
  ) : super(MachineState(connection: _agentGateway.snapshot)) {
    _connectionSubscription = _agentGateway.updates.listen(
      _handleConnectionUpdate,
    );
  }

  final LoadMachineProfiles _loadMachineProfiles;
  final SaveMachinePairing _saveMachinePairing;
  final UpdateMachineProfile _updateMachineProfile;
  final ReadMachineToken _readMachineToken;
  final ExecuteAgentCommand _executeAgentCommand;
  final LoadPerformanceHistory _loadPerformanceHistory;
  final SavePerformanceSample _savePerformanceSample;
  final AgentGateway _agentGateway;
  final WakeMachine _wakeMachine;
  final Map<String, DateTime> _lastRecordedAt = {};
  Future<void> _historyWriteQueue = Future<void>.value();
  String? _telemetryProfileId;
  int _wakeAttemptId = 0;
  late final StreamSubscription<AgentConnectionSnapshot>
  _connectionSubscription;

  Future<void> loadProfiles() async {
    emit(state.copyWith(isLoading: true, clearPageError: true));
    try {
      final profiles = await _loadMachineProfiles();
      emit(
        state.copyWith(
          profiles: profiles,
          selectedMachineId: profiles.isEmpty ? null : profiles.first.id,
          clearSelectedMachine: profiles.isEmpty,
          isLoading: false,
          clearPageError: true,
        ),
      );
      if (profiles.isNotEmpty) {
        await _loadHistory(profiles.first.id);
      }
      if (profiles.isNotEmpty) await _connect(profiles.first);
    } catch (error) {
      emit(
        state.copyWith(
          isLoading: false,
          pageError: 'Não foi possível abrir as máquinas salvas: $error',
        ),
      );
    }
  }

  Future<void> selectMachine(String profileId) async {
    MachineProfile? profile;
    for (final item in state.profiles) {
      if (item.id == profileId) {
        profile = item;
        break;
      }
    }
    if (profile == null || state.selectedMachineId == profile.id) return;

    _wakeAttemptId++;
    await _agentGateway.disconnect();
    if (isClosed) return;
    emit(
      state.copyWith(
        selectedMachineId: profile.id,
        performanceHistory: const [],
        isHistoryLoading: true,
        clearHistoryError: true,
        wakeOnLan: const WakeOnLanExecutionState(),
      ),
    );
    await _loadHistory(profile.id);
    await _connect(profile);
  }

  Future<String?> addPairing(PairingPayload pairing) async {
    try {
      _wakeAttemptId++;
      final profile = await _saveMachinePairing(pairing);
      emit(
        state.copyWith(
          profiles: [...state.profiles, profile],
          selectedMachineId: profile.id,
          performanceHistory: const [],
          isHistoryLoading: true,
          clearPageError: true,
          wakeOnLan: const WakeOnLanExecutionState(),
        ),
      );
      await _loadHistory(profile.id);
      await _connect(profile);
      return null;
    } catch (error) {
      return 'Não foi possível salvar o pareamento: $error';
    }
  }

  Future<String?> updateMachineHost(String profileId, String host) async {
    final index = state.profiles.indexWhere(
      (profile) => profile.id == profileId,
    );
    if (index < 0) return 'A máquina selecionada não foi encontrada.';

    final currentProfile = state.profiles[index];
    final selected = state.selectedMachineId == profileId;
    if (selected && currentProfile.host != host) _wakeAttemptId++;

    final MachineProfile updatedProfile;
    try {
      updatedProfile = await _updateMachineProfile(
        currentProfile.copyWith(host: host),
      );
    } catch (error) {
      return 'Não foi possível atualizar o endereço IP: $error';
    }
    if (isClosed) return null;

    final profiles = List<MachineProfile>.of(state.profiles);
    final currentIndex = profiles.indexWhere(
      (profile) => profile.id == profileId,
    );
    if (currentIndex < 0) return 'A máquina não está mais cadastrada.';
    profiles[currentIndex] = updatedProfile;
    emit(state.copyWith(profiles: profiles));

    if (state.selectedMachineId == profileId &&
        currentProfile.host != updatedProfile.host) {
      _wakeAttemptId++;
      await _agentGateway.disconnect();
      if (isClosed || state.selectedMachineId != profileId) return null;
      emit(
        state.copyWith(
          connection: const AgentConnectionSnapshot(
            status: AgentConnectionStatus.connecting,
          ),
          wakeOnLan: const WakeOnLanExecutionState(),
        ),
      );
      await _connect(updatedProfile);
    }
    return null;
  }

  Future<void> reconnectSelected() async {
    final profile = state.selectedProfile;
    if (profile == null) return;
    _wakeAttemptId++;
    if (state.wakeOnLan.status == WakeOnLanStatus.connecting) {
      emit(state.copyWith(wakeOnLan: const WakeOnLanExecutionState()));
    }
    await _connect(profile);
  }

  Future<void> wakeSelectedMachine() async {
    final profile = state.selectedProfile;
    if (profile == null ||
        state.connection.status == AgentConnectionStatus.online ||
        state.wakeOnLan.status == WakeOnLanStatus.sending ||
        state.wakeOnLan.status == WakeOnLanStatus.connecting) {
      return;
    }
    final attemptId = ++_wakeAttemptId;
    emit(
      state.copyWith(
        wakeOnLan: const WakeOnLanExecutionState(
          status: WakeOnLanStatus.sending,
        ),
      ),
    );
    try {
      await _wakeMachine(profile.mac);
    } catch (error) {
      if (!_isCurrentWakeAttempt(attemptId, profile.id)) return;
      emit(
        state.copyWith(
          wakeOnLan: WakeOnLanExecutionState(
            status: WakeOnLanStatus.failed,
            message: 'Não foi possível enviar o pacote Wake-on-LAN: $error',
          ),
        ),
      );
      return;
    }

    if (!_isCurrentWakeAttempt(attemptId, profile.id)) return;
    final deadline = DateTime.now().add(_wakeConnectionTimeout);
    var attempts = 0;
    emit(
      state.copyWith(
        wakeOnLan: const WakeOnLanExecutionState(
          status: WakeOnLanStatus.connecting,
          message: 'Pacote enviado. Aguardando o agente voltar online…',
        ),
      ),
    );

    while (_isCurrentWakeAttempt(attemptId, profile.id) &&
        DateTime.now().isBefore(deadline)) {
      attempts++;
      emit(
        state.copyWith(
          wakeOnLan: WakeOnLanExecutionState(
            status: WakeOnLanStatus.connecting,
            attempts: attempts,
            message: attempts == 1
                ? 'Pacote enviado. Conectando ao agente…'
                : 'Aguardando a máquina iniciar (tentativa $attempts)…',
          ),
        ),
      );

      await _connect(profile);
      if (!_isCurrentWakeAttempt(attemptId, profile.id)) return;
      if (_agentGateway.snapshot.status == AgentConnectionStatus.online) {
        _markWakeConnected(profile.id);
        return;
      }

      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      await Future<void>.delayed(
        remaining < _wakeRetryInterval ? remaining : _wakeRetryInterval,
      );
    }

    if (!_isCurrentWakeAttempt(attemptId, profile.id)) return;
    if (_agentGateway.snapshot.status == AgentConnectionStatus.online) {
      _markWakeConnected(profile.id);
    } else {
      emit(
        state.copyWith(
          wakeOnLan: WakeOnLanExecutionState(
            status: WakeOnLanStatus.timedOut,
            attempts: attempts,
            message:
                'Não foi possível conectar após $attempts tentativas. Verifique o WoL e a rede e tente novamente.',
          ),
        ),
      );
    }
  }

  bool _isCurrentWakeAttempt(int attemptId, String machineId) =>
      !isClosed &&
      _wakeAttemptId == attemptId &&
      state.selectedMachineId == machineId;

  void _markWakeConnected(String machineId) {
    if (isClosed || state.selectedMachineId != machineId) return;
    _wakeAttemptId++;
    emit(
      state.copyWith(
        wakeOnLan: const WakeOnLanExecutionState(
          status: WakeOnLanStatus.connected,
          message: 'Máquina reconectada.',
        ),
      ),
    );
  }

  Future<void> _loadHistory(String machineId) async {
    try {
      final history = await _loadPerformanceHistory(machineId);
      if (isClosed || state.selectedMachineId != machineId) return;
      emit(
        state.copyWith(
          performanceHistory: history,
          isHistoryLoading: false,
          clearHistoryError: true,
        ),
      );
      if (history.isNotEmpty) {
        _lastRecordedAt[machineId] = history.last.capturedAt;
      }
    } catch (error) {
      if (isClosed || state.selectedMachineId != machineId) return;
      emit(
        state.copyWith(
          isHistoryLoading: false,
          historyError: 'Não foi possível ler o histórico local: $error',
        ),
      );
    }
  }

  void _handleConnectionUpdate(AgentConnectionSnapshot connection) {
    if (isClosed) return;
    if (connection.status == AgentConnectionStatus.online &&
        state.wakeOnLan.status == WakeOnLanStatus.connecting) {
      _wakeAttemptId++;
      emit(
        state.copyWith(
          connection: connection,
          wakeOnLan: const WakeOnLanExecutionState(
            status: WakeOnLanStatus.connected,
            message: 'Máquina reconectada.',
          ),
        ),
      );
    } else {
      emit(state.copyWith(connection: connection));
    }

    final sample = connection.latestMetrics;
    final machineId = _telemetryProfileId;
    if (sample == null || machineId == null) return;
    if (_lastRecordedAt[machineId] == sample.capturedAt) return;
    _lastRecordedAt[machineId] = sample.capturedAt;

    if (state.selectedMachineId == machineId) {
      final updatedHistory = [...state.performanceHistory, sample];
      emit(
        state.copyWith(
          performanceHistory: updatedHistory.length > 60
              ? updatedHistory.sublist(updatedHistory.length - 60)
              : updatedHistory,
          clearHistoryError: true,
        ),
      );
    }

    _historyWriteQueue = _historyWriteQueue
        .then((_) => _savePerformanceSample(machineId, sample))
        .catchError((Object error) {
          if (!isClosed && state.selectedMachineId == machineId) {
            emit(
              state.copyWith(
                historyError:
                    'Não foi possível salvar o histórico local: $error',
              ),
            );
          }
        });
  }

  Future<void> executeCommand(
    AgentCommand command, {
    bool confirmed = false,
  }) async {
    final commandKey = '${command.type.name}:${command.action}';
    final currentExecution = state.commandExecutions[commandKey];
    if (currentExecution?.status == CommandExecutionStatus.sending) return;

    if (command.requiresConfirmation && !confirmed) {
      final result = await _executeAgentCommand(command);
      if (isClosed) return;
      _updateCommandExecution(
        commandKey,
        CommandExecutionState(
          requestId: command.id,
          status: result.failure == AgentCommandFailure.confirmationRequired
              ? CommandExecutionStatus.awaitingConfirmation
              : CommandExecutionStatus.failed,
          message: _commandMessage(result),
        ),
      );
      return;
    }

    _updateCommandExecution(
      commandKey,
      CommandExecutionState(
        requestId: command.id,
        status: CommandExecutionStatus.sending,
      ),
    );

    final result = await _executeAgentCommand(command, confirmed: confirmed);
    if (isClosed) return;
    _updateCommandExecution(
      commandKey,
      CommandExecutionState(
        requestId: result.requestId,
        status: result.accepted
            ? CommandExecutionStatus.accepted
            : result.transitionUnconfirmed
            ? CommandExecutionStatus.transitionUnconfirmed
            : CommandExecutionStatus.failed,
        message: result.accepted ? null : _commandMessage(result),
      ),
    );
  }

  void _updateCommandExecution(
    String commandKey,
    CommandExecutionState execution,
  ) {
    final commandExecutions = Map<String, CommandExecutionState>.of(
      state.commandExecutions,
    )..[commandKey] = execution;
    emit(state.copyWith(commandExecutions: commandExecutions));
  }

  String? _commandMessage(AgentCommandResult result) {
    if (result.transitionUnconfirmed) return result.message;
    return switch (result.failure) {
      AgentCommandFailure.confirmationRequired =>
        'Este comando exige confirmação.',
      AgentCommandFailure.connectionRequired =>
        'Conecte-se à máquina para enviar comandos.',
      AgentCommandFailure.capabilityUnavailable =>
        'O agente não oferece suporte a este comando.',
      AgentCommandFailure.invalidCommand =>
        result.message ?? 'O comando ou seus parâmetros são inválidos.',
      AgentCommandFailure.timeout =>
        result.message ?? 'O agente não confirmou o comando dentro do prazo.',
      AgentCommandFailure.transport =>
        result.message ?? 'A conexão foi perdida antes da confirmação.',
      AgentCommandFailure.agentRejected =>
        result.message ?? 'O agente não conseguiu executar o comando.',
      null => null,
    };
  }

  Future<void> _connect(MachineProfile profile) async {
    try {
      final token = await _readMachineToken(profile.id);
      if (isClosed || state.selectedMachineId != profile.id) return;
      _telemetryProfileId = profile.id;
      await _agentGateway.connect(profile, token);
    } catch (error) {
      if (isClosed) return;
      emit(
        state.copyWith(
          connection: AgentConnectionSnapshot(
            status: AgentConnectionStatus.error,
            statusMessage: 'Não foi possível abrir o perfil: $error',
          ),
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    _wakeAttemptId++;
    await _connectionSubscription.cancel();
    await _historyWriteQueue;
    return super.close();
  }
}
