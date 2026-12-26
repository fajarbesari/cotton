import 'dart:typed_data';

/// In-memory holding area for image bytes picked by the user on platforms
/// that do not expose a real file path (web, and any provider that returns a
/// path-less [XFile]).
///
/// The picker stores the bytes here and returns a synthetic id
/// (`cotton-pick:...`) as the "source path". [AvatarStore] later resolves that
/// id back to the bytes via [take], which also removes the entry so temporary
/// memory is cleaned up after a single use.
class AvatarPickRegistry {
  AvatarPickRegistry._();

  static final Map<String, Uint8List> _entries = <String, Uint8List>{};
  static int _sequence = 0;

  /// Stores [bytes] and returns the synthetic source id to hand back to the
  /// caller instead of a file path.
  static String put(Uint8List bytes) {
    final id = 'cotton-pick:${++_sequence}:${DateTime.now().microsecondsSinceEpoch}';
    _entries[id] = bytes;
    return id;
  }

  /// Removes and returns the bytes previously stored with [id], or `null` when
  /// [id] is not a registry id (e.g. a real file path).
  static Uint8List? take(String id) => _entries.remove(id);

  /// Discards every pending entry (used by tests).
  static void clear() => _entries.clear();
}
