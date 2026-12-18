import 'dart:async';

import 'package:arkanode_app_control/endpoint.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'design.dart';
import 'workspace.dart';

void main() => runApp(const AdminApp());

typedef ApiFactory = ConsoleApi Function(AppControlEndpoint);

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, this.makeApi, this.locale});
  final ApiFactory? makeApi;
  final Locale? locale;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Arkanode App Control',
    debugShowCheckedModeBanner: false,
    theme: consoleTheme(),
    locale: locale,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('fr')],
    home: _Session(makeApi: makeApi ?? ConsoleApi.new),
  );
}

class _Session extends StatefulWidget {
  const _Session({required this.makeApi});
  final ApiFactory makeApi;
  @override
  State<_Session> createState() => _SessionState();
}

class _SessionState extends State<_Session> {
  final url = FormInput(text: const String.fromEnvironment('SUPABASE_URL'));
  final key = FormInput(
    text: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );
  final email = FormInput();
  final password = FormInput();
  final form = GlobalKey<FormState>();
  ConsoleApi? api;
  List<String> apps = [];
  Timer? timeout;
  Problem? problem;
  bool busy = false;

  @override
  void dispose() {
    timeout?.cancel();
    if (api != null) unawaited(api!.signOut());
    for (final controller in [url, key, email, password]) {
      controller.dispose();
    }
    super.dispose();
  }

  void signOut([Problem? reason]) {
    timeout?.cancel();
    Navigator.of(context).popUntil((route) => route.isFirst);
    final old = api;
    setState(() {
      api = null;
      apps = [];
      problem = reason;
      password.clear();
    });
    if (old != null) unawaited(old.signOut());
  }

  Future<void> connect() async {
    if (busy || !validateAndFocus(form)) return;
    setState(() {
      busy = true;
      problem = null;
    });
    ConsoleApi? client;
    Problem? failure;
    try {
      client = widget.makeApi(AppControlEndpoint(url.text, key.text));
      final allowed = await client.signIn(email.text, password.text);
      if (!mounted) {
        unawaited(client.signOut());
        return;
      }
      apps = allowed;
      api = client;
      timeout = Timer(
        client.expiresAt!.difference(DateTime.now()),
        () => signOut(Problem.expired),
      );
    } on Problem catch (error) {
      failure = error;
    } on FormatException {
      failure = Problem.unavailable;
    }
    if (failure != null && client != null) unawaited(client.signOut());
    if (!mounted) return;
    setState(() {
      password.clear();
      busy = false;
      problem = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (api != null) return Workspace(api: api!, apps: apps, signOut: signOut);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final wide =
              box.maxWidth >= 900 && box.maxHeight >= 560 && !context.largeText;
          final fields = Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!wide) ...[
                  const Align(alignment: Alignment.centerLeft, child: Mark()),
                  const SizedBox(height: 20),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    context.tr(
                      'Sign in to App Control',
                      'Connexion à App Control',
                    ),
                    style: context.type.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    'Use the Supabase project that hosts your apps.',
                    'Utilise le projet Supabase de tes applications.',
                  ),
                  style: context.type.bodyLarge?.copyWith(color: muted),
                ),
                const SizedBox(height: 28),
                field(
                  url,
                  context.tr('Project URL', 'URL du projet'),
                  Icons.dns_outlined,
                ),
                field(
                  key,
                  context.tr('Publishable key', 'Clé publiable'),
                  Icons.key_rounded,
                ),
                const Divider(height: 28),
                field(
                  email,
                  context.tr('Email address', 'Adresse e-mail'),
                  Icons.mail_outline_rounded,
                ),
                field(
                  password,
                  context.tr('Password', 'Mot de passe'),
                  Icons.lock_outline_rounded,
                ),
                if (problem != null) ...[
                  StatusLine(context.problem(problem!), warning: true),
                  const SizedBox(height: 16),
                ],
                const SizedBox(height: 4),
                FilledButton(
                  onPressed: busy ? null : connect,
                  child: Text(
                    busy
                        ? context.tr('Signing in…', 'Connexion…')
                        : context.tr('Sign in', 'Se connecter'),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  context.tr(
                    'The session stays in memory until you sign out, close the app or the token expires.',
                    'La session reste en mémoire jusqu’à la déconnexion, la fermeture ou l’expiration du jeton.',
                  ),
                  style: context.type.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                SizedBox(
                  width: (box.maxWidth * .38).clamp(320, 530),
                  child: ColoredBox(
                    color: ink,
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Mark(),
                                SizedBox(width: 12),
                                Text(
                                  'ARKANODE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    letterSpacing: 2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            const Text(
                              'App Control',
                              style: TextStyle(
                                fontSize: 38,
                                height: 1.1,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              context.tr(
                                'Review updates, maintenance and announcements before they reach your users.',
                                'Vérifie les mises à jour, les maintenances et les annonces avant leur diffusion.',
                              ),
                              style: const TextStyle(
                                color: Color(0xffc6dddc),
                                fontSize: 17,
                                height: 1.5,
                              ),
                            ),
                            const Spacer(),
                            const Text(
                              'V1.0   /   macOS',
                              style: TextStyle(color: mint, letterSpacing: 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 416),
                      child: fields,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget field(FormInput controller, String label, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      focusNode: controller.focus,
      enabled: !busy,
      obscureText: controller == password,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: controller == password
          ? TextInputAction.done
          : TextInputAction.next,
      onFieldSubmitted: controller == password ? (_) => connect() : null,
      validator: (s) => s == null || s.trim().isEmpty
          ? context.tr('Required', 'Champ obligatoire')
          : null,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
      ),
    ),
  );
}
