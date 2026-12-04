import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:mirrorline/core/services/verification_code_service.dart';
import 'package:mirrorline/shared/presentation/message_presentation_mapper.dart';

void main() {
  test('legacy SMS history UI and UI service reject lower-layer shortcuts', () {
    final sources = {
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          file.path.replaceAll('\\', '/'): file.readAsStringSync(),
    };
    const entries = [
      'lib/features/sms/ui/sms_screen.dart',
      'lib/features/sms/ui/sms_thread_screen.dart',
      'lib/features/sms/ui/widgets/sms_bubble.dart',
      'lib/features/sms/ui/widgets/sms_thread_tile.dart',
      'lib/features/sms/ui_service/sms_thread_provider.dart',
    ];
    for (final entry in entries) {
      expect(_historyUiViolations(entry, sources), isEmpty, reason: entry);
    }
    const entry = 'lib/features/sms/ui_service/sms_thread_provider.dart';
    final actual = sources[entry]!;
    sources[entry] = "$actual\nimport '../facade/sms_facade.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources[entry] = "$actual\nimport '../service/leak.dart';";
    sources['lib/features/sms/service/leak.dart'] =
        "export '../facade/sms_facade.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources[entry] =
        "$actual\nimport '../domain/sms_message.dart' if (dart.library.io) '../facade/sms_facade.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    const ui = 'lib/features/sms/ui/sms_screen.dart';
    sources[ui] =
        "${sources[ui]}\nimport '../service/sms_history_service.dart';";
    expect(_historyUiViolations(ui, sources), isNotEmpty);
  });

  test('Home feed respects the history UI boundary', () {
    final sources = {
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          file.path.replaceAll('\\', '/'): file.readAsStringSync(),
    };
    for (final entry in [
      'lib/features/home/ui/home_feed_screen.dart',
      'lib/features/home/ui_service/home_feed_provider.dart',
    ]) {
      expect(sources, contains(entry));
      expect(_historyUiViolations(entry, sources), isEmpty, reason: entry);
    }
  });

  test('history boundary detects part, conditional and cyclic exports', () {
    const entry = 'lib/features/home/ui/home_feed_screen.dart';
    const api = 'lib/features/home/ui_service/api.dart';
    final sources = <String, String>{
      entry: "import '../ui_service/api.dart';",
      api: "export 'bridge.dart';",
      'lib/features/home/ui_service/bridge.dart': "export 'api.dart';",
    };
    expect(_historyUiViolations(entry, sources), isEmpty);
    sources[entry] = "import 'dart:io';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources[entry] = "import 'package:mirrorline/core/network/socket.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources[entry] = "import '../ui_service/api.dart';";
    sources['lib/features/home/ui_service/bridge.dart'] =
        "export 'api.dart' if (dart.library.io) '../facade/hidden.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources['lib/features/home/ui_service/bridge.dart'] =
        "part 'bridge_part.dart';";
    sources['lib/features/home/ui_service/bridge_part.dart'] =
        "export '../base/socket.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
  });

  test('shared theme stays in the UI layer', () {
    expect(File('lib/ui/core/theme.dart').existsSync(), isTrue);
    expect(File('lib/core/theme/theme.dart').existsSync(), isFalse);
    final violations = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final path = file.path.replaceAll('\\', '/');
      if (!path.startsWith('lib/core/') &&
          !RegExp(
            r'^lib/features/[^/]+/(base|domain|facade|service|ui_service)/',
          ).hasMatch(path)) {
        continue;
      }
      final unit = parseString(content: file.readAsStringSync()).unit;
      for (final directive in unit.directives.whereType<UriBasedDirective>()) {
        final uri = directive.uri.stringValue;
        if (uri != null &&
            _localTarget(path, uri) == 'lib/ui/core/theme.dart') {
          violations.add('$path: $uri');
        }
      }
    }
    expect(violations, isEmpty);
  });

  test('Settings LAN actions use their Service contracts', () {
    final source = File(
      'lib/features/settings/ui_service/settings_controller.dart',
    ).readAsStringSync();
    expect(_settingsLanViolations(source), isEmpty);
    for (final replacement in [
      ('selectedPackagesActionsServiceProvider', 'watchedAppsProvider'),
      ('legacySettingsServiceProvider', 'syncFacadeProvider'),
      ('legacySettingsServiceProvider', 'peerFacadeProvider'),
    ]) {
      expect(
        _settingsLanViolations(
          source.replaceAll(replacement.$1, replacement.$2),
        ),
        isNotEmpty,
      );
    }
    expect(
      _settingsLanViolations(
        '$source\nvoid unrelated() { syncFacadeProvider; }',
      ),
      isEmpty,
    );
  });

  test(
    'history Service composition uses only Facade and Service dependencies',
    () {
      final source = File(
        'lib/features/sync/service/main_observation_history_dependencies.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('/base/')));
      expect(source, isNot(contains('/core/')));
      expect(source, isNot(contains('package:cryptography/')));
      expect(source, isNot(contains('encryptedRelayDaoProvider')));
      expect(
        source,
        isNot(contains('mainObservationHistoryKeyLoaderProvider')),
      );
    },
  );

  test('production code never uses the test-only raw sync socket', () {
    final violations = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (file.path.endsWith('.dart')) {
        violations.addAll(_testSocketUses(file.readAsStringSync(), file.path));
      }
    }
    expect(violations, isEmpty);
  });

  test('raw sync socket guard detects production access', () {
    expect(
      _testSocketUses(
        'void f(dynamic sync) { sync.socketManagerForTesting; }',
        'fixture.dart',
      ),
      isNotEmpty,
    );
    expect(
      _testSocketUses('void f() { socketManagerForTesting; }', 'fixture.dart'),
      isNotEmpty,
    );
    expect(
      _testSocketUses(
        '// socketManagerForTesting\nvoid f() {}',
        'fixture.dart',
      ),
      isEmpty,
    );
  });

  test('domain models do not depend on localization or crypto', () {
    final callModel = File(
      'lib/features/calls/domain/call_event.dart',
    ).readAsStringSync();
    final smsModel = File(
      'lib/features/sms/domain/sms_message.dart',
    ).readAsStringSync();
    final peerModel = File(
      'lib/features/pairing/domain/peer.dart',
    ).readAsStringSync();
    expect(callModel, isNot(contains('app_localizations.dart')));
    expect(smsModel, isNot(contains('app_localizations.dart')));
    expect(peerModel, isNot(contains('crypto_manager.dart')));
  });

  test('presentation and verification services are injectable contracts', () {
    expect(const MessagePresentationMapper(), isA<MessagePresentationMapper>());
    expect(
      const CryptoVerificationCodeService(),
      isA<VerificationCodeService>(),
    );
  });

  test('core source files do not depend on feature modules', () {
    final directives = RegExp(
      r'^\s*(?:import|export)\s+[^;]*;',
      multiLine: true,
    );
    final urls = RegExp(r'''['"]([^'"]+)['"]''');
    final violations = <String>[];

    for (final file in _dartFilesBelow('lib/core', '/core/')) {
      for (final directive in directives.allMatches(file.readAsStringSync())) {
        for (final url in urls.allMatches(directive.group(0)!)) {
          final uri = Uri.parse(url.group(1)!);
          if (uri.toString().startsWith('package:mirrorline/features/') ||
              (uri.scheme.isEmpty &&
                  file.absolute.uri
                      .resolveUri(uri)
                      .path
                      .contains('/lib/features/'))) {
            violations.add('${file.path}: ${uri.toString()}');
          }
        }
      }
    }

    expect(violations, isEmpty, reason: 'Forbidden core dependencies');
  });

  test(
    'UI imports only UI services, domain values, and shared presentation',
    () {
      final violations = _dartFilesBelow('lib/features', '/ui/')
          .where((file) {
            final source = file.readAsStringSync();
            return source.contains('/base/') ||
                source.contains('/facade/') ||
                source.contains('/core/services/') ||
                source.contains('/core/telephony/');
          })
          .map((file) => file.path)
          .toList();

      expect(violations, isEmpty, reason: 'Forbidden UI imports: $violations');
    },
  );

  test('UI services never import base or native platform implementations', () {
    final violations = _dartFilesBelow('lib/features', '/ui_service/')
        .where((file) {
          final source = file.readAsStringSync();
          return source.contains('/base/') ||
              source.contains('/core/network/') ||
              source.contains('/core/telephony/');
        })
        .map((file) => file.path)
        .toList();

    expect(
      violations,
      isEmpty,
      reason: 'Forbidden UI-service imports: $violations',
    );
  });

  test('migrated LAN UI services depend only on Service contracts', () {
    final files = <String>[
      'lib/features/pairing/ui_service/pairing_controller.dart',
      'lib/features/pairing/ui_service/role_selection_controller.dart',
      'lib/features/pairing/ui_service/source_role_activation_controller.dart',
      'lib/features/notifications/ui_service/foreground_notification_check_controller.dart',
      'lib/features/calls/ui_service/call_actions_controller.dart',
      'lib/features/sms/ui_service/sms_actions_controller.dart',
      'lib/features/sms/ui_service/sms_connection_status_provider.dart',
      'lib/features/home/ui_service/home_connection_status_provider.dart',
      'lib/features/settings/ui_service/foreground_notification_consent_controller.dart',
      'lib/features/settings/ui_service/foreground_notification_relay_controller.dart',
      'lib/features/sync/ui_service/connection_status_provider.dart',
      'lib/features/sync/ui_service/main_observation_history_controller.dart',
      'lib/features/sync/ui_service/main_call_history_controller.dart',
      'lib/features/sync/ui_service/main_observation_foreground_controller.dart',
      'lib/features/sync/ui_service/main_sms_history_controller.dart',
      'lib/features/settings/ui_service/legacy_settings_controller.dart',
    ];
    final sources = {
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          file.path.replaceAll('\\', '/'): file.readAsStringSync(),
    };
    final violations = <String>[];
    for (final path in files) {
      expect(
        sources.containsKey(path),
        isTrue,
        reason: 'Missing migrated path $path',
      );
      violations.addAll(_layerViolations(path, sources, uiService: true));
    }
    expect(violations, isEmpty, reason: 'Migrated LAN UI-service boundaries');
  });

  test(
    'call history UI service rejects facade and transitive export bypasses',
    () {
      const entry =
          'lib/features/sync/ui_service/main_call_history_controller.dart';
      final actual = File(entry).readAsStringSync();
      final sources = <String, String>{
        entry: actual,
        'lib/features/sync/service/leak.dart':
            "export '../facade/hidden.dart';",
        'lib/features/sync/facade/hidden.dart': '',
      };
      expect(_layerViolations(entry, sources, uiService: true), isEmpty);
      sources[entry] = "$actual\nimport '../facade/hidden.dart';";
      expect(_layerViolations(entry, sources, uiService: true), isNotEmpty);
      sources[entry] = "$actual\nimport '../service/leak.dart';";
      expect(_layerViolations(entry, sources, uiService: true), isNotEmpty);
    },
  );

  test('migrated LAN UI actions expose no facade shortcuts', () {
    final sources = {
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          file.path.replaceAll('\\', '/'): file.readAsStringSync(),
    };
    for (final path in [
      'lib/features/calls/ui/calls_screen.dart',
      'lib/features/calls/ui/call_group_detail_screen.dart',
      'lib/features/sms/ui/sms_thread_screen.dart',
      'lib/features/settings/ui/settings_screen.dart',
      'lib/features/settings/ui/diagnostics_screen.dart',
      'lib/features/settings/ui/secure_storage_recovery.dart',
      'lib/features/settings/ui/legacy_connection_copy.dart',
    ]) {
      expect(
        sources.containsKey(path),
        isTrue,
        reason: 'Missing affected UI $path',
      );
      expect(_actionUiViolations(path, sources), isEmpty, reason: path);
    }
  });

  test('Home connection status uses its UI-service contract', () {
    final source = File(
      'lib/features/home/ui/home_screen.dart',
    ).readAsStringSync();
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    final imports = unit.directives
        .whereType<ImportDirective>()
        .map((directive) => directive.uri.stringValue)
        .toList();
    expect(
      imports,
      contains(
        'package:mirrorline/features/home/ui_service/home_connection_status_provider.dart',
      ),
    );
    expect(
      imports,
      isNot(
        contains(
          'package:mirrorline/features/home/ui_service/home_feed_provider.dart',
        ),
      ),
    );
    expect(
      imports.whereType<String>().where(
        (uri) =>
            uri.contains('/sync/facade/') || uri.contains('/sync/service/'),
      ),
      isEmpty,
    );
    expect(_homeStatusBypasses(source), isEmpty);
    expect(_homeStatusBypasses('void f() { syncFacadeProvider; }'), isNotEmpty);
  });

  test('call history UI service exposes no facade via exports', () {
    const view = 'lib/features/calls/ui/calls_screen.dart';
    const group = 'lib/features/calls/ui_service/call_group_provider.dart';
    final sources = <String, String>{
      view: "import '../ui_service/call_group_provider.dart';",
      group: '',
    };
    expect(_actionUiViolations(view, sources), isEmpty);
    sources[group] =
        "export '../facade/call_facade.dart' show callFacadeProvider;";
    expect(_actionUiViolations(view, sources), isNotEmpty);
    sources[group] = '';
    sources[view] =
        "import '../ui_service/call_group_provider.dart'; void f() { syncFacadeProvider; }";
    expect(_actionUiViolations(view, sources), isNotEmpty);
  });

  test('legacy call history rejects facade and domain bypasses', () {
    final sources = {
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          file.path.replaceAll('\\', '/'): file.readAsStringSync(),
    };
    const entries = [
      'lib/features/calls/ui/calls_screen.dart',
      'lib/features/calls/ui/call_group_detail_screen.dart',
      'lib/features/calls/ui_service/call_group_provider.dart',
    ];
    for (final entry in entries) {
      expect(_historyUiViolations(entry, sources), isEmpty, reason: entry);
    }
    const entry = 'lib/features/calls/ui_service/call_group_provider.dart';
    final original = sources[entry]!;
    sources[entry] = "$original\nimport '../facade/call_facade.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources[entry] = "$original\nimport '../service/leak.dart';";
    sources['lib/features/calls/service/leak.dart'] =
        "export '../facade/call_facade.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
    sources[entry] =
        "$original\nimport '../service/leak.dart' if (dart.library.io) '../domain/call_event.dart';";
    expect(_historyUiViolations(entry, sources), isNotEmpty);
  });

  test('production Source activation uses its UI-service action boundary', () {
    const path = 'lib/app/primary_app_shell.dart';
    final source = File(path).readAsStringSync();
    expect(_sourceActivationViolations(source), isEmpty);
  });

  test('Source activation guard detects a facade action bypass', () {
    const source =
        "import 'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart'; class App { void _activateSource() { syncFacadeProvider; } }";
    expect(_sourceActivationViolations(source), isNotEmpty);
  });

  test('layer checker detects relative, conditional and transitive exports', () {
    final sources = <String, String>{
      'lib/features/x/ui_service/good.dart': "import '../service/api.dart';",
      'lib/features/x/ui_service/native.dart': "import 'dart:io';",
      'lib/features/x/ui_service/bad.dart':
          "import '../service/api.dart' if (dart.library.io) '../facade/hidden.dart';",
      'lib/features/x/ui_service/leak.dart': "export 'bridge.dart';",
      'lib/features/x/ui_service/bridge.dart': "export '../base/socket.dart';",
      'lib/features/x/ui_service/indirect.dart':
          "import '../service/leaky.dart';",
      'lib/features/x/service/leaky.dart': "export '../facade/hidden.dart';",
      'lib/features/x/ui/good.dart': "import '../ui_service/good.dart';",
      'lib/features/x/ui/bad.dart': "import '../service/api.dart';",
      'lib/features/x/ui/leak.dart': "import '../ui_service/leak.dart';",
      'lib/features/x/service/api.dart': '',
      'lib/features/x/facade/hidden.dart': '',
      'lib/features/x/base/socket.dart': '',
    };
    expect(
      _layerViolations(
        'lib/features/x/ui/good.dart',
        sources,
        uiService: false,
      ),
      isEmpty,
    );
    expect(
      _layerViolations('lib/features/x/ui/bad.dart', sources, uiService: false),
      isNotEmpty,
    );
    expect(
      _layerViolations(
        'lib/features/x/ui/leak.dart',
        sources,
        uiService: false,
      ),
      isNotEmpty,
    );
    expect(
      _layerViolations(
        'lib/features/x/ui_service/native.dart',
        sources,
        uiService: true,
      ),
      isNotEmpty,
    );
    expect(
      _layerViolations(
        'lib/features/x/ui_service/good.dart',
        sources,
        uiService: true,
      ),
      isEmpty,
    );
    expect(
      _layerViolations(
        'lib/features/x/ui_service/bad.dart',
        sources,
        uiService: true,
      ),
      isNotEmpty,
    );
    expect(
      _layerViolations(
        'lib/features/x/ui_service/leak.dart',
        sources,
        uiService: true,
      ),
      isNotEmpty,
    );
    expect(
      _layerViolations(
        'lib/features/x/ui_service/indirect.dart',
        sources,
        uiService: true,
      ),
      isNotEmpty,
    );
  });

  test('legacy transport and Android bridges have explicit module homes', () {
    expect(
      File(
        'lib/features/sync/base/legacy_lan/'
        'legacy_lan_transport_adapter.dart',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        'lib/features/pairing/base/'
        'legacy_pairing_handshake_adapter.dart',
      ).existsSync(),
      isTrue,
    );
    for (final packageName in [
      'bridge',
      'telephony',
      'notifications',
      'lifecycle',
      'runtime',
    ]) {
      expect(
        Directory(
          'android/app/src/main/kotlin/io/github/yildizib/mirrorline/'
          '$packageName',
        ).existsSync(),
        isTrue,
      );
    }
  });
}

