import 'dart:io';

import 'collect_empty_source_evidence.dart';

void _expect(bool value, String message) {
  if (!value) throw StateError(message);
}

void main(List<String> arguments) {
  if (arguments.length != 1) {
    throw ArgumentError('usage: collector_test.dart <mobile-lib-root>');
  }
  final current = collect(Directory(arguments.single));
  final paths = (current['sources']! as List)
      .cast<Map<String, Object>>()
      .map((source) => source['path'])
      .toSet();
  _expect(
    paths.containsAll({
      'core/security/security_constants.dart',
      'features/account/facade/account_token_store.dart',
      'features/sync/base/transport_adapter.dart',
      'features/sync/base/transport_ports.dart',
      'features/sync/domain/source_sms_transport.dart',
    }),
    'Current declaration-only sources must be proven',
  );

  final temp = Directory.systemTemp.createTempSync('empty-source-evidence');
  try {
    File('${temp.path}/constructor.dart').writeAsStringSync(
      'abstract interface class Bad { Bad() : value = 1; final int value; }\n',
    );
    File('${temp.path}/getter.dart')
        .writeAsStringSync('abstract class Bad { int get value => 1; }\n');
    File('${temp.path}/nonconst.dart').writeAsStringSync(
      'abstract final class Bad { static final int value = 1; }\n',
    );
    File('${temp.path}/mixed.dart').writeAsStringSync(
      'abstract interface class Port { void run(); } void run() {}\n',
    );
    File('${temp.path}/plain.dart').writeAsStringSync('enum Mode { a, b }\n');
    final plain = (collect(temp)['sources']! as List)
        .cast<Map<String, Object>>();
    _expect(
      plain.length == 1 && plain.single['kind'] == 'plain_enum',
      'A plain enum must be proven',
    );
    File('${temp.path}/plain.dart').deleteSync();
    File('${temp.path}/enum_method.dart')
        .writeAsStringSync('enum Mode { a; int get value => 1; }\n');
    File('${temp.path}/enum_constructor.dart').writeAsStringSync(
      'enum Mode { a(1); const Mode(this.value); final int value; }\n',
    );
    File('${temp.path}/enum_mixed.dart')
        .writeAsStringSync('enum Mode { a } void execute() {}\n');
    File('${temp.path}/enum_field.dart').writeAsStringSync(
      'enum Mode { a; static final value = DateTime.now(); }\n',
    );
    File('${temp.path}/enum_metadata.dart')
        .writeAsStringSync('@Deprecated("old") enum Mode { a }\n');
    _expect(
      (collect(temp)['sources']! as List).isEmpty,
      'Executable constructors, getters, non-const fields, and mixed units '
      'must remain unmeasured',
    );
  } finally {
    temp.deleteSync(recursive: true);
  }
}
