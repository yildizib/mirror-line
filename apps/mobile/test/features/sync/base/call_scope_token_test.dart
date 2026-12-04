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

  Future<List<int>> mainToken({
    SecretKey? localKey,
    String owner = 'owner',
    String main = 'device',
    String source = 'peer',
    String call = 'sensitive-call-id',
  }) => CallScopeToken.deriveMain(
    localKey: localKey ?? key,
    ownerUserId: owner,
    mainDeviceId: main,
    sourceDeviceId: source,
    callId: call,
  );

  test('Main token is deterministic, opaque and purpose separated', () async {
    final value = await mainToken();
    expect(value, hasLength(32));
    expect(await mainToken(), value);
    expect(base64Encode(value), isNot(contains('sensitive-call-id')));
    expect(value, isNot(containsAll(utf8.encode('sensitive-call-id'))));
    expect(value, isNot(await token()));
    expect(value, isNot(await mainToken(main: 'peer', source: 'device')));
    expect(
      (await token()).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      'd12a4414aab2d4b4073ad2b3e5b461be9250f2070a22ba89a572a13ec743f464',
    );
  });

  test('Main token binds each scope component and length prefixes', () async {
    final original = await mainToken();
    for (final changed in [
      await mainToken(owner: 'other'),
      await mainToken(main: 'other'),
      await mainToken(source: 'other'),
      await mainToken(call: 'other'),
      await mainToken(localKey: SecretKey(List<int>.filled(32, 8))),
    ]) {
      expect(changed, isNot(original));
    }
    expect(
      await mainToken(owner: 'a', main: 'bc'),
      isNot(await mainToken(owner: 'ab', main: 'c')),
    );
  });

  test('Main token rejects empty, oversized and invalid key inputs', () async {
    for (final operation in [
      () => mainToken(owner: ''),
      () => mainToken(main: ''),
      () => mainToken(source: ''),
      () => mainToken(call: ''),
      () => mainToken(localKey: SecretKey([1])),
      () => mainToken(owner: 'a' * 129),
      () => mainToken(main: 'a' * 129),
      () => mainToken(source: 'a' * 129),
      () => mainToken(call: 'a' * 129),
    ]) {
      await expectLater(operation(), throwsArgumentError);
    }
    expect(await mainToken(call: 'é' * 65), hasLength(32));
    expect(await mainToken(call: 'é' * 128), hasLength(32));
  });
}
