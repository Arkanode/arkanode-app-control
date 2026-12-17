import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'design.dart';
import 'model.dart';

String decisionLabel(BuildContext context, DecisionKind kind) => switch (kind) {
  DecisionKind.allow => context.tr('Normal access', 'Accès normal'),
  DecisionKind.requiredUpdate => context.tr(
    'Update required',
    'Mise à jour requise',
  ),
  DecisionKind.recommendedUpdate => context.tr(
    'Update recommended',
    'Mise à jour conseillée',
  ),
  DecisionKind.maintenance => 'Maintenance',
  DecisionKind.message => context.tr('In-app message', 'Annonce'),
  DecisionKind.whatsNew => context.tr('What’s New', 'Nouveautés'),
};

class Preview extends StatefulWidget {
  const Preview({
    super.key,
    required this.change,
    required this.snapshot,
    this.validLanguages = true,
  });
  final bool validLanguages;
  final Change change;
  final Snapshot snapshot;
  @override
  State<Preview> createState() => _PreviewState();
}

class _PreviewState extends State<Preview> {
  late final installedCtl = TextEditingController(
    text: _defaultBuild().toString(),
  );
  final time = TextEditingController();
  String language = '';
  bool upgrade = false;

  int _defaultBuild() {
    final key = widget.change.item;
    if (key.feature == ControlFeature.notes && key.build > 0) return key.build;
    final target =
        widget.change.value?['latest_build'] ??
        widget
            .snapshot[(feature: ControlFeature.update, build: 0)]
            ?.value?['latest_build'];
    return target is int && target > 1 ? target - 1 : 145;
  }

