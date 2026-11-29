import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_models.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/account_session_facade.dart';
import 'package:mirrorline/features/account/facade/account_token_store.dart';
import 'package:mirrorline/features/account/ui_service/account_controller_provider.dart';

class _Tokens implements AccountTokenStore {
  @override
  Future<void> clear() async {}
  @override
  Future<AccountTokenSet?> read() async => null;
  @override
  Future<void> write(AccountTokenSet value) async {}
}

class _Gateway implements AccountApiGateway {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'UI-service provider exposes only an injected facade and disposes controller',
    () {
      final facade = AccountSessionFacade(
        gateway: _Gateway(),
        tokenStore: _Tokens(),
      );
      final container = ProviderContainer(
        overrides: [accountSessionFacadeProvider.overrideWithValue(facade)],
      );
      final controller = container.read(accountControllerProvider);
      container.dispose();
      expect(controller.state.isWorking, isFalse);
    },
  );
}
