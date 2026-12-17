import 'package:arkanode_app_control/control_core.dart';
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
  const Preview({super.key, required this.change, required this.snapshot});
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
    final number = buildNumber(installedCtl.text);
    final at = time.text.trim().isEmpty ? DateTime.now() : localDate(time.text);
    AppDecision? proposed;
    AppDecision? current;
    if (number != null && at != null && widget.change.valid(DateTime.now())) {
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
                child: Text(
                  context.tr('User preview', 'Aperçu utilisateur'),
                  style: context.type.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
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
              labelText: context.tr(
                'Local time · now if empty',
                'Heure locale · maintenant si vide',
              ),
              hintText: 'YYYY-MM-DD HH:mm',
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
          if (proposed == null || current == null)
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
            _Outcome(proposed),
          ],
        ],
      ),
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome(this.decision);
  final AppDecision decision;
  @override
  Widget build(BuildContext context) {
    final detail = switch (decision.content) {
      null => context.tr('No prompt', 'Aucun écran'),
      UpdatePolicy p => [
        '${context.tr('Version', 'Version')} ${p.latestVersion}',
        ?p.message,
      ].join('\n'),
      Maintenance m => '${m.message}\n${stamp(m.endsAt)}',
      Announcement a => '${a.title} · ${a.style.name}\n${a.body}',
      ReleaseNotes n => '${n.title}\n${n.body}',
    };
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
          Text(
            detail,
            style: context.type.bodyMedium?.copyWith(
              color: const Color(0xffe2efee),
            ),
          ),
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

  String value(Json? data, String key) {
    final v = data?[key];
    if (key == 'ends_at' && v is String) return stamp(DateTime.parse(v));
    return v?.toString() ?? '—';
  }

  @override
  Widget build(BuildContext context) {
    final keys = <String>{...?left?.keys, ...?right?.keys};
    Widget pair(
      String a,
      String b, {
      bool header = false,
      bool changed = false,
    }) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            a,
            style: header
                ? context.type.titleSmall
                : context.type.bodyMedium?.copyWith(color: muted),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            b,
            style: header
                ? context.type.titleSmall
                : context.type.bodyMedium?.copyWith(
                    color: changed ? accent : ink,
                    fontWeight: changed ? FontWeight.w700 : FontWeight.w400,
                  ),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pair(leftLabel, rightLabel, header: true),
        for (final key in keys) ...[
          const Divider(height: 18),
          Text(
            context.field(key),
            style: context.type.labelSmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          pair(
            value(left, key),
            value(right, key),
            changed: left?[key] != right?[key],
          ),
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
            title: Text(
              context.tr('Review change', 'Vérifier la modification'),
            ),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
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
                        onChanged: (value) =>
                            setDialog(() => confirmed = value!),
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
                        context.tr(
                          'A new publication ID will make this announcement eligible again.',
                          'Un nouvel identifiant permettra de réafficher cette annonce.',
                        ),
                      ),
                    const SizedBox(height: 16),
                    ValueDiff(
                      left: old?.value,
                      right: change.value,
                      leftLabel:
                          '${context.tr('Current', 'Actuel')} · #${old?.id ?? 0}',
                      rightLabel: context.tr('Proposed', 'Proposition'),
                    ),
                    const SizedBox(height: 16),
                    Preview(change: change, snapshot: snapshot),
                  ],
                ),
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
