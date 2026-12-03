/// Explicit caller-supplied local capture limits; no production value is set.
final class SourceSmsCapturePolicy {
  SourceSmsCapturePolicy({required this.perSource, required this.perDevice}) {
    if (perSource < 1 || perDevice < perSource || perDevice > 2147483647) {
      throw ArgumentError('Invalid capture capacity');
    }
  }
  final int perSource;
  final int perDevice;
}

enum SourceSmsCaptureResult { created, idempotent, capacityReached }
