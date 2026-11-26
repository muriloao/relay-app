enum WakeOnLanStatus { idle, sending, connecting, connected, timedOut, failed }

class WakeOnLanExecutionState {
  const WakeOnLanExecutionState({
    this.status = WakeOnLanStatus.idle,
    this.message,
    this.attempts = 0,
  });

  final WakeOnLanStatus status;
  final String? message;
  final int attempts;
}
