import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final socket = await WebSocket.connect(
    '${arguments[0].replaceFirst('http://', 'ws://')}ws',
  );
  final responses = <String, Completer<Map<String, dynamic>>>{};
  var nextId = 0;
  socket.listen((message) {
    final response = jsonDecode(message as String) as Map<String, dynamic>;
    final id = response['id']?.toString();
    if (id != null) responses.remove(id)?.complete(response);
  });
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? params,
  ]) {
    final id = '${++nextId}';
    final completion = Completer<Map<String, dynamic>>();
    responses[id] = completion;
    socket.add(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        if (params != null) 'params': params,
      }),
    );
    return completion.future.timeout(const Duration(seconds: 60));
  }

  final vm = await call('getVM');
  final isolateId =
      ((vm['result'] as Map<String, dynamic>)['isolates'] as List).single['id']
          as String;
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (true) {
    final isolate = await call('getIsolate', {'isolateId': isolateId});
    final pauseEvent =
        (isolate['result'] as Map<String, dynamic>)['pauseEvent']
            as Map<String, dynamic>?;
    if (pauseEvent?['kind'] == 'PauseExit') break;
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Collector did not reach PauseExit');
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  final report = await call('getSourceReport', {
    'isolateId': isolateId,
    'reports': ['Coverage'],
    'forceCompile': true,
  });
  if (report.containsKey('error')) throw StateError('${report['error']}');
  await File(arguments[1]).writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(report['result'])}\n',
  );
  final resumed = await call('resume', {'isolateId': isolateId});
  if (resumed.containsKey('error')) throw StateError('${resumed['error']}');
  await socket.close();
}
