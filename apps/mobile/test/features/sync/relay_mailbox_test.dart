import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';

const _id = 'a1234567-1234-1234-1234-123456789abc';
final _envelope = SignedEnvelope(
  protocolVersion: 1,
  senderUserId: 'user',
  senderDeviceId: 'sender',
  recipientUserId: 'user',
  recipientDeviceId: 'recipient',
  senderKeyVersion: 1,
  recipientKeyVersion: 1,
  messageId: _id,
  messageType: 'sync.batch',
  createdAt: 123,
  nonce: base64Encode(List.filled(12, 0)),
  ciphertext: base64Encode(List.filled(32, 0)),
  signature: base64Encode(List.filled(64, 0)),
);
const _receipt = {
  'envelopeId': _id,
  'acceptedAt': '2026-11-29T00:00:00Z',
  'expiresAt': '2026-12-06T00:00:00Z',
};

Map<String, Object?> _page({Object? envelope, String? cursor}) => {
  'envelopes': [
    {..._receipt, 'envelope': envelope ?? jsonDecode(_envelope.encode())},
  ],
  'nextCursor': cursor,
};

Matcher _error(String code) =>
    isA<RelayMailboxException>().having((error) => error.code, 'code', code);

void main() {
  late _Transport transport;
  RelayMailboxFacade facade(String device) => RelayMailboxFacade(
    userId: 'user',
    deviceId: device,
    gateway: RelayMailboxGateway(transport),
    accessToken: () async => 'token',
  );

  setUp(() => transport = _Transport());

  test(
    'sends only signed wire fields with bearer and parses receipt',
    () async {
      transport.response = const AccountHttpResponse(
        statusCode: 200,
        body: {..._receipt, 'idempotent': true},
      );
      final result = await facade('sender').send(_envelope);
      expect(result.idempotent, isTrue);
      expect(result.receipt.envelopeId, _id);
      expect(
        result.receipt.expiresAt.difference(result.receipt.acceptedAt).inDays,
        7,
      );
      final request = transport.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/v1/mailbox/envelopes');
      expect(request.headers['authorization'], 'Bearer token');
      expect(request.body, jsonDecode(_envelope.encode()));
      await expectLater(
        facade('recipient').send(_envelope),
        throwsA(_error('AUTH_FORBIDDEN')),
      );
      expect(transport.requests, hasLength(1));
    },
  );

  test(
    'pull preserves exact envelope and cursor; ack can be retried',
    () async {
      transport.response = AccountHttpResponse(
        statusCode: 200,
        body: _page(cursor: 'next'),
      );
      final client = facade('recipient');
      final page = await client.pull(cursor: 'a+b/&', limit: 1);
      expect(page.nextCursor, 'next');
      expect(page.envelopes.single.envelope.encode(), _envelope.encode());
      final request = transport.requests.single;
      expect(request.method, 'GET');
      expect(Uri.parse(request.path).queryParameters, {
        'limit': '1',
        'cursor': 'a+b/&',
      });
      transport.response = const AccountHttpResponse(statusCode: 204);
      await client.acknowledge(_id);
      await client.acknowledge(_id);
      expect(transport.requests.last.path, '/v1/mailbox/envelopes/$_id/ack');
      expect(transport.requests.last.body, isNull);
      await expectLater(
        client.acknowledge('../other'),
        throwsA(_error('ENVELOPE_INVALID')),
      );
      await expectLater(
        client.pull(limit: 51),
        throwsA(_error('VALIDATION_FAILED')),
      );
      expect(transport.requests, hasLength(3));
    },
  );

  test('rejects malformed response and a foreign recipient', () async {
    final client = facade('recipient');
    for (final body in [
      null,
      _page(cursor: ''),
      _page(envelope: {'ciphertext': 'wrong'}),
      _page(
        envelope: {
          ...jsonDecode(_envelope.encode()) as Map,
          'recipientDeviceId': 'other',
        },
      ),
      {'envelopes': [], 'nextCursor': 'unexpected'},
      {
        'envelopes': [
          {
            ..._receipt,
            'expiresAt': '2026-12-07T00:00:00Z',
            'envelope': jsonDecode(_envelope.encode()),
          },
        ],
      },
    ]) {
      transport.response = AccountHttpResponse(statusCode: 200, body: body);
      await expectLater(client.pull(), throwsA(_error('MALFORMED_RESPONSE')));
    }
    transport.response = const AccountHttpResponse(
      statusCode: 200,
      body: _receipt,
    );
    await expectLater(
      facade('sender').send(_envelope),
      throwsA(_error('MALFORMED_RESPONSE')),
    );
  });

  test('stable server failures and transport errors are propagated', () async {
    final client = facade('recipient');
    transport.response = const AccountHttpResponse(
      statusCode: 400,
      body: {'code': 'MAILBOX_CURSOR_INVALID'},
    );
    await expectLater(client.pull(), throwsA(_error('MAILBOX_CURSOR_INVALID')));
    transport.response = const AccountHttpResponse(statusCode: 503);
    await expectLater(client.pull(), throwsA(_error('SERVICE_UNAVAILABLE')));
    transport.fail = true;
    await expectLater(client.pull(), throwsA(_error('NETWORK_UNAVAILABLE')));
  });

  test(
    'withdrawal during token acquisition prevents mailbox requests',
    () async {
      for (final operation in ['send', 'pull', 'ack']) {
        final token = Completer<String>();
        final tokenStarted = Completer<void>();
        var consent = true;
        final client = RelayMailboxFacade(
          userId: 'user',
          deviceId: operation == 'send' ? 'sender' : 'recipient',
          gateway: RelayMailboxGateway(transport),
          accessToken: () {
            tokenStarted.complete();
            return token.future;
          },
        );
        Future<void> guard() async {
          if (!consent) {
            throw const RelayMailboxException('CONSENT_REQUIRED');
          }
        }

        final pending = switch (operation) {
          'send' => client.send(_envelope, beforeRequest: guard),
          'pull' => client.pull(beforeRequest: guard),
          _ => client.acknowledge(_id, beforeRequest: guard),
        };
        final expectation = expectLater(
          pending,
          throwsA(_error('CONSENT_REQUIRED')),
        );
        await tokenStarted.future;
        consent = false;
        token.complete('token');
        await expectation;
        expect(transport.requests, isEmpty);
      }
    },
  );

  test(
    'composition rejects signed-out and foreign identity sessions',
    () async {
      final store = _Store();
      final container = ProviderContainer(
        overrides: [
          relayMailboxTokenStoreProvider.overrideWithValue(store),
          relayMailboxTransportProvider.overrideWithValue(transport),
        ],
      );
      addTearDown(container.dispose);
      expect(await container.read(relayMailboxFacadeProvider.future), isNull);
      store.value = const AccountTokenSet(
        accessToken: 'token',
        refreshToken: 'refresh',
        userId: 'user',
        deviceId: 'recipient',
      );
      container.invalidate(relayMailboxFacadeProvider);
      final client = (await container.read(relayMailboxFacadeProvider.future))!;
      transport.response = AccountHttpResponse(statusCode: 200, body: _page());
      await client.pull();
      store.value = null;
      await expectLater(client.pull(), throwsA(_error('AUTH_SESSION_EXPIRED')));
      store.value = const AccountTokenSet(
        accessToken: 'foreign',
        refreshToken: 'refresh',
        userId: 'other',
        deviceId: 'recipient',
      );
      await expectLater(client.pull(), throwsA(_error('AUTH_SESSION_EXPIRED')));
      expect(transport.requests, hasLength(1));
    },
  );
}

class _Transport implements AccountHttpTransport {
  final requests = <AccountHttpRequest>[];
  late AccountHttpResponse response;
  bool fail = false;

  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    requests.add(request);
    if (fail) throw StateError('network');
    return response;
  }
}

class _Store implements AccountTokenStore {
  AccountTokenSet? value;

  @override
  Future<AccountTokenSet?> read() async => value;

  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;

  @override
  Future<void> clear() async => value = null;
}
