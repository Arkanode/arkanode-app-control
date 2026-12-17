import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../control_core.dart';
import 'config.dart';

/// Null means a successful empty response. Throw on failure or invalid content.
typedef ContentReader = Future<Map<String, dynamic>?> Function(
  ControlFeature feature,
  int build,
);

/// A null write removes the key. Implement this to use a host-owned device store.
abstract interface class AppControlStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class DeviceStorage implements AppControlStorage {
  final _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _preferences.getString(key);

  @override
  Future<void> write(String key, String? value) => value == null
      ? _preferences.remove(key)
      : _preferences.setString(key, value);
}

// PackageInfo.fromPlatform caches its first answer. Ask the platform each time.
Future<int> installedBuild() async => checkedBuild(
  int.tryParse((await PackageInfoPlatform.instance.getAll()).buildNumber),
);

Future<bool> launchStore(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// A dedicated request with only the publishable key. Never reuse host auth.
class PublicReader {
  PublicReader(this.config, {http.Client Function()? client})
    : _client = client ?? http.Client.new;

  final AppControlConfig config;
  final http.Client Function() _client;

  Future<Map<String, dynamic>?> call(ControlFeature feature, int build) async {
    final table = switch (feature) {
      ControlFeature.update => 'app_update_policies',
      ControlFeature.maintenance => 'app_maintenance',
      ControlFeature.message => 'app_messages',
      ControlFeature.notes => 'app_release_notes',
    };
    final uri = config.endpoint.base.replace(
      path: '/rest/v1/$table',
      queryParameters: {
        'app_id': 'eq.${config.appId}',
        'platform': 'eq.${config.platform.name}',
        if (feature == ControlFeature.notes) 'build': 'eq.$build',
        'limit': '2',
      },
    );
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['apikey'] = config.endpoint.publishableKey;
    final client = _client();
    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(config.timeout);
      if (response.statusCode != 200) {
        throw const FormatException('Data API lookup failed.');
      }
      final rows = jsonDecode(utf8.decode(response.bodyBytes));
      if (rows is! List || rows.length > 1) {
        throw const FormatException('Expected at most one row.');
      }
      if (rows.isEmpty) return null;
      final row = rows.single;
      if (row is! Map<String, dynamic> ||
          row['app_id'] != config.appId ||
          row['platform'] != config.platform.name ||
          (feature == ControlFeature.notes && row['build'] != build)) {
        throw const FormatException('Unexpected response target.');
      }
      return row;
    } finally {
      client.close();
    }
  }
}
