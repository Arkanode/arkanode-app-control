import 'package:arkanode_app_control/control_core.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';

const ink = Color(0xff102f35);
const accent = Color(0xff00695e);
const mint = Color(0xff97ead5);
const muted = Color(0xff516469);
const border = Color(0xffdce4e5);
const outline = Color(0xff6e8185);
const canvas = Color(0xfff4f7f7);
const danger = Color(0xffac3728);

extension Copy on BuildContext {
  String tr(String english, String french) =>
      Localizations.localeOf(this).languageCode == 'fr' ? french : english;
  TextTheme get type => Theme.of(this).textTheme;
  bool get largeText => MediaQuery.textScalerOf(this).scale(16) > 20;
  String section(ControlFeature? f) => switch (f) {
    ControlFeature.update => tr('Updates', 'Mises à jour'),
    ControlFeature.maintenance => 'Maintenance',
    ControlFeature.message => tr('In-app messages', 'Annonces'),
    ControlFeature.notes => tr('What’s New', 'Nouveautés'),
    null => tr('Change history', 'Historique'),
  };
  String problem(Problem p) => switch (p) {
    Problem.login => tr(
      'Check your email, password and project settings.',
      'Vérifie ton adresse, ton mot de passe et les paramètres du projet.',
    ),
    Problem.denied => tr(
      'No access to this app. Ask your project owner for permission.',
      'Accès refusé. Demande une autorisation au responsable du projet.',
    ),
    Problem.expired => tr(
      'Session expired. Sign in again.',
      'Session expirée. Reconnecte-toi.',
    ),
    Problem.network => tr(
      'Cannot reach the project. Check the connection and try again.',
      'Projet inaccessible. Vérifie la connexion et réessaie.',
    ),
    Problem.conflict => tr(
      'Another change was saved first. Your draft is intact. Review it against the latest version.',
      'Une autre modification a été enregistrée. Compare ton brouillon à la nouvelle version.',
    ),
    Problem.invalid => tr(
      'Check the values and the maintenance deadline.',
      'Vérifie les valeurs et la date de fin de maintenance.',
    ),
    Problem.unavailable => tr(
      'Check the project URL, key and database migrations.',
      'Vérifie l’URL, la clé et les migrations de la base.',
    ),
    Problem.readback => tr(
      'Saved, but the latest version could not be verified. Reload before trying again.',
      'Enregistré, mais la vérification a échoué. Actualise avant de réessayer.',
    ),
  };
  String field(String key) => switch (key) {
    'latest_version' => tr('Version label', 'Version'),
    'latest_build' => tr('Latest build', 'Dernier build'),
    'min_build' => tr('Minimum build', 'Build minimum'),
    'message' => 'Message',
    'ends_at' => tr('Ends at · local time', 'Fin · heure locale'),
    'title' => tr('Title', 'Titre'),
    'body' => tr('Content', 'Contenu'),
    'presentation' => tr('Presentation', 'Présentation'),
    'publication_id' => tr('Publication ID', 'ID de publication'),
    'default_locale' => tr('Original language', 'Langue d’origine'),
    _ => key,
  };
}

String platformTitle(AppPlatform p) => p == AppPlatform.ios ? 'iOS' : 'Android';
String stamp(DateTime date) => date.toLocal().toString().substring(0, 16);

IconData sectionIcon(ControlFeature? f) => switch (f) {
  ControlFeature.update => Icons.system_update_alt_outlined,
  ControlFeature.maintenance => Icons.schedule_rounded,
  ControlFeature.message => Icons.campaign_outlined,
  ControlFeature.notes => Icons.auto_awesome_outlined,
  null => Icons.history_rounded,
};

ThemeData consoleTheme() {
  final colors = ColorScheme.fromSeed(seedColor: accent).copyWith(
    primary: accent,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
    error: danger,
    outline: outline,
    outlineVariant: border,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  final input = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: outline),
  );
  return ThemeData(
    colorScheme: colors,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    scaffoldBackgroundColor: canvas,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      helperMaxLines: 5,
      errorMaxLines: 5,
      hintStyle: const TextStyle(color: muted),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: input,
      enabledBorder: input,
      focusedBorder: input.copyWith(
        borderSide: const BorderSide(color: accent, width: 2),
      ),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: outline),
      ),
    ),
    dividerColor: border,
  );
}

class FormInput extends TextEditingController {
  FormInput({super.text});
  final focus = FocusNode();

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }
}

bool validateAndFocus(GlobalKey<FormState> form) {
  final first = form.currentState!.validateGranularly().firstOrNull;
  if (first == null) return true;
  final field = first.widget;
  if (field case TextFormField(controller: final FormInput input)) {
    input.focus.requestFocus();
  }
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) Scrollable.ensureVisible(first.context, alignment: .35);
  });
  return false;
}

class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: mint,
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(Icons.hub_outlined, color: ink, size: size * .65),
  );
}

class Sheet extends StatelessWidget {
  const Sheet({
    super.key,
    required this.child,
    this.padding = 20,
    this.color = Colors.white,
  });
  final Widget child;
  final double padding;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: border),
    ),
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  );
}

class StatusLine extends StatelessWidget {
  const StatusLine(this.label, {super.key, this.warning = false});
  final String label;
  final bool warning;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: warning ? const Color(0xfffff0ea) : const Color(0xffe6f5f1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            warning ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
            color: warning ? danger : accent,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: context.type.bodyMedium?.copyWith(
                color: warning ? danger : ink,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ProjectLabel extends StatelessWidget {
  const ProjectLabel(this.uri, {super.key, this.dark = false});
  final Uri uri;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final local = const {
      'localhost',
      '127.0.0.1',
      '::1',
      '10.0.2.2',
    }.contains(uri.host);
    return Row(
      children: [
        Icon(
          local ? Icons.computer_rounded : Icons.cloud_outlined,
          size: 17,
          color: dark ? mint : accent,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                local
                    ? context.tr('Local project', 'Projet local')
                    : context.tr('Hosted project', 'Projet hébergé'),
                style: context.type.labelMedium?.copyWith(
                  color: dark ? mint : accent,
                ),
              ),
              Tooltip(
                message: uri.origin,
                child: Text(
                  uri.authority,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.bodySmall?.copyWith(
                    color: dark ? Colors.white : ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