Iterable<File> _dartFilesBelow(String root, String pathSegment) =>
    Directory(root)
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file.path.replaceAll('\\', '/').contains(pathSegment));

/// Check local import/export directives using the Dart parser, including all
/// conditional URIs and transitive exports. Package imports outside this app
/// are framework/tooling dependencies, not application layer edges.
List<String> _historyUiViolations(String entry, Map<String, String> sources) {
  final violations = <String>[];
  final visited = <String>{};
  void visit(String path, {required bool exportsOnly}) {
    if (!visited.add('$path:$exportsOnly')) return;
    final source = sources[path];
    if (source == null) return;
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    for (final part in unit.directives.whereType<PartDirective>()) {
      final uri = part.uri.stringValue;
      final target = uri == null ? null : _localTarget(path, uri);
      if (target != null) visit(target, exportsOnly: exportsOnly);
    }
    for (final directive in unit.directives.whereType<NamespaceDirective>()) {
      if (exportsOnly && directive is! ExportDirective) continue;
      for (final uri in [
        directive.uri.stringValue,
        ...directive.configurations.map((c) => c.uri.stringValue),
      ]) {
        if (uri == 'dart:io' ||
            uri == 'dart:ffi' ||
            uri == 'package:flutter/services.dart' ||
            (uri != null &&
                (uri.startsWith('package:permission_handler/') ||
                    uri.startsWith('package:sqflite/') ||
                    uri.startsWith('package:cryptography/')))) {
          violations.add('$path -> $uri');
          continue;
        }
        final target = uri == null ? null : _localTarget(path, uri);
        if (target == null) continue;
        if (target.startsWith('lib/core/') ||
            target.contains('/facade/') ||
            target.contains('/base/') ||
            target.contains('/domain/') ||
            (entry.contains('/ui/') && target.contains('/service/'))) {
          violations.add('$path -> $target');
        } else {
          visit(target, exportsOnly: true);
        }
      }
    }
  }

  visit(entry, exportsOnly: false);
  return violations;
}

