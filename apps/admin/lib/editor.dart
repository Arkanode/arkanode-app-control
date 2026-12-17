import 'dart:async';

import 'package:arkanode_app_control/control_core.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'design.dart';
import 'model.dart';
import 'review.dart';

class Editor extends StatefulWidget {
  const Editor({
    super.key,
    required this.feature,
    required this.snapshot,
    required this.submit,
    required this.onDirty,
  });
  final ControlFeature feature;
  final Snapshot snapshot;
  final Future<void> Function(Change) submit;
  final ValueChanged<bool> onDirty;
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final form = GlobalKey<FormState>();
  final latest = TextEditingController();
  final minimum = TextEditingController();
  final version = TextEditingController();
  final title = TextEditingController();
  final body = TextEditingController();
  final deadline = TextEditingController();
  final noteBuild = TextEditingController();
  int? selectedNotes;
  String style = 'banner';
  Timer? timer;
  bool dirty = false;
  bool invalid = false;

  ControlFeature get feature => widget.feature;
  List<int> get publishedBuilds =>
      widget.snapshot.entries
          .where(
            (e) =>
                e.key.feature == ControlFeature.notes && e.value.value != null,
          )
          .map((e) => e.key.build)
          .toList()
        ..sort((a, b) => b.compareTo(a));
  Item get item => (
    feature: feature,
    build: feature == ControlFeature.notes
        ? (buildNumber(noteBuild.text) ?? 0)
        : 0,
  );

