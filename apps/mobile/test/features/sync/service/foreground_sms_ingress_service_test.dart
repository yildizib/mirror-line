import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/domain/source_sms_transport.dart';
import 'package:mirrorline/features/sync/facade/native_event_ingress_facade.dart';
import 'package:mirrorline/features/sync/service/foreground_sms_ingress_service.dart';
import 'package:mirrorline/features/sync/service/source_sms_transport_service.dart';

class _Native implements NativeEventIngressFacade {
  final starts = <String>[];
  final stops = <String>[];
  bool fail = false;
  int failingStops = 0;
  @override
  Future<bool> startForegroundSms(String epoch) async {
    starts.add(epoch);
    if (fail) throw StateError('permission');
    return true;
  }

  @override
  Future<void> stopForegroundSms(String epoch) async {
    stops.add(epoch);
    if (failingStops > 0) {
      failingStops--;
      throw StateError('stop failed');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Selection implements SourceSmsTransportService {
  final changes = StreamController<void>.broadcast(sync: true);
  final sessions = StreamController<void>.broadcast(sync: true);
  bool failAfterStart = false;
  bool failFence = false;
  int reads = 0;
  @override
  bool get isChanging {
    if (failFence) throw StateError('local fence failed');
    return false;
  }

  @override
  Stream<void> get selectionChanges => changes.stream;
  @override
  Stream<void> get sessionChanges => sessions.stream;
  @override
  Future<SourceSmsTransport> read() async {
    reads++;
    if (failAfterStart && reads.isEven) throw StateError('late read');
    return SourceSmsTransport.server;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test(
    'foreground grant starts and withdrawal fences old epoch on regrant',
    () async {
      final native = _Native();
      final selection = _Selection();
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      final service = ForegroundSmsIngressService(native, consent, selection);
      addTearDown(() async {
        service.dispose();
        consent.dispose();
        await selection.changes.close();
        await selection.sessions.close();
      });
      consent.foreground(true);
      service.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      await settle();
      final first = native.starts.single;
      final lease = service.leaseForEvent(first);
      expect(lease, isNotNull);
      consent.withdraw(SourcePurpose.smsObservation);
      expect(service.leaseForEvent(first), isNull);
      await settle();
      expect(native.stops, contains(first));
      await consent.grant(SourcePurpose.smsObservation);
      await settle();
      expect(native.starts, hasLength(2));
      expect(service.leaseForEvent(first), isNull);
      expect(service.leaseForEvent(native.starts.last), isNotNull);
      service.foreground(false);
      expect(service.leaseForEvent(native.starts.last), isNull);
    },
  );
  test('failed post-start check stops exact attempted epoch', () async {
    final native = _Native();
    final selection = _Selection()..failAfterStart = true;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'session'),
    );
    final service = ForegroundSmsIngressService(native, consent, selection);
    addTearDown(() async {
      service.dispose();
      consent.dispose();
      await selection.changes.close();
      await selection.sessions.close();
    });
    consent.foreground(true);
    service.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    await settle();
    expect(native.starts, hasLength(1));
    expect(native.stops, native.starts);
    expect(service.leaseForEvent(native.starts.single), isNull);
  });
  test(
    'native permission failure remains closed and stops attempted token',
    () async {
      final native = _Native()..fail = true;
      final selection = _Selection();
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      final service = ForegroundSmsIngressService(native, consent, selection);
      addTearDown(() async {
        service.dispose();
        consent.dispose();
        await selection.changes.close();
        await selection.sessions.close();
      });
      consent.foreground(true);
      service.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      await settle();
      expect(native.starts, hasLength(1));
      expect(native.stops, native.starts);
      expect(service.leaseForEvent(native.starts.single), isNull);
    },
  );
  test(
    'failed local fence does not poison later start or dispose stop',
    () async {
      final native = _Native();
      final selection = _Selection()..failFence = true;
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      final service = ForegroundSmsIngressService(native, consent, selection);
      addTearDown(() async {
        consent.dispose();
        await selection.changes.close();
        await selection.sessions.close();
      });
      consent.foreground(true);
      service.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      await settle();
      expect(native.starts, isEmpty);
      selection.failFence = false;
      service.foreground(true);
      await settle();
      expect(native.starts, hasLength(1));
      service.dispose();
      await settle();
      expect(native.stops, native.starts);
    },
  );
  test('failed stop is retried before starting a new epoch', () async {
    final native = _Native();
    final selection = _Selection();
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'session'),
    );
    final service = ForegroundSmsIngressService(native, consent, selection);
    addTearDown(() async {
      service.dispose();
      consent.dispose();
      await selection.changes.close();
      await selection.sessions.close();
    });
    consent.foreground(true);
    service.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    await settle();
    final first = native.starts.single;
    native.failingStops = 1;
    consent.withdraw(SourcePurpose.smsObservation);
    expect(service.leaseForEvent(first), isNull);
    await settle();
    expect(native.stops, [first]);
    await consent.grant(SourcePurpose.smsObservation);
    await settle();
    expect(native.stops, [first, first]);
    expect(native.starts, hasLength(2));
    expect(native.starts.last, isNot(first));
  });
}
