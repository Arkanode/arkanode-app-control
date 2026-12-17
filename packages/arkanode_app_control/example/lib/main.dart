import 'dart:async';
import 'dart:io';

import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:material_ui/material_ui.dart';

import 'presentation.dart';
import 'simulation.dart';

enum Mode { standard, custom, direct }

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  const apple = String.fromEnvironment('APP_STORE_ID');
  const play = String.fromEnvironment('ANDROID_PACKAGE');
  const appId = String.fromEnvironment(
    'APP_ID',
    defaultValue: 'com.example.almanac',
  );
  const updatesOnly = bool.fromEnvironment('UPDATES_ONLY');
  const selected = String.fromEnvironment(
    'EXAMPLE_MODE',
    defaultValue: 'standard',
  );
  final demo = url.isEmpty && key.isEmpty ? ControlSimulation() : null;
  try {
    final endpoint = demo != null
        ? AppControlEndpoint('https://demo.invalid', 'sb_publishable_sample')
        : AppControlEndpoint(url, key);
    final config = AppControlConfig(
      appId: appId,
      endpoint: endpoint,
      enabled: updatesOnly
          ? {ControlFeature.update}
          : ControlFeature.values.toSet(),
      appStoreId: apple.isEmpty ? '123456789' : apple,
      androidPackage: play.isEmpty ? 'com.example.almanac' : play,
    );
    final storeConfigured = Platform.isIOS ? apple.isNotEmpty : play.isNotEmpty;
    final controller = AppControlController(
      config,
      storage: demo,
      read: demo?.fetch,
      buildNumber: demo == null ? null : () async => demo.build,
      openUrl: demo != null || !storeConfigured ? (_) async => false : null,
    );
    runApp(
      ExampleApp(
        controller: controller,
        simulation: demo,
        initialMode: Mode.values.byName(selected),
      ),
    );
  } catch (_) {
    runApp(
      MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('fr')],
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Builder(
                  builder: (context) => Text(
                    Localizations.localeOf(context).languageCode == 'fr'
                        ? 'Vérifiez l’URL, la clé publiable, les identifiants des boutiques et le mode de l’exemple.'
                        : 'Check the project URL, publishable key, store IDs and example mode.',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ExampleApp extends StatefulWidget {
  const ExampleApp({
    super.key,
    required this.controller,
    this.simulation,
    this.initialMode = Mode.standard,
  });
  final AppControlController controller;
  final ControlSimulation? simulation;
  final Mode initialMode;

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  late Mode mode = widget.initialMode;
  AppControlController get controller => widget.controller;
  final navigator = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    unawaited(controller.start());
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'App Control',
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('fr')],
    debugShowCheckedModeBanner: false,
    navigatorKey: navigator,
    restorationScopeId: 'example',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff006955)),
      scaffoldBackgroundColor: const Color(0xfff3f6f7),
    ),
    builder: (context, child) => switch (mode) {
      Mode.standard => AppControlGate.controlled(
        controller: controller,
        child: child!,
      ),
      Mode.custom => customGate(
        controller,
        child!,
        AppControlStrings.of(context),
      ),
      Mode.direct => DirectGate(controller: controller, child: child!),
    },
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListenableBuilder(listenable: controller, builder: _home),
          ),
        ),
      ),
    ),
  );

  Widget _home(BuildContext context, Widget? child) {
    final demo = widget.simulation;
    final fr = Localizations.localeOf(context).languageCode == 'fr';
    final labels = AppControlStrings.of(context);
    String tr(String en, String french) => fr ? french : en;
    final theme = Theme.of(context);
    final config = controller.config;
    final live = demo == null;
    final problem =
        controller.unavailableFeatures.isNotEmpty ||
        controller.buildUnavailable;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 36),
      children: [
        Row(
          children: [
            const Icon(Icons.hub_outlined, color: Color(0xff006955)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ARKANODE',
                style: theme.textTheme.labelLarge?.copyWith(
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'App Control',
          style: theme.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 20),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: const Color(0xff102f35),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      problem
                          ? Icons.cloud_off_outlined
                          : live
                          ? Icons.cloud_done_outlined
                          : Icons.science_outlined,
                      color: const Color(0xff91ead6),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        live
                            ? (problem
                                  ? tr(
                                      'Refresh failed',
                                      'Échec de l’actualisation',
                                    )
                                  : tr('Live project', 'Projet connecté'))
                            : tr('Local simulation', 'Simulation locale'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: const Color(0xff91ead6),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  config.appId,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${config.platform == AppPlatform.ios ? 'iOS' : 'Android'}  ·  Build ${controller.installedBuild ?? '…'}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
                if (live)
                  Text(
                    config.endpoint.base.origin,
                    style: const TextStyle(color: Colors.white70),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          tr('Integration', 'Intégration'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (choice, label) in [
              (Mode.standard, tr('Default', 'Par défaut')),
              (Mode.custom, tr('Custom', 'Personnalisé')),
              (Mode.direct, tr('Dart API', 'API Dart')),
            ])
              ChoiceChip(
                label: Text(label),
                selected: mode == choice,
                onSelected: (_) => setState(() => mode = choice),
              ),
          ],
        ),
        const SizedBox(height: 20),
        if (demo != null) ...[
          Text(
            tr('Try a scenario', 'Tester un scénario'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'No network or real store. Check again clears a simulated block.',
              'Simulation hors ligne. « Vérifier à nouveau » lève le blocage sans ouvrir la boutique.',
            ),
          ),
          const SizedBox(height: 12),
          for (final (kind, label, icon) in [
            (
              DecisionKind.recommendedUpdate,
              tr('Recommend an update', 'Conseiller une mise à jour'),
              Icons.system_update_rounded,
            ),
            (
              DecisionKind.requiredUpdate,
              tr('Require an update', 'Exiger une mise à jour'),
              Icons.lock_outline,
            ),
            if (config.enabled.contains(ControlFeature.maintenance))
              (
                DecisionKind.maintenance,
                tr('Start maintenance', 'Démarrer la maintenance'),
                Icons.schedule,
              ),
            if (config.enabled.contains(ControlFeature.message))
              (
                DecisionKind.message,
                tr('Show a banner', 'Afficher un bandeau'),
                Icons.campaign_outlined,
              ),
            if (config.enabled.contains(ControlFeature.notes))
              (
                DecisionKind.whatsNew,
                tr('Simulate an upgrade', 'Simuler une mise à jour'),
                Icons.auto_awesome_outlined,
              ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(icon, color: theme.colorScheme.primary),
                  title: Text(label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: controller.checking
                      ? null
                      : () {
                          demo.stage(kind, french: fr);
                          unawaited(controller.refresh());
                        },
                ),
              ),
            ),
        ] else ...[
          Text(
            config.enabled.length == 1
                ? tr('Updates only', 'Mises à jour seules')
                : tr(
                    'All four features enabled',
                    'Les quatre fonctionnalités sont activées',
                  ),
          ),
          const SizedBox(height: 16),
          TextField(
            restorationId: 'draft',
            decoration: InputDecoration(
              labelText: tr('Test draft', 'Brouillon de test'),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: controller.checking ? null : controller.refresh,
            icon: const Icon(Icons.refresh),
            label: Text(controller.checking ? labels.checking : labels.retry),
          ),
        ],
      ],
    );
  }
}
