import '../models/ssh_failure.dart';

sealed class TerminalSessionState {
  const TerminalSessionState();
}

final class SessionStarting extends TerminalSessionState {
  const SessionStarting();
}

final class SessionRunning extends TerminalSessionState {
  const SessionRunning();
}

final class SessionClosed extends TerminalSessionState {
  const SessionClosed({this.exitCode});
  final int? exitCode;
}

final class SessionFailed extends TerminalSessionState {
  const SessionFailed(this.failure);
  final SshFailure failure;
}
