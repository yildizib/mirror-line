import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/sync/base/source_call_transport_store.dart';
import 'package:mirrorline/features/sync/base/source_sms_transport_store.dart';
import 'package:mirrorline/features/sync/domain/source_call_transport.dart';
import 'package:mirrorline/features/sync/facade/source_call_transport_facade.dart';
import 'package:mirrorline/features/sync/service/source_call_transport_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Mutable fake for storage failures and race injection.
// ignore: must_be_immutable
class _Preferences implements SharedPreferencesAsync {
  final values = <String, String>{};
  bool failRead = false, failWrite = false;
  void Function()? afterWrite, afterRead;
  Completer<void>? blockWrite;
  Completer<void>? writeEntered;
  Completer<void>? blockRead;
  Completer<void>? readEntered;
  bool failBlockedWrite = false;
  @override
  Future<String?> getString(String key) async {
    if (failRead) throw StateError('read failed');
    final value = values[key];
    final block = blockRead;
    if (block != null) {
      blockRead = null;
      readEntered?.complete();
      await block.future;
    }
    afterRead?.call();
    return value;
  }

  @override
  Future<void> setString(String key, String value) async {
    if (failWrite) throw StateError('write failed');
    final block = blockWrite;
    if (block != null) {
      blockWrite = null;
      writeEntered?.complete();
      final shouldFail = failBlockedWrite;
      failBlockedWrite = false;
      await block.future;
      if (shouldFail) throw StateError('blocked write failed');
    }
    values[key] = value;
    afterWrite?.call();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Tokens implements AccountTokenStore {
  AccountTokenSet? value = token('u', 's');
  Completer<void>? blockRead;
  Completer<void>? readEntered;
  static AccountTokenSet token(String user, String device) => AccountTokenSet(
    userId: user,
    deviceId: device,
    accessToken: 'a',
    refreshToken: 'r',
  );
  @override
  Future<AccountTokenSet?> read() async {
    final block = blockRead;
    if (block != null) {
      blockRead = null;
      readEntered?.complete();
      await block.future;
    }
    return value;
  }

  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class _Gateway implements AccountApiGateway {
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async => {
    'tokens': {
      'userId': 'u',
      'deviceId': 's',
      'accessToken': 'a',
      'refreshToken': 'r',
    },
  };
  @override
  Future<void> logout(String token) async {}
  @override
  Future<List<Map<String, Object?>>> devices(String token) async => [
    {
      'deviceId': 's',
      'role': 'SOURCE',
      'status': 'ACTIVE',
      'displayName': 'Phone',
      'createdAt': '2026-01-01T00:00:00Z',
    },
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Account implements AccountSessionFacade {
  _Account(this.tokenStore)
    : backing = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: tokenStore,
      );
  @override
  final _Tokens tokenStore;
  final AccountSessionFacade backing;
  final changes = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get sessionChanges => changes.stream;
  bool active = true, failList = false, duplicate = false;
  String role = 'SOURCE';
  @override
  Future<AuthenticatedSessionFence?> captureAuthenticatedSession({
    required String userId,
    required String deviceId,
  }) => backing.captureAuthenticatedSession(userId: userId, deviceId: deviceId);
  @override
  Future<bool> authenticatedSessionCurrent(AuthenticatedSessionFence fence) =>
      backing.authenticatedSessionCurrent(fence);
  @override
  Future<AccountResult<List<AccountDevice>>> listDevices() async {
    if (failList) throw StateError('role lookup failed');
    return AccountSuccess([
      for (var i = 0; i < (duplicate ? 2 : 1); i++)
        AccountDevice(
          deviceId: tokenStore.value?.deviceId ?? '',
          role: role,
          status: active ? 'ACTIVE' : 'REVOKED',
          displayName: '',
          createdAt: DateTime.utc(2026),
        ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelayedFacade implements SourceCallTransportFacade {
  final changes = StreamController<void>.broadcast(sync: true);
  final pending = Completer<void>();
  @override
  Stream<void> get sessionChanges => changes.stream;
  @override
  Future<void> select(
    SourceCallTransport transport, {
    required bool Function() current,
  }) {
    SourceCallTransportFacade.invalidateSharedRevision();
    return pending.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'selection is scoped and fails closed on storage or session failure',
    () async {
      final preferences = _Preferences();
      final tokens = _Tokens();
      final account = _Account(tokens);
      addTearDown(account.backing.dispose);
      addTearDown(account.changes.close);
      final store = SourceCallTransportStore(preferences: preferences);
      final service = SourceCallTransportService(
        SourceCallTransportFacade(account: account, store: store),
      );
      expect(await service.read(), isNull);
      var changes = 0;
      final subscription = service.sessionChanges.listen((_) => changes++);
      addTearDown(subscription.cancel);
      account.changes.add(null);
      expect(changes, 1);
      await service.select(SourceCallTransport.server);
      expect(await service.read(), SourceCallTransport.server);
      tokens.value = _Tokens.token('u', 'other');
      expect(await service.read(), isNull);
      tokens.value = _Tokens.token('other-user', 's');
      expect(await service.read(), isNull);
      tokens.value = _Tokens.token('u', 's');
      expect(await service.read(), SourceCallTransport.server);
      preferences.afterRead = () => tokens.value = null;
      await expectLater(service.read(), throwsStateError);
      preferences.afterRead = null;
      tokens.value = _Tokens.token('u', 's');
      preferences.failRead = true;
      await expectLater(service.read(), throwsStateError);
      preferences.failRead = false;
      preferences.failWrite = true;
      await expectLater(
        service.select(SourceCallTransport.legacy),
        throwsStateError,
      );
      preferences.failWrite = false;
      expect(await service.read(), SourceCallTransport.server);
      account.active = false;
      await expectLater(service.read(), throwsStateError);
      account.active = true;
      account.role = 'MAIN';
      await expectLater(service.read(), throwsStateError);
      account.role = 'SOURCE';
      account.duplicate = true;
      await expectLater(service.read(), throwsStateError);
      account.duplicate = false;
      account.failList = true;
      await expectLater(service.read(), throwsStateError);
      account.failList = false;
      preferences.afterWrite = () => tokens.value = null;
      await expectLater(
        service.select(SourceCallTransport.legacy),
        throwsStateError,
      );
      preferences.afterWrite = null;
      tokens.value = _Tokens.token('u', 's');
      expect(await service.read(), SourceCallTransport.legacy);
      preferences.values[SourceCallTransportStore.policyKey] = '{bad';
      await expectLater(service.read(), throwsStateError);
    },
  );
  test(
    'same-scope ABA cannot let a stale write overwrite newer intent',
    () async {
      final preferences = _Preferences();
      final tokens = _Tokens();
      final account = _Account(tokens);
      final store = SourceCallTransportStore(preferences: preferences);
      final first = SourceCallTransportService(
        SourceCallTransportFacade(account: account, store: store),
      );
      final second = SourceCallTransportService(
        SourceCallTransportFacade(account: account, store: store),
      );
      addTearDown(() async {
        first.dispose();
        second.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      preferences.blockWrite = Completer<void>();
      preferences.writeEntered = Completer<void>();
      final gate = preferences.blockWrite!;
      final pending = first.select(SourceCallTransport.legacy);
      final stale = expectLater(pending, throwsStateError);
      await preferences.writeEntered!.future;
      tokens.value = _Tokens.token('other', 's');
      account.changes.add(null);
      tokens.value = _Tokens.token('u', 's');
      account.changes.add(null);
      final latest = second.select(SourceCallTransport.server);
      gate.complete();
      await stale;
      await latest;
      expect(await second.read(), SourceCallTransport.server);
    },
  );

  test('real logout and same-token login fence a pending selection', () async {
    final preferences = _Preferences();
    final tokens = _Tokens();
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: tokens,
    );
    final first = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: preferences),
      ),
    );
    final second = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: preferences),
      ),
    );
    addTearDown(() {
      first.dispose();
      second.dispose();
      account.dispose();
    });
    preferences.blockWrite = Completer<void>();
    preferences.writeEntered = Completer<void>();
    final gate = preferences.blockWrite!;
    final stale = expectLater(
      first.select(SourceCallTransport.legacy),
      throwsStateError,
    );
    await preferences.writeEntered!.future;
    expect(await account.logout(), isA<AccountSuccess<void>>());
    expect(
      await account.login(
        const AccountCredentials(email: 'x@y.z', password: 'p'),
      ),
      isA<AccountSuccess<LoginOutcome>>(),
    );
    final newer = second.select(SourceCallTransport.server);
    gate.complete();
    await stale;
    await newer;
    expect(await second.read(), SourceCallTransport.server);
  });

  test('real same-token logout and login invalidate a pending read', () async {
    final preferences = _Preferences();
    final tokens = _Tokens();
    final account = AccountSessionFacade(
      gateway: _Gateway(),
      tokenStore: tokens,
    );
    final service = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: preferences),
      ),
    );
    addTearDown(() {
      service.dispose();
      account.dispose();
    });
    preferences.blockRead = Completer<void>();
    preferences.readEntered = Completer<void>();
    final gate = preferences.blockRead!;
    final stale = expectLater(service.read(), throwsStateError);
    await preferences.readEntered!.future;
    expect(await account.logout(), isA<AccountSuccess<void>>());
    expect(
      await account.login(
        const AccountCredentials(email: 'x@y.z', password: 'p'),
      ),
      isA<AccountSuccess<LoginOutcome>>(),
    );
    gate.complete();
    await stale;
    expect(await service.read(), isNull);
  });

  test('new local selection invalidates a pending read', () async {
    final prefs = _Preferences();
    final account = _Account(_Tokens());
    final service = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: prefs),
      ),
    );
    addTearDown(() async {
      service.dispose();
      await account.changes.close();
      account.backing.dispose();
    });
    prefs.blockRead = Completer<void>();
    prefs.readEntered = Completer<void>();
    final gate = prefs.blockRead!;
    final stale = expectLater(service.read(), throwsStateError);
    await prefs.readEntered!.future;
    final selection = service.select(SourceCallTransport.server);
    gate.complete();
    await stale;
    await selection;
    expect(await service.read(), SourceCallTransport.server);
  });

  test('concurrent scopes preserve both choices in one policy', () async {
    final prefs = _Preferences();
    final firstTokens = _Tokens();
    final secondTokens = _Tokens()..value = _Tokens.token('other', 's');
    final firstAccount = _Account(firstTokens);
    final secondAccount = _Account(secondTokens);
    final first = SourceCallTransportService(
      SourceCallTransportFacade(
        account: firstAccount,
        store: SourceCallTransportStore(preferences: prefs),
      ),
    );
    final second = SourceCallTransportService(
      SourceCallTransportFacade(
        account: secondAccount,
        store: SourceCallTransportStore(preferences: prefs),
      ),
    );
    addTearDown(() async {
      first.dispose();
      second.dispose();
      await firstAccount.changes.close();
      await secondAccount.changes.close();
      firstAccount.backing.dispose();
      secondAccount.backing.dispose();
    });
    prefs.blockWrite = Completer<void>();
    prefs.writeEntered = Completer<void>();
    final gate = prefs.blockWrite!;
    final held = first.select(SourceCallTransport.legacy);
    await prefs.writeEntered!.future;
    final next = second.select(SourceCallTransport.server);
    await expectLater(second.read(), throwsStateError);
    gate.complete();
    await held;
    await next;
    expect(await first.read(), SourceCallTransport.legacy);
    expect(await second.read(), SourceCallTransport.server);
  });

  test('failed write releases the same-scope queue', () async {
    final prefs = _Preferences();
    final account = _Account(_Tokens());
    final first = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: prefs),
      ),
    );
    final second = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: prefs),
      ),
    );
    addTearDown(() async {
      first.dispose();
      second.dispose();
      await account.changes.close();
      account.backing.dispose();
    });
    prefs.blockWrite = Completer<void>();
    prefs.writeEntered = Completer<void>();
    prefs.failBlockedWrite = true;
    final gate = prefs.blockWrite!;
    final failed = expectLater(
      first.select(SourceCallTransport.legacy),
      throwsStateError,
    );
    await prefs.writeEntered!.future;
    final next = second.select(SourceCallTransport.server);
    gate.complete();
    await failed;
    await next;
    expect(await second.read(), SourceCallTransport.server);
  });

  test('disposing service invalidates an in-flight preference read', () async {
    final prefs = _Preferences();
    final account = _Account(_Tokens());
    final service = SourceCallTransportService(
      SourceCallTransportFacade(
        account: account,
        store: SourceCallTransportStore(preferences: prefs),
      ),
    );
    addTearDown(() async {
      await account.changes.close();
      account.backing.dispose();
    });
    prefs.blockRead = Completer<void>();
    prefs.readEntered = Completer<void>();
    final gate = prefs.blockRead!;
    final pending = expectLater(service.read(), throwsStateError);
    await prefs.readEntered!.future;
    final before = service.generation;
    service.dispose();
    expect(service.current(before), isFalse);
    gate.complete();
    await pending;
  });

  test(
    'another service write invalidates captured route before storage',
    () async {
      final prefs = _Preferences();
      final account = _Account(_Tokens());
      final first = SourceCallTransportService(
        SourceCallTransportFacade(
          account: account,
          store: SourceCallTransportStore(preferences: prefs),
        ),
      );
      final second = SourceCallTransportService(
        SourceCallTransportFacade(
          account: account,
          store: SourceCallTransportStore(preferences: prefs),
        ),
      );
      addTearDown(() async {
        first.dispose();
        second.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      await first.select(SourceCallTransport.legacy);
      final ticket = first.generation;
      expect(await first.read(), SourceCallTransport.legacy);
      expect(first.current(ticket), isTrue);
      prefs.blockWrite = Completer<void>();
      prefs.writeEntered = Completer<void>();
      final gate = prefs.blockWrite!;
      final pending = second.select(SourceCallTransport.server);
      expect(first.current(ticket), isFalse);
      await expectLater(first.read(), throwsStateError);
      await prefs.writeEntered!.future;
      gate.complete();
      await pending;
      expect(first.current(ticket), isFalse);
      expect(await first.read(), SourceCallTransport.server);
    },
  );

  test('direct facade write invalidates captured service revision', () async {
    final prefs = _Preferences();
    final account = _Account(_Tokens());
    final facade = SourceCallTransportFacade(
      account: account,
      store: SourceCallTransportStore(preferences: prefs),
    );
    final service = SourceCallTransportService(facade);
    addTearDown(() async {
      service.dispose();
      await account.changes.close();
      account.backing.dispose();
    });
    final ticket = service.generation;
    final write = facade.select(
      SourceCallTransport.server,
      current: () => true,
    );
    expect(service.current(ticket), isFalse);
    await write;
    expect(await service.read(), SourceCallTransport.server);
  });

  test(
    'newer same-scope intent wins when older scope capture is delayed',
    () async {
      final prefs = _Preferences();
      final oldTokens = _Tokens()
        ..blockRead = Completer<void>()
        ..readEntered = Completer<void>();
      final newTokens = _Tokens();
      final oldAccount = _Account(oldTokens);
      final newAccount = _Account(newTokens);
      final oldService = SourceCallTransportService(
        SourceCallTransportFacade(
          account: oldAccount,
          store: SourceCallTransportStore(preferences: prefs),
        ),
      );
      final newService = SourceCallTransportService(
        SourceCallTransportFacade(
          account: newAccount,
          store: SourceCallTransportStore(preferences: prefs),
        ),
      );
      addTearDown(() async {
        oldService.dispose();
        newService.dispose();
        await oldAccount.changes.close();
        await newAccount.changes.close();
        oldAccount.backing.dispose();
        newAccount.backing.dispose();
      });
      final gate = oldTokens.blockRead!;
      final old = oldService.select(SourceCallTransport.legacy);
      await oldTokens.readEntered!.future;
      await newService.select(SourceCallTransport.server);
      gate.complete();
      await expectLater(old, throwsStateError);
      expect(await newService.read(), SourceCallTransport.server);
    },
  );

  test(
    'local routing distinguishes missing, server and unknown owner',
    () async {
      final prefs = _Preferences();
      final tokens = _Tokens();
      final account = _Account(tokens)..failList = true;
      final store = SourceCallTransportStore(preferences: prefs);
      final service = SourceCallTransportService(
        SourceCallTransportFacade(account: account, store: store),
      );
      addTearDown(() async {
        service.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      expect(await service.readLocal(), isNull);
      await store.write('u', 's', 'legacy');
      expect(await service.readLocal(), SourceCallTransport.legacy);
      await store.write('u', 's', 'server');
      expect(await service.readLocal(), SourceCallTransport.server);
      tokens.value = null;
      await expectLater(service.readLocal(), throwsStateError);
      await store.write('u', 's', 'legacy');
      expect(await service.readLocal(), isNull);
      prefs.values[SourceCallTransportStore.policyKey] =
          '{"version":2,"choices":{"bad":"legacy"}}';
      await expectLater(service.readLocal(), throwsStateError);
    },
  );

  test(
    'ownerless route only allows a fully valid policy without server scopes',
    () async {
      final prefs = _Preferences();
      final tokens = _Tokens()..value = null;
      final account = _Account(tokens);
      final store = SourceCallTransportStore(preferences: prefs);
      final service = SourceCallTransportService(
        SourceCallTransportFacade(account: account, store: store),
      );
      addTearDown(() async {
        service.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      expect(await service.readLocal(), isNull);
      await store.write('a', 's', 'legacy');
      await store.write('b', 's', 'server');
      await expectLater(service.readLocal(), throwsStateError);
      await store.write('b', 's', 'legacy');
      expect(await service.readLocal(), isNull);
      final key = SourceCallTransportStore.policyKey;
      for (final bad in [
        '{',
        '{"version":2.0,"choices":{}}',
        '{"version":2,"version":2,"choices":{}}',
        '{"version":3,"choices":{}}',
        '{"version":2,"choices":{"bad":"legacy"}}',
        '{"version":2,"choices":{},"extra":true}',
      ]) {
        prefs.values[key] = bad;
        await expectLater(service.readLocal(), throwsStateError);
      }
      prefs.failRead = true;
      await expectLater(service.readLocal(), throwsStateError);
    },
  );

  test(
    'local policy read rejects account transition while awaiting IO',
    () async {
      final prefs = _Preferences();
      final tokens = _Tokens();
      final account = _Account(tokens);
      final service = SourceCallTransportService(
        SourceCallTransportFacade(
          account: account,
          store: SourceCallTransportStore(preferences: prefs),
        ),
      );
      addTearDown(() async {
        service.dispose();
        await account.changes.close();
        account.backing.dispose();
      });
      prefs.blockRead = Completer<void>();
      prefs.readEntered = Completer<void>();
      final gate = prefs.blockRead!;
      final stale = expectLater(service.readLocal(), throwsStateError);
      await prefs.readEntered!.future;
      tokens.value = null;
      account.changes.add(null);
      gate.complete();
      await stale;
    },
  );

  test('call and SMS stores have independent keys', () async {
    final preferences = _Preferences();
    final calls = SourceCallTransportStore(preferences: preferences);
    final sms = SourceSmsTransportStore(preferences: preferences);
    await calls.write('u', 's', 'server');
    expect(await sms.read('u', 's'), isNull);
    await sms.write('u', 's', 'legacy');
    expect(await calls.read('u', 's'), 'server');
  });

  test(
    'overlapping selections fail closed until first write finishes',
    () async {
      final facade = _DelayedFacade();
      final service = SourceCallTransportService(facade);
      addTearDown(() async {
        service.dispose();
        await facade.changes.close();
      });
      final old = service.generation;
      final pending = service.select(SourceCallTransport.server);
      expect(service.isChanging, isTrue);
      expect(service.current(old), isFalse);
      await expectLater(
        service.select(SourceCallTransport.legacy),
        throwsStateError,
      );
      expect(service.isChanging, isTrue);
      facade.pending.complete();
      await pending;
      expect(service.isChanging, isFalse);
      expect(service.current(old), isFalse);
    },
  );
}
