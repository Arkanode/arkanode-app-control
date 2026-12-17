import 'package:arkanode_app_control/arkanode_app_control.dart';

/// The simulation never contacts a server, opens a real listing or writes to
/// the host device. Each button publishes one example on the next lookup.
class ControlSimulation implements AppControlStorage {
  int build = 145;
  int _serial = 0;
  final _storage = <String, String>{};
  final _items = <ControlFeature, Map<String, dynamic>>{};

  @override
  Future<String?> read(String key) async => _storage[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _storage.remove(key);
    } else {
      _storage[key] = value;
    }
  }

  Future<Map<String, dynamic>?> fetch(
    ControlFeature feature,
    int build,
  ) async => _items.remove(feature);

  void stage(DecisionKind kind, {required bool french}) {
    String tr(String en, String fr) => french ? fr : en;
    _serial++;
    _items.clear();
    switch (kind) {
      case DecisionKind.maintenance:
        _items[ControlFeature.maintenance] = {
          'message': tr(
            'We’re improving sync. Your entries are safe. Check again to end this simulation.',
            'Nous améliorons la synchronisation. Vos notes sont conservées. Vérifiez à nouveau pour terminer la simulation.',
          ),
          'ends_at': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 15))
              .toIso8601String(),
        };
      case DecisionKind.recommendedUpdate:
      case DecisionKind.requiredUpdate:
        final required = kind == DecisionKind.requiredUpdate;
        final latest = build + _serial;
        _items[ControlFeature.update] = {
          'latest_version': '1.5.$_serial',
          'latest_build': latest,
          'min_build': required ? latest : null,
          'message': required
              ? tr(
                  'This build fixes a sync issue. Check again to end this simulation.',
                  'Cette version corrige la synchronisation. Vérifiez à nouveau pour terminer la simulation.',
                )
              : tr(
                  'Find your saved entries faster with the new search filters.',
                  'Retrouvez vos notes plus vite avec les nouveaux filtres.',
                ),
        };
      case DecisionKind.message:
        _items[ControlFeature.message] = {
          'publication_id': 'demo-$_serial',
          'presentation': 'banner',
          'title': tr('Sync is back', 'Synchronisation rétablie'),
          'body': tr(
            'Your latest entries are available on every device.',
            'Vos dernières notes sont disponibles sur tous vos appareils.',
          ),
        };
      case DecisionKind.whatsNew:
        build++;
        _items[ControlFeature.notes] = {
          'build': build,
          'title': tr(
            'Meet your new journal',
            'Découvrez votre nouveau journal',
          ),
          'body': tr(
            'Pin your favorite entries, filter by date and keep writing offline.',
            'Épinglez vos notes, filtrez-les par date et continuez à écrire hors ligne.',
          ),
        };
      case DecisionKind.allow:
        break;
    }
  }
}
