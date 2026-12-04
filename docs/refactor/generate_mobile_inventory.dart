// From apps/mobile after flutter pub get:
// dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_mobile_inventory.dart
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

void main(List<String> args) {
  if (args.contains('--self-test')) {
    selfTest();
    return;
  }
  final root = Directory('lib').absolute;
  if (!root.existsSync()) throw StateError('Run from apps/mobile');
  final files =
      root
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final paths = {
    for (final f in files) 'lib/${f.path.substring(root.path.length + 1)}': f,
  };
  final direct = <String, List<(String, String)>>{};
  final edges = <String, Set<String>>{};
  final missing = <String>[];
  for (final entry in paths.entries) {
    final directives = directivesOf(entry.key, entry.value.readAsStringSync());
    final targets = <String>{};
    for (final (_, value) in directives) {
      if (value.startsWith('lib/')) {
        targets.add(value);
        if (!paths.containsKey(value)) missing.add('${entry.key} -> $value');
      }
    }
    direct[entry.key] = directives;
    edges[entry.key] = targets;
  }
  if (missing.isNotEmpty) throw StateError('Missing local targets: $missing');

  final out = StringBuffer('''# Mobile Dart dependency inventory (#253)

Generated from every Dart file under `apps/mobile/lib` using the Dart Analyzer
AST. Each row lists direct import/export/part URI alternatives and show/hide combinators, with relative
and `package:mirrorline/` URIs resolved to `lib/` paths. The transitive count
is the union of all reachable project-local alternatives, including export
chains and parts; cycles exclude the starting file. Conditional alternatives
are shown together, not as a claim they coexist on a particular platform.

Reproduce from `apps/mobile` after `flutter pub get`:

```sh
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_mobile_inventory.dart
```

A dash means no URI directives. External `dart:` and package URIs are listed
but not traversed. Generated files already present in `lib` are included;
native code, dynamic callbacks, external package internals and runtime provider
overrides are outside this static source graph. Re-run after source changes.

''');
  out.writeln(
    'Files: ${paths.length}; local direct edges: ${edges.values.fold<int>(0, (n, e) => n + e.length)}.',
  );
  out.writeln();
  for (final path in paths.keys) {
    out.writeln(
      '## `$path`\n\nReachable local files: ${closure(path, edges).length}.\n',
    );
    final ds = direct[path]!;
    if (ds.isEmpty) {
      out.writeln('—');
    } else {
      for (final (kind, target) in ds) {
        out.writeln('- $kind: `$target`');
      }
    }
    out.writeln();
  }
  File('../../docs/refactor/mobile-dependency-inventory.md')
      .writeAsStringSync('${out.toString().trimRight()}\n');
  final reach = StringBuffer(
    '# Mobile Dart transitive dependency closure (#253)\n\n'
    'Generated alongside the direct dependency inventory. Each source lists '
    'the sorted union of all reachable local files, including conditional '
    'alternatives, imports, exports and parts; the source itself is excluded.\n\n',
  );
  for (final path in paths.keys) {
    final targets = closure(path, edges).toList()..sort();
    reach.writeln('## `$path`\n');
    if (targets.isEmpty) {
      reach.writeln('—');
    } else {
      for (final target in targets) {
        reach.writeln('- `$target`');
      }
    }
    reach.writeln();
  }
  File('../../docs/refactor/mobile-dependency-closure.md')
      .writeAsStringSync('${reach.toString().trimRight()}\n');
}

String? localTarget(String source, String value) {
  if (value.startsWith('package:mirrorline/'))
    return 'lib/${value.substring('package:mirrorline/'.length)}';
  final uri = Uri.parse(value);
  if (uri.hasScheme) return null;
  final result = Uri.parse('file:///$source').resolveUri(uri).path;
  if (!result.startsWith('/lib/'))
    throw StateError('$source escapes lib: $value');
  return result.substring(1);
}

List<(String, String)> directivesOf(String path, String source) {
  final parsed = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  final errors = parsed.errors
      .where((e) => e.errorCode.errorSeverity.name == 'ERROR')
      .toList();
  if (errors.isNotEmpty) throw StateError('$path: $errors');
  final directives = <(String, String)>[];
  for (final directive
      in parsed.unit.directives.whereType<UriBasedDirective>()) {
    if (directive is! ImportDirective &&
        directive is! ExportDirective &&
        directive is! PartDirective)
      continue;
    final kind = directive is ImportDirective
        ? 'import'
        : directive is ExportDirective
        ? 'export'
        : 'part';
    final modifiers = directive is NamespaceDirective
        ? directive.combinators.map((c) => c.toSource()).join(' ')
        : '';
    final suffix = modifiers.isEmpty ? '' : ' ($modifiers)';
    final all = <(String, String?)>[
      ('$kind$suffix', directive.uri.stringValue),
    ];
    if (directive is NamespaceDirective) {
      for (final c in directive.configurations) {
        all.add((
          '$kind if (${c.name.toSource()}${c.value == null ? '' : ' == ${c.value!.toSource()}'})$suffix',
          c.uri.stringValue,
        ));
      }
    }
    for (final (label, value) in all) {
      if (value == null) throw StateError('Nonliteral URI in $path');
      directives.add((label, localTarget(path, value) ?? value));
    }
  }
  return directives;
}

void selfTest() {
  final result = directivesOf('lib/a/root.dart', """
import '../base.dart' if (dart.library.io) 'io.dart';
import 'dart:async';
export 'package:mirrorline/b.dart' show B hide C;
part 'piece.dart';
""");
  final expected = <(String, String)>[
    ('import', 'lib/base.dart'),
    ('import if (dart.library.io)', 'lib/a/io.dart'),
    ('import', 'dart:async'),
    ('export (show B hide C)', 'lib/b.dart'),
    ('part', 'lib/a/piece.dart'),
  ];
  if (result.toString() != expected.toString())
    throw StateError('Unexpected fixture: $result');
  var escaped = false;
  try {
    localTarget('lib/a.dart', '../outside.dart');
  } on StateError {
    escaped = true;
  }
  if (!escaped) throw StateError('Escaping lib was not rejected');
  final reached = closure('a', {
    'a': {'b'},
    'b': {'c'},
    'c': {'a'},
  });
  if (reached.length != 2 || !reached.containsAll({'b', 'c'})) {
    throw StateError('Transitive or cyclic closure failed: $reached');
  }
  print('Inventory parser and closure fixtures passed');
}

Set<String> closure(String source, Map<String, Set<String>> edges) {
  final seen = <String>{};
  final stack = [...?edges[source]];
  while (stack.isNotEmpty) {
    final next = stack.removeLast();
    if (next == source || !seen.add(next)) continue;
    stack.addAll(edges[next] ?? const <String>{});
  }
  return seen;
}
