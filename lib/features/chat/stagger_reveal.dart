import 'dart:async';

/// Human texting rhythm — extra bubbles land a beat after the
/// first, like someone actually typing the next text.
///
/// Pure UI bookkeeping: the messages themselves already live in the
/// driver's session (and on disk); this only tracks which message
/// ids are still hidden and reveals them one per [partDelay].
/// The parent screen owns the setState/scroll callbacks.
class StaggerReveal {
  /// Ids of Sky messages not yet shown, in append order.
  final List<int> hiddenIds = [];

  Timer? _timer;

  /// The beat between two revealed bubbles.
  static const Duration partDelay = Duration(milliseconds: 600);

  /// Queues ids for the staggered reveal.
  void queue(Iterable<int> ids) => hiddenIds.addAll(ids);

  /// Reveals queued bubbles one per beat until none are hidden.
  /// [onTick] runs the parent's reveal + scroll for one bubble.
  void start(void Function() onTick) {
    if (hiddenIds.isEmpty) return;
    _timer?.cancel();
    _timer = Timer.periodic(partDelay, (_) {
      if (hiddenIds.isEmpty) {
        _timer?.cancel();
        return;
      }
      onTick();
    });
  }

  /// Cancels the timer and clears the queue (/new, /cls, dispose).
  void reset() {
    _timer?.cancel();
    hiddenIds.clear();
  }
}