  @override
  void didUpdateWidget(Preview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.change.item.feature == ControlFeature.notes &&
        widget.change.item.build != oldWidget.change.item.build &&
        widget.change.item.build > 0) {
      installedCtl.text = widget.change.item.build.toString();
    }
  }

  @override
  void dispose() {
    installedCtl.dispose();
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final requested = language.trim().isEmpty
        ? Localizations.localeOf(context).toLanguageTag()
        : canonicalContentLocale(language);
    final number = buildNumber(installedCtl.text);
    final at = time.text.trim().isEmpty ? DateTime.now() : localDate(time.text);
    AppDecision? proposed;
    AppDecision? current;
    if (widget.validLanguages &&
        number != null &&
        at != null &&
        widget.change.valid(DateTime.now())) {
      try {
        current = widget.change.preview(
          widget.snapshot,
          build: number,
          upgrade: upgrade,
          time: at,
          proposed: false,
        );
        proposed = widget.change.preview(
          widget.snapshot,
          build: number,
          upgrade: upgrade,
          time: at,
          proposed: true,
        );
      } on FormatException {
        proposed = null;
      }
    }
    return Sheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.visibility_outlined, size: 20, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    context.tr('User preview', 'Aperçu utilisateur'),
                    style: context.type.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Assumes no deferral or prior dismissal.',
              'Sans report ni annonce déjà fermée.',
            ),
            style: context.type.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: installedCtl,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: context.tr('Installed build', 'Build installé'),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: time,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: context.tr('Local time', 'Heure locale'),
              helperText: context.tr(
                'Leave blank for now.',
                'Vide pour l’heure actuelle.',
              ),
              hintText: 'YYYY-MM-DD HH:mm',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (value) => setState(() => language = value),
            autocorrect: false,
            decoration: InputDecoration(
              labelText: context.tr('Preview language', 'Langue de l’aperçu'),
              hintText: 'fr-CA',
              helperText: context.tr(
                'Defaults to the console language.',
                'Langue de la console par défaut.',
              ),
              errorText: requested == null
                  ? context.tr(
                      'Use a code like en, fr-CA or zh-Hant.',
                      'Utilise un code comme en, fr-CA ou zh-Hant.',
                    )
                  : null,
            ),
          ),
          CheckboxListTile(
            value: upgrade,
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (v) => setState(() => upgrade = v!),
            title: Text(
              context.tr('Upgraded to this build', 'Après mise à jour'),
            ),
            subtitle: Text(
              upgrade
                  ? context.tr('Notes are pending', 'Notes en attente')
                  : context.tr('Fresh installation', 'Nouvelle installation'),
            ),
          ),
          const SizedBox(height: 8),
          if (proposed == null || current == null || requested == null)
            StatusLine(
              context.tr(
                'Complete the fields and check the preview date and build.',
                'Complète les champs et vérifie la date et le build de l’aperçu.',
              ),
            )
          else ...[
            Text(
              '${context.tr('Current', 'Actuel')} · ${decisionLabel(context, current.kind)}',
              style: context.type.bodyMedium?.copyWith(color: muted),
            ),
            const SizedBox(height: 10),
            _Outcome(proposed, requested),
          ],
        ],
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome(this.decision, this.language);
  final AppDecision decision;
  final String language;
  @override
  Widget build(BuildContext context) {
    final content = decision.contentFor(language);
    final detail = switch (content) {
      null => null,
      UpdatePolicy p => p.message,
      Maintenance m => m.message,
      Announcement a => '${a.title}\n${a.body}',
      ReleaseNotes n => '${n.title}\n${n.body}',
    };
    final metadata = switch (content) {
      null => context.tr('No prompt', 'Aucun écran'),
      UpdatePolicy p => 'Version ${p.latestVersion}',
      Maintenance m => stamp(m.endsAt),
      Announcement a =>
        a.style == MessageStyle.banner
            ? context.tr('Banner', 'Bandeau')
            : context.tr('Dialog', 'Dialogue'),
      ReleaseNotes() => null,
    };
    final locale = content?.locale;
    final resolved = locale ?? context.tr('Original', 'Original');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                decision.blocksAccess ? Icons.lock_outline : Icons.phone_iphone,
                size: 16,
                color: mint,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('After publishing', 'Après publication'),
                  style: context.type.labelMedium?.copyWith(color: mint),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            decisionLabel(context, decision.kind),
            style: context.type.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          if (metadata != null)
            Text(
              metadata,
              style: context.type.bodyMedium?.copyWith(color: Colors.white),
            ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              locale == language
                  ? context.tr('Language · $resolved', 'Langue · $resolved')
                  : context.tr(
                      'Fallback for $language · $resolved',
                      'Repli pour $language · $resolved',
                    ),
              style: context.type.labelMedium?.copyWith(color: mint),
            ),
            const SizedBox(height: 4),
            AppControlText(
              detail,
              locale: locale,
              style: context.type.bodyMedium?.copyWith(
                color: const Color(0xffe2efee),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ValueDiff extends StatelessWidget {
  const ValueDiff({
    super.key,
    required this.left,
    required this.right,
    required this.leftLabel,
    required this.rightLabel,
  });
  final Json? left, right;
  final String leftLabel, rightLabel;

  @override
  Widget build(BuildContext context) {
    Json fields(Json? data) =>
        {...?data, ...translatedFields(data)}..remove('translations');
    final before = fields(left);
    final after = fields(right);
    final compact =
        MediaQuery.sizeOf(context).width < 620 ||
        MediaQuery.textScalerOf(context).scale(16) > 22;
    Widget value(Json data, String key, String side) {
      final v = data[key];
      final locale = key.contains('.')
          ? key.split('.').first
          : const ['message', 'title', 'body'].contains(key)
          ? data['default_locale'] as String?
          : null;
      final text = switch ((key, v)) {
        ('ends_at', final String date) => stamp(DateTime.parse(date)),
        ('presentation', 'banner') => context.tr('Banner', 'Bandeau'),
        ('presentation', 'dialog') => context.tr('Dialog', 'Dialogue'),
        _ => v?.toString() ?? '—',
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact)
            Text(side, style: context.type.labelMedium?.copyWith(color: muted)),
          Semantics(
            container: true,
            label: compact ? null : side,
            child: AppControlText(
              text,
              locale: v == null ? null : locale,
              style: context.type.bodyMedium,
            ),
          ),
        ],
      );
    }

    Widget row(Widget a, Widget b) => compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [a, const SizedBox(height: 6), b],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact)
          row(
            Text(leftLabel, style: context.type.titleSmall),
            Text(rightLabel, style: context.type.titleSmall),
          ),
        for (final key in {...before.keys, ...after.keys}) ...[
          const Divider(height: 18),
          Text(
            [
              if (key.contains('.')) key.split('.').first,
              context.field(key.split('.').last),
              if (before[key] != after[key]) context.tr('Changed', 'Modifié'),
            ].join(' · '),
            style: context.type.labelMedium?.copyWith(
              color: before[key] != after[key] ? accent : muted,
            ),
          ),
          const SizedBox(height: 4),
          row(value(before, key, leftLabel), value(after, key, rightLabel)),
        ],
      ],
    );
  }
}

