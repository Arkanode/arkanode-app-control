/// Shared decision logic for the mobile SDK and the console preview.
/// No Flutter binding, network, clock or persistent storage is used here.
library;

enum AppPlatform { ios, android }

enum ControlFeature { update, maintenance, message, notes }

enum MessageStyle { banner, dialog }

enum DecisionKind {
  allow,
  maintenance,
  requiredUpdate,
  whatsNew,
  recommendedUpdate,
  message,
}

/// Matches a positive PostgreSQL integer. A version label is never compared.
int checkedBuild(Object? value) {
  if (value is! int || value < 1 || value > 2147483647) {
    throw const FormatException('Expected a positive 32-bit build number.');
  }
  return value;
}

String _text(Map<String, dynamic> value, String field, int limit) {
  final raw = value[field];
  final text = raw is String ? raw.trim() : '';
  if (text.isEmpty || text.runes.length > limit) {
    throw FormatException('Invalid $field.');
  }
  return text;
}

/// Normalizes language, optional script and optional region, e.g. zh-Hant-TW.
/// Returns null for a missing or unsupported tag.
String? canonicalContentLocale(String? input) {
  final match = RegExp(
    r'^([a-zA-Z]{2,3})(?:[-_]([a-zA-Z]{4}))?(?:[-_]([a-zA-Z]{2}|[0-9]{3}))?$',
  ).firstMatch(input?.trim() ?? '');
  if (match == null) return null;
  final script = match[2];
  return [
    match[1]!.toLowerCase(),
    if (script != null)
      script[0].toUpperCase() + script.substring(1).toLowerCase(),
    ?match[3]?.toUpperCase(),
  ].join('-');
}

/// One published item. An empty successful lookup is represented by null.
sealed class ControlContent {
  const ControlContent._(this.locale, this._variants);

  /// The language of this copy. Older publications may have no language tag.
  final String? locale;
  final Map<String, ControlContent> _variants;

  ControlContent _resolve(String? requested) {
    final tag = canonicalContentLocale(requested);
    if (tag == null || _variants.isEmpty) return this;
    final parts = tag.split('-');
    for (final candidate in [
      tag,
      if (parts.length == 3) '${parts.first}-${parts[1]}',
      if (parts.length == 3) '${parts.first}-${parts.last}',
      parts.first,
    ]) {
      if (candidate == locale) return this;
      final variant = _variants[candidate];
      if (variant != null) return variant;
    }
    return this;
  }

  static ControlContent parse(
    ControlFeature feature,
    Map<String, dynamic> value, {
    int? build,
  }) {
    final original = value['default_locale'];
    if (original != null &&
        (original is! String || canonicalContentLocale(original) != original)) {
      throw const FormatException('Invalid default locale.');
    }
    final raw = value.containsKey('translations')
        ? value['translations']
        : const <String, dynamic>{};
    if (raw is! Map<String, dynamic> || raw.isNotEmpty && original == null) {
      throw const FormatException(
        'Expected translations and an original language.',
      );
    }
    final variants = <String, ControlContent>{};
    final titled =
        feature == ControlFeature.message || feature == ControlFeature.notes;
    for (final entry in raw.entries) {
      final tag = entry.key;
      final fields = entry.value;
      if (canonicalContentLocale(tag) != tag ||
          tag == original ||
          fields is! Map<String, dynamic> ||
          fields.length != (titled ? 2 : 1)) {
        throw const FormatException('Invalid translation.');
      }
      // Only text may vary. Never overlay untrusted keys on the policy.
      final translated = <String, dynamic>{
        ...value,
        if (titled) ...{
          'title': _text(fields, 'title', 160),
          'body': _text(
            fields,
            'body',
            feature == ControlFeature.notes ? 12000 : 4000,
          ),
        } else
          'message': _text(fields, 'message', 4000),
      };
      variants[tag] = _parse(feature, translated, build, tag, const {});
    }
    if (variants.isNotEmpty && feature == ControlFeature.update) {
      _text(value, 'message', 4000);
    }
    return _parse(feature, value, build, original, variants);
  }

  static ControlContent _parse(
    ControlFeature feature,
    Map<String, dynamic> value,
    int? build,
    String? locale,
    Map<String, ControlContent> variants,
  ) {
    switch (feature) {
      case ControlFeature.update:
        final latest = checkedBuild(value['latest_build']);
        final min = value['min_build'] == null
            ? null
            : checkedBuild(value['min_build']);
        if (min != null && min > latest) {
          throw const FormatException('The minimum exceeds the latest build.');
        }
        final message = value['message'];
        if (message != null &&
            (message is! String || message.runes.length > 4000)) {
          throw const FormatException('Invalid update message.');
        }
        return UpdatePolicy._(
          _text(value, 'latest_version', 80),
          latest,
          min,
          message is String && message.trim().isNotEmpty
              ? message.trim()
              : null,
          locale,
          variants,
        );
      case ControlFeature.maintenance:
        final raw = _text(value, 'ends_at', 40);
        final end = DateTime.tryParse(raw);
        // DateTime.parse normalizes impossible dates. Check the wall time
        // before applying the offset, which may change the calendar day.
        final wall = raw.length < 19 ? '' : raw.substring(0, 19);
        if (end == null ||
            !end.isUtc ||
            !RegExp(
              r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-](0\d|1[0-5]):[0-5]\d)$',
            ).hasMatch(raw) ||
            DateTime.tryParse('${wall}Z')?.toIso8601String().substring(0, 19) !=
                wall) {
          throw const FormatException(
            'Expected an absolute maintenance deadline.',
          );
        }
        return Maintenance._(
          _text(value, 'message', 4000),
          end,
          locale,
          variants,
        );
      case ControlFeature.message:
        final style = switch (value['presentation']) {
          'banner' => MessageStyle.banner,
          'dialog' => MessageStyle.dialog,
          _ => throw const FormatException(
            'Invalid announcement presentation.',
          ),
        };
        return Announcement._(
          _text(value, 'publication_id', 100),
          _text(value, 'title', 160),
          _text(value, 'body', 4000),
          style,
          locale,
          variants,
        );
      case ControlFeature.notes:
        final target = checkedBuild(build ?? value['build']);
        if (value.containsKey('build') &&
            checkedBuild(value['build']) != target) {
          throw const FormatException('Unexpected release build.');
        }
        return ReleaseNotes._(
          target,
          _text(value, 'title', 160),
          _text(value, 'body', 12000),
          locale,
          variants,
        );
    }
  }
}

