// From apps/mobile after flutter pub get:
// dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_composition_inventory.dart
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

const _broadPattern =
    r'Provider|\bRef\b|WidgetRef|ProviderContainer|overrideWith|\.read\s*\(|\.watch\s*\(|\.listen\s*\(|\.listenManual\s*\(';
final _providerPattern = RegExp(
  r'\b(?:Provider|FutureProvider|StreamProvider|StateProvider|StateNotifierProvider|ChangeNotifierProvider|NotifierProvider|AsyncNotifierProvider)\b',
);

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
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final paths = {
    for (final f in files) 'lib/${f.path.substring(root.path.length + 1)}': f,
  };
  final importInventory = File(
    '../../docs/refactor/mobile-dependency-inventory.md',
  ).readAsStringSync();
  final importPaths = RegExp(
    r'^## `(lib/[^`]+)`$',
    multiLine: true,
  ).allMatches(importInventory).map((m) => m.group(1)!).toSet();
  if (importPaths.length != paths.length ||
      !importPaths.containsAll(paths.keys)) {
    throw StateError('Composition and import inventory source sets differ');
  }
  final scan = <String, _Scan>{};
  for (final entry in paths.entries) {
    scan[entry.key] = scanSource(entry.key, entry.value.readAsStringSync());
  }
  // Independent ripgrep candidate pass, reconciled by file and line. Every
  // candidate is listed either as AST-accounted or as an explicit review row.
  final rg = Process.runSync('rg', [
    '--json',
    '-n',
    _broadPattern,
    'lib',
    '-g',
    '*.dart',
  ]);
  if (rg.exitCode != 0 && rg.exitCode != 1)
    throw StateError('rg failed: ${rg.stderr}');
  final rgLines = <String, Set<int>>{};
  for (final line in (rg.stdout as String).split('\n')) {
    if (line.isEmpty) continue;
    final event = jsonDecode(line) as Map<String, dynamic>;
    if (event['type'] != 'match') continue;
    final data = event['data'] as Map<String, dynamic>;
    final path = (data['path'] as Map<String, dynamic>)['text'] as String;
    final lineNumber = data['line_number'] as int;
    if (!paths.containsKey(path)) throw StateError('Unknown rg path: $path');
    rgLines.putIfAbsent(path, () => {}).add(lineNumber);
  }
  final out = StringBuffer('''# Mobile composition-site inventory (#253)

Generated source snapshot of every `apps/mobile/lib` Dart file, including files
with no sites. Run the generator from `apps/mobile` after regenerating the
Dart dependency inventory and running `flutter pub get`. It inventories
Riverpod-shaped provider declarations, ProviderScope constructions, override
calls, all syntactic read/watch/listen/listenManual calls and constructor or
tear-off candidates inside recognized provider/override composition. Rows
include source line, lexical owner, layer, kind and expression. Receiver and
constructor binding are not resolved; ambiguous candidates are retained.

`rg` separately searches broad Provider/Ref/override/read/watch/listen text.
Every matching source line is represented as AST-accounted or as a review row;
review rows include comments, strings, imports, type references and constructs
outside the recognized AST patterns. They must not be treated as verified
composition edges. The source graph excludes runtime overrides outside the
source tree, external package internals, generated platform callbacks and native
behavior. This inventory does not certify C7 purity or C8 enforcement.

Reproduce:

```sh
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_mobile_inventory.dart
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_composition_inventory.dart --self-test
dart --packages=.dart_tool/package_config.json run ../../docs/refactor/generate_composition_inventory.dart
```

''');
  var siteCount = 0;
  var reviewCount = 0;
  for (final path in paths.keys) {
    final result = scan[path]!;
    final broad = rgLines[path] ?? <int>{};
    final matched = result.coveredLines;
    final review = broad.difference(matched).toList()..sort();
    siteCount += result.rows.length;
    reviewCount += review.length;
    out.writeln('## `$path`\n');
    out.writeln(
      'Layer: `${layer(path)}`; AST sites: ${result.rows.length}; broad candidate lines for review: ${review.length}.\n',
    );
    for (final row in result.rows) {
      out.writeln(
        '- L${row.line} | `${row.owner}` | ${row.kind} | `${row.text.replaceAll('`', r'\`')}`',
      );
    }
    final lines = result.source.split('\n');
    for (final line in review) {
      out.writeln(
        '- L$line | `${result.owners[line] ?? '<top-level>'}` | review: `${lines[line - 1].trim().replaceAll('`', r'\`')}`',
      );
    }
    if (result.rows.isEmpty && review.isEmpty) out.writeln('—');
    out.writeln();
  }
  out.writeln(
    'Files: ${paths.length}; AST sites: $siteCount; broad unmatched review lines: $reviewCount.',
  );
  File('../../docs/refactor/mobile-composition-inventory.md')
      .writeAsStringSync('${out.toString().trimRight()}\n');
}

String layer(String path) {
  if (path == 'lib/main.dart') return 'process root';
  if (path.startsWith('lib/app/')) return 'app shell';
  final m = RegExp(r'^lib/features/[^/]+/([^/]+)/').firstMatch(path);
  if (m != null) return m[1]!;
  return path.split('/').skip(1).first;
}

class _Row {
  _Row(this.line, this.owner, this.kind, this.text);
  final int line;
  final String owner, kind, text;
}

