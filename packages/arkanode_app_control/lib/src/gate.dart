import 'dart:async';

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PredictiveBackEvent, SystemUiOverlayStyle;
import 'package:intl/intl.dart' show Bidi;
import 'package:material_ui/material_ui.dart';

import '../control_core.dart';
import 'config.dart';
import 'controller.dart';
import 'notice_scroll_view.dart';

/// Override any default label or provide a complete translation.
class AppControlStrings {
  const AppControlStrings({
    this.checking = 'Checking for updates…',
    this.requiredTitle = 'Update required',
    this.optionalTitle = 'An update is available',
    this.version = 'Version',
    this.requiredBody = 'Install the latest version to continue.',
    this.optionalBody = 'Get the latest improvements and fixes.',
    this.maintenance = 'Back soon',
    this.returnTime = 'Expected return',
    this.storeError = 'Could not open the store. Search for this app in the store or try again.',
    this.offline = 'Could not refresh. Check your connection and try again.',
    this.update = 'Update',
    this.retry = 'Check again',
    this.later = 'Later',
    this.dismiss = 'Dismiss',
    this.whatsNew = 'What’s new',
    this.continueLabel = 'Continue',
    this.contentAndActions = 'Details and actions',
  });
  final String checking,
      requiredTitle,
      optionalTitle,
      version,
      requiredBody,
      optionalBody,
      maintenance,
      returnTime,
      storeError,
      offline,
      update,
      retry,
      later,
      dismiss,
      whatsNew,
      continueLabel,
      contentAndActions;

  static const french = AppControlStrings(
    checking: 'Vérification en cours…',
    requiredTitle: 'Mise à jour requise',
    optionalTitle: 'Une mise à jour est disponible',
    requiredBody: 'Installez la dernière version pour continuer.',
    optionalBody: 'Profitez des dernières améliorations et corrections.',
    maintenance: 'De retour bientôt',
    returnTime: 'Retour prévu',
    storeError: 'Impossible d’ouvrir la boutique. Recherchez l’application dans la boutique ou réessayez.',
    offline: 'Actualisation impossible. Vérifiez votre connexion et réessayez.',
    update: 'Mettre à jour',
    retry: 'Vérifier à nouveau',
    later: 'Plus tard',
    dismiss: 'Fermer',
    whatsNew: 'Nouveautés',
    continueLabel: 'Continuer',
    contentAndActions: 'Détails et actions',
  );
  static AppControlStrings of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'fr'
      ? french
      : const AppControlStrings();
}

final class UpdateViewData {
  UpdateViewData._(
    this.policy,
    AppControlController controller,
    AppDecision captured,
  ) : isRequired = captured.blocksAccess,
      openStore = controller.openStore,
      retry = controller.refresh,
      checking = controller.checking,
      storeFailed = controller.storeFailed,
      unavailable =
          controller.unavailableFeatures.contains(ControlFeature.update) ||
          controller.buildUnavailable,
      defer = captured.blocksAccess
          ? null
          : (() => controller.dismiss(captured));
  final UpdatePolicy policy;
  String get latestVersion => policy.latestVersion;
  String? get message => policy.message;
  final bool isRequired, checking, storeFailed, unavailable;
  final Future<bool> Function() openStore;
  final Future<void> Function() retry;
  final VoidCallback? defer;
}

final class MaintenanceViewData {
  MaintenanceViewData._(this.maintenance, AppControlController controller)
    : retry = controller.refresh,
      checking = controller.checking,
      unavailable = controller.unavailableFeatures.contains(
        ControlFeature.maintenance,
      );
  final Maintenance maintenance;
  String get message => maintenance.message;
  DateTime get endsAt => maintenance.endsAt.toLocal();
  final bool checking, unavailable;
  final Future<void> Function() retry;
}

final class MessageViewData {
  MessageViewData._(this.message, this.dismiss);
  final Announcement message;
  final VoidCallback dismiss;
}

final class WhatsNewViewData {
  WhatsNewViewData._(this.notes, this.dismiss);
  final ReleaseNotes notes;
  final VoidCallback dismiss;
}

/// Install above the Navigator using MaterialApp.builder. One overlay owns
/// presentation. The host subtree remains mounted across all checks.
class AppControlGate extends StatefulWidget {
  const AppControlGate({
    super.key,
    required AppControlConfig this._config,
    required this.child,
    this.updateBuilder,
    this.maintenanceBuilder,
    this.messageBuilder,
    this.whatsNewBuilder,
    this.strings,
    this.contentLocale,
  }) : _controller = null;

