import 'dart:async';
import 'dart:isolate';

class IsolateRunner {
  IsolateRunner._();

  static Future<R> run<R>(FutureOr<R> Function() task) {
    return Isolate.run(task);
  }

  static Future<R> runWithProgress<A, R>({
    required A args,
    required Future<R> Function(
      A args,
      void Function(int done, int total) onProgress,
    ) task,
    required void Function(int done, int total) onProgress,
  }) async {
    final receivePort = ReceivePort();
    final sendPort = receivePort.sendPort;

    await Isolate.spawn(
      ((SendPort port, A payload, Future<R> Function(A, void Function(int, int)) fn) input) async {
        try {
          final res = await input.$3(
            input.$2,
            (done, total) => input.$1.send((done, total, null, null)),
          );
          input.$1.send((1, 1, res, null));
        } catch (e, st) {
          input.$1.send((0, 1, null, '$e\n$st'));
        }
      },
      (sendPort, args, task),
    );

    await for (final msg in receivePort) {
      final (int done, int total, R? result, String? error) =
          msg as (int, int, R?, String?);
      if (error != null) {
        receivePort.close();
        throw StateError(error);
      }
      if (result != null) {
        receivePort.close();
        return result;
      }
      onProgress(done, total);
    }
    throw StateError('Isolate finished without result');
  }
}
