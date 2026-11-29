import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mirrorline/features/account/domain/account_failure.dart';
import 'package:mirrorline/features/account/domain/terms_document.dart';
import 'package:mirrorline/features/account/facade/account_composition_provider.dart';
import 'package:mirrorline/features/account/facade/terms_document_facade.dart';

final termsDocumentControllerProvider = Provider<TermsDocumentController>(
  (ref) => TermsDocumentController(ref.read(termsDocumentFacadeProvider)),
);

class TermsDocumentController {
  const TermsDocumentController(this._facade);

  final TermsDocumentFacade _facade;

  Future<AccountResult<TermsDocument>> current(String locale) =>
      _facade.current(locale);
}
