import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/base/secure_account_token_store.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/io_account_http_transport.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/device_enrollment_facade.dart';
import 'package:mirrorline/features/account/facade/terms_document_facade.dart';

final _accountGatewayProvider = Provider<HttpAccountApiGateway>((ref) {
  final transport = IoAccountHttpTransport();
  ref.onDispose(transport.close);
  return HttpAccountApiGateway(transport);
});

/// App-scoped account composition; UI code sees only the facade provider.
final accountSessionFacadeProvider = Provider<AccountSessionFacade>((ref) {
  final facade = AccountSessionFacade(
    gateway: ref.read(_accountGatewayProvider),
    tokenStore: SecureAccountTokenStore(),
    associationStore: SecureAccountDeviceAssociationStore(),
  );
  ref.onDispose(facade.dispose);
  return facade;
});

final termsDocumentFacadeProvider = Provider<TermsDocumentFacade>(
  (ref) => TermsDocumentFacade(ref.read(_accountGatewayProvider)),
);

final deviceEnrollmentFacadeProvider = Provider<DeviceEnrollmentFacade>(
  (ref) => DeviceEnrollmentFacade(ref.read(accountSessionFacadeProvider)),
);