List<String> _layerViolations(
  String entry,
  Map<String, String> sources, {
  required bool uiService,
}) {
  final violations = <String>[];
  final visited = <String>{};
  void visit(String path, {required bool exportOnly}) {
    if (!visited.add(path)) return;
    final source = sources[path];
    if (source == null) return;
    final unit = parseString(content: source, throwIfDiagnostics: false).unit;
    for (final directive in unit.directives) {
      if (directive is! ImportDirective && directive is! ExportDirective) {
        continue;
      }
      if (exportOnly && directive is! ExportDirective) continue;
      final isExport = directive is ExportDirective;
      final namespace = directive as NamespaceDirective;
      final uris = <String?>[
        namespace.uri.stringValue,
        ...namespace.configurations.map((config) => config.uri.stringValue),
      ];
      for (final uri in uris) {
        if (uri == null) continue;
        if (uri == 'dart:io' ||
            uri == 'dart:ffi' ||
            uri == 'package:flutter/services.dart' ||
            uri.startsWith('package:permission_handler/') ||
            uri.startsWith('package:sqflite/') ||
            uri.startsWith('package:cryptography/')) {
          violations.add('$path -> $uri');
          continue;
        }
        final target = _localTarget(path, uri);
        if (target == null) continue;
        final allowed = uiService
            ? target.contains('/service/') && !isExport
            : target.contains('/ui_service/') ||
                  target.contains('/ui/') ||
                  target.startsWith('lib/ui/');
        if (!allowed) violations.add('$path -> $target');
        // Imports expose the target's re-exports too; follow them without
        // descending into its implementation imports.
        if (isExport || allowed) visit(target, exportOnly: true);
      }
    }
  }

  visit(entry, exportOnly: false);
  return violations;
}

