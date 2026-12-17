import 'dart:async';

import 'package:arkanode_app_control/control_core.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'design.dart';
import 'editor.dart';
import 'model.dart';
import 'review.dart';

class Workspace extends StatefulWidget {
  const Workspace({
    super.key,
    required this.api,
    required this.apps,
    required this.signOut,
  });
  final ConsoleApi api;
  final List<String> apps;
  final void Function([Problem? reason]) signOut;
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  late Target target = (app: widget.apps.first, platform: AppPlatform.ios);
  ControlFeature? section = ControlFeature.update;
  Snapshot? snapshot;
  List<Revision> changes = [];
  bool more = false, busy = false, dirty = false, needsRefresh = false;
  Problem? error;
  String? verified;
  int generation = 0;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final entries = await widget.api.read(target);
    final log = section == null
        ? await widget.api.read(target, history: true)
        : <Revision>[];
    if (!mounted) return;
    snapshot = {for (final r in entries) r.item: r};
    changes = log;
    more = log.length == 50;
    needsRefresh = false;
  }

  void _report(Problem problem) {
    if (!mounted) return;
    if (problem == Problem.denied || problem == Problem.expired) {
      widget.signOut(problem);
    } else {
      error = problem;
    }
  }

  Future<void> _load({bool keep = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      verified = null;
    });
    try {
      await _fetch();
      if (!keep) {
        dirty = false;
        generation++;
      }
    } on Problem catch (problem) {
      _report(problem);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _moreHistory() async {
    if (busy || changes.isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final page = await widget.api.read(
        target,
        history: true,
        before: changes.last.id,
      );
      if (!mounted) return;
      changes.addAll(page);
      more = page.length == 50;
    } on Problem catch (problem) {
      _report(problem);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _change(Target next, ControlFeature? page) async {
    if (busy || (target == next && page == section)) return;
    if (dirty && !await discardDraft(context)) return;
    if (!mounted) return;
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      target = next;
      section = page;
      snapshot = null;
      dirty = false;
      changes = [];
    });
    await _load();
  }

  Future<void> _submit(Change change) async {
    final current = snapshot;
    if (current == null || busy || needsRefresh) return;
    final expected = current[change.item]?.id ?? 0;
    final confirmed = await reviewChange(
      context,
      target,
      current,
      change,
      widget.api.endpoint.base,
    );
    if (!mounted || !confirmed) return;
    if (!change.valid(DateTime.now())) {
      setState(() => error = Problem.invalid);
      return;
    }
    setState(() {
      busy = true;
      error = null;
      verified = null;
    });
    int? revision;
    try {
      revision = await widget.api.publish(
        target,
        change.item,
        expected,
        change.value,
        restore: change.restore,
      );
      if (!mounted) return;
      await _fetch();
      if (!mounted) return;
      final actual = snapshot![change.item];
      if (actual?.id != revision) throw Problem.conflict;
      if (!matchesPublication(change.value, actual!.value)) {
        throw Problem.readback;
      }
      dirty = false;
      generation++;
      verified = context.tr(
        'Revision #$revision verified on ${platformTitle(target.platform)}.',
        'Révision nº $revision vérifiée sur ${platformTitle(target.platform)}.',
      );
    } on Problem catch (problem) {
      if (!mounted) return;
      if (problem == Problem.conflict) {
        needsRefresh = true;
        try {
          await _fetch();
          if (mounted) error = Problem.conflict;
        } on Problem catch (reloadFailure) {
          _report(reloadFailure);
        }
      } else if (problem == Problem.denied || problem == Problem.expired) {
        _report(problem);
      } else {
        needsRefresh = revision != null || problem == Problem.network;
        error = revision == null ? problem : Problem.readback;
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (scroll.hasClients) scroll.jumpTo(0);
      }
    }
  }

  Future<void> _signOut() async {
    if (dirty && !await discardDraft(context)) return;
    if (mounted) widget.signOut();
  }

  String subtitle(BuildContext context) => switch (section) {
    ControlFeature.update => context.tr(
      'Choose which builds to recommend or require.',
      'Définis les builds conseillés et obligatoires.',
    ),
    ControlFeature.maintenance => context.tr(
      'Pause access immediately and set a return time.',
      'Suspends l’accès et définis une heure de retour.',
    ),
    ControlFeature.message => context.tr(
      'Publish one dismissible announcement for this platform.',
      'Publie une annonce pour cette plateforme.',
    ),
    ControlFeature.notes => context.tr(
      'Show release notes once after an upgrade to a specific build.',
      'Affiche les notes une seule fois après une mise à jour.',
    ),
    null => context.tr(
      'Review publications and restore one item at a time.',
      'Examine les publications et restaure un réglage à la fois.',
    ),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide =
              box.maxWidth >= 940 && box.maxHeight >= 500 && !context.largeText;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide) _sidebar(),
              Expanded(
                child: Column(
                  children: [
                    if (wide) _header(true),
                    if (busy)
                      LinearProgressIndicator(
                        minHeight: 2,
                        semanticsLabel: context.tr(
                          'Loading app settings',
                          'Chargement des réglages',
                        ),
                      )
                    else
                      const SizedBox(height: 2),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: scroll,
                        padding: EdgeInsets.all(wide ? 28 : 18),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1120),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!wide) ...[
                                  _header(false),
                                  const SizedBox(height: 16),
                                ],
                                Row(
                                  children: [
                                    Expanded(
                                      child: Semantics(
                                        header: true,
                                        child: Text(
                                          context.section(section),
                                          style: context.type.headlineMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: busy
                                          ? null
                                          : () => _load(keep: dirty),
                                      icon: const Icon(Icons.refresh_rounded),
                                      tooltip: context.tr(
                                        'Refresh',
                                        'Actualiser',
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  subtitle(context),
                                  style: context.type.bodyLarge?.copyWith(
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                if (error != null || verified != null) ...[
                                  StatusLine(
                                    error == null
                                        ? verified!
                                        : context.problem(error!),
                                    warning: error != null,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (needsRefresh || snapshot == null && !busy)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: OutlinedButton(
                                      onPressed: busy
                                          ? null
                                          : () => _load(keep: dirty),
                                      child: Text(
                                        context.tr(
                                          'Reload settings',
                                          'Actualiser les réglages',
                                        ),
                                      ),
                                    ),
                                  ),
                                if (snapshot != null)
                                  AbsorbPointer(
                                    absorbing: busy || needsRefresh,
                                    child: ExcludeFocus(
                                      excluding: busy || needsRefresh,
                                      child: section == null
                                          ? _history()
                                          : Editor(
                                              key: ValueKey(generation),
                                              feature: section!,
                                              snapshot: snapshot!,
                                              onDirty: (value) => dirty = value,
                                              submit: _submit,
                                            ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _sidebar() => Container(
    width: 218,
    color: ink,
    padding: const EdgeInsets.fromLTRB(14, 24, 14, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 8, bottom: 32),
          child: Row(
            children: [
              Mark(size: 36),
              SizedBox(width: 12),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ARKANODE',
                        style: TextStyle(
                          color: mint,
                          letterSpacing: 1.6,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'App Control',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final f in [...ControlFeature.values, null])
                Padding(
                  padding: EdgeInsets.only(bottom: 6, top: f == null ? 20 : 0),
                  child: Material(
                    color: section == f
                        ? const Color(0xff244d50)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      leading: Icon(sectionIcon(f), size: 20),
                      horizontalTitleGap: 12,
                      iconColor: Colors.white70,
                      textColor: Colors.white,
                      selectedColor: mint,
                      selected: section == f,
                      title: Text(
                        context.section(f),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: busy ? null : () => _change(target, f),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: ProjectLabel(widget.api.endpoint.base, dark: true),
        ),
        const Divider(color: Color(0xff38575b), height: 30),
        TextButton.icon(
          onPressed: busy ? null : _signOut,
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            alignment: Alignment.centerLeft,
          ),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: Text(context.tr('Sign out', 'Se déconnecter')),
        ),
      ],
    ),
  );

  Widget _header(bool wide) => Material(
    color: Colors.white,
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!wide) ...[
            Row(
              children: [
                Expanded(child: ProjectLabel(widget.api.endpoint.base)),
                IconButton(
                  onPressed: busy ? null : _signOut,
                  tooltip: context.tr('Sign out', 'Se déconnecter'),
                  icon: const Icon(Icons.logout_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              SizedBox(
                width: wide ? 380 : 420,
                child: Semantics(
                  label: 'Application',
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: target.app,
                      isExpanded: true,
                      items: [
                        for (final app in widget.apps)
                          DropdownMenuItem(
                            value: app,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.apps_rounded,
                                  size: 20,
                                  color: accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    app,
                                    style: context.type.titleMedium,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (app) => _change((
                              app: app!,
                              platform: target.platform,
                            ), section),
                    ),
                  ),
                ),
              ),
              SegmentedButton<AppPlatform>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  selectedBackgroundColor: ink,
                  selectedForegroundColor: Colors.white,
                ),
                segments: [
                  for (final p in AppPlatform.values)
                    ButtonSegment(value: p, label: Text(platformTitle(p))),
                ],
                selected: {target.platform},
                onSelectionChanged: busy
                    ? null
                    : (set) => _change((
                        app: target.app,
                        platform: set.first,
                      ), section),
              ),
            ],
          ),
          if (!wide) ...[
            const SizedBox(height: 10),
            Wrap(
              runSpacing: 6,
              spacing: 8,
              children: [
                for (final f in [...ControlFeature.values, null])
                  ChoiceChip(
                    label: Text(context.section(f)),
                    selected: f == section,
                    onSelected: busy ? null : (_) => _change(target, f),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );

  Widget _history() {
    if (changes.isEmpty) {
      return StatusLine(
        context.tr(
          'Nothing has been published on this platform.',
          'Aucune publication sur cette plateforme.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final revision in changes) ...[
          _historyRow(revision),
          const SizedBox(height: 12),
        ],
        if (more)
          OutlinedButton(
            onPressed: _moreHistory,
            child: Text(
              context.tr(
                'Load older changes',
                'Charger les modifications précédentes',
              ),
            ),
          ),
      ],
    );
  }

  Widget _historyRow(Revision revision) {
    final item = revision.item;
    final change = Change(item, revision.value, restore: revision.id);
    final current = snapshot![item];
    final removed = revision.value == null;
    final title =
        context.section(item.feature) +
        (item.build == 0 ? '' : ' · Build ${item.build}');
    final origin = revision.restoredFrom != null
        ? context.tr(
            'Restored #${revision.restoredFrom}',
            'Restauration nº ${revision.restoredFrom}',
          )
        : removed
        ? context.tr('Withdrawn', 'Retrait')
        : context.tr('Published', 'Publication');
    return Sheet(
      padding: 0,
      child: Material(
        color: Colors.transparent,
        child: ExpansionTile(
          key: ValueKey(revision.id),
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(sectionIcon(item.feature), color: accent),
          title: Text(
            '#${revision.id}  ·  $title',
            style: context.type.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text('$origin  ·  ${stamp(revision.changed!)}'),
          childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(
              '${context.tr('Actor', 'Auteur')} · ${revision.actor}',
              style: context.type.bodySmall,
            ),
            const Divider(height: 28),
            ValueDiff(
              left: revision.before,
              right: revision.value,
              leftLabel: context.tr('Before', 'Avant'),
              rightLabel: context.tr('After', 'Après'),
            ),
            const SizedBox(height: 16),
            if (current?.id == revision.id)
              StatusLine(context.tr('Current revision', 'Révision actuelle'))
            else if (!change.valid(DateTime.now()))
              StatusLine(
                context.tr(
                  'This window has expired. Publish a new deadline instead.',
                  'La date de retour est dépassée. Publie une nouvelle échéance.',
                ),
                warning: true,
              )
            else if (!removed || current?.value != null)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.restore_rounded),
                  onPressed: () => _submit(change),
                  label: Text(
                    context.tr('Review restore', 'Vérifier la restauration'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

bool matchesPublication(Json? proposal, Json? saved) {
  if (proposal == null || saved == null) return proposal == saved;
  if (!sameTranslations(proposal, saved)) return false;
  for (final entry in proposal.entries) {
    if (entry.key == 'translations') continue;
    if (entry.key == 'ends_at') {
      if (DateTime.tryParse(entry.value.toString()) !=
          DateTime.tryParse(saved[entry.key].toString())) {
        return false;
      }
    } else if (entry.value != saved[entry.key]) {
      return false;
    }
  }
  return true;
}
