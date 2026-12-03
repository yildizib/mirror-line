import 'dart:convert';

import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';

/// Maximum entries in one supplied snapshot, including duplicates.
const maxMainCallUpdates = 64;

/// An in-memory result; no authorization, persistence, or delivery is implied.
final class MainCallUpdateFold {
  const MainCallUpdateFold({
    required this.callId,
    required this.number,
    required this.contactName,
    required this.status,
  });

  final String callId;
  final String number;
  final String contactName;
  final String status;
}

/// Pure in-memory checkpoint. It has no durable replay or authorization proof.
final class MainCallFoldCheckpoint {
  const MainCallFoldCheckpoint._(this.state, this.lastSequence);
  final MainCallUpdateFold state;
  final int lastSequence;
}

/// Creates the initial state from a validated incoming sequence-zero DTO.
MainCallFoldCheckpoint beginMainCallFold(RelayCallObservation incoming) {
  incoming.encode();
  return MainCallFoldCheckpoint._(
    MainCallUpdateFold(
      callId: incoming.callId,
      number: incoming.number,
      contactName: incoming.contactName,
      status: 'ringing',
    ),
    0,
  );
}

/// Reconstructs a validated materialization. This performs no authentication
/// or replay verification; callers must verify ciphertext and scope first.
MainCallFoldCheckpoint restoreMainCallFold({
  required RelayCallObservation incoming,
  required int lastSequence,
  required String callId,
  required String number,
  required String contactName,
  required String status,
}) {
  incoming.encode();
  if (callId != incoming.callId ||
      lastSequence < 0 ||
      lastSequence > maxCallUpdateSequence ||
      number.length > 128 ||
      contactName.length > 256 ||
      !{'ringing', 'answered', 'missed', 'ended'}.contains(status) ||
      (lastSequence == 0 &&
          (status != 'ringing' ||
              number != incoming.number ||
              contactName != incoming.contactName))) {
    throw const FormatException('Invalid restored call checkpoint');
  }
  return MainCallFoldCheckpoint._(
    MainCallUpdateFold(
      callId: callId,
      number: number,
      contactName: contactName,
      status: status,
    ),
    lastSequence,
  );
}

/// Advances a previously produced checkpoint with a complete contiguous batch.
/// Updates already represented by the checkpoint are rejected; durable replay
/// evidence, authentication and checkpoint persistence are caller duties.
MainCallFoldCheckpoint advanceMainCallFold(
  MainCallFoldCheckpoint checkpoint,
  List<Object> updates,
) {
  if (updates.length > maxMainCallUpdates) {
    throw const FormatException('Too many call updates');
  }
  final bySequence = <int, (String, Object)>{};
  for (final update in updates) {
    final (sequence, callId, canonical) = switch (update) {
      RelayCallStatus value => (
        value.sequence,
        value.callId,
        'status:${base64Encode(value.encode())}',
      ),
      RelayCallInfo value => (
        value.sequence,
        value.callId,
        'info:${base64Encode(value.encode())}',
      ),
      _ => throw const FormatException('Unsupported call update'),
    };
    if (callId != checkpoint.state.callId) {
      throw const FormatException('Call update scope mismatch');
    }
    if (sequence <= checkpoint.lastSequence) {
      throw const FormatException('Call sequence already checkpointed');
    }
    final prior = bySequence[sequence];
    if (prior != null && prior.$1 != canonical) {
      throw const FormatException('Conflicting call sequence');
    }
    bySequence[sequence] = (canonical, update);
  }

  final sequences = bySequence.keys.toList()..sort();
  for (var index = 0; index < sequences.length; index++) {
    if (sequences[index] != checkpoint.lastSequence + index + 1) {
      throw const FormatException('Missing call sequence');
    }
  }
  var number = checkpoint.state.number;
  var name = checkpoint.state.contactName;
  var status = checkpoint.state.status;
  for (final sequence in sequences) {
    final update = bySequence[sequence]!.$2;
    if (update is RelayCallInfo) {
      number = update.number ?? number;
      name = update.contactName ?? name;
    } else if (update is RelayCallStatus) {
      final next = update.status;
      final allowed =
          next == status ||
          (status == 'ringing' &&
              (next == 'answered' || next == 'missed' || next == 'ended')) ||
          (status == 'answered' && next == 'ended');
      if (!allowed) throw const FormatException('Invalid call transition');
      status = next;
    }
  }
  return MainCallFoldCheckpoint._(
    MainCallUpdateFold(
      callId: checkpoint.state.callId,
      number: number,
      contactName: name,
      status: status,
    ),
    sequences.isEmpty ? checkpoint.lastSequence : sequences.last,
  );
}

/// Folds a complete supplied set in Source sequence order. Exact duplicates are
/// harmless; gaps, differing payloads at one sequence, and invalid transitions
/// fail. Updates must form a contiguous prefix starting at sequence 1.
/// The bounded list is a complete supplied snapshot, not a lifetime or
/// production compaction limit. It is not authenticated by this function.
MainCallUpdateFold foldMainCallUpdates(
  RelayCallObservation incoming,
  List<Object> updates,
) => advanceMainCallFold(beginMainCallFold(incoming), updates).state;
