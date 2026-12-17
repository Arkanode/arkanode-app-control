import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../control_core.dart';
import '../endpoint.dart';

/// Enable only the features this host uses. Store identifiers are host-owned.
final class AppControlConfig {
  AppControlConfig({
    required this.appId,
    required this.endpoint,
    AppPlatform? platform,
    Set<ControlFeature> enabled = const {ControlFeature.update},
    this.appStoreId,
    this.androidPackage,
    this.timeout = const Duration(seconds: 5),
    this.refreshInterval = const Duration(minutes: 5),
    this.cacheLifetime = const Duration(hours: 6),
  }) : platform = platform ?? _currentPlatform(),
       enabled = Set.unmodifiable(enabled) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$').hasMatch(appId)) {
      throw ArgumentError('Invalid app identifier.');
    }
    if ([
      timeout,
      refreshInterval,
      cacheLifetime,
    ].any((d) => d <= Duration.zero)) {
      throw ArgumentError('Durations must be positive.');
    }
    if (enabled.contains(ControlFeature.update)) {
      if (this.platform == AppPlatform.ios &&
          !RegExp(r'^[1-9][0-9]*$').hasMatch(appStoreId ?? '')) {
        throw ArgumentError('Provide the numeric App Store ID.');
      }
      if (this.platform == AppPlatform.android &&
          !RegExp(r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$')
              .hasMatch(androidPackage ?? '')) {
        throw ArgumentError('Provide the Google Play package name.');
      }
    }
  }

  final String appId;
  final AppControlEndpoint endpoint;
  final AppPlatform platform;
  final Set<ControlFeature> enabled;
  final String? appStoreId;
  final String? androidPackage;
  final Duration timeout;
  final Duration refreshInterval;
  final Duration cacheLifetime;

  static AppPlatform _currentPlatform() {
    if (Platform.isIOS) return AppPlatform.ios;
    if (Platform.isAndroid) return AppPlatform.android;
    throw UnsupportedError('AppControlGate requires an iOS or Android host.');
  }

  Uri? get storeUri => !enabled.contains(ControlFeature.update)
      ? null
      : platform == AppPlatform.ios
      ? Uri.https('apps.apple.com', '/app/id$appStoreId')
      : Uri.https('play.google.com', '/store/apps/details', {
          'id': androidPackage!,
        });

  bool sameSetup(AppControlConfig other) =>
      appId == other.appId &&
      platform == other.platform &&
      endpoint.base.origin == other.endpoint.base.origin &&
      endpoint.publishableKey == other.endpoint.publishableKey &&
      setEquals(enabled, other.enabled) &&
      storeUri == other.storeUri &&
      timeout == other.timeout &&
      refreshInterval == other.refreshInterval &&
      cacheLifetime == other.cacheLifetime;
}
