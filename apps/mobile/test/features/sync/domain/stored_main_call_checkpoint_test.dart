import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/features/sync/domain/stored_main_call_checkpoint.dart';

void main() {
  Uint8List bytes(int count, [int value = 7]) =>
      Uint8List.fromList(List.filled(count, value));
  MainCallCheckpointScope scope({
    String owner = 'user',
    String main = 'main',
    String source = 'source',
    String incoming = 'incoming',
    Uint8List? token,
  }) => MainCallCheckpointScope(
    ownerUserId: owner,
    ownerDeviceId: main,
    senderUserId: owner,
    senderDeviceId: source,
    callToken: token ?? bytes(32),
    incomingMessageId: incoming,
  );
  final key = SecretKey(List.filled(32, 3));
  test(
    'encrypted checkpoint binds all row metadata and hides private data',
    () async {
      final binding = scope();
      final checkpoint = StoredMainCallCheckpoint(
        scope: binding,
        lastSequence: 3,
        revision: 2,
        callId: 'private-call',
        number: 'private-number',
        contactName: 'private-name',
        status: 'ended',
      );
      final encrypted = await LocalStorageCrypto.encrypt(
        key,
        checkpoint.encode(),
      );
      expect(encrypted, isNot(contains('private-call')));
      final result = StoredMainCallCheckpoint.decode(
        (await LocalStorageCrypto.decrypt(key, encrypted))!,
      );
      expect(
        (result.callId, result.number, result.contactName, result.status),
        ('private-call', 'private-number', 'private-name', 'ended'),
      );
      expect(
        result.matches(scope: binding, lastSequence: 3, revision: 2),
        isTrue,
      );
      for (final changed in [
        scope(owner: 'other'),
        scope(main: 'other'),
        scope(source: 'other'),
        scope(incoming: 'other'),
        scope(token: bytes(32, 8)),
      ]) {
        expect(
          result.matches(scope: changed, lastSequence: 3, revision: 2),
          isFalse,
        );
      }
      expect(
        result.matches(scope: binding, lastSequence: 2, revision: 2),
        isFalse,
      );
      expect(
        result.matches(scope: binding, lastSequence: 3, revision: 3),
        isFalse,
      );
      final tampered = jsonDecode(checkpoint.encode()) as Map<String, dynamic>;
      tampered['status'] = 'invalid';
      expect(
        () => StoredMainCallCheckpoint.decode(jsonEncode(tampered)),
        throwsFormatException,
      );
      expect(
        () => StoredMainCallCheckpoint.decode('${checkpoint.encode()} '),
        throwsFormatException,
      );
    },
  );
  test(
    'per-message encrypted proof binds sequence, digest and scope',
    () async {
      final binding = scope();
      final proof = StoredMainCallConsumedProof(
        scope: binding,
        sequence: 3,
        messageId: 'message',
        digest: bytes(32),
      );
      final encrypted = await LocalStorageCrypto.encrypt(key, proof.encode());
      final result = StoredMainCallConsumedProof.decode(
        (await LocalStorageCrypto.decrypt(key, encrypted))!,
      );
      expect(
        result.matches(
          scope: binding,
          sequence: 3,
          messageId: 'message',
          digest: bytes(32),
        ),
        isTrue,
      );
      expect(
        result.matches(
          scope: scope(source: 'other'),
          sequence: 3,
          messageId: 'message',
          digest: bytes(32),
        ),
        isFalse,
      );
      expect(
        result.matches(
          scope: binding,
          sequence: 4,
          messageId: 'message',
          digest: bytes(32),
        ),
        isFalse,
      );
      expect(
        result.matches(
          scope: binding,
          sequence: 3,
          messageId: 'other',
          digest: bytes(32),
        ),
        isFalse,
      );
      expect(
        result.matches(
          scope: binding,
          sequence: 3,
          messageId: 'message',
          digest: bytes(32, 8),
        ),
        isFalse,
      );
      final altered = jsonDecode(proof.encode()) as Map<String, dynamic>;
      altered['digest'] = base64Encode(bytes(31));
      expect(
        () => StoredMainCallConsumedProof.decode(jsonEncode(altered)),
        throwsFormatException,
      );
    },
  );
  test('invalid bounds and malformed scopes fail closed', () {
    expect(() => scope(token: bytes(31)), throwsFormatException);
    expect(() => scope(main: 'source'), throwsFormatException);
    expect(
      () => StoredMainCallCheckpoint(
        scope: scope(),
        lastSequence: 0,
        revision: 1,
        callId: 'call',
        number: '',
        contactName: '',
        status: 'ended',
      ),
      throwsFormatException,
    );
    expect(
      () => StoredMainCallCheckpoint(
        scope: scope(),
        lastSequence: 1,
        revision: 0,
        callId: 'call',
        number: '',
        contactName: '',
        status: 'ended',
      ),
      throwsFormatException,
    );
    expect(
      () => StoredMainCallConsumedProof(
        scope: scope(),
        sequence: 0,
        messageId: 'id',
        digest: bytes(32),
      ),
      throwsFormatException,
    );
  });
}
