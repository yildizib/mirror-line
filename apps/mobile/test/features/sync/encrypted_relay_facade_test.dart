import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mirrorline/features/calls/domain/relay_call_observation.dart';
import 'package:mirrorline/features/calls/facade/call_facade.dart';
import 'package:mirrorline/features/sync/base/source_call_transport_store.dart';
import 'package:mirrorline/features/sync/facade/source_call_transport_facade.dart';
import 'package:mirrorline/features/sync/service/source_call_transport_service.dart';
import 'package:mirrorline/features/sync/service/native_product_event_service.dart';
import 'package:mirrorline/features/sync/facade/native_product_event_dispatcher.dart';
import 'package:logger/logger.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mirrorline/features/calls/domain/relay_call_updates.dart';
import 'package:mirrorline/features/permissions/service/source_purpose_consent_service.dart';
import 'package:mirrorline/features/sync/service/source_observation_outbox_service.dart';
import 'package:mirrorline/features/sync/service/main_mixed_observation_page_service.dart';
import 'package:mirrorline/features/sync/service/main_mixed_observation_evidence_service.dart';
import 'package:mirrorline/features/sync/service/main_stored_observation_ack_service.dart';
import 'package:mirrorline/features/sync/service/main_consumed_call_update_ack_service.dart';
import 'package:mirrorline/features/sync/service/main_call_scoped_compaction_service.dart';
import 'package:mirrorline/features/sync/service/main_selected_call_update_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_lookahead_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_foreground_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_receive_service.dart';
import 'package:mirrorline/features/sync/service/main_observation_policy_service.dart';
import 'package:mirrorline/features/sync/facade/main_foreground_relay_composition.dart';
import 'package:mirrorline/features/sms/domain/relay_sms_payload.dart';
import 'package:mirrorline/core/security/local_storage_crypto.dart';
import 'package:mirrorline/core/security/key_store.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/signed_envelope.dart';
import 'package:mirrorline/features/sync/base/call_scope_token.dart';
import 'package:mirrorline/features/sync/domain/stored_relay_observation.dart';
import 'package:mirrorline/features/sync/facade/main_call_compaction_facade.dart';
import 'package:mirrorline/features/notifications/base/notification_event_dao.dart';
import 'package:mirrorline/features/notifications/domain/relay_notification_payload.dart';
import 'package:mirrorline/core/data/database.dart';
import 'package:mirrorline/core/security/secure_key_value_store.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/key_lifecycle/base/device_key_vault.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_lifecycle_gateway.dart';
import 'package:mirrorline/features/key_lifecycle/base/key_rotation_crypto.dart';
import 'package:mirrorline/features/key_lifecycle/domain/key_lifecycle_models.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_facade.dart';
import 'package:mirrorline/features/key_lifecycle/facade/key_lifecycle_composition_provider.dart';
import 'package:mirrorline/features/sync/base/protocol_v1/protocol_crypto.dart';
import 'package:mirrorline/features/sync/base/relay_mailbox_gateway.dart';
import 'package:mirrorline/features/sync/base/sync_persistence_dao.dart';
import 'package:mirrorline/features/sync/domain/sync_persistence_models.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_facade.dart';
import 'package:mirrorline/features/sync/facade/encrypted_relay_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_composition_provider.dart';
import 'package:mirrorline/features/sync/facade/relay_mailbox_facade.dart';
import 'package:mirrorline/features/sync/ui_service/relay_test_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _user = '00000000-0000-4000-8000-000000000001';
const _sender = '00000000-0000-4000-8000-000000000002';
const _recipient = '00000000-0000-4000-8000-000000000003';
const _receiptId = '00000000-0000-4000-8000-000000000004';

