import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../control_core.dart';
import 'config.dart';
import 'io.dart' as device;

typedef _Entry = ({ControlContent item, DateTime saved});
typedef _Result = ({Map<String, dynamic>? raw, ControlContent? item});

/// Own one controller per host session. Call [start] after binding initialization
/// and [dispose] at shutdown. The gate can also own this lifecycle for you.
class AppControlController extends ChangeNotifier with WidgetsBindingObserver {
  AppControlController(
    this.config, {
    device.ContentReader? read,
    device.AppControlStorage? storage,
    Future<int> Function()? buildNumber,
    Future<bool> Function(Uri)? openUrl,
    DateTime Function()? clock,
  }) : _read = read ?? device.PublicReader(config).call,
       _storage = storage ?? device.DeviceStorage(),
       _getBuild = buildNumber ?? device.installedBuild,
       _openUrl = openUrl ?? device.launchStore,
       _clock = clock ?? DateTime.now;

  final AppControlConfig config;
  final device.ContentReader _read;
  final device.AppControlStorage _storage;
  final Future<int> Function() _getBuild;
  final Future<bool> Function(Uri) _openUrl;
  final DateTime Function() _clock;

  final _entries = <ControlFeature, _Entry>{};
  DisplayState _display = const DisplayState();
  int? _build;
  final _deferred = <int>{};
  ReleaseNotes? _onScreen;
  int _request = 0;
  bool _ready = false,
      _checking = false,
      _closed = false,
      _started = false,
      _storeVisit = false;
  bool _storeFailed = false, _buildFailed = false, _storageFailed = false;
  Set<ControlFeature> _failures = const {};
  DateTime? _lastCheck;
  Timer? _timer;
  late Future<void> _writes = Future.value();
  Future<void>? _loading;
  AppDecision _decision = AppDecision.allow;

  AppDecision get decision => _decision;
  int? get installedBuild => _build;
  bool get ready => _ready;
  bool get checking => _checking;
  bool get storeFailed => _storeFailed;
  bool get buildUnavailable => _buildFailed;
  bool get storageUnavailable => _storageFailed;
  Set<ControlFeature> get unavailableFeatures => _failures;

  /// Wait for queued local display records before restarting a host in tests.
  Future<void> get persisted => _writes;

  String get _prefix =>
      'arkanode.v1.${config.endpoint.base.origin}/${config.appId}/${config.platform.name}';
  String _cacheKey(ControlFeature feature) => '$_prefix/cache/${feature.name}';
  String _displayKey(ControlFeature feature) =>
      '$_prefix/display/${feature.name}';

  Future<void> start() async {
    if (_started || _closed) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await refresh();
  }

  Future<Map<String, dynamic>?> _stored(String key) async {
    try {
      final text = await _storage.read(key).timeout(config.timeout);
      return text == null ? null : jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      _storageFailed = true;
      return null;
    }
  }

  void _save(String key, Map<String, dynamic>? data) {
    final text = data == null ? null : jsonEncode(data);
    _writes = _writes.then((_) async {
      try {
        await _storage.write(key, text).timeout(config.timeout);
      } catch (_) {
        _storageFailed = true;
      }
    });
  }

  void _record(DisplayState state) {
    if (identical(_display, state)) return;
    final old = _display;
    _display = state;
    if (state.highestBuild != old.highestBuild ||
        state.pendingBuild != old.pendingBuild) {
      _save(_displayKey(ControlFeature.notes), {
        'highest': state.highestBuild,
        'pending': state.pendingBuild,
      });
    }
    if (!identical(state.dismissed, old.dismissed)) {
      _save(_displayKey(ControlFeature.message), {
        'dismissed': state.dismissed.toList(),
      });
    }
  }

  Future<void> _hydrate() async {
    await Future.wait([
      if (config.enabled.contains(ControlFeature.notes) ||
          config.enabled.contains(ControlFeature.message))
        _loadDisplay(),
      for (final feature in config.enabled) _loadEntry(feature),
    ]);
  }

