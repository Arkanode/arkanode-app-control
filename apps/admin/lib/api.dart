import 'dart:async';
import 'dart:convert';

import 'package:arkanode_app_control/control_core.dart';
import 'package:arkanode_app_control/endpoint.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;
typedef Target = ({String app, AppPlatform platform});
typedef Item = ({ControlFeature feature, int build});
typedef Snapshot = Map<Item, Revision>;

enum Problem implements Exception {
  login,
  denied,
  expired,
  network,
  invalid,
  conflict,
  unavailable,
  readback,
}

/// Live snapshots include withdrawn items so an edit cannot reuse revision zero.
class Revision {
  const Revision(
    this.item,
    this.id,
    this.value, {
    this.before,
    this.actor,
    this.changed,
    this.restoredFrom,
  });
  final Item item;
  final int id;
  final Json? value, before;
  final String? actor;
  final DateTime? changed;
  final int? restoredFrom;

  factory Revision.fromJson(Json json) {
    final item = (
      feature: ControlFeature.values.byName(json['feature'] as String),
      build: json['build'] as int,
    );
    return Revision(
      item,
      json['revision'] as int,
      json['after_value'] as Json?,
      before: json['before_value'] as Json?,
      actor: json['actor'] as String?,
      changed: DateTime.tryParse(json['changed_at'] as String? ?? '')
          ?.toLocal(),
      restoredFrom: json['restored_from'] as int?,
    );
  }
}

/// One in-memory session. Refresh tokens, passwords and response bodies are
/// never stored on disk or included in errors.
class ConsoleApi {
  ConsoleApi(this.endpoint, {http.Client? client})
    : _client = client ?? http.Client();
  final AppControlEndpoint endpoint;
  final http.Client _client;
  String? _token;
  DateTime? _expires;
  DateTime? get expiresAt => _expires;

  Future<dynamic> _request(String path, Json body, {bool login = false}) async {
    if (!login && (_token == null || !_expires!.isAfter(DateTime.now()))) {
      throw Problem.expired;
    }
    final request = http.Request('POST', endpoint.base.resolve(path))
      ..followRedirects = false
      ..headers.addAll({
        'apikey': endpoint.publishableKey,
        'content-type': 'application/json; charset=utf-8',
        if (!login) 'authorization': 'Bearer $_token',
      })
      ..bodyBytes = utf8.encode(jsonEncode(body));
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      final status = response.statusCode;
      if (status == 204) return null;
      if (login && (status == 400 || status == 401 || status == 403)) {
        throw Problem.login;
      }
      if (status == 401) throw Problem.expired;
      if (status == 403) throw Problem.denied;
      final dynamic data;
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        throw status >= 500 ? Problem.network : Problem.unavailable;
      }
      if (status == 200) return data;
      final code = data is Map ? data['code'] : null;
      if (code == '40001' || status == 409) throw Problem.conflict;
      if (status >= 500 || status == 429) throw Problem.network;
      if (code == '42501') throw Problem.denied;
      if (status == 400 &&
          code is String &&
          (code.startsWith('22') || code.startsWith('23'))) {
        throw Problem.invalid;
      }
      throw Problem.unavailable;
    } on Problem {
      rethrow;
    } on FormatException {
      throw Problem.unavailable;
    } catch (_) {
      throw Problem.network;
    }
  }

  Future<List<String>> signIn(String email, String password) async {
    final result = await _request('/auth/v1/token?grant_type=password', {
      'email': email.trim(),
      'password': password,
    }, login: true);
    if (result is! Json ||
        result['access_token'] is! String ||
        result['expires_in'] is! int) {
      throw Problem.unavailable;
    }
    _token = result['access_token'] as String;
    _expires = DateTime.now().add(
      Duration(seconds: result['expires_in'] as int),
    );
    final apps = await _request('/rest/v1/rpc/app_control_apps', {});
    if (apps is! List || apps.any((a) => a is! String)) {
      throw Problem.unavailable;
    }
    if (apps.isEmpty) throw Problem.denied;
    return apps.cast<String>();
  }

  Future<void> signOut() async {
    try {
      if (_token != null) await _request('/auth/v1/logout?scope=local', {});
    } on Problem {
      // Local sign-out must still complete during an outage.
    } finally {
      _token = null;
      _expires = null;
      _client.close();
    }
  }

  Json _params(Target target) => {
    'p_app_id': target.app,
    'p_platform': target.platform.name,
  };

  Future<List<Revision>> read(
    Target target, {
    bool history = false,
    int? before,
  }) async {
    final raw = await _request('/rest/v1/rpc/app_control_read', {
      ..._params(target),
      'p_history': history,
      'p_before': before,
    });
    try {
      return (raw as List).map((e) => Revision.fromJson(e as Json)).toList();
    } catch (_) {
      throw Problem.unavailable;
    }
  }

  Future<int> publish(
    Target target,
    Item item,
    int expected,
    Json? value, {
    int? restore,
  }) async {
    final revision = await _request('/rest/v1/rpc/app_control_publish', {
      ..._params(target),
      'p_feature': item.feature.name,
      'p_build': item.build,
      'p_expected': expected,
      'p_value': restore == null ? value : null,
      'p_restore': restore,
    });
    if (revision is! int || revision <= expected) throw Problem.unavailable;
    return revision;
  }
}