  @override
  void initState() {
    super.initState();
    if (feature == ControlFeature.notes && publishedBuilds.isNotEmpty) {
      selectedNotes = publishedBuilds.first;
    }
    _load();
    if (feature == ControlFeature.maintenance) {
      timer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => setState(() {}),
      );
    }
  }

  void _load() {
    noteBuild.text = selectedNotes?.toString() ?? '';
    final data = widget.snapshot[item]?.value;
    version.text = data?['latest_version'] ?? '';
    latest.text = (data?['latest_build'] ?? '').toString();
    minimum.text = (data?['min_build'] ?? '').toString();
    body.text = data?['body'] ?? data?['message'] ?? '';
    title.text = data?['title'] ?? '';
    style = data?['presentation'] ?? 'banner';
    if (data?['ends_at'] != null) {
      deadline.text = stamp(DateTime.parse(data!['ends_at']));
    }
    dirty = false;
    invalid = false;
  }

  void _changed() {
    widget.onDirty(true);
    setState(() {
      dirty = true;
      invalid = false;
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    for (final c in [
      latest,
      minimum,
      version,
      title,
      body,
      deadline,
      noteBuild,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Change get draft => Change(item, switch (feature) {
    ControlFeature.update => {
      'latest_version': version.text.trim(),
      'latest_build': buildNumber(latest.text),
      'min_build': minimum.text.trim().isEmpty
          ? null
          : (buildNumber(minimum.text) ?? 0),
      'message': body.text.trim().isEmpty ? null : body.text.trim(),
    },
    ControlFeature.maintenance => {
      'message': body.text.trim(),
      'ends_at': localDate(deadline.text)?.toUtc().toIso8601String(),
    },
    ControlFeature.message => {
      'title': title.text.trim(),
      'body': body.text.trim(),
      'presentation': style,
    },
    ControlFeature.notes => {
      'title': title.text.trim(),
      'body': body.text.trim(),
    },
  });

  bool get collision =>
      feature == ControlFeature.notes &&
      selectedNotes == null &&
      publishedBuilds.contains(item.build);

  void review() {
    final change = draft;
    if (!form.currentState!.validate() ||
        collision ||
        !change.valid(DateTime.now())) {
      setState(() => invalid = true);
      return;
    }
    widget.submit(change);
  }

  Widget input(
    TextEditingController c,
    String label, {
    bool number = false,
    bool optional = false,
    String? hint,
    int lines = 1,
    int? maxLength,
    bool readOnly = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: c,
        minLines: lines,
        maxLines: lines == 1 ? 1 : lines + 4,
        readOnly: readOnly,
        maxLength: maxLength,
        textInputAction: lines == 1
            ? TextInputAction.next
            : TextInputAction.newline,
        keyboardType: number
            ? TextInputType.number
            : lines > 1
            ? TextInputType.multiline
            : TextInputType.text,
        onChanged: (_) => _changed(),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: lines > 1,
          counterText: lines == 1 ? '' : null,
        ),
        validator: (text) {
          final s = text?.trim() ?? '';
          if (s.isEmpty) {
            return optional
                ? null
                : context.tr('Required', 'Champ obligatoire');
          }
          final n = buildNumber(s);
          if (number && n == null) {
            return context.tr(
              'Use a positive integer',
              'Entier positif requis',
            );
          }
          if (c == minimum && n! > (buildNumber(latest.text) ?? 0)) {
            return context.tr('Above latest build', 'Dépasse le dernier build');
          }
          if (c == deadline &&
              !(localDate(s)?.isAfter(DateTime.now()) ?? false)) {
            return context.tr(
              'Enter a future local time',
              'Indique une date future',
            );
          }
          if (c == noteBuild && collision) {
            return context.tr(
              'Select this build above to edit it',
              'Sélectionne le build existant',
            );
          }
          return null;
        },
      ),
    );
  }

  List<Widget> updateFields() {
    final required = requiresLatest(latest.text, minimum.text);
    return [
      input(
        version,
        context.field('latest_version'),
        maxLength: 80,
        hint: '1.5.0',
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: input(
              latest,
              context.field('latest_build'),
              number: true,
              hint: '150',
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: input(
              minimum,
              context.field('min_build'),
              number: true,
              optional: true,
              hint: context.tr('Optional', 'Facultatif'),
            ),
          ),
        ],
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(context.tr('Require this version', 'Exiger cette version')),
        subtitle: Text(
          context.tr(
            'An empty minimum makes every update optional.',
            'Sans minimum, toutes les mises à jour restent facultatives.',
          ),
        ),
        value: required,
        onChanged: buildNumber(latest.text) == null
            ? null
            : (checked) {
                minimum.text = checked! ? latest.text.trim() : '';
                _changed();
              },
      ),
      const SizedBox(height: 12),
      input(
        body,
        context.tr('Message · optional', 'Message · facultatif'),
        lines: 3,
        maxLength: 4000,
        optional: true,
      ),
    ];
  }

  List<Widget> maintenanceFields() {
    final current = widget.snapshot[item]?.value;
    final remaining = current == null
        ? null
        : DateTime.parse(current['ends_at']).difference(DateTime.now());
    return [
      if (remaining != null) ...[
        StatusLine(
          remaining.isNegative
              ? context.tr('Window expired', 'Maintenance terminée')
              : context.tr(
                  'Current window · ${(remaining.inSeconds / 60).ceil()} min remaining',
                  'Maintenance en cours · ${(remaining.inSeconds / 60).ceil()} min restantes',
                ),
        ),
        const SizedBox(height: 16),
      ],
      input(
        body,
        context.tr('Public explanation', 'Explication publique'),
        lines: 3,
        maxLength: 4000,
      ),
      input(deadline, context.field('ends_at'), hint: 'YYYY-MM-DD HH:mm'),
      Wrap(
        spacing: 8,
        children: [
          for (final minutes in [30, 60, 120])
            ActionChip(
              label: Text('+$minutes min'),
              onPressed: () {
                deadline.text = stamp(
                  DateTime.now().add(Duration(minutes: minutes)),
                );
                _changed();
              },
            ),
        ],
      ),
      const SizedBox(height: 20),
    ];
  }

  List<Widget> contentFields() {
    final notes = feature == ControlFeature.notes;
    return [
      if (notes) ...[
        if (publishedBuilds.isNotEmpty) ...[
          InputDecorator(
            decoration: InputDecoration(
              labelText: context.tr('Release', 'Version'),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                isDense: true,
                isExpanded: true,
                value: publishedBuilds.contains(selectedNotes)
                    ? selectedNotes
                    : 0,
                items: [
                  DropdownMenuItem(
                    value: 0,
                    child: Text(context.tr('New release', 'Nouvelle version')),
                  ),
                  for (final build in publishedBuilds)
                    DropdownMenuItem(value: build, child: Text('Build $build')),
                ],
                onChanged: (v) async {
                  if (v == null || v == (selectedNotes ?? 0)) return;
                  if (dirty && !await discardDraft(context)) return;
                  if (!mounted) return;
                  setState(() {
                    selectedNotes = v == 0 ? null : v;
                    _load();
                  });
                  widget.onDirty(false);
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        input(
          noteBuild,
          context.tr('Release build', 'Build de la version'),
          number: true,
          readOnly: selectedNotes != null,
        ),
      ] else ...[
        SegmentedButton<String>(
          segments: [
            ButtonSegment(
              value: 'banner',
              label: Text(context.tr('Banner', 'Bandeau')),
            ),
            ButtonSegment(
              value: 'dialog',
              label: Text(context.tr('Dialog', 'Dialogue')),
            ),
          ],
          selected: {style},
          onSelectionChanged: (v) {
            style = v.first;
            _changed();
          },
        ),
        const SizedBox(height: 20),
      ],
      input(title, context.field('title'), maxLength: 160),
      input(
        body,
        context.field('body'),
        lines: 5,
        maxLength: notes ? 12000 : 4000,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.snapshot[item];
    final published = saved?.value != null && !collision;
    final editor = Sheet(
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    published
                        ? context.tr('Published settings', 'Réglages publiés')
                        : context.tr(
                            'First publication',
                            'Première publication',
                          ),
                    style: context.type.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (saved != null)
                  Text(
                    '#${saved.id}',
                    style: context.type.labelMedium?.copyWith(color: muted),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            ...switch (feature) {
              ControlFeature.update => updateFields(),
              ControlFeature.maintenance => maintenanceFields(),
              _ => contentFields(),
            },
            if (invalid) ...[
              StatusLine(context.problem(Problem.invalid), warning: true),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: review,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(
                    context.tr('Review change', 'Vérifier la modification'),
                  ),
                ),
                if (published)
                  TextButton(
                    onPressed: () => widget.submit(Change(item, null)),
                    style: TextButton.styleFrom(foregroundColor: danger),
                    child: Text(
                      feature == ControlFeature.maintenance
                          ? context.tr(
                              'End maintenance',
                              'Arrêter la maintenance',
                            )
                          : context.tr('Withdraw', 'Retirer'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final preview = Preview(change: draft, snapshot: widget.snapshot);
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 790
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: editor),
                const SizedBox(width: 20),
                Expanded(flex: 4, child: preview),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [editor, const SizedBox(height: 16), preview],
            ),
    );
  }
}

Future<bool> discardDraft(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          context.tr(
            'Discard unsaved changes?',
            'Abandonner les modifications ?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Keep editing', 'Continuer')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Discard', 'Abandonner')),
          ),
        ],
      ),
    ) ??
    false;