  Future<void> _loadDisplay() async {
    Future<Map<String, dynamic>?> load(ControlFeature feature) async =>
        config.enabled.contains(feature) ? _stored(_displayKey(feature)) : null;
    final [notes, messages] = await Future.wait([
      load(ControlFeature.notes),
      load(ControlFeature.message),
    ]);
    int? highest;
    Set<String> dismissed = const {};
    try {
      if (notes != null) highest = checkedBuild(notes['highest']);
    } catch (_) {
      _storageFailed = true;
    }
    try {
      if (messages != null) {
        dismissed = Set<String>.from(messages['dismissed'] as List);
      }
    } catch (_) {
      _storageFailed = true;
    }
    _display = DisplayState(
      highestBuild: highest,
      pendingBuild: notes?['pending'] == highest ? highest : null,
      dismissed: dismissed,
    );
  }

  Future<void> _loadEntry(ControlFeature feature) async {
    final entry = await _stored(_cacheKey(feature));
    if (entry == null) return;
    try {
      final saved = DateTime.parse(entry['saved'] as String);
      final raw = entry['content'] as Map<String, dynamic>;
      final item = ControlContent.parse(
        feature,
        raw,
        build: entry['build'] as int?,
      );
      _entries[feature] = (item: item, saved: saved);
    } catch (_) {
      _storageFailed = true;
    }
  }

  Future<_Result?> _fetch(ControlFeature feature, int build) async {
    try {
      final raw = await _read(feature, build).timeout(config.timeout);
      return (
        raw: raw,
        item: raw == null
            ? null
            : ControlContent.parse(feature, raw, build: build),
      );
    } catch (_) {
      // A failure cannot be interpreted as a successful withdrawal.
      return null;
    }
  }

  /// Re-read the installed build and all enabled content without touching Auth.
  Future<void> refresh() async {
    if (_closed) return;
    final id = ++_request;
    _checking = true;
    notifyListeners();
    final hydrate = _loading ??= _hydrate();
    int? installed;
    try {
      installed = checkedBuild(await _getBuild().timeout(config.timeout));
    } catch (_) {
      // Keep the last known build. On a cold failure only independent items apply.
    }
    await hydrate;
    if (_closed || id != _request) return;
    _buildFailed = installed == null;
    if (installed != null && installed != _build) {
      _build = installed;
      _onScreen = null;
      if (config.enabled.contains(ControlFeature.notes)) {
        _record(_display.observe(installed));
      }
    }
    final build = _build;
    final features = config.enabled
        .where(
          (f) =>
              (f != ControlFeature.update || build != null) &&
              (f != ControlFeature.notes ||
                  (build != null && _display.pendingBuild == build)),
        )
        .toList();
    _evaluate();
    final responses = await Future.wait(
      features.map((f) => _fetch(f, build ?? 0)),
    );
    if (_closed || id != _request) return;
    final now = _clock().toUtc();
    final failed = <ControlFeature>{};
    for (final (index, feature) in features.indexed) {
      final response = responses[index];
      if (response == null) {
        failed.add(feature);
        continue;
      }
      final item = response.item;
      if (item == null) {
        _entries.remove(feature);
        _save(_cacheKey(feature), null);
        if (feature == ControlFeature.notes) _record(_display.resolveNotes());
      } else {
        _entries[feature] = (item: item, saved: now);
        _save(_cacheKey(feature), {
          'saved': now.toIso8601String(),
          'content': response.raw,
          if (feature == ControlFeature.notes) 'build': build,
        });
      }
    }
    _failures = Set.unmodifiable(failed);
    _lastCheck = now;
    _ready = true;
    _checking = false;
    _evaluate();
    await _writes;
  }

