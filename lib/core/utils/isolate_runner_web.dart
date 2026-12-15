import 'dart:async';

class IsolateRunner {
  IsolateRunner._();

  static Future<R> run<R>(FutureOr<R> Function() task) async {
    return await task();
  }

  static Future<R> runWithProgress<A, R>({
    required A args,
    required Future<R> Function(
      A args,
      void Function(int done, int total) onProgress,
    ) task,
    required void Function(int done, int total) onProgress,
  }) {
    return task(args, onProgress);
  }
}