String? _localTarget(String source, String value) {
  if (value.startsWith('package:mirrorline/')) {
    final path = value.substring('package:mirrorline/'.length);
    final resolved = Uri.parse('file:///lib/').resolve(path).path;
    return resolved.startsWith('/lib/') ? resolved.substring(1) : null;
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.hasScheme) return null;
  final resolved = Uri.parse('file:///$source').resolveUri(uri).path;
  return resolved.startsWith('/lib/') ? resolved.substring(1) : null;
}

/// #252 is action/status scoped. Existing read-model imports are allowed only
/// with a narrow `show`; an unrestricted import would expose facade providers
/// re-exported by those legacy read-model modules.
List<String> _actionUiViolations(String entry, Map<String, String> sources) {
  final source = sources[entry];
  if (source == null) return ['Missing $entry'];
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final violations = <String>[];
  const readModels = <String, Set<String>>{
    'lib/features/settings/ui_service/settings_controller.dart': {
      'settingsControllerProvider',
    },
  };
  const deferredViews = {
    'lib/features/calls/domain/call_event.dart',
    'lib/features/sms/domain/sms_message.dart',
    'lib/ui/core/theme.dart',
    'lib/app/localization/locale_service.dart',
    'lib/shared/presentation/message_presentation_extensions.dart',
  };
  const forbiddenSymbols = {
    'callFacadeProvider',
    'syncFacadeProvider',
    'smsFacadeProvider',
    'notificationFacadeProvider',
    'callEventMapProvider',
  };
  void checkExports(String path, Set<String> visited) {
    if (!visited.add(path) || sources[path] == null) return;
    final parsed = parseString(
      content: sources[path]!,
      throwIfDiagnostics: false,
    ).unit;
    for (final directive in parsed.directives.whereType<ExportDirective>()) {
      for (final uri in [
        directive.uri.stringValue,
        ...directive.configurations.map((c) => c.uri.stringValue),
      ]) {
        final target = uri == null ? null : _localTarget(path, uri);
        if (target == null) continue;
        if (!target.contains('/ui_service/')) {
          violations.add('$path exposes $target');
        }
        checkExports(target, visited);
      }
    }
  }

  for (final directive in unit.directives.whereType<NamespaceDirective>()) {
    final uris = [
      directive.uri.stringValue,
      ...directive.configurations.map((c) => c.uri.stringValue),
    ];
    for (final uri in uris) {
      if (uri == null) continue;
      if (uri == 'dart:io' ||
          uri == 'dart:ffi' ||
          uri == 'package:flutter/services.dart' ||
          uri.startsWith('package:permission_handler/') ||
          uri.startsWith('package:sqflite/') ||
          uri.startsWith('package:cryptography/')) {
        violations.add('$entry imports $uri');
        continue;
      }
      final target = _localTarget(entry, uri);
      if (target == null) continue;
      final allowedSymbols = readModels[target];
      if (allowedSymbols != null) {
        final shows = directive.combinators
            .whereType<ShowCombinator>()
            .toList();
        final names = shows
            .expand((show) => show.shownNames.map((name) => name.name))
            .toSet();
        if (directive is! ImportDirective ||
            shows.length != 1 ||
            names.isEmpty ||
            !allowedSymbols.containsAll(names)) {
          violations.add('$entry must restrict $target to read-model symbols');
        }
      } else if (target.contains('/ui_service/')) {
        checkExports(target, <String>{});
      } else if (target.contains('/ui/')) {
        checkExports(target, <String>{});
      } else if (target.startsWith('lib/shared/widgets/') ||
          target.startsWith('lib/l10n/') ||
          deferredViews.contains(target)) {
        // Existing same-layer presentation or specifically deferred read data.
      } else {
        violations.add('$entry imports $target');
      }
    }
  }
  unit.accept(_ForbiddenIdentifiers(forbiddenSymbols, violations, entry));
  return violations;
}