  /// Use an existing controller. The owner is responsible for disposal.
  const AppControlGate.controlled({
    super.key,
    required AppControlController this._controller,
    required this.child,
    this.updateBuilder,
    this.maintenanceBuilder,
    this.messageBuilder,
    this.whatsNewBuilder,
    this.strings,
    this.contentLocale,
  }) : _config = null;

  final AppControlConfig? _config;
  final AppControlController? _controller;
  final Widget child;
  final Widget Function(BuildContext, UpdateViewData)? updateBuilder;
  final Widget Function(BuildContext, MaintenanceViewData)? maintenanceBuilder;
  final Widget Function(BuildContext, MessageViewData)? messageBuilder;
  final Widget Function(BuildContext, WhatsNewViewData)? whatsNewBuilder;
  final AppControlStrings? strings;

  /// Override the host locale for published content only, e.g. `fr-CA`.
  final String? contentLocale;

  @override
  State<AppControlGate> createState() => _GateState();
}

class _GateState extends State<AppControlGate> with WidgetsBindingObserver {
  late AppControlController _controller;
  bool _covered = false;
  FocusNode? _returnFocus;

  void _trackFocus(bool covered) {
    if (_covered == covered) return;
    _covered = covered;
    if (covered) {
      final node = FocusManager.instance.primaryFocus;
      if (node?.context?.findAncestorStateOfType<_GateState>() == this) {
        _returnFocus = node;
      }
      return;
    }
    final previous = _returnFocus;
    _returnFocus = null;
    if (previous == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _covered) return;
      // Deep links can replace the original route while it is covered.
      final host = previous.context;
      if (host != null &&
          host.mounted &&
          previous.canRequestFocus &&
          (ModalRoute.of(host)?.isCurrent ?? true)) {
        previous.requestFocus();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attach();
  }

  void _attach() {
    _controller = widget._controller ?? AppControlController(widget._config!);
    unawaited(_controller.start());
  }

  @override
  void didUpdateWidget(AppControlGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget._controller != oldWidget._controller ||
        (widget._config != null &&
            !_controller.config.sameSetup(widget._config!))) {
      if (oldWidget._controller == null) _controller.dispose();
      _attach();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget._controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    child: widget.child,
    builder: (context, child) {
      final captured = _controller.decision;
      final item = captured.contentFor(
        widget.contentLocale ??
            Localizations.maybeLocaleOf(context)?.toLanguageTag(),
      );
      final strings = widget.strings ?? AppControlStrings.of(context);
      final banner = item is Announcement && item.style == MessageStyle.banner;
      final inline = banner && widget.messageBuilder == null;
      final hidden = !_controller.ready || captured.blocksAccess;
      final modal = hidden || (item != null && !banner);
      _trackFocus(modal);
      return Stack(
        fit: StackFit.expand,
        children: [
          Column(
            // Paint the banner after the navigator so its route cannot hide banner semantics.
            verticalDirection: VerticalDirection.up,
            children: [
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: inline,
                  child: AppControlBackGuard(
                    active: modal,
                    onDismiss: hidden
                        ? null
                        : () => _controller.dismiss(captured),
                    child: ExcludeSemantics(
                      excluding: modal,
                      child: ExcludeFocus(
                        excluding: modal,
                        child: IgnorePointer(
                          ignoring: modal,
                          child: TickerMode(
                            enabled: !hidden,
                            child: Offstage(offstage: hidden, child: child),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (inline)
                Overlay.wrap(child: _overlay(context, captured, item, strings)),
            ],
          ),
          if (!_controller.ready)
            Material(
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: strings.checking,
                ),
              ),
            )
          else if (item != null && !inline) ...[
            if (!hidden && !banner)
              const ModalBarrier(dismissible: false, color: Color(0x70000000)),
            Overlay.wrap(
              key: ValueKey(captured.kind),
              child: Builder(
                builder: (context) {
                  final view = _overlay(context, captured, item, strings);
                  if (banner) return view;
                  return CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape): () {
                        if (!hidden) _controller.dismiss(captured);
                      },
                    },
                    child: FocusScope(autofocus: true, child: view),
                  );
                },
              ),
            ),
          ],
        ],
      );
    },
  );

  Widget _overlay(
    BuildContext context,
    AppDecision captured,
    ControlContent item,
    AppControlStrings s,
  ) {
    void dismiss() => _controller.dismiss(captured);
    switch (item) {
      case UpdatePolicy():
        final data = UpdateViewData._(item, _controller, captured);
        return widget.updateBuilder?.call(context, data) ??
            _Panel(
              scrollLabel: s.contentAndActions,
              fullscreen: data.isRequired,
              icon: Icons.system_update_rounded,
              eyebrow: '${s.version} ${data.latestVersion}',
              title: data.isRequired ? s.requiredTitle : s.optionalTitle,
              bodyLocale: data.message == null ? null : item.locale,
              body:
                  data.message ??
                  (data.isRequired ? s.requiredBody : s.optionalBody),
              error: data.storeFailed
                  ? s.storeError
                  : (data.unavailable ? s.offline : null),
              action: s.update,
              onAction: data.openStore,
              secondary: data.isRequired ? s.retry : s.later,
              onSecondary: data.isRequired
                  ? (data.checking ? null : data.retry)
                  : data.defer,
              checking: data.checking,
              checkingLabel: s.checking,
            );
      case Maintenance():
        final data = MaintenanceViewData._(item, _controller);
        if (widget.maintenanceBuilder != null) {
          return widget.maintenanceBuilder!(context, data);
        }
        final l = MaterialLocalizations.of(context);
        final date = l.formatMediumDate(data.endsAt);
        final time = l.formatTimeOfDay(
          TimeOfDay.fromDateTime(data.endsAt),
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        );
        return _Panel(
          scrollLabel: s.contentAndActions,
          fullscreen: true,
          icon: Icons.schedule_rounded,
          title: s.maintenance,
          bodyLocale: item.locale,
          body: data.message,
          detail: '${s.returnTime} · $date · $time',
          error: data.unavailable ? s.offline : null,
          action: s.retry,
          onAction: data.checking ? null : data.retry,
          checking: data.checking,
          checkingLabel: s.checking,
        );
      case Announcement():
        final data = MessageViewData._(item, dismiss);
        return widget.messageBuilder?.call(context, data) ??
            (item.style == MessageStyle.banner
                ? _Banner(data, s)
                : _Panel(
                    scrollLabel: s.contentAndActions,
                    icon: Icons.campaign_outlined,
                    title: item.title,
                    titleLocale: item.locale,
                    bodyLocale: item.locale,
                    body: item.body,
                    action: s.dismiss,
                    onAction: dismiss,
                  ));
      case ReleaseNotes():
        final view =
            widget.whatsNewBuilder?.call(
              context,
              WhatsNewViewData._(item, dismiss),
            ) ??
            _Panel(
              scrollLabel: s.contentAndActions,
              icon: Icons.auto_awesome_outlined,
              eyebrow: s.whatsNew,
              title: item.title,
              titleLocale: item.locale,
              bodyLocale: item.locale,
              body: item.body,
              action: s.continueLabel,
              onAction: dismiss,
            );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final life = WidgetsBinding.instance.lifecycleState;
          if (mounted &&
              context.mounted &&
              (life == null || life == AppLifecycleState.resumed)) {
            _controller.presented(captured);
          }
        });
        return view;
    }
  }
}

