import 'package:arkanode_app_control/control_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const update = ControlFeature.update;
  const maintenance = ControlFeature.maintenance;
  const notes = ControlFeature.notes;
  const message = ControlFeature.message;
  final now = DateTime.utc(2026, 1, 1);
  Map<String, dynamic> policy(int? minimum) => {
    'latest_version': '1.5.0',
    'latest_build': 150,
    'min_build': minimum,
  };
  final items = <ControlFeature, ControlContent>{};
  AppDecision decide(
    int build, {
    DisplayState display = const DisplayState(),
    int? deferred,
    DateTime? time,
    Set<ControlFeature>? enabled,
  }) => evaluateAppControl(
    installedBuild: build,
    now: time ?? now,
    items: items,
    display: display,
    deferredBuild: deferred,
    enabled: enabled,
  );
  setUp(items.clear);

  for (final (min, build, expected) in [
    (140, 139, DecisionKind.requiredUpdate),
    (140, 140, DecisionKind.recommendedUpdate),
    (140, 149, DecisionKind.recommendedUpdate),
    (140, 150, DecisionKind.allow),
    (140, 151, DecisionKind.allow),
    (150, 149, DecisionKind.requiredUpdate),
    (null, 139, DecisionKind.recommendedUpdate),
  ]) {
    test('minimum $min, installed $build', () {
      items[update] = ControlContent.parse(update, policy(min));
      expect(decide(build).kind, expected);
    });
  }
  test('absence is valid but a malformed response never means withdrawal', () {
    expect(decide(1).blocksAccess, isFalse);
    final padded = ControlContent.parse(update, {
      ...policy(150),
      'latest_version': '1.5'.padRight(81),
    }) as UpdatePolicy;
    expect(padded.latestVersion, '1.5');
    for (final value in [
      policy(151),
      policy(0),
      policy(-1),
      {...policy(null), 'latest_build': 1.5},
      {...policy(null), 'latest_version': ' '},
      {...policy(null), 'message': false},
      <String, dynamic>{},
    ]) {
      expect(() => ControlContent.parse(update, value), throwsFormatException);
    }
    expect(
      () => ControlContent.parse(maintenance, {
        'message': 'test',
        'ends_at': '2027-01-01',
      }),
      throwsFormatException,
    );
    expect(
      () => ControlContent.parse(message, {
        'title': 'test',
        'body': 'body',
        'presentation': 'banner',
      }),
      throwsFormatException,
    );
    expect(
      () => ControlContent.parse(notes, {
        'build': 145,
        'title': 'T',
        'body': 'B',
      }, build: 144),
      throwsFormatException,
    );
    expect(() => decide(0), throwsFormatException);
    expect(
      () => ControlContent.parse(notes, {
        'build': 145.0,
        'title': 'T',
        'body': 'B',
      }, build: 145),
      throwsFormatException,
    );
  });
  test('invalid calendar dates and offsets cannot extend maintenance', () {
    for (final deadline in [
      '2027-02-29T10:00:00Z',
      '2026-03-01T25:00:00Z',
      '2026-03-01T18:64:00Z',
      '2026-03-01T18:00:00+35:00',
    ]) {
      expect(
        () => ControlContent.parse(maintenance, {
          'message': 'Pause',
          'ends_at': deadline,
        }),
        throwsFormatException,
        reason: deadline,
      );
    }
  });
  test('deadlines, blockers, pending notes, deferrals and dismissal', () {
    final state = const DisplayState().observe(100).observe(145);
    items[update] = ControlContent.parse(update, policy(150));
    items[notes] = ControlContent.parse(notes, {
      'build': 145,
      'title': 'Notes',
      'body': 'Hello',
    });
    items[maintenance] = ControlContent.parse(maintenance, {
      'message': 'Window',
      'ends_at': '2026-01-01T02:00:00+01:00',
    });
    items[message] = ControlContent.parse(message, {
      'title': 'News',
      'body': 'Hello',
      'publication_id': 'first',
      'presentation': 'banner',
    });
    expect(decide(145, display: state).kind, DecisionKind.maintenance);
    expect(
      decide(
        145,
        display: state,
        time: now.add(const Duration(hours: 1)),
        deferred: 150,
      ).kind,
      DecisionKind.requiredUpdate,
    );
    expect(
      decide(145, display: state, enabled: {notes}).kind,
      DecisionKind.whatsNew,
    );
    items.remove(maintenance);
    items[update] = ControlContent.parse(update, policy(140));
    expect(decide(145, display: state).kind, DecisionKind.whatsNew);
    final seen = state.resolveNotes();
    expect(
      decide(145, display: seen, deferred: 149).kind,
      DecisionKind.recommendedUpdate,
    );
    expect(
      decide(145, display: seen, deferred: 150).kind,
      DecisionKind.message,
    );
    expect(
      decide(145, display: seen.dismiss('first'), deferred: 150).kind,
      DecisionKind.allow,
    );
    expect(decide(145, enabled: {}).kind, DecisionKind.allow);
  });
  test('skip, downgrade and re-upgrade never requeue old notes', () {
    final first = const DisplayState().observe(140);
    expect(first.pendingBuild, isNull);
    final skipped = first.observe(145).observe(150);
    expect(skipped.pendingBuild, 150);
    expect(skipped.observe(150).pendingBuild, 150);
    expect(skipped.observe(149).observe(150).pendingBuild, isNull);
    expect(skipped.resolveNotes().observe(150).pendingBuild, isNull);
    expect(skipped.resolveNotes().observe(151).pendingBuild, 151);
  });
}