class _ForbiddenIdentifiers extends RecursiveAstVisitor<void> {
  _ForbiddenIdentifiers(this.names, this.violations, this.entry);
  final Set<String> names;
  final List<String> violations;
  final String entry;
  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (names.contains(node.name)) violations.add('$entry uses ${node.name}');
    super.visitSimpleIdentifier(node);
  }
}

List<String> _testSocketUses(String source, String path) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final violations = <String>[];
  unit.accept(
    _ForbiddenIdentifiers({'socketManagerForTesting'}, violations, path),
  );
  return violations;
}

List<String> _homeStatusBypasses(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final violations = <String>[];
  unit.accept(
    _ForbiddenIdentifiers(
      {
        'syncFacadeProvider',
        'legacyConnectedServiceProvider',
        'legacyConnectingServiceProvider',
      },
      violations,
      'Home connection status',
    ),
  );
  return violations;
}

List<String> _settingsLanViolations(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final violations = <String>[];
  final nodes = <String, AstNode>{};
  for (final declaration in unit.declarations) {
    if (declaration is TopLevelVariableDeclaration) {
      for (final variable in declaration.variables.variables) {
        if (variable.initializer != null) {
          nodes[variable.name.lexeme] = variable.initializer!;
        }
      }
    }
  }
  unit.accept(_SettingsMethods(nodes));
  const requiredProviders = {
    'selectedPackagesProvider': 'selectedPackagesServiceProvider',
    'selectedPackagesReadyProvider': 'selectedPackagesActionsServiceProvider',
    'setPackageSelected': 'selectedPackagesActionsServiceProvider',
    'resetDevice': 'legacySettingsServiceProvider',
  };
  for (final entry in requiredProviders.entries) {
    final node = nodes[entry.key];
    if (node == null) {
      violations.add('Missing ${entry.key}');
      continue;
    }
    node.accept(
      _ForbiddenIdentifiers(
        {
          'watchedAppsProvider',
          'watchedAppsFacadeProvider',
          'syncFacadeProvider',
          'peerFacadeProvider',
        },
        violations,
        entry.key,
      ),
    );
    final finder = _IdentifierFinder(entry.value);
    node.accept(finder);
    if (!finder.found) violations.add('${entry.key} must use ${entry.value}');
  }
  return violations;
}