/// Renders published text in its own reading language and direction.
/// A custom builder can pass the content's resolved [ControlContent.locale].
class AppControlText extends StatelessWidget {
  const AppControlText(this.text, {super.key, this.locale, this.style});

  final String text;
  final String? locale;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final tag = canonicalContentLocale(locale);
    if (tag == null) return Text(text, style: style);
    final parts = tag.split('-');
    final language = Locale.fromSubtags(
      languageCode: parts.first,
      scriptCode: parts.length > 1 && parts[1].length == 4 ? parts[1] : null,
      countryCode: parts.length > 1 && parts.last.length != 4
          ? parts.last
          : null,
    );
    return Semantics(
      localeForSubtree: language,
      child: Text(
        text,
        locale: language,
        textDirection: Bidi.isRtlLanguage(tag)
            ? TextDirection.rtl
            : TextDirection.ltr,
        style: style,
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.scrollLabel,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.fullscreen = false,
    this.eyebrow,
    this.detail,
    this.error,
    this.secondary,
    this.onSecondary,
    this.checking = false,
    this.checkingLabel,
    this.titleLocale,
    this.bodyLocale,
  });
  final IconData icon;
  final bool fullscreen, checking;
  final String? eyebrow, detail, error, secondary, checkingLabel;
  final String title, body, action, scrollLabel;
  final String? titleLocale, bodyLocale;
  final VoidCallback? onAction, onSecondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final panel = LayoutBuilder(
      builder: (context, box) {
        final padding = fullscreen ? 24.0 : 20.0;
        return NoticeScrollView(
          label: scrollLabel,
          padding: EdgeInsets.all(padding),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: fullscreen
                  ? (box.maxHeight - 2 * padding).clamp(0, double.infinity)
                  : 0,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: fullscreen ? 48 : 4),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Icon(
                          icon,
                          color: colors.onPrimaryContainer,
                          size: fullscreen ? 40 : 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (eyebrow != null) ...[
                      Text(
                        eyebrow!,
                        style: text.labelLarge?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Semantics(
                      header: true,
                      namesRoute: true,
                      child: AppControlText(
                        title,
                        locale: titleLocale,
                        style:
                            (fullscreen
                                    ? text.headlineLarge
                                    : text.headlineSmall)
                                ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppControlText(
                      body,
                      locale: bodyLocale,
                      style: text.bodyLarge?.copyWith(
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 20),
                      Text(
                        detail!,
                        style: text.titleSmall?.copyWith(color: colors.primary),
                      ),
                    ],
                    const SizedBox(height: 32),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          style: text.bodyMedium?.copyWith(color: colors.error),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (checking) ...[
                      LinearProgressIndicator(semanticsLabel: checkingLabel),
                      const SizedBox(height: 12),
                    ],
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52),
                      ),
                      onPressed: onAction,
                      child: Text(action, textAlign: TextAlign.center),
                    ),
                    if (secondary != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: onSecondary,
                        child: Text(secondary!, textAlign: TextAlign.center),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    final view = fullscreen
        ? Material(
            color: colors.surface,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: panel,
                ),
              ),
            ),
          )
        : SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Material(
                    color: colors.surface,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.circular(28),
                    child: panel,
                  ),
                ),
              ),
            ),
          );
    return Semantics(scopesRoute: true, explicitChildNodes: true, child: view);
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.data, this.strings);
  final MessageViewData data;
  final AppControlStrings strings;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: theme.colorScheme.surface,
        child: SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 560,
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: Material(
                  color: theme.colorScheme.surfaceContainerHigh,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(20),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: NoticeScrollView(
                            label: strings.contentAndActions,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  header: true,
                                  child: AppControlText(
                                    data.message.title,
                                    locale: data.message.locale,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AppControlText(
                                  data.message.body,
                                  locale: data.message.locale,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Tooltip(
                          message: strings.dismiss,
                          excludeFromSemantics: true,
                          child: IconButton(
                            style: IconButton.styleFrom(
                              minimumSize: const Size.square(48),
                            ),
                            onPressed: data.dismiss,
                            icon: Icon(
                              Icons.close_rounded,
                              semanticLabel: strings.dismiss,
                            ),
                          ),
                        ),
                      ],
                    ),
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

/// Routes Android back to a covering view while keeping the host's own
/// navigation state. Hosts using the Dart API may also wrap their navigator.
class AppControlBackGuard extends StatefulWidget {
  const AppControlBackGuard({
    super.key,
    required this.active,
    required this.child,
    this.onDismiss,
  });
  final bool active;
  final Widget child;
  final VoidCallback? onDismiss;
  @override
  State<AppControlBackGuard> createState() => _BackGuardState();
}

class _BackGuardState extends State<AppControlBackGuard>
    with WidgetsBindingObserver {
  bool _hostHandlesBack = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _announce();
  }

  @override
  void didUpdateWidget(AppControlBackGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _announce();
  }

  // Predictive back is resolved before didPopRoute. Advertise the gate to
  // WidgetsApp, then restore the last Navigator notification on dismissal.
  void _announce() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        NavigationNotification(canHandlePop: widget.active || _hostHandlesBack)
            .dispatch(context);
      }
    });
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => widget.active;

  @override
  void handleCommitBackGesture() {
    if (widget.active) widget.onDismiss?.call();
  }

  @override
  Future<bool> didPopRoute() async {
    if (!widget.active) return false;
    widget.onDismiss?.call();
    return true;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<NavigationNotification>(
        onNotification: (event) {
          _hostHandlesBack = event.canHandlePop;
          return widget.active;
        },
        child: widget.child,
      );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
