import 'package:flutter_test/flutter_test.dart';
import 'package:gitdash/state/issues.dart';
import 'package:gitdash/ui/issue_modal.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14, 12);

  test('ago', () {
    expect(ago('2026-12-14T11:59:30Z', now: now), 'just now');
    expect(ago('2026-12-14T11:59:00Z', now: now), '1 minute ago');
    expect(ago('2026-12-14T09:00:00Z', now: now), '3 hours ago');
    expect(ago('2026-12-13T10:00:00Z', now: now), 'yesterday');
    expect(ago('2026-12-10T12:00:00Z', now: now), '4 days ago');
    expect(ago('2026-10-01T12:00:00Z', now: now), 'on Oct 1');
    expect(ago('not a date', now: now), '');
  });

  test('date', () {
    expect(date('2026-12-03T10:20:30Z', now: now), 'Dec 3');
    expect(date('2025-01-09T10:20:30Z', now: now), 'Jan 9, 2025');
  });

  test('StatusKind.of', () {
    expect(StatusKind.of('Todo'), StatusKind.todo);
    expect(StatusKind.of('In Progress'), StatusKind.inProgress);
    expect(StatusKind.of('✅ Done'), StatusKind.done);
  });
}