final class UpdatePolicy extends ControlContent {
  const UpdatePolicy._(
    this.latestVersion,
    this.latestBuild,
    this.minBuild,
    this.message,
    super.locale,
    super._variants,
  ) : super._();
  final String latestVersion;
  final int latestBuild;
  final int? minBuild;
  final String? message;
}

final class Maintenance extends ControlContent {
  const Maintenance._(this.message, this.endsAt, super.locale, super._variants)
    : super._();
  final String message;
  final DateTime endsAt;
}

final class Announcement extends ControlContent {
  const Announcement._(
    this.publicationId,
    this.title,
    this.body,
    this.style,
    super.locale,
    super._variants,
  ) : super._();
  final String publicationId;
  final String title;
  final String body;
  final MessageStyle style;
}

final class ReleaseNotes extends ControlContent {
  const ReleaseNotes._(
    this.build,
    this.title,
    this.body,
    super.locale,
    super._variants,
  ) : super._();
  final int build;
  final String title;
  final String body;
}

/// Durable display state for one source, app and platform. Only new build
/// high-water marks generate pending notes, including after a downgrade.
final class DisplayState {
  const DisplayState({
    this.highestBuild,
    this.pendingBuild,
    this.dismissed = const {},
  });
  final int? highestBuild;
  final int? pendingBuild;
  final Set<String> dismissed;

  DisplayState observe(int installed) {
    checkedBuild(installed);
    final highest = highestBuild;
    if (highest == installed) return this;
    if (highest != null && installed < highest) return resolveNotes();
    return DisplayState(
      highestBuild: installed,
      pendingBuild: highest == null ? null : installed,
      dismissed: dismissed,
    );
  }

  DisplayState resolveNotes() =>
      DisplayState(highestBuild: highestBuild, dismissed: dismissed);

  DisplayState dismiss(String publicationId) => DisplayState(
    highestBuild: highestBuild,
    pendingBuild: pendingBuild,
    dismissed: Set.unmodifiable({...dismissed, publicationId}),
  );
}

final class AppDecision {
  const AppDecision._(this.kind, this.content);
  static const allow = AppDecision._(DecisionKind.allow, null);

  final DecisionKind kind;

  /// Original publication. Keep the decision itself for presented and dismiss.
  final ControlContent? content;

  /// Resolves a whole translation without changing eligibility or display state.
  /// Tries exact, language with script, language with region, language, original.
  ControlContent? contentFor(String? locale) => content?._resolve(locale);

  bool get blocksAccess =>
      kind == DecisionKind.maintenance || kind == DecisionKind.requiredUpdate;
}

/// Evaluates one target. The caller supplies only currently valid cached items.
AppDecision evaluateAppControl({
  required int installedBuild,
  required DateTime now,
  required Map<ControlFeature, ControlContent> items,
  required DisplayState display,
  Set<ControlFeature>? enabled,
  int? deferredBuild,
}) {
  checkedBuild(installedBuild);
  ControlContent? get(ControlFeature f) =>
      (enabled == null || enabled.contains(f)) ? items[f] : null;
  final maintenance = get(ControlFeature.maintenance);
  if (maintenance is Maintenance && maintenance.endsAt.isAfter(now)) {
    return AppDecision._(DecisionKind.maintenance, maintenance);
  }
  final update = get(ControlFeature.update);
  if (update is UpdatePolicy && installedBuild < (update.minBuild ?? 0)) {
    return AppDecision._(DecisionKind.requiredUpdate, update);
  }
  final notes = get(ControlFeature.notes);
  if (notes is ReleaseNotes &&
      notes.build == installedBuild &&
      display.pendingBuild == installedBuild) {
    return AppDecision._(DecisionKind.whatsNew, notes);
  }
  if (update is UpdatePolicy &&
      installedBuild < update.latestBuild &&
      deferredBuild != update.latestBuild) {
    return AppDecision._(DecisionKind.recommendedUpdate, update);
  }
  final message = get(ControlFeature.message);
  if (message is Announcement &&
      !display.dismissed.contains(message.publicationId)) {
    return AppDecision._(DecisionKind.message, message);
  }
  return AppDecision.allow;
}