class _SettingsMethods extends RecursiveAstVisitor<void> {
  _SettingsMethods(this.nodes);
  final Map<String, AstNode> nodes;
  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme == 'setPackageSelected' ||
        node.name.lexeme == 'resetDevice') {
      nodes[node.name.lexeme] = node.body;
    }
    super.visitMethodDeclaration(node);
  }
}

List<String> _sourceActivationViolations(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final violations = <String>[];
  const contract =
      'package:mirrorline/features/pairing/ui_service/source_role_activation_controller.dart';
  final imports = unit.directives.whereType<ImportDirective>().where(
    (d) => d.uri.stringValue == contract,
  );
  if (imports.length != 1) {
    violations.add('Missing Source activation UI-service import');
  }
  final visitor = _SourceActivationVisitor(violations);
  unit.accept(visitor);
  if (visitor.count != 1 || !visitor.usedController) {
    violations.add('Source activation must use its UI-service provider');
  }
  return violations;
}

class _SourceActivationVisitor extends RecursiveAstVisitor<void> {
  _SourceActivationVisitor(this.violations);
  final List<String> violations;
  int count = 0;
  bool usedController = false;
  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme == '_activateSource') {
      count++;
      final check = _ForbiddenIdentifiers(
        {
          'syncFacadeProvider',
          'peerFacadeProvider',
          'legacyPairingServiceProvider',
          'pairingFacadeProvider',
          'roleSelectionControllerProvider',
        },
        violations,
        '_activateSource',
      );
      node.body.accept(check);
      final finder = _IdentifierFinder(
        'sourceRoleActivationControllerProvider',
      );
      node.body.accept(finder);
      usedController = finder.found;
    }
    super.visitMethodDeclaration(node);
  }
}

class _IdentifierFinder extends RecursiveAstVisitor<void> {
  _IdentifierFinder(this.target);
  final String target;
  bool found = false;
  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == target) found = true;
    super.visitSimpleIdentifier(node);
  }
}
