class TermsDocument {
  const TermsDocument({
    required this.version,
    required this.locale,
    required this.title,
    required this.body,
  });

  final int version;
  final String locale;
  final String title;
  final String body;
}