  void _evaluate() {
    if (_closed) return;
    _timer?.cancel();
    final now = _clock().toUtc();
    DateTime? next = _checking ? null : _lastCheck?.add(config.refreshInterval);
    final items = <ControlFeature, ControlContent>{};
    void schedule(DateTime when) {
      if (next == null || when.isBefore(next!)) next = when;
    }

    for (final e in _entries.entries.toList()) {
      final item = e.value.item;
      final expiry = e.value.saved.add(config.cacheLifetime);
      if (!expiry.isAfter(now) ||
          e.value.saved.isAfter(now) ||
          (item is Maintenance && !item.endsAt.isAfter(now)) ||
          (item is ReleaseNotes && item.build != _build)) {
        _entries.remove(e.key);
        _save(_cacheKey(e.key), null);
        continue;
      }
      schedule(expiry);
      if (item is Maintenance) schedule(item.endsAt);
      if (item is! UpdatePolicy || _build != null) items[e.key] = item;
    }
    final shown = _onScreen;
    if (shown != null) items[ControlFeature.notes] = shown;
    final previous = _decision;
    final latest = (items[ControlFeature.update] as UpdatePolicy?)?.latestBuild;
    _decision = evaluateAppControl(
      installedBuild: _build ?? 1,
      now: now,
      items: items,
      display: shown == null
          ? _display
          : DisplayState(
              pendingBuild: shown.build,
              dismissed: _display.dismissed,
            ),
      deferredBuild: _deferred.contains(latest) ? latest : null,
      enabled: config.enabled,
    );
    if (_decision.blocksAccess) {
      _onScreen = null;
      _ready = true;
    }
    if (_decision.kind != previous.kind ||
        previous.content is! UpdatePolicy ||
        (previous.content as UpdatePolicy).latestBuild !=
            (_decision.content as UpdatePolicy).latestBuild) {
      _storeFailed = false;
    }
    if (next != null) {
      _timer = Timer(next!.difference(now), () {
        if (_closed) return;
        _evaluate();
        if (!_checking) unawaited(refresh());
      });
    }
    notifyListeners();
  }

  /// Report a frame that actually displayed this decision. Hidden, queued or
  /// stale views must never mark release notes as seen.
  void presented(AppDecision shown) {
    if (_closed || !identical(shown, _decision)) return;
    final item = shown.content;
    if (item is ReleaseNotes && _display.pendingBuild == item.build) {
      _onScreen = item;
      _record(_display.resolveNotes());
    }
  }

  /// Applies only to the current optional decision. A stale action is harmless.
  void dismiss(AppDecision shown) {
    if (_closed || !identical(shown, _decision) || shown.blocksAccess) return;
    switch (shown.content) {
      case UpdatePolicy policy:
        _deferred.add(policy.latestBuild);
      case Announcement message:
        _record(_display.dismiss(message.publicationId));
      case ReleaseNotes _:
        presented(shown);
        _onScreen = null;
      default:
        return;
    }
    _evaluate();
  }

  /// Open only the host's listing. The outcome never grants access.
  Future<bool> openStore() async {
    final uri = config.storeUri;
    if (_closed || uri == null || _decision.content is! UpdatePolicy) {
      return false;
    }
    _storeVisit = true;
    var success = false;
    try {
      success = await _openUrl(uri).timeout(config.timeout);
    } catch (_) {
      success = false;
    }
    if (!_closed) {
      _storeFailed = !success;
      if (!success) _storeVisit = false;
      notifyListeners();
    }
    return success;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _closed) return;
    final last = _lastCheck;
    final due =
        _storeVisit ||
        last == null ||
        _failures.isNotEmpty ||
        _buildFailed ||
        !_clock().isBefore(last.add(config.refreshInterval)) ||
        _entries.values.any(
          (e) =>
              e.item is Maintenance &&
              !(e.item as Maintenance).endsAt.isAfter(_clock()),
        );
    _storeVisit = false;
    _evaluate();
    if (due) unawaited(refresh());
  }

  @override
  void dispose() {
    _closed = true;
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }
}