void main() {
  sqfliteFfiInit();
  test('call and SMS authorization gates admission and every retry', () async {
    final now = DateTime.utc(2026, 11, 29);
    var senderClock = now;
    var persistenceClock = now;
    var recipientClock = now;
    final storage = _Storage();
    final directory = <String, Map<String, Object?>>{};
    final vaults = <String, DeviceKeyVault>{};
    for (final (id, seed) in [(_sender, 1), (_recipient, 2)]) {
      final vault = DeviceKeyVault(
        userId: _user,
        deviceId: id,
        storage: storage,
      );
      vaults[id] = vault;
      await vault.installRegisteredKeys(
        signing: await Ed25519().newKeyPairFromSeed(List.filled(32, seed)),
        encryption: await X25519().newKeyPairFromSeed(
          List.filled(32, seed + 4),
        ),
        activatedAt: now,
      );
      final record = (await vault.read())!;
      directory[id] = {
        'userId': _user,
        'deviceId': id,
        'activeKeyVersion': 1,
        'recoveryRequired': false,
        'keys': [
          DevicePublicKeyVersion.fromJson(
            Map<String, Object?>.from((record['keys'] as List).single as Map),
          ).toJson(),
        ],
      };
    }
    for (final (id, peer) in [(_sender, _recipient), (_recipient, _sender)]) {
      final vault = vaults[id]!;
      final record = (await vault.read())!;
      final key = (directory[peer]!['keys'] as List).single as Map;
      record['comparedPeers'] = {
        peer: {
          'keyVersion': 1,
          'keyFingerprint': ProtocolCrypto.pairingKeyFingerprint(
            KeyRotationCrypto.decode(key['signingPublicKey'] as String, 32),
            KeyRotationCrypto.decode(key['encryptionPublicKey'] as String, 32),
          ),
        },
      };
      await vault.write(record);
    }
    final senderGateway = _Keys(_sender, directory);
    KeyLifecycleFacade keys(String id, _Keys gateway) => KeyLifecycleFacade(
      userId: _user,
      deviceId: id,
      vault: vaults[id]!,
      gateway: gateway,
      accessToken: () async => 'qa-token',
      clock: () => id == _sender ? senderClock : now,
    );
    final databases = <SyncPersistenceDao, Database>{};
    Future<SyncPersistenceDao> dao() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: AppDatabase.schemaVersion,
          onConfigure: AppDatabase.instance.configureDatabase,
          onCreate: AppDatabase.instance.createTables,
        ),
      );
      addTearDown(db.close);
      final result = SyncPersistenceDao.forDatabase(
        db,
        clock: () => persistenceClock,
        keyLoader: () async => SecretKey(List.filled(32, 7)),
      );
      databases[result] = db;
      return result;
    }

    final transport = _Mailbox(now);
    var current = true;
    Future<void> Function()? accessHook;
    EncryptedRelayFacade relay(
      String id,
      _Keys gateway,
      SyncPersistenceDao dao,
    ) => EncryptedRelayFacade(
      keys: keys(id, gateway),
      mailbox: RelayMailboxFacade(
        userId: _user,
        deviceId: id,
        gateway: RelayMailboxGateway(transport),
        accessToken: () async {
          await accessHook?.call();
          return 'qa-token';
        },
      ),
      dao: dao,
      sessionCurrent: () async => current,
      clock: () => recipientClock,
      localKeyLoader: () async => SecretKey(List.filled(32, 7)),
    );
    await keys(_sender, senderGateway).trustedPeerKey(_recipient);
    // Call/SMS types require caller authorization at admission and every send.
    final productDao = await dao();
    final productRelay = relay(_sender, senderGateway, productDao);
    for (final type in [
      RelayCallObservation.messageType,
      RelayCallStatus.messageType,
      RelayCallInfo.messageType,
    ]) {
      await expectLater(
        productRelay.enqueue(
          peerDeviceId: _recipient,
          messageType: type,
          plaintext: utf8.encode('private'),
          authorizeCallSms:
              ({
                required messageType,
                required peerDeviceId,
                messageId,
              }) async => true,
        ),
        throwsA(
          isA<RelayMailboxException>().having(
            (e) => e.code,
            'code',
            'CALL_SEQUENCE_REQUIRED',
          ),
        ),
      );
    }
    final protectedTypes = [
      'mirrorline.sms.incoming.v1',
      'mirrorline.sms.outgoing.v1',
      'mirrorline.sms.status.v1',
      'mirrorline.call.rejected.v1',
      'mirrorline.sms.incoming.v1',
      'mirrorline.sms.outgoing.v1',
      'mirrorline.sms.status.v1',
    ];
    Future<bool> deny({
      required String messageType,
      required String peerDeviceId,
      String? messageId,
    }) async => false;
    Future<bool> fail({
      required String messageType,
      required String peerDeviceId,
      String? messageId,
    }) async => throw StateError('private detail');
    for (final type in protectedTypes) {
      for (final guard in <CallSmsAuthorization?>[null, deny, fail]) {
        await expectLater(
          productRelay.enqueue(
            peerDeviceId: _recipient,
            messageType: type,
            plaintext: utf8.encode('private'),
            authorizeCallSms: guard,
          ),
          throwsA(
            isA<RelayMailboxException>().having(
              (e) => e.code,
              'code',
              'CONSENT_REQUIRED',
            ),
          ),
        );
      }
    }
    expect(await productDao.pendingEnvelopes('outbox'), isEmpty);
    var admissionChecks = 0;
    await expectLater(
      productRelay.enqueue(
        peerDeviceId: _recipient,
        messageType: protectedTypes.first,
        plaintext: utf8.encode('private'),
        authorizeCallSms:
            ({required messageType, required peerDeviceId, messageId}) async =>
                ++admissionChecks == 1,
      ),
      throwsA(
        isA<RelayMailboxException>().having(
          (e) => e.code,
          'code',
          'CONSENT_REQUIRED',
        ),
      ),
    );
    expect(await productDao.pendingEnvelopes('outbox'), isEmpty);
    var authorized = true;
    var guardChecks = 0;
    Future<bool> allow({
      required String messageType,
      required String peerDeviceId,
      String? messageId,
    }) async {
      expect(messageType, protectedTypes[3]);
      expect(peerDeviceId, _recipient);
      guardChecks++;
      return authorized;
    }

    final protectedId = await productRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: protectedTypes[3],
      plaintext: utf8.encode('private'),
      authorizeCallSms: allow,
    );
    expect(guardChecks, 2);
    var productSends = 0;
    transport.onSend = () => productSends++;
    for (final guards in <Map<String, CallSmsAuthorization>>[
      {},
      {protectedId: deny},
      {protectedId: fail},
    ]) {
      await expectLater(
        productRelay.flushOutbox(callSmsAuthorizations: guards),
        throwsA(
          isA<RelayMailboxException>().having(
            (e) => e.code,
            'code',
            'CONSENT_REQUIRED',
          ),
        ),
      );
      expect(productSends, 0);
      expect(await productDao.pendingEnvelopes('outbox'), hasLength(1));
    }
    // Authorization is checked again immediately before network I/O.
    var sendChecks = 0;
    await expectLater(
      productRelay.flushOutbox(
        callSmsAuthorizations: {
          protectedId:
              ({
                required messageType,
                required peerDeviceId,
                messageId,
              }) async => ++sendChecks <= 2,
        },
      ),
      throwsA(
        isA<RelayMailboxException>().having(
          (e) => e.code,
          'code',
          'CONSENT_REQUIRED',
        ),
      ),
    );
    expect(productSends, 0);
    transport.loseSend = true;
    await expectLater(
      productRelay.flushOutbox(callSmsAuthorizations: {protectedId: allow}),
      throwsA(isA<RelayMailboxException>()),
    );
    final acceptedWire = jsonEncode(transport.envelope);
    authorized = false;
    await expectLater(
      productRelay.flushOutbox(callSmsAuthorizations: {protectedId: allow}),
      throwsA(
        isA<RelayMailboxException>().having(
          (e) => e.code,
          'code',
          'CONSENT_REQUIRED',
        ),
      ),
    );
    expect(productSends, 1);
    expect(await productDao.pendingEnvelopes('outbox'), hasLength(1));
    authorized = true;
    expect(
      await productRelay.flushOutbox(
        callSmsAuthorizations: {protectedId: allow},
      ),
      1,
    );
    expect(jsonEncode(transport.envelope), acceptedWire);
    expect(productSends, 2);
    expect(await productDao.pendingEnvelopes('outbox'), isEmpty);
    transport.onSend = null;

    final genericDao = await dao();
    final genericRelay = relay(_sender, senderGateway, genericDao);
    Future<bool> genericGuard({
      required String messageType,
      required String peerDeviceId,
      String? messageId,
    }) async => true;
    final genericCall = await genericRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('call'),
      authorizeCallSms: genericGuard,
    );
    final genericSms = await genericRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('sms'),
      authorizeCallSms: genericGuard,
    );
    await genericRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'unrelated.v1',
      plaintext: utf8.encode('other'),
    );
    expect(
      await genericRelay.flushOutbox(
        callSmsAuthorizations: {
          genericCall: genericGuard,
          genericSms: genericGuard,
        },
      ),
      1,
    );
    expect(transport.envelope!['messageType'], 'unrelated.v1');
    expect(
      (await genericDao.pendingEnvelopes(
        'outbox',
      )).map((e) => e.messageId).toSet(),
      {genericCall, genericSms},
    );

    final exactDao = await dao();
    final exactRelay = relay(_sender, senderGateway, exactDao);
    Future<bool> anyGuard({
      required String messageType,
      required String peerDeviceId,
      String? messageId,
    }) async => true;
    final callId = await exactRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('call'),
      authorizeCallSms: anyGuard,
    );
    final smsId = await exactRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('sms'),
      authorizeCallSms: anyGuard,
    );
    await exactRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'unrelated.v1',
      plaintext: utf8.encode('other'),
    );
    const other = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    expect(
      () => (exactRelay as dynamic).flushObservation(
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
      ),
      throwsA(isA<NoSuchMethodError>()),
    );
    await expectLater(
      exactDao.pendingObservation(
        userId: _user,
        deviceId: _sender,
        peerDeviceId: _recipient,
        messageId: callId,
        messageType: 'mirrorline.sms.outgoing.v1',
      ),
      throwsArgumentError,
    );
    expect(
      await exactDao.pendingObservation(
        userId: other,
        deviceId: _sender,
        peerDeviceId: _recipient,
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
      ),
      isNull,
    );
    expect(
      await exactDao.pendingObservation(
        userId: _user,
        deviceId: _sender,
        peerDeviceId: other,
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
      ),
      isNull,
    );
    expect(
      await exactDao.pendingObservation(
        userId: _user,
        deviceId: _sender,
        peerDeviceId: _recipient,
        messageId: callId,
        messageType: 'mirrorline.call.incoming.v1',
      ),
      isNull,
    );
    expect(
      await exactRelay.flushObservation(
        messageId: callId,
        messageType: 'mirrorline.call.incoming.v1',
        peerDeviceId: _recipient,
        authorize: anyGuard,
      ),
      isFalse,
    );
    var exactSends = 0;
    transport.onSend = () => exactSends++;
    await expectLater(
      exactRelay.flushObservation(
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize: deny,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    var exactChecks = 0;
    await expectLater(
      exactRelay.flushObservation(
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize:
            ({required messageType, required peerDeviceId, messageId}) async =>
                ++exactChecks < 5,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(exactSends, 0);
    transport.loseSend = true;
    await expectLater(
      exactRelay.flushObservation(
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize: anyGuard,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    final wire = jsonEncode(transport.envelope);
    expect(
      await exactRelay.flushObservation(
        messageId: callId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize: anyGuard,
      ),
      isTrue,
    );
    expect(jsonEncode(transport.envelope), wire);
    expect(exactSends, 2);
    final remaining = await exactDao.pendingEnvelopes('outbox');
    expect(remaining.map((e) => e.messageId), contains(smsId));
    expect(remaining, hasLength(2));
    final purgedId = await exactRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('purged'),
      authorizeCallSms: anyGuard,
    );
    final keyStarted = Completer<void>();
    final releaseKey = Completer<void>();
    senderGateway.beforeKeys = () async {
      if (!keyStarted.isCompleted) keyStarted.complete();
      await releaseKey.future;
    };
    final sendsBeforePurge = exactSends;
    final inFlight = exactRelay.flushObservation(
      messageId: purgedId,
      messageType: 'mirrorline.sms.incoming.v1',
      peerDeviceId: _recipient,
      authorize: anyGuard,
    );
    await keyStarted.future;
    await exactDao.acknowledgeEnvelope(_user, _sender, purgedId);
    releaseKey.complete();
    await expectLater(inFlight, throwsA(isA<RelayMailboxException>()));
    senderGateway.beforeKeys = null;
    expect(exactSends, sendsBeforePurge);
    transport.onSend = null;
    transport.envelope = null;

    final consent = SourcePurposeConsentService(
      (_) async => const PurposeScope(_user, _sender, _recipient, 'private'),
    );
    addTearDown(consent.dispose);
    consent.foreground(true);
    await consent.grant(SourcePurpose.callObservation);
    await consent.grant(SourcePurpose.smsObservation);
    final outboxDao = await dao();
    final outboxRelay = relay(_sender, senderGateway, outboxDao);
    final outbox = SourceObservationOutboxService(
      relay: outboxRelay,
      consent: consent,
      clock: () => now,
    );
    // Real production dispatch → guarded CallFacade → encrypted sequenced
    // outbox → fake mailbox HTTP, with real two-device keys and SQLite.
    FlutterSecureStorage.setMockInitialValues({});
    databaseFactory = databaseFactoryFfi;
    final oldPath = PathProviderPlatform.instance;
    final tempPath = await Directory.systemTemp.createTemp(
      'source_call_ingress',
    );
    PathProviderPlatform.instance = _CallPath(tempPath.path);
    final policyPrefs = _CallPrefs();
    final policyStore = SourceCallTransportStore(preferences: policyPrefs);
    await policyStore.write(_user, _sender, 'server');
    final productionRelay = relay(_sender, senderGateway, await dao());
    final callTokens = _TokenStore()
      ..value = const AccountTokenSet(
        userId: _user,
        deviceId: _sender,
        accessToken: 'test-token',
        refreshToken: 'test-refresh',
      );
    final callAccount = AccountSessionFacade(
      gateway: _CallSourceDevices(),
      tokenStore: callTokens,
    );
    final callSelection = SourceCallTransportService(
      SourceCallTransportFacade(account: callAccount, store: policyStore),
    );
    var legacySends = 0;
    var serverPosts = 0;
    transport.onSend = () => serverPosts++;
    transport.envelope = null;
    final production = ProviderContainer(
      overrides: [
        nativeProductEventDispatcherProvider.overrideWith(
          (ref) => ref.read(nativeProductEventServiceProvider).dispatch,
        ),
        sourceCallTransportServiceProvider.overrideWithValue(callSelection),
        sourcePurposeConsentServiceProvider.overrideWithValue(consent),
        encryptedRelayFacadeProvider.overrideWith((_) async => productionRelay),
        callFacadeProvider.overrideWith(
          (ref) => CallFacade(
            ref: ref,
            logger: Logger(),
            isSource: () => true,
            sendOrQueue: (type, payload) async {
              legacySends++;
              return true;
            },
            guardedSendOrQueue: (type, payload, guard) async {
              if (guard()) legacySends++;
              return true;
            },
            notify:
                ({
                  required id,
                  required title,
                  required body,
                  payload,
                }) async {},
          ),
        ),
      ],
    );
    final nativeDispatch = production.read(
      nativeProductEventDispatcherProvider,
    );
    const nativeGeneration = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    await nativeDispatch('onCall', {
      'state': 'RINGING',
      'number': '123',
      'callGeneration': nativeGeneration,
    });
    expect(serverPosts, 1);
    expect(legacySends, 0);
    expect(transport.envelope, isNotNull);
    final savedNativeCalls = await production
        .read(callFacadeProvider.notifier)
        .loadRecent(limit: 10);
    expect(savedNativeCalls, hasLength(1));
    await nativeDispatch('onCall', {
      'state': 'MISSED',
      'callGeneration': nativeGeneration,
    });
    expect(serverPosts, 1);
    expect(legacySends, 0);
    expect(
      (await production.read(callFacadeProvider.notifier).loadRecent(limit: 10))
          .single
          .status,
      'ringing',
    );
    consent.withdraw(SourcePurpose.callObservation);
    await nativeDispatch('onCall', {
      'state': 'RINGING',
      'callGeneration': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
    });
    expect(serverPosts, 1);
    expect(legacySends, 0);
    expect(
      await production.read(callFacadeProvider.notifier).loadRecent(limit: 10),
      hasLength(1),
    );
    expect(await consent.grant(SourcePurpose.callObservation), isTrue);

    // A lost server response cannot switch the same episode to legacy or
    // automatically repeat an uncertain send.
    const lostGeneration = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
    transport.loseSend = true;
    await expectLater(
      nativeDispatch('onCall', {
        'state': 'RINGING',
        'callGeneration': lostGeneration,
      }),
      throwsA(anything),
    );
    expect(serverPosts, 2);
    await nativeDispatch('onCall', {
      'state': 'MISSED',
      'callGeneration': lostGeneration,
    });
    expect(serverPosts, 2);
    expect(legacySends, 0);
    production.dispose();
    callSelection.dispose();
    callAccount.dispose();
    await AppDatabase.instance.close();
    PathProviderPlatform.instance = oldPath;
    await tempPath.delete(recursive: true);
    transport.onSend = null;
    transport.envelope = null;

    final callEvent = RelayCallObservation(
      callId: 'call',
      number: '',
      contactName: '',
      observedAt: now.millisecondsSinceEpoch,
      notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
    );
    final smsEvent = RelaySmsIncomingPayload(
      id: 'sms',
      address: '',
      contactName: '',
      body: 'hello',
      threadId: '',
      timestamp: now.millisecondsSinceEpoch,
      notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
    );
    final callLease = consent.capture(SourcePurpose.callObservation)!;
    final smsLease = consent.capture(SourcePurpose.smsObservation)!;
    final expiredCall = RelayCallObservation(
      callId: 'expired',
      number: '',
      contactName: '',
      observedAt: now
          .subtract(const Duration(seconds: 1))
          .millisecondsSinceEpoch,
      notAfter: now.millisecondsSinceEpoch,
    );
    await expectLater(
      outbox.enqueueCall(expiredCall, callLease),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(await outboxDao.pendingEnvelopes('outbox'), isEmpty);
    await expectLater(
      outbox.enqueueCall(callEvent, smsLease),
      throwsStateError,
    );
    final wrongConsent = SourcePurposeConsentService(
      (_) async => const PurposeScope(_user, _recipient, _sender, 'private'),
    );
    addTearDown(wrongConsent.dispose);
    wrongConsent.foreground(true);
    await wrongConsent.grant(SourcePurpose.callObservation);
    await expectLater(
      outbox.enqueueCall(
        callEvent,
        wrongConsent.capture(SourcePurpose.callObservation)!,
      ),
      throwsStateError,
    );
    Future<String> status(CapturedSourcePurposeLease lease) =>
        outbox.enqueueCallStatus(
          callId: 'call',
          status: 'ended',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
          lease: lease,
        );
    Future<String> info(CapturedSourcePurposeLease lease) =>
        outbox.enqueueCallInfo(
          callId: 'call',
          number: '123',
          contactName: null,
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
          lease: lease,
        );
    await expectLater(status(smsLease), throwsStateError);
    await expectLater(status(callLease), throwsStateError);
    final initialId = await outbox.enqueueCall(callEvent, callLease);
    expect(await outbox.retry(initialId), isTrue);
    final updateIds = await Future.wait([status(callLease), info(callLease)]);
    final statusId = updateIds[0];
    final infoId = updateIds[1];
    expect(statusId, isNot(infoId));
    final scopeToken = await CallScopeToken.derive(
      localKey: SecretKey(List.filled(32, 7)),
      ownerUserId: _user,
      ownerDeviceId: _sender,
      peerDeviceId: _recipient,
      callId: 'call',
    );
    expect(
      await outboxDao.lastCallSequence(
        userId: _user,
        sourceDeviceId: _sender,
        peerDeviceId: _recipient,
        callToken: scopeToken,
      ),
      2,
    );
    expect(await outboxRelay.flushOutbox(), 0);
    expect((await outboxDao.pendingEnvelopes('outbox')).length, 2);
    transport.loseSend = true;
    await expectLater(
      outbox.retry(statusId),
      throwsA(isA<RelayMailboxException>()),
    );
    final statusWire = jsonEncode(transport.envelope);
    expect(await outbox.retry(statusId), isTrue);
    expect(jsonEncode(transport.envelope), statusWire);
    final statusEnvelope = Map<String, Object?>.from(transport.envelope!);
    expect(await outbox.retry(infoId), isTrue);
    final infoEnvelope = Map<String, Object?>.from(transport.envelope!);
    final recipientKeys = keys(_recipient, _Keys(_recipient, directory));
    final decodedStatus = RelayCallStatus.decode(
      await recipientKeys.decryptFromPeer(
        SignedEnvelope.decode(jsonEncode(statusEnvelope)),
      ),
    );
    final decodedInfo = RelayCallInfo.decode(
      await recipientKeys.decryptFromPeer(
        SignedEnvelope.decode(jsonEncode(infoEnvelope)),
      ),
    );
    expect(decodedStatus.callId, 'call');
    expect(decodedInfo.callId, 'call');
    expect({decodedStatus.sequence, decodedInfo.sequence}, {1, 2});
    transport.pullEnvelopes = [statusEnvelope, infoEnvelope];
    final inboundDao = await dao();
    final inbound = relay(_recipient, _Keys(_recipient, directory), inboundDao);
    final acksBeforeUpdates = transport.acks;
    final inboundResult = await inbound.pullNext((_, _, _) async {
      throw StateError('Call updates must not reach generic dispatch');
    });
    expect(inboundResult.dispatched, 0);
    expect(transport.acks, acksBeforeUpdates);
    final updatePage = await inbound.scanCallUpdatePage(
      beforeRequest: () async {},
    );
    expect(updatePage.observations, hasLength(2));
    var authorizationCurrent = true;
    Future<bool> updateAllowed({
      required ObservationEnvelopeIdentity envelope,
      required int observedAt,
      required int notAfter,
      required ObservationPurpose purpose,
    }) async =>
        authorizationCurrent &&
        purpose == ObservationPurpose.callObservation &&
        envelope.senderDeviceId == _sender;
    await expectLater(
      inbound.stageScannedCallUpdate(
        updatePage.observations.first,
        admissionCurrent: () => false,
        authorize: updateAllowed,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    await expectLater(
      inbound.stageScannedCallUpdate(
        updatePage.observations.first,
        admissionCurrent: () => true,
        authorize:
            ({
              required envelope,
              required observedAt,
              required notAfter,
              required purpose,
            }) async => false,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(
      await inboundDao.readMainCallPending(
        userId: _user,
        mainDeviceId: _recipient,
        sourceDeviceId: _sender,
        callToken: await CallScopeToken.deriveMain(
          localKey: SecretKey(List.filled(32, 7)),
          ownerUserId: _user,
          mainDeviceId: _recipient,
          sourceDeviceId: _sender,
          callId: 'call',
        ),
      ),
      isEmpty,
    );
    bool scopeFence() => current;
    for (final update in updatePage.observations) {
      final staged = await inbound.stageScannedCallUpdateWithScope(
        update,
        admissionCurrent: scopeFence,
        authorize: updateAllowed,
      );
      expect(staged.disposition, ReplayDisposition.accepted);
      final scope = staged.scope!;
      final fields = await inbound.resolveVerifiedMainCallScope(
        scope,
        ownerUserId: _user,
        sessionCurrent: scopeFence,
      );
      expect(fields.ownerUserId, _user);
      expect(fields.mainDeviceId, _recipient);
      expect(fields.sourceDeviceId, _sender);
      expect(fields.callId, 'call');
      await expectLater(
        inbound.resolveVerifiedMainCallScope(
          scope,
          ownerUserId: _sender,
          sessionCurrent: scopeFence,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      await expectLater(
        inbound.resolveVerifiedMainCallScope(
          scope,
          ownerUserId: _user,
          sessionCurrent: () => current,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      final otherFacade = relay(
        _recipient,
        _Keys(_recipient, directory),
        inboundDao,
      );
      await expectLater(
        otherFacade.resolveVerifiedMainCallScope(
          scope,
          ownerUserId: _user,
          sessionCurrent: scopeFence,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      current = false;
      await expectLater(
        inbound.resolveVerifiedMainCallScope(
          scope,
          ownerUserId: _user,
          sessionCurrent: scopeFence,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      current = true;
      recipientClock = now.add(const Duration(minutes: 2));
      await expectLater(
        inbound.resolveVerifiedMainCallScope(
          scope,
          ownerUserId: _user,
          sessionCurrent: scopeFence,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      recipientClock = now;
      final retryScope = await inbound.stageScannedCallUpdateWithScope(
        update,
        admissionCurrent: scopeFence,
        authorize: updateAllowed,
      );
      expect(retryScope.disposition, ReplayDisposition.idempotent);
      expect(retryScope.scope, isNotNull);
      expect(
        await inbound.stageScannedCallUpdate(
          update,
          admissionCurrent: () => true,
          authorize: updateAllowed,
        ),
        ReplayDisposition.idempotent,
      );
    }
    // Revocation observed after the transaction returns yields no scope while
    // preserving the durable stage for an idempotent fresh retry.
    final withdrawnDao = await dao();
    final withdrawnDb = databases[withdrawnDao]!;
    final withdrawnRelay = relay(
      _recipient,
      _Keys(_recipient, directory),
      withdrawnDao,
    );
    transport.pullEnvelopes = [statusEnvelope];
    final withdrawnPage = await withdrawnRelay.scanCallUpdatePage(
      beforeRequest: () async {},
    );
    Future<bool> withdrawAfterCommit({
      required ObservationEnvelopeIdentity envelope,
      required int observedAt,
      required int notAfter,
      required ObservationPurpose purpose,
    }) async => (await withdrawnDb.query('main_call_pending')).isEmpty;
    await expectLater(
      withdrawnRelay.stageScannedCallUpdateWithScope(
        withdrawnPage.observations.single,
        authorize: withdrawAfterCommit,
        admissionCurrent: scopeFence,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(await withdrawnDb.query('main_call_pending'), hasLength(1));
    final retryWithdrawn = await withdrawnRelay.stageScannedCallUpdateWithScope(
      withdrawnPage.observations.single,
      authorize: updateAllowed,
      admissionCurrent: scopeFence,
    );
    expect(retryWithdrawn.disposition, ReplayDisposition.idempotent);
    expect(retryWithdrawn.scope, isNotNull);
    transport.pullEnvelopes = [statusEnvelope, infoEnvelope];
    expect(
      await inbound.inspectConsumedCallUpdate(
        updatePage.observations.first,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      ConsumedCallUpdateEvidence.unresolved,
    );
    // Pending-only stage never authorizes an ACK.
    await expectLater(
      inbound.acknowledgeConsumedCallUpdate(
        updatePage.observations.first,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(transport.acks, acksBeforeUpdates);
    final inboundDb = databases[inboundDao]!;
    final incomingWrapper = StoredRelayObservation(
      ownerUserId: _user,
      ownerDeviceId: _recipient,
      senderUserId: _user,
      senderDeviceId: _sender,
      messageId: _receiptId,
      observedAt: callEvent.observedAt,
      messageType: RelayCallObservation.messageType,
      payload: utf8.decode(callEvent.encode()),
    );
    final incomingToken = await CallScopeToken.deriveMain(
      localKey: SecretKey(List.filled(32, 7)),
      ownerUserId: _user,
      mainDeviceId: _recipient,
      sourceDeviceId: _sender,
      callId: 'call',
    );
    await inboundDb.insert('relay_call_observation', {
      'owner_user_id': _user,
      'owner_device_id': _recipient,
      'sender_user_id': _user,
      'sender_device_id': _sender,
      'message_id': _receiptId,
      'observed_at': callEvent.observedAt,
      'encrypted_payload': await LocalStorageCrypto.encrypt(
        SecretKey(List.filled(32, 7)),
        incomingWrapper.encode(),
      ),
    });
    await inboundDb.insert('main_call_index', {
      'owner_user_id': _user,
      'owner_device_id': _recipient,
      'sender_device_id': _sender,
      'call_token': incomingToken,
      'incoming_message_id': _receiptId,
      'observed_at': callEvent.observedAt,
    });
    final compactor = MainCallCompactionFacade(
      dao: inboundDao,
      keyLoader: () async => SecretKey(List.filled(32, 7)),
    );
    expect(
      await compactor.compact(
        userId: _user,
        mainDeviceId: _recipient,
        sourceDeviceId: _sender,
        callId: 'call',
        sessionCurrent: () => true,
        authorize: () async => true,
      ),
      MainCallCompactionResult.compacted,
    );
    final ackItem = updatePage.observations.first;
    accessHook = () async {
      authorizationCurrent = false;
      accessHook = null;
    };
    await expectLater(
      inbound.acknowledgeConsumedCallUpdate(
        ackItem,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    authorizationCurrent = true;
    // Pick an exact message whose tombstone will be removed during token load.
    final firstConsumedId = (await inboundDb.query(
      'main_call_consumed_update',
      orderBy: 'sequence',
    )).first['message_id'];
    final matching = (await inboundDb.query(
      'replay_tombstone',
      where: 'message_id = ?',
      whereArgs: [firstConsumedId],
    )).single;
    accessHook = () async {
      accessHook = null;
      await inboundDb.delete(
        'replay_tombstone',
        where: 'message_id = ?',
        whereArgs: [firstConsumedId],
      );
    };
    final target = decodedStatus.sequence == 1
        ? ackItem
        : updatePage.observations.last;
    await expectLater(
      inbound.acknowledgeConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(
      await inbound.inspectConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      ConsumedCallUpdateEvidence.unresolved,
    );
    await inboundDb.insert('replay_tombstone', matching);
    final beforeInspectWrites = (await inboundDb.rawQuery(
      'SELECT total_changes() AS n',
    )).single['n'];
    expect(
      await inbound.inspectConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      ConsumedCallUpdateEvidence.verifiedConsumed,
    );
    expect(
      (await inboundDb.rawQuery('SELECT total_changes() AS n')).single['n'],
      beforeInspectWrites,
    );
    expect(transport.acks, acksBeforeUpdates);
    for (final table in ['main_call_checkpoint', 'relay_call_observation']) {
      final saved = (await inboundDb.query(table)).single;
      await inboundDb.update(table, {'encrypted_payload': 'corrupt'});
      final inspection = inbound.inspectConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      );
      await expectLater(inspection, throwsStateError);
      await inboundDb.update(table, {
        'encrypted_payload': saved['encrypted_payload'],
      });
    }
    final savedIndex = (await inboundDb.query('main_call_index')).single;
    await inboundDb.update('main_call_index', {
      'observed_at': (savedIndex['observed_at']! as int) + 1,
    });
    await expectLater(
      inbound.inspectConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      throwsStateError,
    );
    await inboundDb.update('main_call_index', {
      'observed_at': savedIndex['observed_at'],
    });
    final postEvidenceDao = _AfterEvidenceDao(
      inboundDb,
      now,
      () => authorizationCurrent = false,
    );
    final postEvidenceRelay = relay(
      _recipient,
      _Keys(_recipient, directory),
      postEvidenceDao,
    );
    final postEvidencePage = await postEvidenceRelay.scanCallUpdatePage(
      beforeRequest: () async {},
    );
    final postEvidenceTarget = decodedStatus.sequence == 1
        ? postEvidencePage.observations.first
        : postEvidencePage.observations.last;
    final writesBeforeWithdrawal = (await inboundDb.rawQuery(
      'SELECT total_changes() AS n',
    )).single['n'];
    await expectLater(
      postEvidenceRelay.inspectConsumedCallUpdate(
        postEvidenceTarget,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(authorizationCurrent, isFalse);
    authorizationCurrent = true;
    expect(
      (await inboundDb.rawQuery('SELECT total_changes() AS n')).single['n'],
      writesBeforeWithdrawal,
    );
    expect(transport.acks, acksBeforeUpdates);
    authorizationCurrent = false;
    await expectLater(
      inbound.inspectConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    authorizationCurrent = true;
    expect(transport.acks, acksBeforeUpdates);
    transport.loseAck = true;
    await expectLater(
      inbound.acknowledgeConsumedCallUpdate(
        target,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    final restartedInbound = relay(
      _recipient,
      _Keys(_recipient, directory),
      inboundDao,
    );
    final restartedPage = await restartedInbound.scanUnifiedObservationPage(
      beforeRequest: () async {},
    );
    final restartedItem = decodedStatus.sequence == 1
        ? restartedPage.items.first
        : restartedPage.items.last;
    final restartedTarget = await restartedInbound.bindUnifiedObservation(
      restartedItem,
      beforeRequest: () async {},
    );
    await restartedInbound.acknowledgeConsumedCallUpdate(
      restartedTarget,
      authorize: updateAllowed,
      admissionCurrent: () => true,
    );
    expect(transport.acks, acksBeforeUpdates + 2);
    expect(transport.ackPaths.last, contains('/$_receiptId/ack'));
    await expectLater(
      inbound.acknowledgeConsumedCallUpdate(
        restartedTarget,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    final savedProof = (await inboundDb.query(
      'main_call_consumed_update',
      where: 'message_id = ?',
      whereArgs: [firstConsumedId],
    )).single;
    await inboundDb.update(
      'main_call_consumed_update',
      {
        'encrypted_proof': await LocalStorageCrypto.encrypt(
          SecretKey(List.filled(32, 7)),
          'corrupt',
        ),
      },
      where: 'message_id = ?',
      whereArgs: [firstConsumedId],
    );
    await expectLater(
      restartedInbound.acknowledgeConsumedCallUpdate(
        restartedTarget,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(
      await restartedInbound.inspectConsumedCallUpdate(
        restartedTarget,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      ConsumedCallUpdateEvidence.unresolved,
    );
    await expectLater(
      inbound.inspectConsumedCallUpdate(
        restartedTarget,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    await inboundDb.update(
      'main_call_consumed_update',
      {'encrypted_proof': savedProof['encrypted_proof']},
      where: 'message_id = ?',
      whereArgs: [firstConsumedId],
    );
    accessHook = () async {
      current = false;
      accessHook = null;
    };
    await expectLater(
      restartedInbound.acknowledgeConsumedCallUpdate(
        restartedTarget,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    current = true;
    final expiredInbound = EncryptedRelayFacade(
      keys: keys(_recipient, _Keys(_recipient, directory)),
      mailbox: RelayMailboxFacade(
        userId: _user,
        deviceId: _recipient,
        gateway: RelayMailboxGateway(transport),
        accessToken: () async => 'qa-token',
      ),
      dao: inboundDao,
      sessionCurrent: () async => true,
      clock: () => now.add(const Duration(minutes: 2)),
      localKeyLoader: () async => SecretKey(List.filled(32, 7)),
    );
    final expiredPage = await expiredInbound.scanCallUpdatePage(
      beforeRequest: () async {},
    );
    await expectLater(
      expiredInbound.acknowledgeConsumedCallUpdate(
        expiredPage.observations.first,
        authorize: updateAllowed,
        admissionCurrent: () => true,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    await expectLater(
      expiredInbound.inspectConsumedCallUpdate(
        expiredPage.observations.first,
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(transport.acks, acksBeforeUpdates + 2);
    final cursorState = await inboundDao.observationMailboxCursor(
      _user,
      _recipient,
    );
    expect(cursorState.cursor, isNull);
    Future<ScannedObservation> scanUpdate(SignedEnvelope value) async {
      transport.pullEnvelopes = [
        Map<String, Object?>.from(jsonDecode(value.encode()) as Map),
      ];
      return (await inbound.scanCallUpdatePage(
        beforeRequest: () async {},
      )).observations.single;
    }

    final competing = await keys(_sender, senderGateway).encryptForPeer(
      peerDeviceId: _recipient,
      messageType: RelayCallStatus.messageType,
      plaintext: RelayCallStatus(
        callId: 'call',
        sequence: decodedStatus.sequence,
        status: 'missed',
        observedAt: now.millisecondsSinceEpoch,
        notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      ).encode(),
    );
    expect(
      await inbound.stageScannedCallUpdate(
        await scanUpdate(competing),
        admissionCurrent: () => true,
        authorize: updateAllowed,
      ),
      ReplayDisposition.conflict,
    );
    final conflictingScope = await inbound.stageScannedCallUpdateWithScope(
      await scanUpdate(competing),
      admissionCurrent: scopeFence,
      authorize: updateAllowed,
    );
    expect(conflictingScope.disposition, ReplayDisposition.conflict);
    expect(conflictingScope.scope, isNull);
    final forged = competing.withSignature(base64Encode(List.filled(64, 0)));
    await expectLater(
      inbound.stageScannedCallUpdate(
        await scanUpdate(forged),
        admissionCurrent: () => true,
        authorize: updateAllowed,
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      inbound.stageScannedCallUpdateWithScope(
        await scanUpdate(forged),
        admissionCurrent: scopeFence,
        authorize: updateAllowed,
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      inbound.inspectConsumedCallUpdate(
        await scanUpdate(forged),
        authorize: updateAllowed,
        admissionCurrent: scopeFence,
      ),
      throwsA(isA<Exception>()),
    );
    final expired = await keys(_sender, senderGateway).encryptForPeer(
      peerDeviceId: _recipient,
      messageType: RelayCallStatus.messageType,
      plaintext: RelayCallStatus(
        callId: 'expired-update',
        sequence: 1,
        status: 'ended',
        observedAt: now
            .subtract(const Duration(seconds: 1))
            .millisecondsSinceEpoch,
        notAfter: now.millisecondsSinceEpoch,
      ).encode(),
    );
    await expectLater(
      inbound.stageScannedCallUpdate(
        await scanUpdate(expired),
        admissionCurrent: () => true,
        authorize: updateAllowed,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    await expectLater(
      inbound.stageScannedCallUpdateWithScope(
        await scanUpdate(expired),
        admissionCurrent: scopeFence,
        authorize: updateAllowed,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(transport.acks, acksBeforeUpdates + 2);
    // A fresh page can ACK one consumed item without granting page completion.
    final gapEnvelope = await keys(_sender, senderGateway).encryptForPeer(
      peerDeviceId: _recipient,
      messageType: RelayCallStatus.messageType,
      plaintext: RelayCallStatus(
        callId: 'call',
        sequence: 3,
        status: 'ended',
        observedAt: now.millisecondsSinceEpoch,
        notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      ).encode(),
    );
    final gapMap = Map<String, Object?>.from(
      jsonDecode(gapEnvelope.encode()) as Map,
    );
    final consumedMap = decodedStatus.sequence == 1
        ? statusEnvelope
        : infoEnvelope;
    final ackServiceDao = await dao();
    final ackServiceDb = databases[ackServiceDao]!;
    final ackRelay = relay(
      _recipient,
      _Keys(_recipient, directory),
      ackServiceDao,
    );
    transport.pullEnvelopes = [consumedMap, gapMap];
    final gapPage = await ackRelay.scanCallUpdatePage(
      beforeRequest: () async {},
    );
    late VerifiedMainCallScope compactionScope;
    for (final item in gapPage.observations) {
      final staged = await ackRelay.stageScannedCallUpdateWithScope(
        item,
        admissionCurrent: scopeFence,
        authorize: updateAllowed,
      );
      expect(staged.disposition, ReplayDisposition.accepted);
      compactionScope = staged.scope!;
    }
    final gapCompactor = MainCallCompactionFacade(
      dao: ackServiceDao,
      keyLoader: () async => SecretKey(List.filled(32, 7)),
    );
    final scopedCompactor = MainCallScopedCompactionService(
      relay: ackRelay,
      compactor: gapCompactor,
    );
    var compactPolicy = true;
    Future<bool> scopedPolicy({
      required String ownerUserId,
      required String mainDeviceId,
      required String sourceDeviceId,
    }) async {
      expect(ownerUserId, _user);
      expect(mainDeviceId, _recipient);
      expect(sourceDeviceId, _sender);
      return compactPolicy;
    }

    Future<MainCallCompactionResult> compactScoped() => scopedCompactor.compact(
      scope: compactionScope,
      ownerUserId: _user,
      sessionCurrent: scopeFence,
      authorize: scopedPolicy,
    );
    final selectedUpdates = MainSelectedCallUpdateService(
      relay: ackRelay,
      compaction: scopedCompactor,
    );
    Future<MainSelectedCallUpdateResult> processSelected(
      UnifiedObservationItem? Function(List<UnifiedObservationItem>) select,
    ) => selectedUpdates.process(
      select: select,
      beforeRequest: () async {},
      authorizeUpdate: updateAllowed,
      authorizeCompaction: scopedPolicy,
      sessionCurrent: scopeFence,
    );
    final selectedAcks = transport.acks;
    expect(
      await processSelected((_) => null),
      MainSelectedCallUpdateResult.noSelection,
    );
    expect(
      await processSelected((items) => items.first),
      MainSelectedCallUpdateResult.unresolved,
    );
    expect(transport.acks, selectedAcks);
    final wrongPage = await inbound.scanUnifiedObservationPage(
      beforeRequest: () async {},
    );
    await expectLater(
      processSelected((_) => wrongPage.items.first),
      throwsStateError,
    );
    transport.pages = {
      null: (
        envelopes: [
          {...gapMap, 'messageType': 'mirrorline.call.unknown.v1'},
          consumedMap,
        ],
        next: null,
      ),
    };
    var invokedOnUnowned = false;
    expect(
      await processSelected((items) {
        invokedOnUnowned = true;
        throw StateError('Selector must not run on an unowned page');
      }),
      MainSelectedCallUpdateResult.blockedUnowned,
    );
    expect(invokedOnUnowned, isFalse);
    transport.pages = null;
    compactPolicy = false;
    await expectLater(
      processSelected((items) => items.first),
      throwsStateError,
    );
    compactPolicy = true;
    recipientClock = now.add(const Duration(minutes: 2));
    await expectLater(
      processSelected((items) => items.first),
      throwsA(isA<RelayMailboxException>()),
    );
    recipientClock = now;
    expect(transport.acks, selectedAcks);
    expect(await compactScoped(), MainCallCompactionResult.noUpdates);
    compactPolicy = false;
    await expectLater(compactScoped(), throwsStateError);
    compactPolicy = true;
    await expectLater(
      scopedCompactor.compact(
        scope: compactionScope,
        ownerUserId: _sender,
        sessionCurrent: scopeFence,
        authorize: scopedPolicy,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    await expectLater(
      scopedCompactor.compact(
        scope: compactionScope,
        ownerUserId: _user,
        sessionCurrent: () => current,
        authorize: scopedPolicy,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    final foreignCompactor = MainCallScopedCompactionService(
      relay: inbound,
      compactor: gapCompactor,
    );
    await expectLater(
      foreignCompactor.compact(
        scope: compactionScope,
        ownerUserId: _user,
        sessionCurrent: scopeFence,
        authorize: scopedPolicy,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    recipientClock = now.add(const Duration(minutes: 2));
    await expectLater(compactScoped(), throwsA(isA<RelayMailboxException>()));
    recipientClock = now;
    await ackServiceDb.insert(
      'relay_call_observation',
      (await inboundDb.query('relay_call_observation')).single,
    );
    await ackServiceDb.insert(
      'main_call_index',
      (await inboundDb.query('main_call_index')).single,
    );
    final pendingBeforeCorruption = await ackServiceDb.query(
      'main_call_pending',
      orderBy: 'sequence',
    );
    final laterPending = pendingBeforeCorruption.last;
    await ackServiceDb.update(
      'main_call_pending',
      {'encrypted_payload': 'corrupt'},
      where: 'message_id = ?',
      whereArgs: [laterPending['message_id']],
    );
    await expectLater(compactScoped(), throwsA(anything));
    expect(await ackServiceDb.query('main_call_checkpoint'), isEmpty);
    expect(await ackServiceDb.query('main_call_pending'), hasLength(2));
    await ackServiceDb.update(
      'main_call_pending',
      {'encrypted_payload': laterPending['encrypted_payload']},
      where: 'message_id = ?',
      whereArgs: [laterPending['message_id']],
    );
    final capBatch = ackServiceDb.batch();
    final otherCallToken = Uint8List.fromList(List.filled(32, 8));
    for (var i = 1; i <= 1024; i++) {
      capBatch.insert('main_call_consumed_update', {
        'owner_user_id': _user,
        'owner_device_id': _recipient,
        'sender_user_id': _user,
        'sender_device_id': _sender,
        'call_token': otherCallToken,
        'incoming_message_id': _receiptId,
        'sequence': i,
        'message_id':
            'cccccccc-cccc-4ccc-8ccc-${i.toString().padLeft(12, '0')}',
        'digest': Uint8List.fromList(List.filled(32, 1)),
        'encrypted_proof': 'placeholder',
      });
    }
    await capBatch.commit(noResult: true);
    expect(await compactScoped(), MainCallCompactionResult.staleOrBackpressure);
    expect(
      await processSelected((items) => items.first),
      MainSelectedCallUpdateResult.staleOrBackpressure,
    );
    expect(transport.acks, selectedAcks);

    expect(await ackServiceDb.query('main_call_pending'), hasLength(2));
    expect(
      await ackServiceDb.query('main_call_consumed_update'),
      hasLength(1024),
    );
    await ackServiceDb.delete(
      'main_call_consumed_update',
      where: 'call_token = ?',
      whereArgs: [otherCallToken],
    );
    expect(
      await processSelected((items) => items.first),
      MainSelectedCallUpdateResult.acknowledged,
    );
    expect(
      (await ackServiceDb.query('main_call_pending')).single['sequence'],
      3,
    );
    expect(
      await processSelected((items) => items.last),
      MainSelectedCallUpdateResult.blockedGap,
    );
    final beforeGapAck = transport.acks;
    expect(
      await selectedUpdates.process(
        blockOnAnyGap: true,
        select: (items) => items.first,
        beforeRequest: () async {},
        authorizeUpdate: updateAllowed,
        authorizeCompaction: scopedPolicy,
        sessionCurrent: scopeFence,
      ),
      MainSelectedCallUpdateResult.blockedGap,
    );
    expect(transport.acks, beforeGapAck);
    // The selected already-consumed first update remains ACKable even when
    // another pending update blocks compaction on a gap.
    expect(
      await processSelected((items) => items.first),
      MainSelectedCallUpdateResult.acknowledged,
    );

    final selectedProof = (await ackServiceDb.query(
      'main_call_consumed_update',
    )).single;
    await ackServiceDb.update('main_call_consumed_update', {
      'encrypted_proof': 'corrupt',
    });
    final beforeCorruptAck = transport.acks;
    await expectLater(
      processSelected((items) => items.first),
      throwsA(anything),
    );
    expect(transport.acks, beforeCorruptAck);
    await ackServiceDb.update('main_call_consumed_update', {
      'encrypted_proof': selectedProof['encrypted_proof'],
    });
    transport.loseAck = true;
    await expectLater(
      processSelected((items) => items.first),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(
      await processSelected((items) => items.first),
      MainSelectedCallUpdateResult.acknowledged,
    );
    final updateCensus = MainMixedObservationEvidenceService(relay: ackRelay);
    final updateCensusAcks = transport.acks;
    final updateCensusWrites = (await ackServiceDb.rawQuery(
      'SELECT total_changes() AS n',
    )).single['n'];
    final updateCensusResult = await updateCensus.inspect(
      beforeRequest: () async {},
      authorizeObservation: updateAllowed,
      authorizeCallUpdate: updateAllowed,
      sessionCurrent: scopeFence,
    );
    expect(updateCensusResult.status, MainMixedEvidenceStatus.unresolved);
    expect(
      (
        updateCensusResult.examined,
        updateCensusResult.verified,
        updateCensusResult.unresolved,
      ),
      (2, 1, 1),
    );
    expect(transport.acks, updateCensusAcks);
    expect(
      (await ackServiceDb.rawQuery('SELECT total_changes() AS n')).single['n'],
      updateCensusWrites,
    );

    final otherEnvelope = await keys(_sender, senderGateway).encryptForPeer(
      peerDeviceId: _recipient,
      messageType: 'unrelated.v1',
      plaintext: utf8.encode('unrelated'),
    );
    final otherMap = Map<String, Object?>.from(
      jsonDecode(otherEnvelope.encode()) as Map,
    );
    transport.simulateAckPurge = true;
    transport.receiptByMessage.clear();
    transport.acknowledgedReceipts.clear();
    transport.pages = {
      null: (envelopes: [otherMap, consumedMap, gapMap], next: null),
    };
    final exactService = MainConsumedCallUpdateAckService(relay: ackRelay);
    Future<MainConsumedCallUpdateAckResult> exact(
      UnifiedObservationItem? Function(List<UnifiedObservationItem>) select,
    ) => exactService.acknowledge(
      select: select,
      beforeRequest: () async {},
      authorizeCallUpdate: updateAllowed,
      sessionCurrent: () => current,
    );
    // A remote ACK may succeed while the local session or policy changes.
    // Do not report current authorization, even though the request was sent.
    transport.simulateAckPurge = false;
    transport.beforeAck = () async => current = false;
    await expectLater(
      exact((items) => items[1]),
      throwsA(isA<RelayMailboxException>()),
    );
    current = true;
    transport.beforeAck = () async => authorizationCurrent = false;
    await expectLater(
      exact((items) => items[1]),
      throwsA(isA<RelayMailboxException>()),
    );
    authorizationCurrent = true;
    transport.beforeAck = null;
    transport.simulateAckPurge = true;
    final ackCount = transport.acks;
    expect(
      await exact((_) => null),
      MainConsumedCallUpdateAckResult.noSelection,
    );
    await expectLater(exact((items) => items.first), throwsStateError);
    await expectLater(
      exact((items) => items.last),
      throwsA(isA<RelayMailboxException>()),
    );
    final foreign = await restartedInbound.scanUnifiedObservationPage(
      beforeRequest: () async {},
    );
    await expectLater(exact((_) => foreign.items[1]), throwsStateError);
    authorizationCurrent = false;
    await expectLater(
      exact((items) => items[1]),
      throwsA(isA<RelayMailboxException>()),
    );
    authorizationCurrent = true;
    current = false;
    await expectLater(exact((items) => items[1]), throwsStateError);
    current = true;
    expect(transport.acks, ackCount);
    transport.loseAck = true;
    await expectLater(
      exact((items) => items[1]),
      throwsA(isA<RelayMailboxException>()),
    );
    final consumedReceipt =
        transport.receiptByMessage[consumedMap['messageId']]!;
    final gapReceipt = transport.receiptByMessage[gapMap['messageId']]!;
    expect(transport.ackPaths.last, contains('/$consumedReceipt/ack'));
    expect(transport.ackPaths.last, isNot(contains('/$gapReceipt/ack')));
    // The accepted ACK purges only its exact receipt. Retry must scan afresh.
    expect(
      await exact((items) {
        expect(items, hasLength(2));
        return null;
      }),
      MainConsumedCallUpdateAckResult.noSelection,
    );
    await expectLater(
      exact((items) => items.last),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(transport.acks, ackCount + 1);
    expect(
      (await ackServiceDao.observationMailboxCursor(_user, _recipient)).cursor,
      isNull,
    );
    transport.simulateAckPurge = false;
    transport.pages = null;
    final secondMap = decodedStatus.sequence == 2
        ? statusEnvelope
        : infoEnvelope;
    transport.pullEnvelopes = [secondMap];
    final secondPage = await ackRelay.scanCallUpdatePage(
      beforeRequest: () async {},
    );
    final secondStage = await ackRelay.stageScannedCallUpdateWithScope(
      secondPage.observations.single,
      admissionCurrent: scopeFence,
      authorize: updateAllowed,
    );
    expect(secondStage.disposition, ReplayDisposition.accepted);
    final changedAfterCommit = await selectedUpdates.process(
      select: (items) => items.single,
      beforeRequest: () async {},
      authorizeUpdate: updateAllowed,
      sessionCurrent: scopeFence,
      authorizeCompaction:
          ({
            required ownerUserId,
            required mainDeviceId,
            required sourceDeviceId,
          }) async {
            final checkpoints = await ackServiceDb.query(
              'main_call_checkpoint',
            );
            return (checkpoints.single['last_sequence']! as int) < 3;
          },
    );
    expect(
      changedAfterCommit,
      MainSelectedCallUpdateResult.compactedPolicyChanged,
    );
    expect(await ackServiceDb.query('main_call_pending'), isEmpty);
    expect(await compactScoped(), MainCallCompactionResult.noUpdates);
    expect(transport.acks, ackCount + 1);
    expect(
      (await ackServiceDao.observationMailboxCursor(_user, _recipient)).cursor,
      isNull,
    );
    transport.pullEnvelopes = [gapMap];
    expect(
      await processSelected((items) => items.single),
      MainSelectedCallUpdateResult.acknowledged,
    );
    expect(
      (await ackServiceDao.observationMailboxCursor(_user, _recipient)).cursor,
      isNull,
    );
    transport.pullEnvelopes = null;
    expect(await outboxDao.pendingEnvelopes('outbox'), isEmpty);
    final retainedCall = await outbox.enqueueCall(
      RelayCallObservation(
        callId: 'retained',
        number: '',
        contactName: '',
        observedAt: callEvent.observedAt,
        notAfter: callEvent.notAfter,
      ),
      callLease,
    );
    final retriedSms = await outbox.enqueueSms(smsEvent, smsLease);
    await outboxRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'other.v1',
      plaintext: utf8.encode('unrelated'),
    );
    var adapterSends = 0;
    transport.onSend = () => adapterSends++;
    transport.loseSend = true;
    await expectLater(
      outbox.retry(retainedCall),
      throwsA(isA<RelayMailboxException>()),
    );
    consent.withdraw(SourcePurpose.callObservation);
    await consent.grant(SourcePurpose.callObservation);
    await expectLater(
      outbox.retry(retainedCall),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(adapterSends, 1);
    final restartedOutbox = SourceObservationOutboxService(
      relay: outboxRelay,
      consent: consent,
      clock: () => now,
    );
    expect(await restartedOutbox.retry(retainedCall), isFalse);
    transport.loseSend = true;
    await expectLater(
      outbox.retry(retriedSms),
      throwsA(isA<RelayMailboxException>()),
    );
    final smsWire = jsonEncode(transport.envelope);
    expect(await outbox.retry(retriedSms), isTrue);
    expect(jsonEncode(transport.envelope), smsWire);
    expect(adapterSends, 3);
    expect(
      (await outboxDao.pendingEnvelopes('outbox')).map((e) => e.messageId),
      contains(retainedCall),
    );
    expect(await outboxDao.pendingEnvelopes('outbox'), hasLength(2));
    final admissionStarted = Completer<void>();
    final releaseAdmission = Completer<void>();
    senderGateway.beforeKeys = () async {
      if (!admissionStarted.isCompleted) admissionStarted.complete();
      await releaseAdmission.future;
    };
    final interrupted = outbox.enqueueCall(
      RelayCallObservation(
        callId: 'interrupted',
        number: '',
        contactName: '',
        observedAt: callEvent.observedAt,
        notAfter: callEvent.notAfter,
      ),
      consent.capture(SourcePurpose.callObservation)!,
    );
    await admissionStarted.future;
    consent.withdraw(SourcePurpose.callObservation);
    releaseAdmission.complete();
    await expectLater(interrupted, throwsA(isA<RelayMailboxException>()));
    senderGateway.beforeKeys = null;
    expect(await outboxDao.pendingEnvelopes('outbox'), hasLength(2));
    expect(adapterSends, 3);
    final fencedDao = await dao();
    final revokingConsent = _RevokingConsent();
    addTearDown(revokingConsent.dispose);
    revokingConsent.foreground(true);
    await revokingConsent.grant(SourcePurpose.callObservation);
    final fencedOutbox = SourceObservationOutboxService(
      relay: relay(_sender, senderGateway, fencedDao),
      consent: revokingConsent,
      clock: () => now,
    );
    await expectLater(
      fencedOutbox.enqueueCall(
        callEvent,
        revokingConsent.capture(SourcePurpose.callObservation)!,
      ),
      throwsStateError,
    );
    expect(revokingConsent.admissionChecks, 2);
    expect(await fencedDao.pendingEnvelopes('outbox'), isEmpty);
    // Revocation during sequenced SQLite admission rolls back seq0 too.
    expect(
      await fencedDao.lastCallSequence(
        userId: _user,
        sourceDeviceId: _sender,
        peerDeviceId: _recipient,
        callToken: scopeToken,
      ),
      isNull,
    );
    expect(adapterSends, 3);
    final cleanupDao = await dao();
    final cleanupRelay = relay(_sender, senderGateway, cleanupDao);
    final cleanupId = await cleanupRelay.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('accepted'),
      authorizeCallSms: anyGuard,
    );
    transport.loseSend = true;
    await expectLater(
      cleanupRelay.flushObservation(
        messageId: cleanupId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize: anyGuard,
      ),
      throwsA(isA<RelayMailboxException>()),
    );
    final acceptedOnServer = jsonEncode(transport.envelope);
    persistenceClock = now.add(const Duration(hours: 24));
    expect(
      await cleanupRelay.cleanupObservationOutbox(ownerCurrent: () => true),
      1,
    );
    expect(await cleanupDao.pendingEnvelopes('outbox'), isEmpty);
    expect(jsonEncode(transport.envelope), acceptedOnServer);
    expect(
      await cleanupRelay.flushObservation(
        messageId: cleanupId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize: anyGuard,
      ),
      isFalse,
    );
    persistenceClock = now;
    transport.onSend = null;
    transport.envelope = null;

    // The owner gate is shared even by two facade instances. A POST that has
    // started finishes (including its lost response) before local cleanup.
    final gateDao = await dao();
    final gateSender = relay(_sender, senderGateway, gateDao);
    final gateCleaner = relay(_sender, senderGateway, gateDao);
    final gateId = await gateSender.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('gate'),
      authorizeCallSms: anyGuard,
    );
    final postStarted = Completer<void>();
    final releasePost = Completer<void>();
    transport.beforePost = () async {
      postStarted.complete();
      await releasePost.future;
    };
    transport.loseSend = true;
    var postsDuringGate = 0;
    transport.onSend = () => postsDuringGate++;
    final sending = gateSender.flushObservation(
      messageId: gateId,
      messageType: 'mirrorline.sms.incoming.v1',
      peerDeviceId: _recipient,
      authorize: anyGuard,
    );
    final sendingResult = expectLater(
      sending,
      throwsA(isA<RelayMailboxException>()),
    );
    await postStarted.future;
    expect(
      await gateCleaner.flushOutbox(callSmsAuthorizations: {gateId: anyGuard}),
      0,
    );
    expect(postsDuringGate, 1);
    persistenceClock = now.add(const Duration(hours: 24));
    var cleaned = false;
    final cleaning = gateCleaner
        .cleanupObservationOutbox(ownerCurrent: () => true)
        .then((value) {
          cleaned = true;
          return value;
        });
    await Future<void>.delayed(Duration.zero);
    expect(cleaned, isFalse);
    final otherOwner = relay(
      _recipient,
      _Keys(_recipient, directory),
      await dao(),
    );
    expect(
      await otherOwner.cleanupObservationOutbox(ownerCurrent: () => true),
      0,
    );
    releasePost.complete();
    await sendingResult;
    expect(await cleaning, 1);
    expect(transport.envelope, isNotNull);
    transport.beforePost = null;
    persistenceClock = now;

    // A cleanup already queued before a send removes the expired row first.
    final cleanupFirstId = await gateSender.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('old'),
      authorizeCallSms: anyGuard,
    );
    persistenceClock = now.add(const Duration(hours: 24));
    var posts = 0;
    transport.onSend = () => posts++;
    final firstCleanup = gateCleaner.cleanupObservationOutbox(
      ownerCurrent: () => true,
    );
    final afterCleanup = gateSender.flushObservation(
      messageId: cleanupFirstId,
      messageType: 'mirrorline.sms.incoming.v1',
      peerDeviceId: _recipient,
      authorize: anyGuard,
    );
    expect(await firstCleanup, 1);
    expect(await afterCleanup, isFalse);
    expect(posts, 0);
    persistenceClock = now;

    // A queued send rechecks authorization after the first POST releases.
    final firstId = await gateSender.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('first'),
      authorizeCallSms: anyGuard,
    );
    final secondId = await gateSender.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('second'),
      authorizeCallSms: anyGuard,
    );
    final secondPostStarted = Completer<void>();
    final releaseSecondPost = Completer<void>();
    transport.beforePost = () async {
      secondPostStarted.complete();
      await releaseSecondPost.future;
    };
    final firstSend = gateSender.flushObservation(
      messageId: firstId,
      messageType: 'mirrorline.sms.incoming.v1',
      peerDeviceId: _recipient,
      authorize: anyGuard,
    );
    await secondPostStarted.future;
    var leaseCurrent = true;
    final waitingSend = gateCleaner.flushObservation(
      messageId: secondId,
      messageType: 'mirrorline.sms.incoming.v1',
      peerDeviceId: _recipient,
      authorize:
          ({required messageType, required peerDeviceId, messageId}) async =>
              leaseCurrent,
    );
    final waitingResult = expectLater(
      waitingSend,
      throwsA(isA<RelayMailboxException>()),
    );
    leaseCurrent = false;
    final postsBeforeRelease = posts;
    releaseSecondPost.complete();
    expect(await firstSend, isTrue);
    await waitingResult;
    expect(posts, postsBeforeRelease);
    transport.beforePost = null;
    final thirdId = await gateSender.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('third'),
      authorizeCallSms: anyGuard,
    );
    final thirdPostStarted = Completer<void>();
    final releaseThirdPost = Completer<void>();
    transport.beforePost = () async {
      thirdPostStarted.complete();
      await releaseThirdPost.future;
    };
    final thirdSend = gateSender.flushObservation(
      messageId: thirdId,
      messageType: 'mirrorline.sms.incoming.v1',
      peerDeviceId: _recipient,
      authorize: anyGuard,
    );
    await thirdPostStarted.future;
    final waitingCleanup = gateCleaner.cleanupObservationOutbox(
      ownerCurrent: () => true,
    );
    final cleanupResult = expectLater(
      waitingCleanup,
      throwsA(isA<RelayMailboxException>()),
    );
    current = false;
    releaseThirdPost.complete();
    expect(await thirdSend, isTrue);
    await cleanupResult;
    current = true;
    transport.beforePost = null;
    transport.onSend = null;
    // A callback must not deadlock by awaiting the same owner's gate.
    for (final nestedCleanup in [true, false]) {
      final reentryId = await gateSender.enqueue(
        peerDeviceId: _recipient,
        messageType: 'mirrorline.sms.incoming.v1',
        plaintext: utf8.encode('reentry'),
        authorizeCallSms: anyGuard,
      );
      Object? reentryFailure;
      final action = gateSender.flushObservation(
        messageId: reentryId,
        messageType: 'mirrorline.sms.incoming.v1',
        peerDeviceId: _recipient,
        authorize:
            ({required messageType, required peerDeviceId, messageId}) async {
              try {
                if (nestedCleanup) {
                  await gateCleaner.cleanupObservationOutbox(
                    ownerCurrent: () => true,
                  );
                } else {
                  await gateCleaner.flushObservation(
                    messageId: reentryId,
                    messageType: messageType,
                    peerDeviceId: peerDeviceId,
                    authorize: anyGuard,
                  );
                }
              } catch (error) {
                reentryFailure = error;
              }
              return false;
            },
      );
      await expectLater(
        action.timeout(const Duration(seconds: 3)),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(reentryFailure, isA<StateError>());
      // An exception must also release the gate for a later external call.
      expect(
        await gateCleaner.cleanupObservationOutbox(ownerCurrent: () => true),
        0,
      );
    }
    final crossOwnerId = await gateSender.enqueue(
      peerDeviceId: _recipient,
      messageType: 'mirrorline.sms.incoming.v1',
      plaintext: utf8.encode('cross-owner'),
      authorizeCallSms: anyGuard,
    );
    var checkedOtherOwner = false;
    await expectLater(
      gateSender
          .flushObservation(
            messageId: crossOwnerId,
            messageType: 'mirrorline.sms.incoming.v1',
            peerDeviceId: _recipient,
            authorize:
                ({
                  required messageType,
                  required peerDeviceId,
                  messageId,
                }) async {
                  expect(
                    await otherOwner.cleanupObservationOutbox(
                      ownerCurrent: () => true,
                    ),
                    0,
                  );
                  checkedOtherOwner = true;
                  return false;
                },
          )
          .timeout(const Duration(seconds: 3)),
      throwsA(isA<RelayMailboxException>()),
    );
    expect(checkedOtherOwner, isTrue);
  });

  test(
    'offline outbox retries exact bytes and durable inbox never repeats dispatch',
    () async {
      final now = DateTime.utc(2026, 11, 29);
      var senderClock = now;
      var persistenceClock = now;
      final storage = _Storage();
      final directory = <String, Map<String, Object?>>{};
      final vaults = <String, DeviceKeyVault>{};
      for (final (id, seed) in [(_sender, 1), (_recipient, 2)]) {
        final vault = DeviceKeyVault(
          userId: _user,
          deviceId: id,
          storage: storage,
        );
        vaults[id] = vault;
        await vault.installRegisteredKeys(
          signing: await Ed25519().newKeyPairFromSeed(List.filled(32, seed)),
          encryption: await X25519().newKeyPairFromSeed(
            List.filled(32, seed + 4),
          ),
          activatedAt: now,
        );
        final record = (await vault.read())!;
        directory[id] = {
          'userId': _user,
          'deviceId': id,
          'activeKeyVersion': 1,
          'recoveryRequired': false,
          'keys': [
            DevicePublicKeyVersion.fromJson(
              Map<String, Object?>.from((record['keys'] as List).single as Map),
            ).toJson(),
          ],
        };
      }
      for (final (id, peer) in [(_sender, _recipient), (_recipient, _sender)]) {
        final vault = vaults[id]!;
        final record = (await vault.read())!;
        final key = (directory[peer]!['keys'] as List).single as Map;
        record['comparedPeers'] = {
          peer: {
            'keyVersion': 1,
            'keyFingerprint': ProtocolCrypto.pairingKeyFingerprint(
              KeyRotationCrypto.decode(key['signingPublicKey'] as String, 32),
              KeyRotationCrypto.decode(
                key['encryptionPublicKey'] as String,
                32,
              ),
            ),
          },
        };
        await vault.write(record);
      }
      final senderGateway = _Keys(_sender, directory);
      final receiverGateway = _Keys(_recipient, directory);
      KeyLifecycleFacade keys(String id, _Keys gateway) => KeyLifecycleFacade(
        userId: _user,
        deviceId: id,
        vault: vaults[id]!,
        gateway: gateway,
        accessToken: () async => 'qa-token',
        clock: () => id == _sender ? senderClock : now,
      );
      Database? notificationDb;
      Future<SyncPersistenceDao> dao({bool notification = false}) async {
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            singleInstance: false,
            version: AppDatabase.schemaVersion,
            onConfigure: AppDatabase.instance.configureDatabase,
            onCreate: AppDatabase.instance.createTables,
          ),
        );
        addTearDown(db.close);
        if (notification) notificationDb = db;
        return SyncPersistenceDao.forDatabase(
          db,
          clock: () => persistenceClock,
        );
      }

      final senderDao = await dao();
      final recipientDao = await dao(notification: true);
      final transport = _Mailbox(now);
      var receiverClock = now;
      var current = true;
      Future<void> Function()? onMailboxToken;
      void Function()? onSessionRead;
      EncryptedRelayFacade relay(
        String id,
        _Keys gateway,
        SyncPersistenceDao dao,
      ) => EncryptedRelayFacade(
        keys: keys(id, gateway),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: id,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async {
            await onMailboxToken?.call();
            return 'qa-token';
          },
        ),
        dao: dao,
        sessionCurrent: () async {
          onSessionRead?.call();
          return current;
        },
        clock: () => receiverClock,
      );
      await keys(_sender, senderGateway).trustedPeerKey(_recipient);
      FlutterSecureStorage.setMockInitialValues({});
      final notificationSender = relay(_sender, senderGateway, senderDao);
      final notificationReceiver = relay(
        _recipient,
        receiverGateway,
        recipientDao,
      );
      Future<ScannedObservation> scanSigned(SignedEnvelope envelope) async {
        transport.envelope = Map<String, Object?>.from(
          jsonDecode(envelope.encode()) as Map,
        );
        return (await notificationReceiver.scanObservationPage(
          beforeRequest: () async {},
        )).observations.single;
      }

      Future<ScannedObservation> observation(
        String type,
        List<int> data,
      ) async => scanSigned(
        await keys(_sender, senderGateway).encryptForPeer(
          peerDeviceId: _recipient,
          messageType: type,
          plaintext: data,
        ),
      );
      var verifiedPolicyCalls = 0;
      Future<bool> allow({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async {
        verifiedPolicyCalls++;
        expect(envelope.senderUserId, _user);
        expect(envelope.recipientUserId, _user);
        expect(envelope.senderKeyVersion, 1);
        expect(envelope.recipientKeyVersion, 1);
        return envelope.senderDeviceId == _sender &&
            envelope.recipientDeviceId == _recipient &&
            observedAt == now.millisecondsSinceEpoch;
      }

      final call = await observation(
        RelayCallObservation.messageType,
        RelayCallObservation(
          callId: 'call',
          number: 'private number',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: (now.millisecondsSinceEpoch) + 600000,
        ).encode(),
      );
      final censusCall = Map<String, Object?>.from(transport.envelope!);
      expect(
        () => (notificationReceiver as dynamic).processObservation(
          admissionCurrent: () => true,
          RelayMessage(
            RelayReceipt(
              envelopeId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
              acceptedAt: now,
              expiresAt: now.add(const Duration(days: 7)),
            ),
            SignedEnvelope.decode(jsonEncode(transport.envelope)),
          ),
          authorize: allow,
        ),
        throwsA(isA<TypeError>()),
      );
      await expectLater(
        notificationSender.processObservation(
          admissionCurrent: () => true,
          call,
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, 0);
      expect(
        await notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        CallObservationEvidence.unresolved,
      );
      var admissionChecks = 0;
      await expectLater(
        notificationReceiver.processObservation(
          call,
          authorize: allow,
          admissionCurrent: () => ++admissionChecks < 2,
        ),
        throwsStateError,
      );
      expect(transport.acks, 0);
      expect(
        await recipientDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: true,
        ),
        isEmpty,
      );
      expect(await notificationDb!.query('main_call_index'), isEmpty);
      expect(await notificationDb!.query('replay_tombstone'), isEmpty);
      String? originalCallCipher;
      onMailboxToken = () async {
        onMailboxToken = null;
        final row = (await notificationDb!.query(
          'relay_call_observation',
        )).single;
        originalCallCipher = row['encrypted_payload'] as String;
        await notificationDb!.update('relay_call_observation', {
          'encrypted_payload': 'corrupt',
        });
      };
      await expectLater(
        notificationReceiver.processObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      expect(transport.acks, 0);
      await notificationDb!.update('relay_call_observation', {
        'encrypted_payload': originalCallCipher,
      });
      onMailboxToken = () async {
        onMailboxToken = null;
        current = false;
      };
      await expectLater(
        notificationReceiver.processObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, 0);
      current = true;
      transport.loseAck = true;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          call,
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      var storedCalls = await recipientDao.relayObservations(
        userId: _user,
        deviceId: _recipient,
        calls: true,
      );
      expect(storedCalls, hasLength(1));
      final indexed = (await notificationDb!.query('main_call_index')).single;
      expect(indexed['incoming_message_id'], storedCalls.single['message_id']);
      expect(
        indexed['call_token'],
        await CallScopeToken.deriveMain(
          localKey: await KeyStore.ensureLocalDatabaseKey(),
          ownerUserId: _user,
          mainDeviceId: _recipient,
          sourceDeviceId: _sender,
          callId: 'call',
        ),
      );
      expect(await notificationDb!.query('replay_tombstone'), hasLength(1));
      final callWrites = (await notificationDb!.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      final callAcks = transport.acks;
      expect(
        await notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        CallObservationEvidence.verifiedLocal,
      );
      expect(
        (await notificationDb!.rawQuery(
          'SELECT total_changes() AS n',
        )).single['n'],
        callWrites,
      );
      expect(transport.acks, callAcks);
      await expectLater(
        notificationSender.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      final callDb = notificationDb!;
      final callHistory = (await callDb.query('relay_call_observation')).single;
      await callDb.update('relay_call_observation', {
        'encrypted_payload': 'bad',
      });
      await expectLater(
        notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      await callDb.update('relay_call_observation', {
        'encrypted_payload': callHistory['encrypted_payload'],
      });
      await callDb.update('main_call_index', {
        'observed_at': (indexed['observed_at']! as int) + 1,
      });
      await expectLater(
        notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      await callDb.update('main_call_index', {
        'observed_at': indexed['observed_at'],
      });
      final tombstone = (await callDb.query('replay_tombstone')).single;
      await callDb.delete('replay_tombstone');
      expect(
        await notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        CallObservationEvidence.unresolved,
      );
      await callDb.insert('replay_tombstone', tombstone);
      final raceDao = _CallSnapshotDao(callDb, () async {
        await callDb.update('main_call_index', {
          'observed_at': (indexed['observed_at']! as int) + 1,
        });
      });
      final callRaceRelay = EncryptedRelayFacade(
        keys: keys(_recipient, receiverGateway),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _recipient,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'qa-token',
        ),
        dao: raceDao,
        sessionCurrent: () async => current,
        clock: () => receiverClock,
      );
      final callRacePage = await callRaceRelay.scanObservationPage(
        beforeRequest: () async {},
      );
      expect(
        await callRaceRelay.inspectCallObservation(
          callRacePage.observations.single,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        CallObservationEvidence.unresolved,
      );
      await callDb.update('main_call_index', {
        'observed_at': indexed['observed_at'],
      });

      var callPolicyCurrent = true;
      Future<bool> callPolicy({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => callPolicyCurrent;
      final policyDao = _CallSnapshotDao(callDb, () async {
        callPolicyCurrent = false;
      });
      final policyRelay = relay(_recipient, receiverGateway, policyDao);
      final policyPage = await policyRelay.scanObservationPage(
        beforeRequest: () async {},
      );
      final writesBeforePolicy = (await callDb.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      await expectLater(
        policyRelay.inspectCallObservation(
          policyPage.observations.single,
          authorize: callPolicy,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(
        (await callDb.rawQuery('SELECT total_changes() AS n')).single['n'],
        writesBeforePolicy,
      );
      expect(transport.acks, callAcks);
      expect(
        await LocalStorageCrypto.decrypt(
          await KeyStore.ensureLocalDatabaseKey(),
          storedCalls.single['encrypted_payload']! as String,
        ),
        contains('private number'),
      );
      expect(
        await notificationReceiver.processObservation(
          admissionCurrent: () => true,
          call,
          authorize: allow,
        ),
        ReplayDisposition.idempotent,
      );
      final acksBeforeMissingIndex = transport.acks;
      await notificationDb!.delete('main_call_index');
      expect(
        await notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        CallObservationEvidence.unresolved,
      );
      expect(
        await notificationReceiver.processObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        ReplayDisposition.conflict,
      );
      expect(transport.acks, acksBeforeMissingIndex);
      await notificationDb!.insert('main_call_index', indexed);
      storedCalls = await recipientDao.relayObservations(
        userId: _user,
        deviceId: _recipient,
        calls: true,
      );
      expect(storedCalls, hasLength(1));
      expect(
        await recipientDao.relayObservations(
          userId: _user,
          deviceId: _sender,
          calls: true,
        ),
        isEmpty,
      );
      final sms = await observation(
        RelaySmsIncomingPayload.messageType,
        RelaySmsIncomingPayload(
          id: 'sms',
          address: '+1',
          contactName: '',
          body: 'private body',
          threadId: '',
          timestamp: now.millisecondsSinceEpoch,
          notAfter: (now.millisecondsSinceEpoch) + 86400000,
        ).encode(),
      );
      expect(
        await notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.unresolved,
      );
      await expectLater(
        notificationSender.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      var observationChecks = 0;
      Future<bool> withdrawn({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => ++observationChecks < 5;
      final ackBefore = transport.acks;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          sms,
          authorize: withdrawn,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(
        await recipientDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
        ),
        isEmpty,
      );
      expect(transport.acks, ackBefore);
      Map<String, Object?>? missingSmsTombstone;
      onMailboxToken = () async {
        onMailboxToken = null;
        final history = (await notificationDb!.query(
          'relay_sms_observation',
        )).single;
        missingSmsTombstone = (await notificationDb!.query(
          'replay_tombstone',
          where: 'message_id = ?',
          whereArgs: [history['message_id']],
        )).single;
        await notificationDb!.delete(
          'replay_tombstone',
          where: 'message_id = ?',
          whereArgs: [history['message_id']],
        );
      };
      await expectLater(
        notificationReceiver.processObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, ackBefore);
      await notificationDb!.insert('replay_tombstone', missingSmsTombstone!);
      expect(
        await notificationReceiver.processObservation(
          admissionCurrent: () => true,
          sms,
          authorize: allow,
        ),
        ReplayDisposition.idempotent,
      );
      expect(
        await recipientDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
        ),
        hasLength(1),
      );
      final callCipherBeforeSwap = (await notificationDb!.query(
        'relay_call_observation',
      )).single['encrypted_payload'];
      final smsCipherForSwap = (await notificationDb!.query(
        'relay_sms_observation',
      )).single['encrypted_payload'];
      final beforeSwapAck = transport.acks;
      onMailboxToken = () async {
        onMailboxToken = null;
        await notificationDb!.update('relay_call_observation', {
          'encrypted_payload': smsCipherForSwap,
        });
      };
      await expectLater(
        notificationReceiver.processObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      expect(transport.acks, beforeSwapAck);
      await notificationDb!.update('relay_call_observation', {
        'encrypted_payload': callCipherBeforeSwap,
      });
      var policyAtRequest = true;
      Future<bool> requestPolicy({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => policyAtRequest;
      onMailboxToken = () async {
        onMailboxToken = null;
        policyAtRequest = false;
      };
      await expectLater(
        notificationReceiver.processObservation(
          call,
          authorize: requestPolicy,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, beforeSwapAck);
      final censusSms = Map<String, Object?>.from(transport.envelope!);
      final censusUpdate = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallStatus.messageType,
        plaintext: RelayCallStatus(
          callId: 'call',
          sequence: 3,
          status: 'ended',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
        ).encode(),
      );
      final censusUpdateMap = Map<String, Object?>.from(
        jsonDecode(censusUpdate.encode()) as Map,
      );
      transport.pages = {
        null: (envelopes: [censusSms, censusUpdateMap, censusCall], next: null),
      };
      final census = MainMixedObservationEvidenceService(
        relay: notificationReceiver,
      );
      final censusPurposes = <ObservationPurpose>[];
      Future<bool> censusPolicy({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async {
        if (censusPurposes.isEmpty || censusPurposes.last != purpose) {
          censusPurposes.add(purpose);
        }
        return allow(
          envelope: envelope,
          observedAt: observedAt,
          notAfter: notAfter,
          purpose: purpose,
        );
      }

      Future<MainMixedEvidenceResult> runCensus() => census.inspect(
        beforeRequest: () async {},
        authorizeObservation: censusPolicy,
        authorizeCallUpdate: censusPolicy,
        sessionCurrent: () => current,
      );
      final beforeCensus = (await notificationDb!.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      final beforeCensusAcks = transport.acks;
      final censusResult = await runCensus();
      expect(censusResult.status, MainMixedEvidenceStatus.unresolved);
      expect(
        (censusResult.examined, censusResult.verified, censusResult.unresolved),
        (3, 2, 1),
      );
      expect(censusPurposes, [
        ObservationPurpose.smsObservation,
        ObservationPurpose.callObservation,
      ]);
      expect(
        (await notificationDb!.rawQuery(
          'SELECT total_changes() AS n',
        )).single['n'],
        beforeCensus,
      );
      expect(transport.acks, beforeCensusAcks);
      final censusUnknown = {
        ...censusUpdateMap,
        'messageType': 'mirrorline.call.unknown.v1',
      };
      transport.pages = {
        null: (envelopes: [censusCall, censusUnknown, censusSms], next: null),
      };
      final blocked = await runCensus();
      expect(blocked.status, MainMixedEvidenceStatus.blockedUnowned);
      expect(blocked.examined, 1);
      transport.pages = {
        null: (envelopes: [censusCall, censusSms], next: null),
      };
      expect(
        (await runCensus()).status,
        MainMixedEvidenceStatus.locallyVerified,
      );
      await expectLater(
        census.inspect(
          beforeRequest: () async {},
          authorizeObservation:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async => false,
          authorizeCallUpdate: censusPolicy,
          sessionCurrent: () => current,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      final unrelated = {...censusUpdateMap, 'messageType': 'unrelated.v1'};
      transport.pages = {
        null: (envelopes: [unrelated, censusCall], next: null),
      };
      expect(
        (await runCensus()).status,
        MainMixedEvidenceStatus.blockedUnowned,
      );
      transport.pages = {
        null: (envelopes: [censusCall, censusSms], next: null),
      };
      current = false;
      await expectLater(runCensus(), throwsStateError);
      current = true;
      receiverClock = now.add(const Duration(days: 2));
      await expectLater(runCensus(), throwsA(isA<RelayMailboxException>()));
      receiverClock = now;
      transport.simulateAckPurge = true;
      transport.receiptByMessage.clear();
      transport.acknowledgedReceipts.clear();
      transport.pages = {
        null: (envelopes: [censusCall, censusSms, censusUpdateMap], next: null),
      };
      Future<void> Function()? tokenHook;
      var ackPolicyCurrent = true;
      final ackRelay = EncryptedRelayFacade(
        keys: keys(_recipient, receiverGateway),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _recipient,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async {
            await tokenHook?.call();
            return 'qa-token';
          },
        ),
        dao: recipientDao,
        sessionCurrent: () async => current,
        clock: () => receiverClock,
      );
      final storedAck = MainStoredObservationAckService(relay: ackRelay);
      Future<bool> ackPolicy({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => ackPolicyCurrent;
      Future<MainStoredObservationAckResult> ackSelected(
        UnifiedObservationItem? Function(List<UnifiedObservationItem>) select,
      ) => storedAck.acknowledge(
        select: select,
        beforeRequest: () async {},
        authorizeObservation: ackPolicy,
        sessionCurrent: () => current,
      );
      final ackDb = notificationDb!;
      final ackWrites = (await ackDb.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      expect(ackWrites, isNotNull);
      final storedAcks = transport.acks;
      expect(
        await ackSelected((_) => null),
        MainStoredObservationAckResult.noSelection,
      );
      await expectLater(ackSelected((items) => items.last), throwsStateError);
      transport.pages = {
        null: (envelopes: [censusUnknown, censusCall], next: null),
      };
      await expectLater(ackSelected((items) => items.first), throwsStateError);
      transport.pages = {
        null: (envelopes: [censusCall, censusSms, censusUpdateMap], next: null),
      };
      final foreignPage = await notificationReceiver.scanUnifiedObservationPage(
        beforeRequest: () async {},
      );
      await expectLater(
        ackSelected((_) => foreignPage.items.first),
        throwsStateError,
      );
      ackPolicyCurrent = false;
      await expectLater(
        ackSelected((items) => items.first),
        throwsA(isA<RelayMailboxException>()),
      );
      ackPolicyCurrent = true;
      current = false;
      await expectLater(ackSelected((items) => items.first), throwsStateError);
      current = true;
      expect(transport.acks, storedAcks);
      expect(
        (await ackDb.rawQuery('SELECT total_changes() AS n')).single['n'],
        ackWrites,
      );
      await expectLater(
        ackSelected((items) {
          tokenHook = () async {
            ackPolicyCurrent = false;
            tokenHook = null;
          };
          return items.first;
        }),
        throwsA(isA<RelayMailboxException>()),
      );
      ackPolicyCurrent = true;
      expect(transport.acks, storedAcks);
      final ackTombstone = (await ackDb.query(
        'replay_tombstone',
        where: 'message_id = ?',
        whereArgs: [censusCall['messageId']],
      )).single;
      await expectLater(
        ackSelected((items) {
          tokenHook = () async {
            tokenHook = null;
            await ackDb.update(
              'replay_tombstone',
              {'digest': Uint8List(32)},
              where: 'message_id = ?',
              whereArgs: [censusCall['messageId']],
            );
          };
          return items.first;
        }),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, storedAcks);
      await ackDb.update(
        'replay_tombstone',
        {'digest': ackTombstone['digest']},
        where: 'message_id = ?',
        whereArgs: [censusCall['messageId']],
      );
      final ackWritesAfterRace = (await ackDb.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      transport.simulateAckPurge = false;
      transport.beforeAck = () async => ackPolicyCurrent = false;
      await expectLater(
        ackSelected((items) => items.first),
        throwsA(isA<RelayMailboxException>()),
      );
      transport.beforeAck = null;
      ackPolicyCurrent = true;
      transport.loseAck = true;
      await expectLater(
        ackSelected((items) => items.first),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(
        await ackSelected((items) => items.first),
        MainStoredObservationAckResult.acknowledged,
      );
      transport.simulateAckPurge = true;
      expect(
        await ackSelected((items) => items.first),
        MainStoredObservationAckResult.acknowledged,
      );
      final storedCallReceipt =
          transport.receiptByMessage[censusCall['messageId']]!;
      expect(transport.ackPaths.last, contains('/$storedCallReceipt/ack'));
      transport.loseAck = true;
      await expectLater(
        ackSelected((items) => items.first),
        throwsA(isA<RelayMailboxException>()),
      );
      final storedSmsReceipt =
          transport.receiptByMessage[censusSms['messageId']]!;
      expect(transport.ackPaths.last, contains('/$storedSmsReceipt/ack'));
      expect(
        await ackSelected((items) {
          expect(items, hasLength(1));
          return null;
        }),
        MainStoredObservationAckResult.noSelection,
      );
      expect(
        (await ackDb.rawQuery('SELECT total_changes() AS n')).single['n'],
        ackWritesAfterRace,
      );
      expect(
        (await recipientDao.observationMailboxCursor(_user, _recipient)).cursor,
        isNull,
      );
      transport.simulateAckPurge = false;
      transport.pages = null;
      final smsDb = notificationDb!;
      final writesBeforeSmsInspect = (await smsDb.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      final acksBeforeSmsInspect = transport.acks;
      expect(
        await notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.verifiedLocal,
      );
      expect(
        (await smsDb.rawQuery('SELECT total_changes() AS n')).single['n'],
        writesBeforeSmsInspect,
      );
      expect(transport.acks, acksBeforeSmsInspect);
      final savedSms = (await smsDb.query('relay_sms_observation')).single;
      await callDb.update('relay_call_observation', {
        'encrypted_payload': savedSms['encrypted_payload'],
      });
      await expectLater(
        notificationReceiver.inspectCallObservation(
          call,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      await callDb.update('relay_call_observation', {
        'encrypted_payload': callHistory['encrypted_payload'],
      });
      final savedSmsTombstone = (await smsDb.query(
        'replay_tombstone',
        where: 'message_id = ?',
        whereArgs: [savedSms['message_id']],
      )).single;
      await smsDb.delete(
        'replay_tombstone',
        where: 'message_id = ?',
        whereArgs: [savedSms['message_id']],
      );
      expect(
        await notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.unresolved,
      );
      await smsDb.insert('replay_tombstone', savedSmsTombstone);
      await smsDb.update('relay_sms_observation', {'encrypted_payload': 'bad'});
      await expectLater(
        notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      await smsDb.update('relay_sms_observation', {
        'encrypted_payload': savedSms['encrypted_payload'],
      });
      await smsDb.update(
        'replay_tombstone',
        {'digest': Uint8List(32)},
        where: 'message_id = ?',
        whereArgs: [savedSms['message_id']],
      );
      expect(
        await notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.unresolved,
      );
      await smsDb.update(
        'replay_tombstone',
        {'digest': savedSmsTombstone['digest']},
        where: 'message_id = ?',
        whereArgs: [savedSms['message_id']],
      );
      await smsDb.update(
        'replay_tombstone',
        {'dispatched_to_device_id': _sender},
        where: 'message_id = ?',
        whereArgs: [savedSms['message_id']],
      );
      expect(
        await notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.unresolved,
      );
      await smsDb.update(
        'replay_tombstone',
        {
          'dispatched_to_device_id':
              savedSmsTombstone['dispatched_to_device_id'],
        },
        where: 'message_id = ?',
        whereArgs: [savedSms['message_id']],
      );
      final callCipher = (await smsDb.query(
        'relay_call_observation',
      )).single['encrypted_payload'];
      await smsDb.update('relay_sms_observation', {
        'encrypted_payload': callCipher,
      });
      await expectLater(
        notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsStateError,
      );
      await smsDb.update('relay_sms_observation', {
        'encrypted_payload': savedSms['encrypted_payload'],
      });
      final originalEnvelope = Map<String, Object?>.from(transport.envelope!);
      final invalidSignature = SignedEnvelope.decode(
        jsonEncode(originalEnvelope),
      ).withSignature(base64Encode(List.filled(64, 0)));
      final forgedSms = await scanSigned(invalidSignature);
      await expectLater(
        notificationReceiver.inspectSmsObservation(
          forgedSms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<Exception>()),
      );
      transport.envelope = originalEnvelope;
      var smsPolicyCurrent = true;
      Future<bool> smsPolicy({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => smsPolicyCurrent;
      final withdrawnRelay = EncryptedRelayFacade(
        keys: keys(_recipient, receiverGateway),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _recipient,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'qa-token',
        ),
        dao: recipientDao,
        sessionCurrent: () async => current,
        clock: () => receiverClock,
        localKeyLoader: () async {
          smsPolicyCurrent = false;
          return KeyStore.ensureLocalDatabaseKey();
        },
      );
      final withdrawnPage = await withdrawnRelay.scanObservationPage(
        beforeRequest: () async {},
      );
      final writesBeforePolicyLoss = (await smsDb.rawQuery(
        'SELECT total_changes() AS n',
      )).single['n'];
      await expectLater(
        withdrawnRelay.inspectSmsObservation(
          withdrawnPage.observations.single,
          authorize: smsPolicy,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(
        (await smsDb.rawQuery('SELECT total_changes() AS n')).single['n'],
        writesBeforePolicyLoss,
      );
      expect(transport.acks, acksBeforeSmsInspect);
      final raceRelay = EncryptedRelayFacade(
        keys: keys(_recipient, receiverGateway),
        mailbox: RelayMailboxFacade(
          userId: _user,
          deviceId: _recipient,
          gateway: RelayMailboxGateway(transport),
          accessToken: () async => 'qa-token',
        ),
        dao: recipientDao,
        sessionCurrent: () async => current,
        clock: () => receiverClock,
        localKeyLoader: () async {
          await smsDb.update('relay_sms_observation', {
            'observed_at': (savedSms['observed_at']! as int) + 1,
          });
          return KeyStore.ensureLocalDatabaseKey();
        },
      );
      final racePage = await raceRelay.scanObservationPage(
        beforeRequest: () async {},
      );
      expect(
        await raceRelay.inspectSmsObservation(
          racePage.observations.single,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.unresolved,
      );
      await smsDb.update('relay_sms_observation', {
        'observed_at': savedSms['observed_at'],
      });
      final restartedSmsRelay = relay(
        _recipient,
        receiverGateway,
        recipientDao,
      );
      final restartedSmsPage = await restartedSmsRelay.scanObservationPage(
        beforeRequest: () async {},
      );
      expect(
        await restartedSmsRelay.inspectSmsObservation(
          restartedSmsPage.observations.single,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        SmsObservationEvidence.verifiedLocal,
      );
      current = false;
      await expectLater(
        notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      current = true;
      receiverClock = now.add(const Duration(days: 2));
      await expectLater(
        notificationReceiver.inspectSmsObservation(
          sms,
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      receiverClock = now;
      expect(transport.acks, acksBeforeSmsInspect);
      expect(await notificationDb!.query('main_call_index'), hasLength(1));
      final stale = await observation(
        RelaySmsIncomingPayload.messageType,
        RelaySmsIncomingPayload(
          id: 'stale',
          address: '',
          contactName: '',
          body: '',
          threadId: '',
          timestamp: now
              .subtract(const Duration(days: 1))
              .millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch,
        ).encode(),
      );
      final beforeStale = transport.acks;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          stale,
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, beforeStale);
      final deniedPurpose = await observation(
        RelayCallObservation.messageType,
        RelayCallObservation(
          callId: 'purpose',
          number: '',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 1000,
        ).encode(),
      );
      final beforePurpose = transport.acks;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          deniedPurpose,
          authorize:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async => purpose == ObservationPurpose.smsObservation,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, beforePurpose);
      final forgedPurpose = await observation(
        RelayCallObservation.messageType,
        utf8.encode(
          jsonEncode({
            ...RelayCallObservation(
              callId: 'forged',
              number: '',
              contactName: '',
              observedAt: now.millisecondsSinceEpoch,
              notAfter: now.millisecondsSinceEpoch + 1000,
            ).toJson(),
            'purpose': 'smsObservation',
          }),
        ),
      );
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          forgedPurpose,
          authorize: allow,
        ),
        throwsFormatException,
      );
      expect(transport.acks, beforePurpose);
      final race = await observation(
        RelayCallObservation.messageType,
        RelayCallObservation(
          callId: 'race',
          number: '',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: (now.millisecondsSinceEpoch) + 600000,
        ).encode(),
      );
      var raceAllowed = true;
      var firstAuthorization = false;
      onSessionRead = () {
        if (firstAuthorization) raceAllowed = false;
      };
      Future<bool> raceGuard({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async {
        firstAuthorization = true;
        return raceAllowed;
      }

      final beforeRace = transport.acks;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          race,
          authorize: raceGuard,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      onSessionRead = null;
      expect(transport.acks, beforeRace);
      final late = await observation(
        RelayCallObservation.messageType,
        RelayCallObservation(
          callId: 'late',
          number: '',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: (now.millisecondsSinceEpoch) + 600000,
        ).encode(),
      );
      var lateChecks = 0;
      Future<bool> withdrawBeforeAck({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async => ++lateChecks < 9;
      final beforeLate = transport.acks;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          late,
          authorize: withdrawBeforeAck,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(lateChecks, 9);
      expect(transport.acks, beforeLate);
      expect(
        await notificationReceiver.processObservation(
          admissionCurrent: () => true,
          late,
          authorize: allow,
        ),
        ReplayDisposition.idempotent,
      );
      final expiresBeforeAck = await observation(
        RelayCallObservation.messageType,
        RelayCallObservation(
          callId: 'expires',
          number: '',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 1000,
        ).encode(),
      );
      var expiryChecks = 0;
      Future<bool> expireAfterCommit({
        required ObservationEnvelopeIdentity envelope,
        required int observedAt,
        required int notAfter,
        required ObservationPurpose purpose,
      }) async {
        if (++expiryChecks == 9) {
          receiverClock = now.add(const Duration(seconds: 1));
        }
        return true;
      }

      final beforeExpiry = transport.acks;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          expiresBeforeAck,
          authorize: expireAfterCommit,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, beforeExpiry);
      receiverClock = now;
      final future = await observation(
        RelayCallObservation.messageType,
        RelayCallObservation(
          callId: 'future',
          number: '',
          contactName: '',
          observedAt: now
              .add(const Duration(minutes: 5, milliseconds: 1))
              .millisecondsSinceEpoch,
          notAfter: now.add(const Duration(minutes: 6)).millisecondsSinceEpoch,
        ).encode(),
      );
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          future,
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, beforeExpiry);
      final malformed = await observation(
        RelaySmsIncomingPayload.messageType,
        utf8.encode('{"version":1}'),
      );
      final unknown = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: 'mirrorline.sms.future.v2',
        plaintext: utf8.encode('{}'),
      );
      final beforeInvalidObservation = transport.acks;
      final policyCallsBeforeInvalid = verifiedPolicyCalls;
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          malformed,
          authorize: allow,
        ),
        throwsFormatException,
      );
      transport.envelope = Map<String, Object?>.from(
        jsonDecode(unknown.encode()) as Map,
      );
      expect(
        (await notificationReceiver.scanObservationPage(
          beforeRequest: () async {},
        )).observations,
        isEmpty,
      );
      final signed = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallObservation.messageType,
        plaintext: RelayCallObservation(
          callId: 'other',
          number: '',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: (now.millisecondsSinceEpoch) + 600000,
        ).encode(),
      );
      final wrongOwner = SignedEnvelope.decode(
        jsonEncode({
          ...jsonDecode(signed.encode()) as Map<String, dynamic>,
          'recipientUserId': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        }),
      );
      await expectLater(
        scanSigned(wrongOwner),
        throwsA(isA<RelayMailboxException>()),
      );
      final badSignature = await scanSigned(
        signed.withSignature(base64Encode(List.filled(64, 0))),
      );
      await expectLater(
        notificationReceiver.processObservation(
          admissionCurrent: () => true,
          badSignature,
          authorize: allow,
        ),
        throwsA(isA<Exception>()),
      );
      expect(transport.acks, beforeInvalidObservation);
      expect(verifiedPolicyCalls, policyCallsBeforeInvalid);
      final coordinatorDao = await dao();
      final unrelatedEnvelope = await keys(_sender, senderGateway)
          .encryptForPeer(
            peerDeviceId: _recipient,
            messageType: 'unrelated.v1',
            plaintext: utf8.encode('other'),
          );
      final callEnvelope = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallObservation.messageType,
        plaintext: RelayCallObservation(
          callId: 'coordinator',
          number: '',
          contactName: '',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: (now.millisecondsSinceEpoch) + 600000,
        ).encode(),
      );
      Map<String, Object?> encoded(SignedEnvelope envelope) =>
          Map<String, Object?>.from(jsonDecode(envelope.encode()) as Map);
      // Stage update sequence 2 before incoming on the same raw page. A lost
      // call ACK leaves the page retryable and the cursor untouched.
      final mixedUpdate = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallStatus.messageType,
        plaintext: RelayCallStatus(
          callId: 'coordinator',
          sequence: 2,
          status: 'ended',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      final mixedSms = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelaySmsIncomingPayload.messageType,
        plaintext: RelaySmsIncomingPayload(
          id: 'mixed-sms',
          address: '',
          contactName: '',
          body: 'private',
          threadId: '',
          timestamp: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      final capturedDao = await dao();
      final capturedRelay = relay(_recipient, receiverGateway, capturedDao);
      final lookahead = MainObservationLookaheadService(relay: capturedRelay);
      final capturedService = MainMixedObservationPageService(
        relay: capturedRelay,
      );
      Future<void> guard() async {}
      bool capturedSession() => current;
      transport.simulateAckPurge = true;
      transport.ackPaths.clear();
      transport.pages = {
        null: (envelopes: [encoded(mixedUpdate)], next: 'lookahead-2'),
        'lookahead-2': (
          envelopes: [encoded(callEnvelope), encoded(mixedSms)],
          next: null,
        ),
      };
      var pulls = 0;
      transport.onPull = () => pulls++;
      transport.acks = 0;
      var captured = await lookahead.scan(
        beforeRequest: guard,
        sessionCurrent: capturedSession,
      );
      expect(captured.status, MainLookaheadStatus.complete);
      expect(pulls, 2);
      final updateReceipt = transport.receiptByMessage[mixedUpdate.messageId]!;
      final callReceipt = transport.receiptByMessage[callEnvelope.messageId]!;
      final smsReceipt = transport.receiptByMessage[mixedSms.messageId]!;
      expect({updateReceipt, callReceipt, smsReceipt}, hasLength(3));
      final otherFacade = relay(_recipient, receiverGateway, capturedDao);
      final foreignService = MainMixedObservationPageService(
        relay: otherFacade,
      );
      await expectLater(
        foreignService.processCaptured(
          captured: captured,
          beforeRequest: guard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: capturedSession,
        ),
        throwsStateError,
      );
      await expectLater(
        capturedService.processCaptured(
          captured: captured,
          beforeRequest: () async {},
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: capturedSession,
        ),
        throwsStateError,
      );
      expect(transport.acks, 0);
      transport.loseAck = true;
      await expectLater(
        capturedService.processCaptured(
          captured: captured,
          beforeRequest: guard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: capturedSession,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(pulls, 2);
      expect(await capturedDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 0,
      ));
      await expectLater(
        capturedService.processCaptured(
          captured: captured,
          beforeRequest: guard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: capturedSession,
        ),
        throwsStateError,
      );
      captured = await lookahead.scan(
        beforeRequest: guard,
        sessionCurrent: capturedSession,
      );
      expect(pulls, 4);
      expect(captured.pages.last.items, hasLength(1));
      expect(
        captured.pages.last.items.single.kind,
        UnifiedObservationKind.incomingSms,
      );
      final capturedResult = await capturedService.processCaptured(
        captured: captured,
        beforeRequest: guard,
        authorizeObservation: allow,
        authorizeCallUpdate: allow,
        sessionCurrent: capturedSession,
      );
      expect(
        (
          capturedResult.status,
          capturedResult.observations,
          capturedResult.updates,
          capturedResult.nextCursor,
        ),
        (MainMixedPageStatus.blockedCallUpdate, 1, 1, null),
      );
      expect(pulls, 4);
      expect(transport.acks, 2);
      expect(transport.ackPaths, [
        contains('/$callReceipt/ack'),
        contains('/$smsReceipt/ack'),
      ]);
      expect(
        transport.ackPaths.any((path) => path.contains('/$updateReceipt/ack')),
        isFalse,
      );
      transport.simulateAckPurge = false;
      expect(
        await capturedDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: true,
        ),
        hasLength(1),
      );
      expect(
        await capturedDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
        ),
        hasLength(1),
      );
      expect(await capturedDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 0,
      ));
      // Exercise the existing captured-page and selected-update paths together
      // with a repacked mailbox after an ACK response is lost.
      final journeyDao = await dao();
      final journeyRelay = relay(_recipient, receiverGateway, journeyDao);
      final journeyLookahead = MainObservationLookaheadService(
        relay: journeyRelay,
      );
      final journeyProcessor = MainMixedObservationPageService(
        relay: journeyRelay,
      );
      final journeyCompactor = MainCallScopedCompactionService(
        relay: journeyRelay,
        compactor: MainCallCompactionFacade(
          dao: journeyDao,
          keyLoader: KeyStore.ensureLocalDatabaseKey,
        ),
      );
      final journeySelected = MainSelectedCallUpdateService(
        relay: journeyRelay,
        compaction: journeyCompactor,
      );
      expect(
        await journeyDao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _recipient,
          expectedRevision: 0,
          nextCursor: 'saved',
          beforeCommit: () async {},
          admissionCurrent: capturedSession,
        ),
        isTrue,
      );
      final sequenceOne = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallStatus.messageType,
        plaintext: RelayCallStatus(
          callId: 'coordinator',
          sequence: 1,
          status: 'answered',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      final journeyRows = <Map<String, Object?>>[encoded(mixedUpdate)];
      for (var i = 0; i < 49; i++) {
        final sms = await keys(_sender, senderGateway).encryptForPeer(
          peerDeviceId: _recipient,
          messageType: RelaySmsIncomingPayload.messageType,
          plaintext: RelaySmsIncomingPayload(
            id: 'journey-$i',
            address: '',
            contactName: '',
            body: 'private',
            threadId: '',
            timestamp: now.millisecondsSinceEpoch,
            notAfter: now.millisecondsSinceEpoch + 600000,
          ).encode(),
        );
        journeyRows.add(encoded(sms));
      }
      journeyRows.addAll([encoded(callEnvelope), encoded(sequenceOne)]);
      final previousJourneyPages = transport.pages;
      transport.pages = null;
      transport.repacking = journeyRows;
      transport.simulateAckPurge = true;
      transport.acknowledgedReceipts.clear();
      transport.repackingCursors.clear();
      transport.loseAck = true;
      var journey = await journeyLookahead.scan(
        beforeRequest: guard,
        sessionCurrent: capturedSession,
      );
      expect(journey.pages.map((p) => p.items.length), [50, 2]);
      expect(
        journey.pages.first.items.first.kind,
        UnifiedObservationKind.callStatus,
      );
      expect(journey.pages.last.items.map((i) => i.kind), [
        UnifiedObservationKind.incomingCall,
        UnifiedObservationKind.callStatus,
      ]);
      Future<MainMixedPageResult> processJourney() =>
          journeyProcessor.processCaptured(
            captured: journey,
            beforeRequest: guard,
            authorizeObservation: allow,
            authorizeCallUpdate: allow,
            sessionCurrent: capturedSession,
          );
      await expectLater(
        processJourney(),
        throwsA(isA<RelayMailboxException>()),
      );
      await expectLater(processJourney(), throwsStateError);
      journey = await journeyLookahead.scan(
        beforeRequest: guard,
        sessionCurrent: capturedSession,
      );
      expect(journey.pages.map((p) => p.items.length), [50, 1]);
      final journeyResult = await processJourney();
      expect(
        (
          journeyResult.status,
          journeyResult.observations,
          journeyResult.updates,
        ),
        (MainMixedPageStatus.blockedCallUpdate, 49, 2),
      );
      Future<bool> journeyPolicy({
        required String ownerUserId,
        required String mainDeviceId,
        required String sourceDeviceId,
      }) async => true;
      Future<MainSelectedCallUpdateResult> selectFirstUpdate() =>
          journeySelected.process(
            select: (items) => items.first,
            beforeRequest: guard,
            authorizeUpdate: allow,
            authorizeCompaction: journeyPolicy,
            sessionCurrent: capturedSession,
          );
      expect(
        await selectFirstUpdate(),
        MainSelectedCallUpdateResult.acknowledged,
      );
      expect(
        await selectFirstUpdate(),
        MainSelectedCallUpdateResult.acknowledged,
      );
      expect(await journeyDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'saved',
        revision: 1,
      ));
      expect(
        transport.repackingCursors.where((cursor) => cursor == 'next'),
        hasLength(2),
      );
      transport.repacking = null;
      transport.pages = previousJourneyPages;
      transport.simulateAckPurge = false;
      transport.onPull = null;
      final boundaryDao = await dao();
      final boundaryRelay = relay(_recipient, receiverGateway, boundaryDao);
      final boundaryLookahead = MainObservationLookaheadService(
        relay: boundaryRelay,
      );
      final boundaryService = MainMixedObservationPageService(
        relay: boundaryRelay,
      );
      var boundaryAlive = true;
      Completer<void>? boundaryGate;
      Completer<void>? boundaryReached;
      Future<void> boundaryGuard() async {
        final gate = boundaryGate;
        if (gate != null) {
          final reached = boundaryReached!;
          if (!reached.isCompleted) reached.complete();
          await gate.future;
        }
      }

      bool boundarySession() => boundaryAlive;
      final initialAckCount = transport.acks;
      var boundary = await boundaryLookahead.scan(
        beforeRequest: boundaryGuard,
        sessionCurrent: boundarySession,
      );
      await expectLater(
        boundaryService.processCaptured(
          captured: boundary,
          beforeRequest: boundaryGuard,
          authorizeObservation: allow,
          authorizeCallUpdate:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async => false,
          sessionCurrent: boundarySession,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      await expectLater(
        boundaryService.processCaptured(
          captured: boundary,
          beforeRequest: boundaryGuard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: boundarySession,
        ),
        throwsStateError,
      );
      expect(transport.acks, initialAckCount);
      boundary = await boundaryLookahead.scan(
        beforeRequest: boundaryGuard,
        sessionCurrent: boundarySession,
      );
      receiverClock = now.add(const Duration(days: 8));
      await expectLater(
        boundaryService.processCaptured(
          captured: boundary,
          beforeRequest: boundaryGuard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: boundarySession,
        ),
        throwsStateError,
      );
      receiverClock = now;
      expect(transport.acks, initialAckCount);
      boundary = await boundaryLookahead.scan(
        beforeRequest: boundaryGuard,
        sessionCurrent: boundarySession,
      );
      boundaryAlive = false;
      await expectLater(
        boundaryService.processCaptured(
          captured: boundary,
          beforeRequest: boundaryGuard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: boundarySession,
        ),
        throwsStateError,
      );
      boundaryAlive = true;
      transport.pages = {
        null: (envelopes: <Map<String, Object?>>[], next: null),
      };
      boundary = await boundaryLookahead.scan(
        beforeRequest: boundaryGuard,
        sessionCurrent: boundarySession,
      );
      boundaryGate = Completer<void>();
      boundaryReached = Completer<void>();
      final concurrent = boundaryService.processCaptured(
        captured: boundary,
        beforeRequest: boundaryGuard,
        authorizeObservation: allow,
        authorizeCallUpdate: allow,
        sessionCurrent: boundarySession,
      );
      await boundaryReached.future;
      final otherSameOwner = MainMixedObservationPageService(
        relay: boundaryRelay,
      );
      await expectLater(
        otherSameOwner.processCaptured(
          captured: boundary,
          beforeRequest: boundaryGuard,
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: boundarySession,
        ),
        throwsStateError,
      );
      final gate = boundaryGate;
      boundaryGate = null;
      gate.complete();
      expect((await concurrent).status, MainMixedPageStatus.complete);
      expect(transport.acks, initialAckCount);
      expect(await boundaryDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 0,
      ));
      final mixedServiceDao = await dao();
      final mixedService = MainMixedObservationPageService(
        relay: relay(_recipient, receiverGateway, mixedServiceDao),
      );
      transport.pages = {
        null: (
          envelopes: [
            encoded(mixedUpdate),
            encoded(callEnvelope),
            encoded(mixedSms),
          ],
          next: 'later',
        ),
      };
      transport.acks = 0;
      transport.loseAck = true;
      Future<MainMixedPageResult> processMixed() => mixedService.process(
        beforeRequest: () async {},
        authorizeObservation: allow,
        authorizeCallUpdate: allow,
        sessionCurrent: () => true,
      );
      await expectLater(processMixed(), throwsA(isA<RelayMailboxException>()));
      expect(
        await mixedServiceDao.observationMailboxCursor(_user, _recipient),
        (cursor: null, revision: 0),
      );
      final mixedResult = await processMixed();
      expect(
        (
          mixedResult.status,
          mixedResult.updates,
          mixedResult.observations,
          mixedResult.nextCursor,
        ),
        (MainMixedPageStatus.blockedCallUpdate, 1, 2, 'later'),
      );
      expect(
        await mixedServiceDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: true,
        ),
        hasLength(1),
      );
      expect(
        await mixedServiceDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
        ),
        hasLength(1),
      );
      final mixedToken = await CallScopeToken.deriveMain(
        localKey: await KeyStore.ensureLocalDatabaseKey(),
        ownerUserId: _user,
        mainDeviceId: _recipient,
        sourceDeviceId: _sender,
        callId: 'coordinator',
      );
      final pendingMixed = await mixedServiceDao.readMainCallPending(
        userId: _user,
        mainDeviceId: _recipient,
        sourceDeviceId: _sender,
        callToken: mixedToken,
      );
      expect(pendingMixed.single['sequence'], 2);
      expect(transport.acks, 3);
      expect(
        await mixedServiceDao.observationMailboxCursor(_user, _recipient),
        (cursor: null, revision: 0),
      );
      for (final blocker in [
        unrelatedEnvelope,
        await keys(_sender, senderGateway).encryptForPeer(
          peerDeviceId: _recipient,
          messageType: 'mirrorline.call.future.v2',
          plaintext: utf8.encode('{}'),
        ),
      ]) {
        final blockedDao = await dao();
        final service = MainMixedObservationPageService(
          relay: relay(_recipient, receiverGateway, blockedDao),
        );
        transport.pages = {
          null: (
            envelopes: [encoded(blocker), encoded(callEnvelope)],
            next: 'next',
          ),
        };
        final beforeAck = transport.acks;
        final blocked = await service.process(
          beforeRequest: () async {},
          authorizeObservation: allow,
          authorizeCallUpdate: allow,
          sessionCurrent: () => true,
        );
        expect(
          (blocked.status, blocked.observations, blocked.updates),
          (MainMixedPageStatus.blockedUnowned, 0, 0),
        );
        expect(blocked.nextCursor, isNull);
        expect(
          await blockedDao.relayObservations(
            userId: _user,
            deviceId: _recipient,
            calls: true,
          ),
          isEmpty,
        );
        expect(transport.acks, beforeAck);
        expect(await blockedDao.observationMailboxCursor(_user, _recipient), (
          cursor: null,
          revision: 0,
        ));
      }
      final mixedDeniedDao = await dao();
      final deniedService = MainMixedObservationPageService(
        relay: relay(_recipient, receiverGateway, mixedDeniedDao),
      );
      transport.pages = {
        null: (
          envelopes: [encoded(mixedUpdate), encoded(callEnvelope)],
          next: 'later',
        ),
      };
      final beforeDenied = transport.acks;
      await expectLater(
        deniedService.process(
          beforeRequest: () async {},
          authorizeObservation:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async => false,
          authorizeCallUpdate: allow,
          sessionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, beforeDenied);
      expect(await mixedDeniedDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 0,
      ));
      var callerCurrent = true;
      await expectLater(
        deniedService.process(
          beforeRequest: () async {},
          authorizeObservation: allow,
          authorizeCallUpdate:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async {
                callerCurrent = false;
                return true;
              },
          sessionCurrent: () => callerCurrent,
        ),
        throwsStateError,
      );
      expect(transport.acks, beforeDenied);
      // The conservative receiver always repulls the head after ACK purge,
      // including after a lost response and despite a stale persisted cursor.
      final freshDao = await dao();
      final fresh = relay(_recipient, receiverGateway, freshDao);
      expect(
        await freshDao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _recipient,
          expectedRevision: 0,
          nextCursor: 'stale-cursor',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        isTrue,
      );
      // Exercise foreground lifecycle through the real encrypted relay, SQLite
      // admission and receipt ACK, including a lost response and fresh retry.
      final foregroundItem = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelaySmsIncomingPayload.messageType,
        plaintext: RelaySmsIncomingPayload(
          id: 'foreground-item',
          address: '',
          contactName: '',
          body: 'foreground-private',
          threadId: '',
          timestamp: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      transport.pages = null;
      transport.repacking = [encoded(foregroundItem)];
      transport.simulateAckPurge = true;
      transport.receiptByMessage.clear();
      transport.acknowledgedReceipts.clear();
      transport.loseAck = true;
      final foregroundStore = _TokenStore()
        ..value = const AccountTokenSet(
          accessToken: 'test-token',
          refreshToken: 'test-refresh',
          userId: _user,
          deviceId: _recipient,
        );
      final foregroundDevices = _MainDevices();
      final foregroundAccount = AccountSessionFacade(
        gateway: foregroundDevices,
        tokenStore: foregroundStore,
      );
      final foregroundContainer = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(foregroundAccount),
          mainObservationForegroundClockProvider.overrideWithValue(() => now),
          mainForegroundRelayProvider.overrideWith(
            (ref, run) async =>
                (relay: fresh, keys: keys(_recipient, receiverGateway)),
          ),
        ],
      );
      final foreground = foregroundContainer.read(
        mainObservationForegroundServiceProvider,
      );
      foreground.foreground(true);
      await foregroundAccount.login(
        const AccountCredentials(email: 'test@example.com', password: 'secret'),
      );
      for (var i = 0; i < 1000 && !foreground.failed; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(foreground.failed, isTrue);
      expect(
        await freshDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
          limit: 100,
        ),
        hasLength(1),
      );
      expect(transport.acknowledgedReceipts, hasLength(1));
      foreground.foreground(false);
      foreground.foreground(true);
      for (var i = 0; i < 1000 && foreground.lastResult == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(
        foreground.lastResult?.status,
        MainObservationCheckStatus.quiescent,
      );
      expect(
        await freshDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
          limit: 100,
        ),
        hasLength(1),
      );
      expect(await freshDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'stale-cursor',
        revision: 1,
      ));
      foreground.foreground(false);
      final orderedDao = await dao();
      final orderedRelay = relay(_recipient, receiverGateway, orderedDao);
      transport.receiptByMessage.clear();
      transport.acknowledgedReceipts.clear();
      transport.repacking = [encoded(callEnvelope)];
      await orderedRelay.drainFreshObservationPages(
        beforeRequest: guard,
        authorize: allow,
        admissionCurrent: capturedSession,
        maxPages: 2,
      );
      final prefixSms = <SignedEnvelope>[];
      for (var i = 0; i < 2; i++) {
        prefixSms.add(
          await keys(_sender, senderGateway).encryptForPeer(
            peerDeviceId: _recipient,
            messageType: RelaySmsIncomingPayload.messageType,
            plaintext: RelaySmsIncomingPayload(
              id: 'prefix-$i',
              address: '',
              contactName: '',
              body: '',
              threadId: '',
              timestamp: now.millisecondsSinceEpoch,
              notAfter: now.millisecondsSinceEpoch + 600000,
            ).encode(),
          ),
        );
      }
      transport.repacking = [
        ...prefixSms.map(encoded),
        encoded(sequenceOne),
        encoded(mixedSms),
      ];
      transport.ackPaths.clear();
      transport.repackingCursors.clear();
      final orderedReceiver = MainObservationReceiveService(
        relay: () async => orderedRelay,
        policy: MainObservationPolicyService(
          account: foregroundAccount,
          keys: () async => keys(_recipient, receiverGateway),
          clock: () => now,
        ),
        compactor: MainCallCompactionFacade(
          dao: orderedDao,
          keyLoader: KeyStore.ensureLocalDatabaseKey,
        ),
      );
      final firstBudget = await orderedReceiver.checkNow(maxPages: 1);
      expect(firstBudget.status, MainObservationCheckStatus.more);
      expect(firstBudget.pages, 1);
      expect(firstBudget.processed, 3);
      expect(transport.repackingCursors, hasLength(1));
      expect(transport.ackPaths, hasLength(3));
      for (var i = 0; i < 2; i++) {
        expect(
          transport.ackPaths[i],
          contains(transport.receiptByMessage[prefixSms[i].messageId]),
        );
      }
      expect(
        transport.ackPaths[2],
        contains(transport.receiptByMessage[sequenceOne.messageId]),
      );
      transport.repackingCursors.clear();
      final orderedResult = await orderedReceiver.checkNow(maxPages: 2);
      expect(orderedResult.status, MainObservationCheckStatus.quiescent);
      expect(orderedResult.pages, 2);
      expect(orderedResult.processed, 1);
      expect(transport.repackingCursors, hasLength(2));
      expect(transport.ackPaths, hasLength(4));
      expect(
        transport.ackPaths.last,
        contains(transport.receiptByMessage[mixedSms.messageId]),
      );
      expect(transport.repackingCursors, everyElement(isNull));

      // A different signed update reusing the consumed sequence is a replay
      // conflict and cannot acknowledge itself or the following SMS.
      final conflicting = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallStatus.messageType,
        plaintext: RelayCallStatus(
          callId: 'coordinator',
          sequence: 1,
          status: 'ended',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      transport.repacking = [encoded(conflicting), encoded(foregroundItem)];
      transport.ackPaths.clear();
      await expectLater(orderedReceiver.checkNow(), throwsA(anything));
      expect(transport.ackPaths, isEmpty);

      // A lost ACK ends this run before the following SMS. The server did
      // accept the ACK here, so the next fresh run sees only the SMS.
      transport.repacking = [encoded(mixedUpdate), encoded(foregroundItem)];
      transport.ackPaths.clear();
      transport.loseAck = true;
      await expectLater(orderedReceiver.checkNow(), throwsA(anything));
      expect(transport.ackPaths, hasLength(1));
      expect(
        transport.ackPaths.single,
        contains(transport.receiptByMessage[mixedUpdate.messageId]),
      );
      expect(
        (await orderedReceiver.checkNow()).status,
        MainObservationCheckStatus.quiescent,
      );
      expect(transport.ackPaths, hasLength(2));

      // When the server did not accept the lost ACK, retry proves the exact
      // consumed update before ACKing it and then advances to the SMS.
      final sequenceThree = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallInfo.messageType,
        plaintext: RelayCallInfo(
          callId: 'coordinator',
          sequence: 3,
          number: '123',
          contactName: 'Contact',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      final retrySms = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelaySmsIncomingPayload.messageType,
        plaintext: RelaySmsIncomingPayload(
          id: 'retry-sms',
          address: '',
          contactName: '',
          body: '',
          threadId: '',
          timestamp: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      transport.repacking = [encoded(sequenceThree), encoded(retrySms)];
      transport.ackPaths.clear();
      transport.simulateAckPurge = false;
      transport.loseAck = true;
      await expectLater(orderedReceiver.checkNow(), throwsA(anything));
      expect(transport.ackPaths, hasLength(1));
      transport.simulateAckPurge = true;
      expect(
        (await orderedReceiver.checkNow()).status,
        MainObservationCheckStatus.quiescent,
      );
      expect(transport.ackPaths, hasLength(3));

      final sequenceFour = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelayCallStatus.messageType,
        plaintext: RelayCallStatus(
          callId: 'coordinator',
          sequence: 5,
          status: 'ended',
          observedAt: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      final blockedSms = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: RelaySmsIncomingPayload.messageType,
        plaintext: RelaySmsIncomingPayload(
          id: 'blocked-sms',
          address: '',
          contactName: '',
          body: '',
          threadId: '',
          timestamp: now.millisecondsSinceEpoch,
          notAfter: now.millisecondsSinceEpoch + 600000,
        ).encode(),
      );
      transport.repacking = [encoded(sequenceFour), encoded(blockedSms)];
      transport.ackPaths.clear();
      final gapResult = await orderedReceiver.checkNow();
      expect(gapResult.status, MainObservationCheckStatus.blockedCallUpdate);
      expect(gapResult.processed, 0);
      expect(transport.ackPaths, isEmpty);
      transport.repacking = [
        {...encoded(sequenceFour), 'messageType': 'mirrorline.call.unknown.v1'},
        encoded(blockedSms),
      ];
      final unknownResult = await orderedReceiver.checkNow();
      expect(unknownResult.status, MainObservationCheckStatus.blockedUnowned);
      expect(transport.ackPaths, isEmpty);
      transport.repacking = [encoded(sequenceFour), encoded(blockedSms)];
      foregroundDevices.sourceStatus = 'REVOKED';
      await expectLater(orderedReceiver.checkNow(), throwsA(anything));
      expect(transport.ackPaths, isEmpty);
      foregroundDevices.sourceStatus = 'ACTIVE';

      // A server that keeps returning an acknowledged head is detected within
      // one invocation and cannot cause a second ACK.
      transport.repacking = [encoded(blockedSms)];
      transport.simulateAckPurge = false;
      await expectLater(orderedReceiver.checkNow(), throwsStateError);
      expect(transport.ackPaths, hasLength(1));
      transport.simulateAckPurge = true;
      transport.ackPaths.clear();
      transport.beforePull = () async {
        transport.beforePull = null;
        await foregroundAccount.logout();
      };
      await expectLater(orderedReceiver.checkNow(), throwsStateError);
      expect(transport.ackPaths, isEmpty);
      foregroundContainer.dispose();
      await freshDao.deleteRelayObservations(
        userId: _user,
        deviceId: _recipient,
        beforeCommit: () async {},
      );
      final queued = <Map<String, Object?>>[];
      for (var i = 0; i < 51; i++) {
        final item = await keys(_sender, senderGateway).encryptForPeer(
          peerDeviceId: _recipient,
          messageType: RelaySmsIncomingPayload.messageType,
          plaintext: RelaySmsIncomingPayload(
            id: 'fresh-$i',
            address: '',
            contactName: '',
            body: 'body',
            threadId: '',
            timestamp: now.millisecondsSinceEpoch,
            notAfter: now.millisecondsSinceEpoch + 600000,
          ).encode(),
        );
        queued.add(encoded(item));
      }
      transport.pages = null;
      transport.repacking = queued;
      transport.repackingCursors.clear();
      transport.simulateAckPurge = true;
      transport.receiptByMessage.clear();
      transport.acknowledgedReceipts.clear();
      transport.loseAck = true;
      await expectLater(
        fresh.drainFreshObservationPages(
          beforeRequest: () async {},
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      final moreFresh = await fresh.drainFreshObservationPages(
        beforeRequest: () async {},
        authorize: allow,
        admissionCurrent: () => true,
        maxPages: 1,
      );
      expect(moreFresh.status, ObservationDrainStatus.more);
      expect(moreFresh.processed, 50);
      final freshRestart = relay(_recipient, receiverGateway, freshDao);
      final quiet = await freshRestart.drainFreshObservationPages(
        beforeRequest: () async {},
        authorize: allow,
        admissionCurrent: () => true,
      );
      expect(quiet.status, ObservationDrainStatus.quiescent);
      expect(quiet.processed, 0);
      expect(
        await freshDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: false,
          limit: 100,
        ),
        hasLength(51),
      );
      expect(transport.repackingCursors, everyElement(isNull));
      expect(await freshDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'stale-cursor',
        revision: 1,
      ));
      transport.repacking = [encoded(mixedSms)];
      transport.simulateAckPurge = false;
      await expectLater(
        fresh.drainFreshObservationPages(
          beforeRequest: () async {},
          authorize: allow,
          admissionCurrent: () => true,
        ),
        throwsA(
          isA<RelayMailboxException>().having(
            (e) => e.code,
            'code',
            'MAILBOX_NO_PROGRESS',
          ),
        ),
      );
      expect(await freshDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'stale-cursor',
        revision: 1,
      ));
      final freshUnknown = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: 'mirrorline.sms.future.v2',
        plaintext: utf8.encode('unknown'),
      );
      for (final (blocker, expected) in [
        (freshUnknown, ObservationDrainStatus.blockedUnowned),
        (mixedUpdate, ObservationDrainStatus.blockedCallUpdate),
      ]) {
        final barrierDao = await dao();
        final barrier = relay(_recipient, receiverGateway, barrierDao);
        transport.repacking = [encoded(mixedSms), encoded(blocker)];
        transport.simulateAckPurge = true;
        transport.receiptByMessage.clear();
        transport.acknowledgedReceipts.clear();
        final blocked = await barrier.drainFreshObservationPages(
          beforeRequest: () async {},
          authorize: allow,
          admissionCurrent: () => true,
        );
        expect(blocked.status, expected);
        expect(blocked.processed, 1);
        final repeated = await barrier.drainFreshObservationPages(
          beforeRequest: () async {},
          authorize: allow,
          admissionCurrent: () => true,
        );
        expect(repeated.status, expected);
        expect(repeated.processed, 0);
        expect(await barrierDao.observationMailboxCursor(_user, _recipient), (
          cursor: null,
          revision: 0,
        ));
      }
      final deniedFreshDao = await dao();
      final deniedFresh = relay(_recipient, receiverGateway, deniedFreshDao);
      transport.repacking = [encoded(mixedSms)];
      transport.acknowledgedReceipts.clear();
      final deniedBeforeAck = transport.acks;
      await expectLater(
        deniedFresh.drainFreshObservationPages(
          beforeRequest: () async {},
          admissionCurrent: () => true,
          authorize:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async => false,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, deniedBeforeAck);
      await expectLater(
        deniedFresh.drainFreshObservationPages(
          beforeRequest: () async {},
          authorize: allow,
          admissionCurrent: () => false,
        ),
        throwsStateError,
      );
      expect(await deniedFreshDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 0,
      ));
      transport.repacking = null;
      transport.simulateAckPurge = false;
      // A mixed raw page may contain call updates that the observation scan
      // does not process. Never commit its shared cursor, even after an ACK.
      for (final isStatus in [true, false]) {
        final update = await keys(_sender, senderGateway).encryptForPeer(
          peerDeviceId: _recipient,
          messageType: isStatus
              ? RelayCallStatus.messageType
              : RelayCallInfo.messageType,
          plaintext: isStatus
              ? RelayCallStatus(
                  callId: 'coordinator',
                  sequence: 1,
                  status: 'ended',
                  observedAt: now.millisecondsSinceEpoch,
                  notAfter: now.millisecondsSinceEpoch + 600000,
                ).encode()
              : RelayCallInfo(
                  callId: 'coordinator',
                  sequence: 1,
                  number: 'new',
                  contactName: null,
                  observedAt: now.millisecondsSinceEpoch,
                  notAfter: now.millisecondsSinceEpoch + 600000,
                ).encode(),
        );
        final mixedDao = await dao();
        final mixed = relay(_recipient, receiverGateway, mixedDao);
        transport.pages = {
          null: (
            envelopes: [encoded(callEnvelope), encoded(update)],
            next: 'later',
          ),
        };
        transport.acks = 0;
        transport.loseAck = true;
        await expectLater(
          mixed.drainObservationPages(
            admissionCurrent: () => true,
            beforeRequest: () async {},
            authorize: allow,
          ),
          throwsA(isA<RelayMailboxException>()),
        );
        expect(await mixedDao.observationMailboxCursor(_user, _recipient), (
          cursor: null,
          revision: 0,
        ));
        for (var attempt = 0; attempt < 2; attempt++) {
          final result = await mixed.drainObservationPages(
            admissionCurrent: () => true,
            beforeRequest: () async {},
            authorize: allow,
          );
          expect(result.status, ObservationDrainStatus.blockedCallUpdate);
          expect((result.pages, result.processed), (1, 1));
          expect(await mixedDao.observationMailboxCursor(_user, _recipient), (
            cursor: null,
            revision: 0,
          ));
          expect(
            await mixedDao.relayObservations(
              userId: _user,
              deviceId: _recipient,
              calls: true,
            ),
            hasLength(1),
          );
        }
        expect(transport.acks, 3);
      }
      // A raw unowned item blocks shared cursor CAS, including after exact
      // owned ACK purges alter the page on a lost-response retry.
      for (final type in [
        RelayNotificationPayload.messageType,
        'mirrorline.call.unknown.v1',
        'mirrorline.sms.unknown.v1',
      ]) {
        final unowned = await keys(_sender, senderGateway).encryptForPeer(
          peerDeviceId: _recipient,
          messageType: type,
          plaintext: utf8.encode('unowned'),
        );
        final blockedDao = await dao();
        final blockedRelay = relay(_recipient, receiverGateway, blockedDao);
        transport.simulateAckPurge = true;
        transport.receiptByMessage.clear();
        transport.acknowledgedReceipts.clear();
        transport.ackPaths.clear();
        transport.acks = 0;
        transport.pages = {
          null: (
            envelopes: [
              encoded(callEnvelope),
              encoded(unowned),
              encoded(mixedSms),
            ],
            next: 'later',
          ),
        };
        final scanned = await blockedRelay.scanObservationPage(
          beforeRequest: () async {},
        );
        expect(scanned.hasUnowned, isTrue);
        expect(scanned.hasCallUpdates, isFalse);
        expect(scanned.observations, hasLength(2));
        transport.loseAck = true;
        await expectLater(
          blockedRelay.drainObservationPages(
            admissionCurrent: () => true,
            beforeRequest: () async {},
            authorize: allow,
          ),
          throwsA(isA<RelayMailboxException>()),
        );
        expect(await blockedDao.observationMailboxCursor(_user, _recipient), (
          cursor: null,
          revision: 0,
        ));
        expect(transport.acks, 1); // Owned call ACK was sent before blocker.
        if (type == RelayNotificationPayload.messageType) {
          final unownedReceipt = transport.receiptByMessage[unowned.messageId]!;
          expect(
            transport.ackPaths.where(
              (path) => path.contains('/$unownedReceipt/ack'),
            ),
            isEmpty,
          );
          // Independent owner acknowledges the unowned receipt; the next
          // scan must process the remaining SMS before advancing.
          transport.acknowledgedReceipts.add(unownedReceipt);
          transport.pages = {
            null: (
              envelopes: [
                encoded(callEnvelope),
                encoded(unowned),
                encoded(mixedSms),
              ],
              next: null,
            ),
          };
          final recovered = await blockedRelay.drainObservationPages(
            admissionCurrent: () => true,
            beforeRequest: () async {},
            authorize: allow,
          );
          expect(recovered.status, ObservationDrainStatus.complete);
          expect(recovered.processed, 1);
          expect(await blockedDao.observationMailboxCursor(_user, _recipient), (
            cursor: null,
            revision: 1,
          ));
          expect(
            await blockedDao.relayObservations(
              userId: _user,
              deviceId: _recipient,
              calls: true,
            ),
            hasLength(1),
          );
          expect(
            await blockedDao.relayObservations(
              userId: _user,
              deviceId: _recipient,
              calls: false,
            ),
            hasLength(1),
          );
          continue;
        }
        final retry = await blockedRelay.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize: allow,
        );
        expect(retry.status, ObservationDrainStatus.blockedUnowned);
        expect(retry.processed, 1);
        final again = await blockedRelay.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize: allow,
        );
        expect(again.status, ObservationDrainStatus.blockedUnowned);
        expect(again.processed, 0);
        expect(await blockedDao.observationMailboxCursor(_user, _recipient), (
          cursor: null,
          revision: 0,
        ));
        expect(
          await blockedDao.relayObservations(
            userId: _user,
            deviceId: _recipient,
            calls: true,
          ),
          hasLength(1),
        );
        expect(
          await blockedDao.relayObservations(
            userId: _user,
            deviceId: _recipient,
            calls: false,
          ),
          hasLength(1),
        );
        final unownedReceipt = transport.receiptByMessage[unowned.messageId]!;
        expect(
          transport.ackPaths.where(
            (path) => path.contains('/$unownedReceipt/ack'),
          ),
          isEmpty,
        );
      }
      transport.simulateAckPurge = false;
      // Real-key owned rows preserve cursor cycle, bound and CAS race tests.
      final mechanicsDao = await dao();
      final mechanics = relay(_recipient, receiverGateway, mechanicsDao);
      transport.pages = {
        null: (envelopes: [encoded(mixedSms)], next: 'A'),
        'A': (envelopes: [encoded(mixedSms)], next: 'B'),
        'B': (envelopes: [encoded(mixedSms)], next: 'A'),
      };
      await expectLater(
        mechanics.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(await mechanicsDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'B',
        revision: 2,
      ));
      transport.rejectCursor = true;
      final resetMechanics = await mechanics.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: allow,
      );
      expect(resetMechanics.status, ObservationDrainStatus.cursorReset);
      expect(await mechanicsDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 3,
      ));
      const otherOwner = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      expect(
        await mechanicsDao.compareAndSetObservationCursor(
          userId: otherOwner,
          deviceId: _recipient,
          expectedRevision: 0,
          nextCursor: 'other',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        isTrue,
      );
      expect(
        await mechanicsDao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _recipient,
          expectedRevision: 3,
          nextCursor: 'B',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        isTrue,
      );
      transport.beforePull = () async {
        transport.beforePull = null;
        await mechanicsDao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _recipient,
          expectedRevision: 4,
          nextCursor: 'newer-worker',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        );
      };
      transport.rejectCursor = true;
      final reset = await mechanics.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: allow,
      );
      expect(reset.status, ObservationDrainStatus.superseded);
      expect(await mechanicsDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'newer-worker',
        revision: 5,
      ));
      expect(
        await mechanicsDao.observationMailboxCursor(otherOwner, _recipient),
        (cursor: 'other', revision: 1),
      );
      await expectLater(
        mechanics.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async => throw StateError('withdrawn'),
          authorize: allow,
        ),
        throwsStateError,
      );
      final boundedDao = await dao();
      transport.pages = {
        null: (envelopes: [encoded(mixedSms)], next: 'A'),
        'A': (envelopes: [encoded(mixedSms)], next: 'B'),
      };
      final bounded = await relay(_recipient, receiverGateway, boundedDao)
          .drainObservationPages(
            admissionCurrent: () => true,
            beforeRequest: () async {},
            authorize: allow,
            maxPages: 2,
          );
      expect(bounded.status, ObservationDrainStatus.more);
      expect(await boundedDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'B',
        revision: 2,
      ));
      transport.pages = {
        null: (envelopes: [encoded(mixedSms)], next: 'page-2'),
        'page-2': (envelopes: [encoded(callEnvelope)], next: null),
      };
      transport.acks = 0;
      var coordinatorPulls = 0;
      transport.onPull = () {
        if (++coordinatorPulls == 2) {
          transport.loseAck = true;
          transport.onPull = null;
        }
      };
      final coordinator = relay(_recipient, receiverGateway, coordinatorDao);
      await expectLater(
        coordinator.drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(await coordinatorDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'page-2',
        revision: 1,
      ));
      expect(
        await coordinatorDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: true,
        ),
        hasLength(1),
      );
      final restartedCoordinator = relay(
        _recipient,
        receiverGateway,
        coordinatorDao,
      );
      final drained = await restartedCoordinator.drainObservationPages(
        admissionCurrent: () => true,
        beforeRequest: () async {},
        authorize: allow,
      );
      expect(drained.status, ObservationDrainStatus.complete);
      final racingDao = await dao();
      var racingPulls = 0;
      transport.onPull = () {
        if (++racingPulls != 2) return;
        transport.onPull = null;
        transport.beforeAck = () async {
          transport.beforeAck = null;
          await racingDao.compareAndSetObservationCursor(
            userId: _user,
            deviceId: _recipient,
            expectedRevision: 1,
            nextCursor: 'other-worker',
            beforeCommit: () async {},
            admissionCurrent: () => true,
          );
        };
      };
      final racingResult = await relay(_recipient, receiverGateway, racingDao)
          .drainObservationPages(
            admissionCurrent: () => true,
            beforeRequest: () async {},
            authorize: allow,
          );
      expect(racingResult.status, ObservationDrainStatus.superseded);
      expect(await racingDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'other-worker',
        revision: 2,
      ));
      expect(await coordinatorDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 2,
      ));
      expect(
        await coordinatorDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: true,
        ),
        hasLength(1),
      );
      expect(transport.acks, 5);
      final deniedDao = await dao();
      transport.acks = 0;
      await expectLater(
        relay(_recipient, receiverGateway, deniedDao).drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize:
              ({
                required envelope,
                required observedAt,
                required notAfter,
                required purpose,
              }) async => false,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(await deniedDao.observationMailboxCursor(_user, _recipient), (
        cursor: null,
        revision: 0,
      ));
      expect(
        await deniedDao.relayObservations(
          userId: _user,
          deviceId: _recipient,
          calls: true,
        ),
        isEmpty,
      );
      expect(transport.acks, 0);
      final conflictDao = await dao();
      expect(
        await conflictDao.compareAndSetObservationCursor(
          userId: _user,
          deviceId: _recipient,
          expectedRevision: 0,
          nextCursor: 'page-2',
          beforeCommit: () async {},
          admissionCurrent: () => true,
        ),
        isTrue,
      );
      await conflictDao.recordReplay(
        _user,
        _sender,
        callEnvelope.messageId,
        Uint8List(32),
      );
      await expectLater(
        relay(_recipient, receiverGateway, conflictDao).drainObservationPages(
          admissionCurrent: () => true,
          beforeRequest: () async {},
          authorize: allow,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(await conflictDao.observationMailboxCursor(_user, _recipient), (
        cursor: 'page-2',
        revision: 1,
      ));
      expect(transport.acks, 0);
      transport.pages = null;
      transport.acks = 0;
      transport.envelope = null;
      final payload = RelayNotificationPayload(
        nativeId: 'native',
        packageName: 'test.app',
        appName: 'Test',
        title: 'private title',
        text: 'private body',
        timestamp: now.millisecondsSinceEpoch,
      );
      var allowed = true;
      final notificationId = await notificationSender.enqueue(
        peerDeviceId: _recipient,
        messageType: RelayNotificationPayload.messageType,
        plaintext: payload.encode(),
        beforeStore: () async {
          if (!allowed) throw StateError('revoked');
        },
      );
      expect(await notificationSender.flushOutbox(), 0);
      allowed = false;
      expect(
        await notificationSender.flushForegroundNotifications(
          guards: {notificationId: () async => allowed},
        ),
        0,
      );
      expect(transport.envelope, isNull);
      allowed = true;
      transport.loseSend = true;
      await expectLater(
        notificationSender.flushForegroundNotifications(
          guards: {notificationId: () async => allowed},
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      final firstNotification = jsonEncode(transport.envelope);
      expect(firstNotification, isNot(contains('private title')));
      expect(firstNotification, isNot(contains('private body')));
      expect(
        await notificationSender.flushForegroundNotifications(
          guards: {notificationId: () async => allowed},
        ),
        1,
      );
      expect(jsonEncode(transport.envelope), firstNotification);
      final notifications = NotificationEventDao.forDatabase(notificationDb!);
      final validEnvelope = Map<String, Object?>.from(transport.envelope!);
      final forged = {
        ...validEnvelope,
        'signature': base64Encode(List<int>.filled(64, 0)),
      };
      transport.pullEnvelopes = [forged, validEnvelope];
      transport.repeatedCursor = 'repeat';
      await expectLater(
        notificationReceiver.pullForegroundNotifications(
          notifications: notifications,
          allowSender: (_) async => false,
          beforeOperation: () async {},
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(transport.acks, 0);
      transport.repeatedCursor = null;
      var checks = 0;
      expect(
        (await notificationReceiver.pullForegroundNotifications(
          notifications: notifications,
          allowSender: (_) async => ++checks == 1,
          beforeOperation: () async {},
        )).received,
        0,
      );
      expect(checks, 2);
      expect(await notifications.getAll(), isEmpty);
      expect(transport.acks, 0);
      // A bad signature is skipped while the following valid row is processed.
      transport.loseAck = true;
      await expectLater(
        notificationReceiver.pullForegroundNotifications(
          notifications: notifications,
          allowSender: (sender) async => sender == _sender,
          beforeOperation: () async {},
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      const owner = NotificationHistoryScope(
        userId: _user,
        deviceId: _recipient,
      );
      expect(await notifications.getAll(), isEmpty);
      expect(
        (await notifications.getAll(scope: owner)).single.title,
        'private title',
      );
      expect(
        (await notificationReceiver.pullForegroundNotifications(
          notifications: notifications,
          allowSender: (sender) async => sender == _sender,
          beforeOperation: () async {},
        )).received,
        0,
      );
      expect(await notifications.getAll(scope: owner), hasLength(1));
      // A valid event behind twenty pages remains reachable after reconstruction.
      final nextId = await notificationSender.enqueue(
        peerDeviceId: _recipient,
        messageType: RelayNotificationPayload.messageType,
        plaintext: payload.encode(),
        beforeStore: () async {},
      );
      expect(
        await notificationSender.flushForegroundNotifications(
          guards: {nextId: () async => true},
        ),
        1,
      );
      transport.forgedEnvelope = {
        ...transport.envelope!,
        'signature': base64Encode(List<int>.filled(64, 0)),
      };
      transport.pagedNotifications = true;
      String? saved;
      final partial = await notificationReceiver.pullForegroundNotifications(
        notifications: notifications,
        allowSender: (_) async => true,
        beforeOperation: () async {},
        saveCursor: (cursor) async => saved = cursor,
      );
      expect(partial.received, 0);
      expect(partial.hasMore, isTrue);
      expect(saved, 'p20');
      final reconstructed = relay(_recipient, receiverGateway, recipientDao);
      final finished = await reconstructed.pullForegroundNotifications(
        notifications: notifications,
        allowSender: (_) async => true,
        beforeOperation: () async {},
        initialCursor: saved,
        saveCursor: (cursor) async => saved = cursor,
      );
      expect(finished.received, 1);
      expect(finished.hasMore, isFalse);
      expect(saved, isNull);
      expect(await notifications.getAll(scope: owner), hasLength(2));
      transport.pagedNotifications = false;
      transport.envelope = null;
      transport.pullEnvelopes = null;
      transport.acks = 0;
      senderGateway.offline = true;
      final sender = relay(_sender, senderGateway, senderDao);
      final id = await sender.enqueue(
        peerDeviceId: _recipient,
        messageType: 'qa.event',
        plaintext: utf8.encode('example'),
      );
      expect((await senderDao.pendingEnvelopes('outbox')).single.messageId, id);
      senderGateway.offline = false;
      transport.loseSend = true;
      await expectLater(
        sender.flushOutbox(),
        throwsA(isA<RelayMailboxException>()),
      );
      final first = jsonEncode(transport.envelope);
      expect(await sender.flushOutbox(), 1);
      expect(jsonEncode(transport.envelope), first);
      expect(await senderDao.pendingEnvelopes('outbox'), isEmpty);

      var dispatches = 0;
      Future<void> dispatch(
        String messageId,
        String type,
        List<int> payload,
      ) async {
        expect(messageId, id);
        expect(type, 'qa.event');
        expect(utf8.decode(payload), 'example');
        dispatches++;
      }

      final receiver = relay(_recipient, receiverGateway, recipientDao);
      transport.loseAck = true;
      await expectLater(
        receiver.pullNext(dispatch),
        throwsA(isA<RelayMailboxException>()),
      );
      expect(dispatches, 1);
      final restarted = relay(_recipient, receiverGateway, recipientDao);
      expect((await restarted.pullNext(dispatch)).dispatched, 0);
      expect(dispatches, 1);
      expect(transport.acks, 2);
      await recipientDao.updateMailboxCursor(_user, _recipient, 'stale', 1);
      transport.rejectCursor = true;
      expect((await restarted.pullNext(dispatch)).dispatched, 0);
      expect(transport.rejectCursor, isFalse);
      expect(await recipientDao.mailboxCursor(_user, _recipient), isNull);
      expect(dispatches, 1);

      // A handler failure after claiming a new message cannot cause another
      // invocation, even after process reconstruction.
      await sender.enqueue(
        peerDeviceId: _recipient,
        messageType: 'qa.event',
        plaintext: utf8.encode('uncertain'),
      );
      expect(await sender.flushOutbox(), 1);
      var attempts = 0;
      Future<void> uncertainHandler(
        String messageId,
        String type,
        List<int> payload,
      ) async {
        attempts++;
        throw StateError('handler interrupted');
      }

      final ackCount = transport.acks;
      expect((await restarted.pullNext(uncertainHandler)).uncertain, 1);
      expect(
        (await relay(
          _recipient,
          receiverGateway,
          recipientDao,
        ).pullNext(uncertainHandler)).uncertain,
        1,
      );
      expect(attempts, 1);
      expect(transport.acks, ackCount);

      senderClock = now.subtract(const Duration(minutes: 5));
      final earlier = await sender.enqueue(
        peerDeviceId: _recipient,
        messageType: 'qa.event',
        plaintext: utf8.encode('earlier'),
      );
      expect(await sender.flushOutbox(), 1);
      expect(
        (await restarted.pullNext((messageId, type, payload) async {
          expect(messageId, earlier);
          expect(utf8.decode(payload), 'earlier');
        })).dispatched,
        1,
      );
      // Synthetic processing ignores generic types and uses its own cursor.
      final priorAcks = transport.acks;
      expect(
        (await restarted.pullTestNext(
          _sender,
          consentCurrent: () async => true,
        )).dispatched,
        0,
      );
      expect(transport.acks, priorAcks);
      var consentChecks = 0;
      await expectLater(
        sender.enqueueTest(
          _recipient,
          consentCurrent: () async => ++consentChecks == 1,
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      expect((await sender.testCounts(_recipient)).queued, 0);
      await expectLater(
        sender.enqueue(
          peerDeviceId: _recipient,
          messageType: syntheticTestMessageType,
          plaintext: utf8.encode(syntheticTestPayload),
        ),
        throwsA(isA<RelayMailboxException>()),
      );
      await sender.enqueueTest(_recipient, consentCurrent: () async => true);
      expect((await sender.testCounts(_recipient)).queued, 1);
      expect(
        await sender.flushTestOutbox(_sender, consentCurrent: () async => true),
        0,
      );
      await senderDao.setTestCursor(_user, _sender, _recipient, 'old-cursor');
      persistenceClock = now.add(const Duration(days: 9));
      await senderDao.cleanupReplay();
      expect(await senderDao.testCursor(_user, _sender, _recipient), isNull);
      expect((await sender.testCounts(_recipient)).queued, 1);
      persistenceClock = now;
      expect(await sender.flushOutbox(), 0);
      expect((await sender.testCounts(_recipient)).queued, 1);
      await expectLater(
        sender.flushTestOutbox(_recipient, consentCurrent: () async => false),
        throwsA(isA<RelayMailboxException>()),
      );
      expect((await sender.testCounts(_recipient)).queued, 1);
      var consent = true;
      transport.onSend = () => consent = false;
      expect(
        await sender.flushTestOutbox(
          _recipient,
          consentCurrent: () async => consent,
        ),
        1,
      );
      transport.onSend = null;
      expect((await sender.testCounts(_recipient)).accepted, 1);
      expect((await sender.testCounts(_sender)).accepted, 0);
      var genericDispatches = 0;
      expect(
        (await restarted.pullNext(
          (_, _, _) async => genericDispatches++,
        )).dispatched,
        0,
      );
      expect(genericDispatches, 0);
      expect(transport.acks, priorAcks);
      expect(
        (await restarted.pullTestNext(
          _recipient,
          consentCurrent: () async => true,
        )).dispatched,
        0,
      );
      expect(transport.acks, priorAcks);
      consent = true;
      transport.onPull = () => consent = false;
      await expectLater(
        restarted.pullTestNext(_sender, consentCurrent: () async => consent),
        throwsA(isA<RelayMailboxException>()),
      );
      transport.onPull = null;
      expect((await restarted.testCounts(_sender)).received, 0);
      expect(transport.acks, priorAcks);
      transport.loseAck = true;
      await expectLater(
        restarted.pullTestNext(_sender, consentCurrent: () async => true),
        throwsA(isA<RelayMailboxException>()),
      );
      expect((await restarted.testCounts(_sender)).received, 1);
      final syntheticRestart = relay(_recipient, receiverGateway, recipientDao);
      expect(
        (await syntheticRestart.pullTestNext(
          _sender,
          consentCurrent: () async => true,
        )).dispatched,
        0,
      );
      expect((await syntheticRestart.testCounts(_sender)).received, 1);
      persistenceClock = now.add(const Duration(days: 9));
      await recipientDao.cleanupReplay();
      await senderDao.cleanupReplay();
      expect((await syntheticRestart.testCounts(_sender)).received, 0);
      expect((await sender.testCounts(_recipient)).accepted, 0);
      persistenceClock = now;
      final invalid = await keys(_sender, senderGateway).encryptForPeer(
        peerDeviceId: _recipient,
        messageType: syntheticTestMessageType,
        plaintext: utf8.encode('not the fixed payload'),
      );
      final mailbox = RelayMailboxFacade(
        userId: _user,
        deviceId: _sender,
        gateway: RelayMailboxGateway(transport),
        accessToken: () async => 'qa-token',
      );
      await mailbox.send(invalid);
      final beforeInvalid = transport.acks;
      expect(
        (await syntheticRestart.pullTestNext(
          _sender,
          consentCurrent: () async => true,
        )).rejected,
        1,
      );
      expect(transport.acks, beforeInvalid);
      final tokenStore = _TokenStore();
      final container = ProviderContainer(
        overrides: [
          accountSessionFacadeProvider.overrideWithValue(
            AccountSessionFacade(gateway: _Devices(), tokenStore: tokenStore),
          ),
          keyLifecycleFacadeProvider.overrideWith(
            (ref) async => keys(_recipient, receiverGateway),
          ),
          encryptedRelayDaoProvider.overrideWithValue(recipientDao),
          relayMailboxTokenStoreProvider.overrideWithValue(tokenStore),
          relayMailboxTransportProvider.overrideWithValue(transport),
        ],
      );
      addTearDown(container.dispose);
      expect(await container.read(encryptedRelayFacadeProvider.future), isNull);
      tokenStore.value = const AccountTokenSet(
        accessToken: 'test-token',
        refreshToken: 'test-refresh',
        userId: _user,
        deviceId: _recipient,
      );
      container.invalidate(relayMailboxFacadeProvider);
      final composed = (await container.read(
        encryptedRelayFacadeProvider.future,
      ))!;
      expect(await composed.flushOutbox(), 0);
      final subscription = container.listen(
        relayTestControllerProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final controller = (await container.read(
        relayTestControllerProvider.future,
      ))!;
      expect(controller.peers.map((peer) => peer.deviceId), [_sender]);
      await controller.selectPeer(_sender);
      expect(controller.consent, isFalse);
      await controller.sendTest();
      expect(controller.counts.accepted, 0);
      controller.setConsent(true);
      await controller.sendTest();
      expect(controller.counts.accepted, 1);
      // A new session on the same enrolled device must require fresh consent.
      tokenStore.value = const AccountTokenSet(
        accessToken: 'new-test-token',
        refreshToken: 'new-test-refresh',
        userId: _user,
        deviceId: _recipient,
      );
      final acceptedEnvelope = jsonEncode(transport.envelope);
      await controller.sendTest();
      expect(controller.consent, isFalse);
      expect(controller.peers, isEmpty);
      expect(controller.error, RelayTestError.sessionExpired);
      expect(jsonEncode(transport.envelope), acceptedEnvelope);
      container.invalidate(relayTestControllerProvider);
      final nextController = (await container.read(
        relayTestControllerProvider.future,
      ))!;
      await nextController.selectPeer(_sender);
      expect(nextController.consent, isFalse);
      expect(nextController.counts.accepted, 1);
      tokenStore.value = null;
      await expectLater(
        composed.flushOutbox(),
        throwsA(isA<RelayMailboxException>()),
      );
      current = false;
      await expectLater(
        restarted.pullNext(dispatch),
        throwsA(isA<RelayMailboxException>()),
      );
    },
  );
}

class _CallPath extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _CallPath(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _CallPrefs implements SharedPreferencesAsync {
  final values = <String, String>{};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CallSourceDevices implements AccountApiGateway {
  @override
  Future<List<Map<String, Object?>>> devices(String token) async => [
    for (final (device, role) in [(_sender, 'SOURCE'), (_recipient, 'MAIN')])
      {
        'deviceId': device,
        'role': role,
        'displayName': 'Phone',
        'status': 'ACTIVE',
        'createdAt': '2026-01-01T00:00:00Z',
      },
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MainDevices implements AccountApiGateway {
  String sourceStatus = 'ACTIVE';
  @override
  Future<Map<String, Object?>> login(Map<String, Object?> request) async => {
    'tokens': {
      'userId': _user,
      'deviceId': _recipient,
      'accessToken': 'test-token',
      'refreshToken': 'test-refresh',
    },
  };
  @override
  Future<List<Map<String, Object?>>> devices(String token) async => [
    for (final (device, role) in [(_recipient, 'MAIN'), (_sender, 'SOURCE')])
      {
        'deviceId': device,
        'role': role,
        'displayName': 'Phone',
        'status': role == 'SOURCE' ? sourceStatus : 'ACTIVE',
        'createdAt': '2026-11-29T00:00:00Z',
      },
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Devices implements AccountApiGateway {
  @override
  Future<List<Map<String, Object?>>> devices(String accessToken) async => [
    for (final (device, role, name) in [
      (_sender, 'MAIN', 'Main phone'),
      (_recipient, 'SOURCE', 'Source phone'),
    ])
      {
        'deviceId': device,
        'role': role,
        'displayName': name,
        'status': 'ACTIVE',
        'createdAt': '2026-11-29T00:00:00Z',
      },
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TokenStore implements AccountTokenStore {
  AccountTokenSet? value;
  @override
  Future<AccountTokenSet?> read() async => value;
  @override
  Future<void> write(AccountTokenSet tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

class _RevokingConsent extends SourcePurposeConsentService {
  _RevokingConsent()
    : super(
        (_) async => const PurposeScope(_user, _sender, _recipient, 'private'),
      );
  int admissionChecks = 0;
  @override
  bool capturedInMemoryCurrent(CapturedSourcePurposeLease lease) {
    if (++admissionChecks == 2) withdraw(lease.purpose);
    return super.capturedInMemoryCurrent(lease);
  }
}

class _Keys implements KeyLifecycleGateway {
  _Keys(this.id, this.directory);
  final String id;
  final Map<String, Map<String, Object?>> directory;
  bool offline = false;
  Future<void> Function()? beforeKeys;
  @override
  Future<Map<String, Object?>> keys(String token) => peerKeys(token, id);
  @override
  Future<Map<String, Object?>> peerKeys(String token, String deviceId) async {
    await beforeKeys?.call();
    if (offline) throw const KeyLifecycleException('NETWORK_UNAVAILABLE');
    return directory[deviceId]!;
  }

  @override
  Future<Map<String, Object?>> propose(
    String token,
    Map<String, Object?> request,
  ) => throw UnimplementedError();
  @override
  Future<Map<String, Object?>> rotation(String token, String rotationId) =>
      throw UnimplementedError();
  @override
  Future<Map<String, Object?>> acknowledge(
    String token,
    String rotationId,
    Map<String, Object?> request,
  ) => throw UnimplementedError();
}

class _Storage implements SecureKeyValueStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _CallSnapshotDao extends SyncPersistenceDao {
  _CallSnapshotDao(super.db, this.afterFirstRead) : super.forDatabase();
  final Future<void> Function() afterFirstRead;

  @override
  Future<
    ({
      Map<String, Object?> history,
      Map<String, Object?> tombstone,
      Map<String, Object?> index,
    })?
  >
  readCallObservationEvidence(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required bool Function() admissionCurrent,
    ({
      Map<String, Object?> history,
      Map<String, Object?> tombstone,
      Map<String, Object?> index,
    })?
    expected,
  }) async {
    final result = await super.readCallObservationEvidence(
      row,
      callToken: callToken,
      admissionCurrent: admissionCurrent,
      expected: expected,
    );
    if (expected == null && result != null) await afterFirstRead();
    return result;
  }
}

class _AfterEvidenceDao extends SyncPersistenceDao {
  _AfterEvidenceDao(super.db, DateTime now, this.afterEvidence)
    : super.forDatabase(
        clock: () => now,
        keyLoader: () async => SecretKey(List.filled(32, 7)),
      );

  final void Function() afterEvidence;

  @override
  Future<bool> verifyConsumedMainCallUpdate(
    RelayEnvelopeRecord row, {
    required Uint8List callToken,
    required int sequence,
    required Future<void> Function() beforeCheck,
    required bool Function() admissionCurrent,
  }) async {
    final result = await super.verifyConsumedMainCallUpdate(
      row,
      callToken: callToken,
      sequence: sequence,
      beforeCheck: beforeCheck,
      admissionCurrent: admissionCurrent,
    );
    afterEvidence();
    return result;
  }
}

class _Mailbox implements AccountHttpTransport {
  Future<void> Function()? beforeAck;
  _Mailbox(this.now);
  final DateTime now;
  Map<String, Object?>? envelope;
  bool loseSend = false;
  bool loseAck = false;
  bool rejectCursor = false;
  bool simulateAckPurge = false;
  final receiptByMessage = <String, String>{};
  final acknowledgedReceipts = <String>{};
  List<Map<String, Object?>>? pullEnvelopes;
  List<Map<String, Object?>>? repacking;
  final repackingCursors = <String?>[];
  String? repeatedCursor;
  bool pagedNotifications = false;
  Map<String, Object?>? forgedEnvelope;
  Map<String?, ({List<Map<String, Object?>> envelopes, String? next})>? pages;
  int acks = 0;
  final ackPaths = <String>[];
  void Function()? onSend;
  void Function()? onPull;
  Future<void> Function()? beforePull;
  Future<void> Function()? beforePost;
  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    final receipt = {
      'envelopeId': _receiptId,
      'acceptedAt': now.toIso8601String(),
      'expiresAt': now.add(const Duration(days: 7)).toIso8601String(),
    };
    if (request.path.endsWith('/ack')) {
      await beforeAck?.call();
      ackPaths.add(request.path);
      acks++;
      if (simulateAckPurge) {
        final segments = Uri.parse(request.path).pathSegments;
        acknowledgedReceipts.add(segments[segments.length - 2]);
      }
      if (loseAck) {
        loseAck = false;
        throw StateError('lost ACK');
      }
      return const AccountHttpResponse(statusCode: 200);
    }
    if (request.method == 'POST') {
      onSend?.call();
      await beforePost?.call();
      final old = envelope;
      envelope = request.body;
      if (loseSend) {
        loseSend = false;
        throw StateError('lost response');
      }
      return AccountHttpResponse(
        statusCode: 200,
        body: {...receipt, 'idempotent': old != null},
      );
    }
    onPull?.call();
    await beforePull?.call();
    if (rejectCursor &&
        Uri.parse(request.path).queryParameters['cursor'] != null) {
      rejectCursor = false;
      return const AccountHttpResponse(
        statusCode: 400,
        body: {'code': 'MAILBOX_CURSOR_INVALID'},
      );
    }
    if (repacking != null) {
      final cursor = Uri.parse(request.path).queryParameters['cursor'];
      repackingCursors.add(cursor);
      String receiptFor(
        Map<String, Object?> value,
      ) => receiptByMessage.putIfAbsent(
        value['messageId']! as String,
        () =>
            '66666666-6666-4666-8666-${(receiptByMessage.length + 1).toString().padLeft(12, '0')}',
      );
      final visible = repacking!
          .where(
            (value) =>
                !simulateAckPurge ||
                !acknowledgedReceipts.contains(receiptFor(value)),
          )
          .toList();
      final page = (cursor == null ? visible : visible.skip(50))
          .take(50)
          .toList();
      return AccountHttpResponse(
        statusCode: 200,
        body: {
          'envelopes': [
            for (final value in page)
              {...receipt, 'envelopeId': receiptFor(value), 'envelope': value},
          ],
          'nextCursor': cursor == null && visible.length > 50 ? 'next' : null,
        },
      );
    }
    if (pages != null) {
      final cursor = Uri.parse(request.path).queryParameters['cursor'];
      final page = pages![cursor]!;
      String receiptFor(
        Map<String, Object?> value,
      ) => receiptByMessage.putIfAbsent(
        value['messageId']! as String,
        () =>
            '66666666-6666-4666-8666-${(receiptByMessage.length + 1).toString().padLeft(12, '0')}',
      );
      final visible = simulateAckPurge
          ? page.envelopes
                .where(
                  (value) => !acknowledgedReceipts.contains(receiptFor(value)),
                )
                .toList()
          : page.envelopes;
      return AccountHttpResponse(
        statusCode: 200,
        body: {
          'envelopes': [
            for (final value in visible)
              {
                ...receipt,
                if (simulateAckPurge) 'envelopeId': receiptFor(value),
                'envelope': value,
              },
          ],
          'nextCursor': page.next,
        },
      );
    }
    if (pagedNotifications) {
      final value = Uri.parse(request.path).queryParameters['cursor'];
      final page = value == null ? 0 : int.parse(value.substring(1));
      return AccountHttpResponse(
        statusCode: 200,
        body: {
          'envelopes': [
            {...receipt, 'envelope': page < 20 ? forgedEnvelope : envelope},
          ],
          'nextCursor': page < 20 ? 'p${page + 1}' : null,
        },
      );
    }
    return AccountHttpResponse(
      statusCode: 200,
      body: {
        'envelopes': [
          for (final item in pullEnvelopes ?? [envelope!])
            {...receipt, 'envelope': item},
        ],
        'nextCursor': repeatedCursor,
      },
    );
  }
}
