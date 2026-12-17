import 'package:arkanode_app_control/arkanode_app_control.dart';

class MemoryStore implements AppControlStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

const update = ControlFeature.update;
const message = ControlFeature.message;
const maintenance = ControlFeature.maintenance;
const notes = ControlFeature.notes;
const every = {update, message, maintenance, notes};

Map<String, dynamic> policy([int? minimum = 140, int latest = 150]) => {
  'latest_version': '1.5',
  'latest_build': latest,
  'min_build': minimum,
  'message': 'Please update.',
};
Map<String, dynamic> notice([String id = 'first', String style = 'banner']) => {
  'publication_id': id,
  'title': 'A new announcement',
  'body': 'A short message.',
  'presentation': style,
};
Map<String, dynamic> release(int build) => {
  'title': 'Release $build',
  'body': 'A simpler editor.',
  'build': build,
};

class Fixture {
  int build = 145;
  DateTime now = DateTime.utc(2026, 1, 1);
  bool offline = false;
  bool openResult = true;
  int checks = 0;
  Uri? opened;
  final storage = MemoryStore();
  final data = <ControlFeature, Map<String, dynamic>>{};
  final requested = <ControlFeature>[];
  Map<String, dynamic> window([int seconds = 60]) => {
    'message': 'Upgrading the service.',
    'ends_at': now.add(Duration(seconds: seconds)).toIso8601String(),
  };

  AppControlConfig config({
    Set<ControlFeature> enabled = every,
    AppPlatform platform = AppPlatform.android,
    String appId = 'com.example.almanac',
    String url = 'https://example.invalid',
    Duration timeout = const Duration(seconds: 5),
  }) => AppControlConfig(
    appId: appId,
    platform: platform,
    enabled: enabled,
    timeout: timeout,
    endpoint: AppControlEndpoint(url, 'sb_publishable_sample'),
    androidPackage: 'com.example.almanac',
    appStoreId: '123456789',
  );

  AppControlController controller({
    AppControlConfig? setup,
    ContentReader? reader,
    Future<int> Function()? getBuild,
    AppControlStorage? store,
  }) => AppControlController(
    setup ?? config(),
    storage: store ?? storage,
    clock: () => now,
    buildNumber:
        getBuild ??
        () async {
          checks++;
          return build;
        },
    openUrl: (uri) async {
      opened = uri;
      return openResult;
    },
    read:
        reader ??
        (feature, build) async {
          requested.add(feature);
          if (offline) throw StateError('Offline');
          return data[feature];
        },
  );
}