class _Scan {
  _Scan(this.source, this.rows, this.coveredLines, this.owners);
  final String source;
  final List<_Row> rows;
  final Set<int> coveredLines;
  final Map<int, String> owners;
}

_Scan scanSource(String path, String source) {
  final result = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  final errors = result.errors.where(
    (e) => e.errorCode.errorSeverity.name == 'ERROR',
  );
  if (errors.isNotEmpty) throw StateError('$path: $errors');
  final visitor = _Visitor(result.lineInfo);
  result.unit.accept(visitor);
  return _Scan(source, visitor.rows, visitor.coveredLines, visitor.owners);
}

class _Visitor extends RecursiveAstVisitor<void> {
  _Visitor(this.lines);
  final dynamic lines;
  final rows = <_Row>[];
  final coveredLines = <int>{};
  final owners = <int, String>{};

  void markOwner(AstNode node, String name) {
    final start = lines.getLocation(node.offset).lineNumber as int;
    final end = lines.getLocation(node.end - 1).lineNumber as int;
    final scope = owner(node);
    for (var i = start; i <= end; i++) {
      owners[i] = scope == '<top-level>' ? name : '$scope.$name';
    }
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    markOwner(node, node.namePart.toSource());
    super.visitClassDeclaration(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    markOwner(node, node.name.lexeme);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    markOwner(node, node.name.lexeme);
    super.visitMethodDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    markOwner(node, node.name?.lexeme ?? '<constructor>');
    super.visitConstructorDeclaration(node);
  }

  String owner(AstNode node) {
    final names = <String>[];
    for (var p = node.parent; p != null; p = p.parent) {
      if (p is VariableDeclaration) names.add(p.name.lexeme);
      if (p is MethodDeclaration) names.add(p.name.lexeme);
      if (p is FunctionDeclaration) names.add(p.name.lexeme);
      if (p is ConstructorDeclaration)
        names.add(p.typeName?.toSource() ?? '<constructor>');
      if (p is ClassDeclaration) names.add(p.namePart.toSource());
    }
    return names.isEmpty ? '<top-level>' : names.reversed.join('.');
  }

  void add(AstNode node, String kind, {bool coverSpan = true}) {
    final start = lines.getLocation(node.offset).lineNumber as int;
    final end = lines.getLocation(node.end - 1).lineNumber as int;
    if (coverSpan)
      coveredLines.addAll(List.generate(end - start + 1, (n) => n + start));
    rows.add(
      _Row(
        start,
        owner(node),
        kind,
        node.toSource().replaceAll(RegExp(r'\s+'), ' '),
      ),
    );
  }

  bool compositionContext(AstNode node) {
    for (var p = node.parent; p != null; p = p.parent) {
      if (p is VariableDeclaration && isProvider(p)) return true;
      if (p is MethodInvocation && p.methodName.name.startsWith('overrideWith'))
        return true;
    }
    return false;
  }

  bool isProvider(VariableDeclaration node) {
    final list = node.parent;
    if (list is! VariableDeclarationList) return false;
    final declaration = list.parent;
    if (declaration is! TopLevelVariableDeclaration &&
        (declaration is! FieldDeclaration || !declaration.isStatic))
      return false;
    return node.name.lexeme.endsWith('Provider') ||
        _providerPattern.hasMatch(
          '${list.type?.toSource() ?? ''} ${node.initializer?.toSource() ?? ''}',
        );
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (isProvider(node)) add(node, 'provider declaration');
    super.visitVariableDeclaration(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    if (name.startsWith('overrideWith')) {
      add(node, 'provider override');
    } else if (name == 'ProviderScope') {
      add(node, 'ProviderScope');
    } else if (compositionContext(node) && RegExp(r'^[A-Z]').hasMatch(name)) {
      add(node, 'composition constructor candidate');
    } else if (const {
      'read',
      'watch',
      'listen',
      'listenManual',
      'invalidate',
      'refresh',
    }.contains(name)) {
      add(node, 'provider access or invalidation candidate');
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final name = node.constructorName.toSource();
    if (name == 'ProviderScope') {
      add(node, 'ProviderScope');
    } else if (compositionContext(node)) {
      add(node, 'composition constructor candidate');
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'new' && compositionContext(node)) {
      add(node, 'composition constructor tear-off candidate');
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitConstructorReference(ConstructorReference node) {
    if (compositionContext(node))
      add(node, 'composition constructor tear-off candidate');
    super.visitConstructorReference(node);
  }
}

void selfTest() {
  final scan = scanSource('lib/test.dart', '''
final pProvider = FutureProvider.autoDispose.family<int, String>((ref, key) {
  final x = ref.watch(otherProvider);
  return Builder(x);
});
final qProvider = Provider<Thing>(Thing.new);
void main() { ProviderScope(overrides: [pProvider.overrideWith((ref) => 1)]); }
// ref.read(ignoredProvider)
''');
  for (final kind in [
    'provider declaration',
    'provider access or invalidation candidate',
    'composition constructor candidate',
    'composition constructor tear-off candidate',
    'ProviderScope',
    'provider override',
  ]) {
    if (!scan.rows.any((row) => row.kind == kind))
      throw StateError(
        'Missing fixture $kind: ${scan.rows.map((r) => r.kind)}',
      );
  }
  if (scan.rows.any((row) => row.line == 7))
    throw StateError('Comment parsed as code');
  print('Composition scanner fixtures passed');
}
