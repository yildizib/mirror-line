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

/// Folds a complete supplied set in Source sequence order. Exact duplicates are
/// harmless; gaps, differing payloads at one sequence, and invalid transitions
/// fail. Updates must form a contiguous prefix starting at sequence 1.
/// The bounded list is a complete supplied snapshot, not a lifetime or
/// production compaction limit. It is not authenticated by this function.
MainCallUpdateFold foldMainCallUpdates(
  RelayCallObservation incoming,
  List<Object> updates,
) {
  if (updates.length > maxMainCallUpdates) {
    throw const FormatException('Too many call updates');
  }
  incoming.encode();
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
    if (callId != incoming.callId) {
      throw const FormatException('Call update scope mismatch');
    }
    final prior = bySequence[sequence];
    if (prior != null && prior.$1 != canonical) {
      throw const FormatException('Conflicting call sequence');
    }
    bySequence[sequence] = (canonical, update);
  }

  final sequences = bySequence.keys.toList()..sort();
  for (var index = 0; index < sequences.length; index++) {
    if (sequences[index] != index + 1) {
      throw const FormatException('Missing call sequence');
    }
  }
  var number = incoming.number;
  var name = incoming.contactName;
  var status = 'ringing';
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
  return MainCallUpdateFold(
    callId: incoming.callId,
    number: number,
    contactName: name,
    status: status,
  );
}
