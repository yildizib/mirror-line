import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  SourceSmsTransport? value = SourceSmsTransport.server;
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
  Future<SourceSmsTransport?> read() async {
    reads++;
    if (failAfterStart && reads.isEven) throw StateError('late read');
    return value;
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
    'pre-record warning expires with its foreground and session owner',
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
      final epoch = native.starts.last;
      final lease = service.leaseForEvent(epoch)!;
      service.reportPreRecordUnavailable(epoch, lease);
      expect(service.preRecordUnavailable, isTrue);
      service.reportOutcomeUnconfirmed(epoch, lease);
      expect(service.outcomeUnconfirmed, isTrue);
      selection.sessions.add(null);
      expect(service.outcomeUnconfirmed, isFalse);
      service.reportOutcomeUnconfirmed(epoch, lease);
      expect(service.outcomeUnconfirmed, isFalse);
      expect(service.preRecordUnavailable, isFalse);
      service.reportPreRecordUnavailable(epoch, lease);
      expect(service.preRecordUnavailable, isFalse);
      await settle();
      final next = native.starts.last;
      final nextLease = service.leaseForEvent(next)!;
      service.reportPreRecordUnavailable(next, nextLease);
      service.reportOutcomeUnconfirmed(next, nextLease);
      expect(service.preRecordUnavailable, isTrue);
      expect(service.outcomeUnconfirmed, isTrue);
      selection.changes.add(null);
      expect(service.outcomeUnconfirmed, isFalse);
      await settle();
      final finalEpoch = native.starts.last;
      service.reportOutcomeUnconfirmed(
        finalEpoch,
        service.leaseForEvent(finalEpoch)!,
      );
      expect(service.outcomeUnconfirmed, isTrue);
      service.foreground(false);
      expect(service.preRecordUnavailable, isFalse);
      expect(service.outcomeUnconfirmed, isFalse);
    },
  );

  test('unselected transport never starts foreground SMS ingress', () async {
    final native = _Native();
    final selection = _Selection()..value = null;
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'session'),
    );
    final service = ForegroundSmsIngressService(native, consent, selection);
    consent.foreground(true);
    service.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    await settle();
    expect(native.starts, isEmpty);
    service.dispose();
    await settle();
    consent.dispose();
    await selection.changes.close();
    await selection.sessions.close();
  });
  test(
    'production coordinator survives provider container replacement',
    () async {
      final native = _Native();
      final replacementNative = _Native();
      final selection = _Selection();
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      ProviderContainer container(_Native facade) => ProviderContainer(
        overrides: [
          nativeEventIngressFacadeProvider.overrideWithValue(facade),
          sourcePurposeConsentServiceProvider.overrideWithValue(consent),
          sourceSmsTransportServiceProvider.overrideWithValue(selection),
        ],
      );
      final firstContainer = container(native);
      final first = firstContainer.read(foregroundSmsIngressServiceProvider);
      consent.foreground(true);
      first.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      await settle();
      final old = native.starts.single;
      native.failingStops = 1;
      firstContainer.dispose();
      await settle();
      expect(native.stops, [old]);
      final secondContainer = container(replacementNative);
      final second = secondContainer.read(foregroundSmsIngressServiceProvider);
      second.foreground(true);
      await settle();
      expect(native.stops, [old, old]);
      expect(native.starts, hasLength(2));
      expect(replacementNative.starts, isEmpty);
      expect(second.leaseForEvent(old), isNull);
      expect(second.leaseForEvent(native.starts.last), isNotNull);
      secondContainer.dispose();
      await settle();
      consent.dispose();
      await selection.changes.close();
      await selection.sessions.close();
    },
  );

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
  for (final scenario in ['dispose', 'lost response', 'persistent failure']) {
    test('cross-instance cleanup: $scenario', () async {
      final native = _Native();
      final coordinator = ForegroundSmsNativeCoordinator(native);
      final selection = _Selection();
      final consent = SourcePurposeConsentService(
        (_) async => const PurposeScope('user', 'source', 'main', 'session'),
      );
      if (scenario == 'lost response') {
        native.fail = true;
        native.failingStops = 1;
      }
      final first = ForegroundSmsIngressService(
        native,
        consent,
        selection,
        coordinator: coordinator,
      );
      consent.foreground(true);
      first.foreground(true);
      await consent.grant(SourcePurpose.smsObservation);
      await settle();
      final old = native.starts.single;
      if (scenario != 'lost response') {
        native.failingStops = scenario == 'persistent failure' ? 10 : 1;
      }
      first.dispose();
      await settle();
      native.fail = false;
      final second = ForegroundSmsIngressService(
        native,
        consent,
        selection,
        coordinator: coordinator,
      );
      second.foreground(true);
      await settle();
      expect(second.leaseForEvent(old), isNull);
      expect(
        native.stops.where((token) => token == old).length,
        greaterThanOrEqualTo(2),
      );
      expect(native.starts.length, scenario == 'persistent failure' ? 1 : 2);
      if (scenario == 'persistent failure') {
        final attempts = native.stops.length;
        await settle();
        expect(native.stops.length, attempts);
      }
      second.dispose();
      await settle();
      consent.dispose();
      await selection.changes.close();
      await selection.sessions.close();
    });
  }
  test(
    'retirement between active result and waiter registration is observed',
    () async {
      final native = _Native();
      final coordinator = ForegroundSmsNativeCoordinator(native);
      final owner = Object();
      await coordinator.start('old', owner);
      final result = coordinator.clearPending();
      coordinator.retire(owner);
      await result;
      var notified = false;
      coordinator.waitForRetirement(Object(), () => notified = true);
      await settle();
      expect(notified, isTrue);
      await coordinator.clearPending();
      expect(native.stops, ['old']);
    },
  );
  test('waiting instance starts when active owner later disposes', () async {
    final native = _Native();
    final coordinator = ForegroundSmsNativeCoordinator(native);
    final selection = _Selection();
    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'session'),
    );
    final first = ForegroundSmsIngressService(
      native,
      consent,
      selection,
      coordinator: coordinator,
    );
    final second = ForegroundSmsIngressService(
      native,
      consent,
      selection,
      coordinator: coordinator,
    );
    consent.foreground(true);
    first.foreground(true);
    await consent.grant(SourcePurpose.smsObservation);
    await settle();
    final old = native.starts.single;
    second.foreground(true);
    await settle();
    expect(native.starts, [old]);
    first.dispose();
    await settle();
    expect(native.stops, [old]);
    expect(native.starts, hasLength(2));
    expect(second.leaseForEvent(old), isNull);
    expect(second.leaseForEvent(native.starts.last), isNotNull);
    second.dispose();
    await settle();
    consent.dispose();
    await selection.changes.close();
    await selection.sessions.close();
  });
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
