import 'package:flutter_test/flutter_test.dart';
import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/base/account_http_transport.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/terms_document.dart';
import 'package:mirrorline/features/account/facade/terms_document_facade.dart';

class _Transport implements AccountHttpTransport {
  AccountHttpRequest? request;
  AccountHttpResponse response = const AccountHttpResponse(
    statusCode: 200,
    body: {'version': 2, 'locale': 'tr', 'title': 'Başlık', 'body': 'Metin'},
  );

  @override
  Future<AccountHttpResponse> send(AccountHttpRequest request) async {
    this.request = request;
    return response;
  }
}

void main() {
  test(
    'requests current terms in the selected locale without credentials',
    () async {
      final transport = _Transport();
      final facade = TermsDocumentFacade(HttpAccountApiGateway(transport));
      final result = await facade.current('tr');
      final document = (result as AccountSuccess<TermsDocument>).value;
      expect(document.version, 2);
      expect(document.locale, 'tr');
      expect(document.title, 'Başlık');
      expect(document.body, 'Metin');
      expect(transport.request?.method, 'GET');
      expect(transport.request?.path, '/v1/legal/terms?locale=tr');
      expect(transport.request?.headers.containsKey('Authorization'), isFalse);
      expect(transport.request?.body, isNull);
    },
  );

  test(
    'rejects mismatched locale, missing content and unsupported locale',
    () async {
      final transport = _Transport();
      final facade = TermsDocumentFacade(HttpAccountApiGateway(transport));
      expect(
        await facade.current('fr'),
        isA<AccountFailureResult<TermsDocument>>(),
      );
      expect(transport.request, isNull);
      expect(
        (await facade.current('en') as AccountFailureResult<TermsDocument>)
            .failure
            .code,
        AccountFailureCode.malformedResponse,
      );
      transport.response = const AccountHttpResponse(
        statusCode: 200,
        body: {'version': 0, 'locale': 'tr', 'title': '', 'body': ''},
      );
      expect(
        (await facade.current('tr') as AccountFailureResult<TermsDocument>)
            .failure
            .code,
        AccountFailureCode.malformedResponse,
      );
      transport.response = const AccountHttpResponse(
        statusCode: 404,
        body: {'code': 'TERMS_NOT_AVAILABLE'},
      );
      expect(
        (await facade.current('tr') as AccountFailureResult<TermsDocument>)
            .failure
            .code,
        AccountFailureCode.unavailable,
      );
    },
  );
}
