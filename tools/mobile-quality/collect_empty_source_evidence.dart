// Emits narrow, content-hashed proof for Dart sources with no executable
// ranges. It deliberately accepts only declaration-only interfaces, typedefs,
// plain enums, and abstract-final static constant containers; all other sources remain
// unmeasured when absent from LCOV.
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:crypto/crypto.dart';

bool _isEmptyMember(ClassMember member) {
  if (member is MethodDeclaration) return member.body is EmptyFunctionBody;
  // An apparently empty constructor can still execute an initializer list or
  // redirect. Current accepted declaration-only sources need no constructors,
  // so reject all constructors rather than over-claiming zero executable code.
  if (member is ConstructorDeclaration) return false;
  if (member is FieldDeclaration) {
    return member.isStatic &&
        member.fields.isConst &&
        member.fields.variables.every(
          (variable) => variable.initializer != null,
        );
  }
  return false;
}

String? _kindFor(CompilationUnit unit) {
  if (unit.declarations.length == 1 &&
      unit.declarations.single is EnumDeclaration) {
    final declaration = unit.declarations.single as EnumDeclaration;
    if (declaration.metadata.isEmpty &&
        declaration.augmentKeyword == null &&
        declaration.namePart.typeParameters == null &&
        declaration.withClause == null &&
        declaration.implementsClause == null &&
        declaration.body.members.isEmpty &&
        declaration.body.constants.isNotEmpty &&
        declaration.body.constants.every(
          (constant) =>
              constant.metadata.isEmpty &&
              constant.augmentKeyword == null &&
              constant.arguments == null,
        )) {
      return 'plain_enum';
    }
    return null;
  }
  if (unit.declarations.every(
    (declaration) => declaration is GenericTypeAlias,
  )) {
    return 'typedef_only';
  }
  if (unit.declarations.length != 1 ||
      unit.declarations.single is! ClassDeclaration) {
    return null;
  }
  final declaration = unit.declarations.single as ClassDeclaration;
  if (declaration.abstractKeyword == null) return null;
  final members = declaration.childEntities
      .whereType<BlockClassBody>()
      .single
      .members;
  if (members.isEmpty || !members.every(_isEmptyMember)) return null;
  final hasFields = members.any((member) => member is FieldDeclaration);
  if (!hasFields) {
    return declaration.toSource().startsWith('abstract interface class ')
        ? 'abstract_interface'
        : null;
  }
  // `abstract` alone is not enough: this category is intentionally limited
  // to abstract-final constant containers, never instantiable classes.
  if (!declaration.toSource().startsWith('abstract final class ')) return null;
  return 'abstract_final_constant_container';
}

Map<String, Object> collect(Directory sourceRoot) {
  final root = sourceRoot.absolute;
  if (!root.existsSync()) throw ArgumentError('Source root is missing');
  final entries = <Map<String, Object>>[];
  for (final entity in root.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final source = entity.readAsStringSync();
    final parsed = parseString(
      content: source,
      path: entity.path,
      throwIfDiagnostics: false,
    );
    if (parsed.errors.isNotEmpty) continue;
    final kind = _kindFor(parsed.unit);
    if (kind == null) continue;
    entries.add({
      'path': entity.absolute.path
          .substring(root.path.length + 1)
          .replaceAll('\\', '/'),
      'sha256': sha256.convert(utf8.encode(source)).toString(),
      'kind': kind,
      'executable_ranges': <Object>[],
    });
  }
  entries.sort(
    (left, right) =>
        (left['path']! as String).compareTo(right['path']! as String),
  );
  return {
    'schema': 1,
    'producer': 'analyzer_ast_zero_executable_v1',
    'sources': entries,
  };
}

void main(List<String> arguments) {
  if (arguments.length != 2) {
    throw ArgumentError(
      'usage: collect_empty_source_evidence.dart <lib-root> <output>',
    );
  }
  final document = collect(Directory(arguments[0]));
  File(arguments[1])
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(document)}\n',
    );
}
