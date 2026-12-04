import 'dart:async';
import 'dart:collection';
import 'dart:isolate';

import 'page_jobs.dart';

/// Runs a job somewhere (a worker isolate, or directly in tests).
typedef JobRunner = Future<Object> Function(PipelineJob job);

/// A small pool of long-lived worker isolates with a FIFO queue.
///
/// * [concurrency] workers run jobs in parallel (default 2).
/// * [submit] with `priority: true` puts a job at the front of the queue
///   (e.g. the page the user is looking at).
/// * [pause] stops starting new jobs (app in background); running ones
///   finish. [resume] continues.
/// * Under memory pressure call `concurrency = 1`.
class WorkerPool {
  WorkerPool({int concurrency = 2, JobRunner? runner})
    : _customRunner = runner {
    _concurrency = concurrency;
  }

  final JobRunner? _customRunner;
  late int _concurrency;
  final _queue = Queue<_Task>();
  final _workers = <_Worker>[];
  int _running = 0;
  bool _paused = false;
  bool _closed = false;

  int get concurrency => _concurrency;
  set concurrency(int v) {
    _concurrency = v.clamp(1, 4);
    // Free memory held by idle workers beyond the new limit.
    final idle = _workers.where((w) => !w.busy).toList();
    while (_workers.length > _concurrency && idle.isNotEmpty) {
      final w = idle.removeLast()..kill();
      _workers.remove(w);
    }
    _pump();
  }

  bool get paused => _paused;
  int get queued => _queue.length;
  int get running => _running;
  bool get idle => _queue.isEmpty && _running == 0;

  /// Queues [job]; completes with its result object.
  /// [isStale] is checked right before the job starts: return true to skip
  /// it (a newer job for the same page was submitted). [onStart] is called
  /// when it starts running. Skipped or cancelled jobs complete with null.
  Future<Object?> submit(
    PipelineJob job, {
    bool priority = false,
    bool Function()? isStale,
    void Function()? onStart,
  }) {
    if (_closed) return Future.value(null);
    final task = _Task(job, isStale, onStart);
    priority ? _queue.addFirst(task) : _queue.addLast(task);
    _pump();
    return task.completer.future;
  }

  void pause() => _paused = true;

  void resume() {
    _paused = false;
    _pump();
  }

  void _pump() {
    while (!_closed &&
        !_paused &&
        _running < _concurrency &&
        _queue.isNotEmpty) {
      final task = _queue.removeFirst();
      if (task.isStale?.call() ?? false) {
        task.completer.complete(null);
        continue;
      }
      _running++;
      task.onStart?.call();
      _run(task.job)
          .then(
            (r) => task.completer.complete(r),
            onError: (Object e) => task.completer.complete(null),
          )
          .whenComplete(() {
            _running--;
            _pump();
          });
    }
  }

  Future<Object> _run(PipelineJob job) async {
    final custom = _customRunner;
    if (custom != null) return custom(job);
    // Pick an idle worker or start a new one (up to concurrency).
    var worker = _workers.where((w) => !w.busy).firstOrNull;
    if (worker == null) {
      worker = await _Worker.spawn();
      if (_closed) {
        worker.kill();
        return const RenderResult(jobId: -1, error: 'closed');
      }
      _workers.add(worker);
    }
    return worker.run(job);
  }

  /// Stops all workers. Queued jobs complete with null.
  void close() {
    if (_closed) return;
    _closed = true;
    for (final t in _queue) {
      t.completer.complete(null);
    }
    _queue.clear();
    for (final w in _workers) {
      w.kill();
    }
    _workers.clear();
  }
}

class _Task {
  _Task(this.job, this.isStale, this.onStart);
  final PipelineJob job;
  final bool Function()? isStale;
  final void Function()? onStart;
  final completer = Completer<Object?>();
}

/// One isolate that runs [runPipelineJob] for each message.
class _Worker {
  _Worker._(this._isolate, this._port, this._send);

  final Isolate _isolate;
  final ReceivePort _port;
  final SendPort _send;
  Completer<Object>? _current;
  bool get busy => _current != null;

  static Future<_Worker> spawn() async {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(_main, port.sendPort);
    final ready = Completer<SendPort>();
    late final _Worker w;
    port.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
      } else {
        final c = w._current;
        w._current = null;
        c?.complete(msg as Object);
      }
    });
    w = _Worker._(isolate, port, await ready.future);
    return w;
  }

  Future<Object> run(PipelineJob job) {
    final c = Completer<Object>();
    _current = c;
    _send.send(job);
    return c.future;
  }

  void kill() {
    _isolate.kill(priority: Isolate.immediate);
    _port.close();
    _current?.complete(const RenderResult(jobId: -1, error: 'closed'));
    _current = null;
  }

  static void _main(SendPort main) {
    final inbox = ReceivePort();
    main.send(inbox.sendPort);
    inbox.listen((msg) => main.send(runPipelineJob(msg as PipelineJob)));
  }
}
