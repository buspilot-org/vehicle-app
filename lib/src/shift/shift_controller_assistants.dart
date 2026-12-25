part of 'shift_controller.dart';

/// Riding along (buspilot-org/server#35): the running shifts an assistant can
/// join, and who rides along on the driver's own shift.
extension ShiftControllerAssistants on ShiftController {
  /// The operator's running shifts to join.
  Future<List<JoinableShift>> shiftsToJoin() => api.shiftsToJoin(setup.operatorId);

  /// The code for assistants of the open shift; null when it is over.
  Future<JoinCode?> joinCode() async {
    final s = shift;
    return s == null ? null : JoinCode(s.id, await api.joinCode(s.id));
  }

  /// Reads [assistants] when the driver's shift is read: right away after
  /// someone joined or left while the engine's stream is there. Without an
  /// answer the last ones stay.
  Future<void> readAssistants() async {
    final s = shift;
    if (s == null || crewRole != CrewRole.driver || api.userId == null) return;
    final read = ++_assistantReads;
    try {
      final now = await api.assistants(s.id);
      if (_disposed || read != _assistantReads || shift?.id != s.id || listEquals(now, assistants)) return;
      assistants = now;
      _changed();
    } on ShiftApiException {
      // No signal: at the next read of the shift.
    }
  }

  /// Takes [assistant] off the driver's shift.
  Future<void> removeAssistant(ShiftAssistant assistant) async {
    final s = shift;
    if (s == null) return;
    await api.removeAssistant(s.id, assistant.userId);
    if (_disposed || shift?.id != s.id) return;
    // An answer from before the removal would bring them back.
    _assistantReads++;
    assistants = [
      for (final a in assistants)
        if (a.userId != assistant.userId) a,
    ];
    _changed();
  }
}
