import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode;

/// Connection settings safe to distribute to an untrusted client.
final class AppControlEndpoint {
  AppControlEndpoint(String url, String key)
    : base = Uri.parse(url.trim()),
      publishableKey = key.trim() {
    final local = {
      '127.0.0.1',
      'localhost',
      '::1',
      if (kDebugMode && Platform.isAndroid) '10.0.2.2',
    }.contains(base.host);
    if (base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !{'', '/'}.contains(base.path) ||
        (base.scheme != 'https' && !(local && base.scheme == 'http'))) {
      throw const FormatException(
        'Use a project HTTPS origin or a local test endpoint.',
      );
    }
    if (!RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(publishableKey)) {
      throw const FormatException('Use a Supabase publishable key.');
    }
  }

  final Uri base;
  final String publishableKey;
}
