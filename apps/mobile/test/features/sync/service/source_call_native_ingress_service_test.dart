import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';
import 'package:mirrorline/features/sync/service/source_call_native_ingress_service.dart';
import 'package:mirrorline/features/sync/service/source_call_server_route_service.dart';
import 'package:mirrorline/features/sync/service/source_call_transport_service.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';

class _Selection implements SourceCallTransportService {
  SourceCallTransport? value;
  int epoch = 0;
  bool fail = false;
  Completer<void>? gate;
  @override
  int get generation => epoch;
  @override
  bool current(int generation) => generation == epoch;
  @override
  Future<SourceCallTransport?> readLocal() async {
    if (gate != null) await gate!.future;
    if (fail) throw StateError('unavailable');
    return value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Server implements SourceCallServerRouteService {
  int sends = 0;
  bool fail = false;
  @override
  Future<void> send(
    Map<dynamic, dynamic> data, {
    required String id,
    required DateTime now,
    required CapturedSourcePurposeLease lease,
    required bool Function() current,
  }) async {
    if (!current()) throw StateError('stale');
    sends++;
    if (fail) throw StateError('unconfirmed');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Selection selection;
  late _Server server;
  late SourcePurposeConsentService consent;
  late SourceCallNativeIngressService ingress;
  late List<String> local;
  late bool legacySource;

  setUp(() {
    selection = _Selection();
    server = _Server();
    local = [];
    legacySource = true;
    consent = SourcePurposeConsentService(
      (_) async => const PurposeScope('user', 'source', 'main', 'scope'),
    )..foreground(true);
    ingress = SourceCallNativeIngressService(
      selection: selection,
      consent: consent,
      legacySource: () => legacySource,
      legacyEvent: (data, id, now, current) async {
        if (current()) local.add('${data['state']}:${data['callGeneration']}');
      },
      serverRoute: () async => server,
    );
  });
  tearDown(() {
    ingress.dispose();
    consent.dispose();
  });
  Map<String, Object> event(String state, [String? token]) => {
    'state': state,
    'callGeneration': ?token,
  };

  test(
    'tokenless legacy keeps ring and follow-up under existing Source guard',
    () async {
      await ingress.dispatch(event('RINGING'));
      await ingress.dispatch(event('MISSED'));
      expect(local, ['RINGING:null', 'MISSED:null']);
      legacySource = false;
      await ingress.dispatch(event('RINGING'));
      expect(local, hasLength(2));
      expect(server.sends, 0);
    },
  );

  test(
    'server requires captured call consent and never accepts tokenless follow-up',
    () async {
      selection.value = SourceCallTransport.server;
      await ingress.dispatch(event('RINGING', _a));
      expect(server.sends, 0);
      expect(await consent.grant(SourcePurpose.callObservation), isTrue);
      await ingress.dispatch(event('MISSED', _a));
      expect(server.sends, 0);
      await ingress.dispatch(event('RINGING', _b));
      expect(server.sends, 1);
      await ingress.dispatch(event('MISSED'));
      expect(local, isEmpty);
      await ingress.dispatch(event('MISSED', _b));
      expect(local, isEmpty);
    },
  );

  test(
    'tokenless old episode cannot receive a newer tokened call terminal',
    () async {
      await ingress.dispatch(event('RINGING'));
      await ingress.dispatch(event('RINGING', _a));
      await ingress.dispatch(event('MISSED'));
      expect(local, ['RINGING:null', 'RINGING:$_a']);
    },
  );

  test(
    'server tokenless ring and unavailable policy never fall back',
    () async {
      selection.value = SourceCallTransport.server;
      await consent.grant(SourcePurpose.callObservation);
      await ingress.dispatch(event('RINGING'));
      expect(server.sends, 0);
      expect(local, isEmpty);
      selection.fail = true;
      await ingress.dispatch(event('RINGING', _a));
      await ingress.dispatch(event('MISSED', _a));
      expect(local, isEmpty);
    },
  );

  test(
    'selection change during policy IO invalidates captured episode',
    () async {
      selection.gate = Completer<void>();
      final pending = ingress.dispatch(event('RINGING', _a));
      await Future<void>.delayed(Duration.zero);
      selection.epoch++;
      selection.gate!.complete();
      await pending;
      await ingress.dispatch(event('MISSED', _a));
      expect(local, isEmpty);
      expect(server.sends, 0);
    },
  );

  test(
    'withdrawal and server failures do not switch later events to LAN',
    () async {
      selection.value = SourceCallTransport.server;
      await consent.grant(SourcePurpose.callObservation);
      server.fail = true;
      await expectLater(
        ingress.dispatch(event('RINGING', _a)),
        throwsStateError,
      );
      consent.withdraw(SourcePurpose.callObservation);
      await ingress.dispatch(event('MISSED', _a));
      expect(local, isEmpty);
      expect(server.sends, 1);
    },
  );

  test(
    'recreated ingress never sends server follow-ups to legacy handler',
    () async {
      await ingress.dispatch(event('RINGING', _a));
      expect(local, ['RINGING:$_a']);
      ingress.dispose();
      selection.value = SourceCallTransport.server;
      await consent.grant(SourcePurpose.callObservation);
      server.fail = true;
      ingress = SourceCallNativeIngressService(
        selection: selection,
        consent: consent,
        legacySource: () => legacySource,
        legacyEvent: (data, id, now, current) async {
          if (current()) {
            local.add('${data['state']}:${data['callGeneration']}');
          }
        },
        serverRoute: () async => server,
      );
      await expectLater(
        ingress.dispatch(event('RINGING', _a)),
        throwsStateError,
      );
      await ingress.dispatch(event('RINGING_UPDATE', _a));
      await ingress.dispatch(event('MISSED', _a));
      expect(local, ['RINGING:$_a']);
    },
  );

  test('delayed A and newer B keep their own legacy episodes', () async {
    await ingress.dispatch(event('RINGING', _a));
    await ingress.dispatch(event('RINGING', _b));
    await ingress.dispatch(event('MISSED', _a));
    await ingress.dispatch(event('ANSWERED', _b));
    expect(local, ['RINGING:$_a', 'RINGING:$_b', 'MISSED:$_a', 'ANSWERED:$_b']);
  });
}
