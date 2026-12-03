import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';

void main() {
  final key = SecretKey(List<int>.filled(32, 7));

  Future<List<int>> token({
    SecretKey? localKey,
    String owner = 'owner',
    String device = 'device',
    String peer = 'peer',
    String call = 'sensitive-call-id',
  }) => CallScopeToken.derive(
    localKey: localKey ?? key,
    ownerUserId: owner,
    ownerDeviceId: device,
    peerDeviceId: peer,
    callId: call,
  );

  test('is deterministic, opaque, and 32 bytes', () async {
    final first = await token();
    expect(first, hasLength(32));
    expect(await token(), first);
    expect(base64Encode(first), isNot(contains('sensitive-call-id')));
    expect(first, isNot(containsAll(utf8.encode('sensitive-call-id'))));
  });

  test('binds every field and the local key', () async {
    final original = await token();
    for (final changed in [
      await token(owner: 'other'),
      await token(device: 'other'),
      await token(peer: 'other'),
      await token(call: 'other'),
      await token(localKey: SecretKey(List<int>.filled(32, 8))),
      await token(owner: 'own', device: 'erdevice'),
      await token(owner: 'ownerdev', device: 'ice'),
    ]) {
      expect(changed, isNot(original));
    }
    expect(
      await token(owner: 'a', device: 'bc'),
      isNot(await token(owner: 'ab', device: 'c')),
    );
  });

  test('rejects empty fields and invalid key lengths', () async {
    for (final operation in [
      () => token(owner: ''),
      () => token(device: ''),
      () => token(peer: ''),
      () => token(call: ''),
      () => token(localKey: SecretKey([1])),
    ]) {
      await expectLater(operation(), throwsArgumentError);
    }
  });
}
