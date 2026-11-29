import 'package:mirrorline/features/account/base/account_api_gateway.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/terms_document.dart';

class TermsDocumentFacade {
  const TermsDocumentFacade(this._gateway);

  final TermsDocumentGateway _gateway;

  Future<AccountResult<TermsDocument>> current(String locale) async {
    if (locale != 'en' && locale != 'tr') {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.validation),
      );
    }
    try {
      final data = await _gateway.currentTerms(locale);
      final version = data['version'];
      final title = data['title'];
      final body = data['body'];
      if (version is! int ||
          version < 1 ||
          data['locale'] != locale ||
          title is! String ||
          title.trim().isEmpty ||
          body is! String ||
          body.trim().isEmpty) {
        return const AccountFailureResult(
          AccountFailure(AccountFailureCode.malformedResponse),
        );
      }
      return AccountSuccess(
        TermsDocument(
          version: version,
          locale: locale,
          title: title,
          body: body,
        ),
      );
    } on AccountApiException catch (error) {
      return AccountFailureResult(
        AccountFailure(
          error.code == 'NETWORK_ERROR'
              ? AccountFailureCode.network
              : AccountFailureCode.unavailable,
        ),
      );
    } catch (_) {
      return const AccountFailureResult(
        AccountFailure(AccountFailureCode.unavailable),
      );
    }
  }
}