Future<bool> reviewChange(
  BuildContext context,
  Target target,
  Snapshot snapshot,
  Change change,
  Uri origin,
) async {
  final old = snapshot[change.item];
  final translationOnly = change.translationOnly(old?.value);
  bool confirmed = false;
  final restore = change.restore;
  final removing = change.value == null;
  final action = restore != null
      ? context.tr('Restore', 'Restaurer')
      : removing
      ? context.tr('Withdraw', 'Retirer')
      : context.tr('Publish', 'Publier');
  return await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            scrollable: true,
            title: Text(
              context.tr('Review change', 'Vérifier la modification'),
            ),
            content: SizedBox(
              width: 560,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ProjectLabel(origin),
                  const SizedBox(height: 16),
                  Text(
                    '${target.app}  /  ${platformTitle(target.platform)}',
                    style: context.type.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${context.section(change.item.feature)}${change.item.build > 0 ? ' · Build ${change.item.build}' : ''}',
                  ),
                  const SizedBox(height: 14),
                  if (restore != null)
                    StatusLine(
                      context.tr(
                        'Apply revision #$restore as a new change. Other items will stay as they are.',
                        'La révision nº $restore sera appliquée comme une nouvelle modification. Les autres réglages seront conservés.',
                      ),
                    ),
                  if (removing)
                    StatusLine(
                      context.tr(
                        'This removes the published item.',
                        'Le contenu publié sera retiré.',
                      ),
                      warning: true,
                    ),
                  if (change.interrupts)
                    StatusLine(
                      context.tr(
                        'This change can block access on the selected platform.',
                        'Cette modification peut bloquer l’accès sur la plateforme choisie.',
                      ),
                      warning: true,
                    ),
                  if (change.requiresAvailability)
                    CheckboxListTile(
                      value: confirmed,
                      onChanged: (value) => setDialog(() => confirmed = value!),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        context.tr(
                          'I verified that a supported build is available to every targeted device, including staged rollouts.',
                          'J’ai vérifié qu’un build compatible est disponible pour chaque appareil ciblé, y compris en déploiement progressif.',
                        ),
                      ),
                    ),
                  if (change.item.feature == ControlFeature.message &&
                      !removing &&
                      restore == null)
                    StatusLine(
                      translationOnly
                          ? context.tr(
                              'Only translations changed. People who dismissed this announcement will not see it again.',
                              'Seules les traductions changent. Les personnes qui ont fermé cette annonce ne la reverront pas.',
                            )
                          : context.tr(
                              'A new publication ID will make this announcement eligible again.',
                              'Un nouvel identifiant permettra de réafficher cette annonce.',
                            ),
                    ),
                  const SizedBox(height: 16),
                  ValueDiff(
                    left: old?.value,
                    right: translationOnly
                        ? {
                            ...change.value!,
                            'publication_id': old!.value!['publication_id'],
                          }
                        : change.value,
                    leftLabel:
                        '${context.tr('Current', 'Actuel')} · #${old?.id ?? 0}',
                    rightLabel: context.tr('Proposed', 'Proposition'),
                  ),
                  const SizedBox(height: 16),
                  Preview(change: change, snapshot: snapshot),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.tr('Cancel', 'Annuler')),
              ),
              FilledButton(
                onPressed: change.requiresAvailability && !confirmed
                    ? null
                    : () => Navigator.pop(context, true),
                style: change.interrupts
                    ? FilledButton.styleFrom(backgroundColor: danger)
                    : null,
                child: Text(action),
              ),
            ],
          ),
        ),
      ) ??
      false;
}
