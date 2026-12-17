import 'package:arkanode_app_control/control_core.dart';
import 'package:flutter/foundation.dart' show mapEquals;

import 'api.dart';

DateTime? localDate(String text) {
  final parsed = DateTime.tryParse(text.trim());
  if (parsed == null ||
      parsed.isUtc ||
      parsed.toString().substring(0, 16) != text.trim()) {
    return null;
  }
  return parsed;
}

int? buildNumber(String text) {
  final raw = text.trim();
  if (!RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(raw)) return null;
  final number = int.tryParse(raw);
  return number != null && number <= 2147483647 ? number : null;
}

/// The checkbox reflects the threshold. Only explicit checkbox actions
/// change the minimum, so a later optional release keeps the previous floor.
bool requiresLatest(String latest, String minimum) =>
    buildNumber(latest) != null && buildNumber(latest) == buildNumber(minimum);

/// Keep language and field together for both the review diff and readback.
Map<String, String> translatedFields(Json? value) => {
  for (final entry in (value?['translations'] as Json? ?? {}).entries)
    for (final field in (entry.value as Json).entries)
      '${entry.key}.${field.key}': field.value as String,
};

bool sameTranslations(Json? left, Json? right) =>
    mapEquals(translatedFields(left), translatedFields(right));

class Change {
  const Change(this.item, this.value, {this.restore});
  final Item item;
  final Json? value;
  final int? restore;

  bool translationOnly(Json? previous) =>
      previous != null &&
      value != null &&
      restore == null &&
      item.feature == ControlFeature.message &&
      [
        'title',
        'body',
        'presentation',
      ].every((key) => previous[key] == value![key]) &&
      (previous['default_locale'] != value!['default_locale'] ||
          !sameTranslations(previous, value));

  bool get requiresAvailability =>
      item.feature == ControlFeature.update && value?['min_build'] != null;
  bool get interrupts =>
      requiresAvailability ||
      item.feature == ControlFeature.maintenance && value != null;
  bool valid(DateTime now) {
    try {
      if (value == null) return true;
      final data = content(item, value!);
      return data is! Maintenance || data.endsAt.isAfter(now);
    } on FormatException {
      return false;
    }
  }

  static ControlContent content(Item key, Json data) => ControlContent.parse(
    key.feature,
    key.feature == ControlFeature.message && !data.containsKey('publication_id')
        ? {...data, 'publication_id': 'preview'}
        : data,
    build: key.feature == ControlFeature.notes ? key.build : null,
  );

  AppDecision preview(
    Snapshot snapshot, {
    required int build,
    required bool upgrade,
    required DateTime time,
    required bool proposed,
  }) {
    final all = {for (final e in snapshot.entries) e.key: e.value.value};
    if (proposed) all[item] = value;
    final items = <ControlFeature, ControlContent>{};
    for (final e in all.entries) {
      if (e.value == null ||
          (e.key.feature == ControlFeature.notes && e.key.build != build)) {
        continue;
      }
      items[e.key.feature] = content(e.key, e.value!);
    }
    return evaluateAppControl(
      installedBuild: build,
      now: time,
      items: items,
      display: DisplayState(
        highestBuild: build,
        pendingBuild: upgrade ? build : null,
      ),
    );
  }
}
