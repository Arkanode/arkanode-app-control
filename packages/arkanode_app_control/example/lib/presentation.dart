import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:material_ui/material_ui.dart';

/// These host-owned widgets can be mixed independently with the SDK views.
Widget customGate(
  AppControlController controller,
  Widget child,
  AppControlStrings labels,
) => AppControlGate.controlled(
  controller: controller,
  updateBuilder: (_, data) => HostNotice(
    blocking: data.isRequired,
    bodyLocale: data.message == null ? null : data.policy.locale,
    title: '${labels.version} ${data.latestVersion}',
    body:
        data.message ??
        (data.isRequired ? labels.requiredTitle : labels.optionalTitle),
    primary: labels.update,
    onPrimary: data.openStore,
    secondary: data.isRequired ? labels.retry : labels.later,
    onSecondary: data.defer ?? data.retry,
    error: data.storeFailed
        ? labels.storeError
        : data.unavailable
        ? labels.offline
        : null,
  ),
  maintenanceBuilder: (_, data) => HostNotice(
    blocking: true,
    bodyLocale: data.maintenance.locale,
    title: labels.maintenance,
    body: data.message,
    detail: '${labels.returnTime} · ${localTime(data.endsAt)}',
    primary: labels.retry,
    onPrimary: data.retry,
    error: data.unavailable ? labels.offline : null,
  ),
  messageBuilder: (_, data) => HostNotice(
    bodyLocale: data.message.locale,
    titleLocale: data.message.locale,
    title: data.message.title,
    body: data.message.body,
    primary: labels.dismiss,
    onPrimary: data.dismiss,
    banner: data.message.style == MessageStyle.banner,
  ),
  whatsNewBuilder: (_, data) => HostNotice(
    bodyLocale: data.notes.locale,
    titleLocale: data.notes.locale,
    title: data.notes.title,
    body: data.notes.body,
    primary: labels.continueLabel,
    onPrimary: data.dismiss,
  ),
  child: child,
);

String localTime(DateTime time) => time.toLocal().toString().split('.').first;

/// Direct API example. The host owns access enforcement, display and reporting.
class DirectGate extends StatelessWidget {
  const DirectGate({super.key, required this.controller, required this.child});
  final AppControlController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    child: child,
    builder: (context, navigator) {
      final labels = AppControlStrings.of(context);
      final decision = controller.decision;
      final data = decision.contentFor(
        Localizations.localeOf(context).toLanguageTag(),
      );
      final block = !controller.ready || decision.blocksAccess;
      final banner = data is Announcement && data.style == MessageStyle.banner;
      final covered = block || (data != null && !banner);
      void close() => controller.dismiss(decision);
      if (controller.ready && data != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final state = WidgetsBinding.instance.lifecycleState;
          if (context.mounted &&
              (state == null || state == AppLifecycleState.resumed)) {
            controller.presented(decision);
          }
        });
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          AppControlBackGuard(
            active: covered,
            onDismiss: block ? null : close,
            child: ExcludeFocus(
              excluding: covered,
              child: ExcludeSemantics(
                excluding: covered,
                child: IgnorePointer(
                  ignoring: covered,
                  child: TickerMode(
                    enabled: !block,
                    child: Offstage(offstage: block, child: navigator),
                  ),
                ),
              ),
            ),
          ),
          if (!controller.ready)
            Material(
              child: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: labels.checking,
                ),
              ),
            )
          else if (data != null) ...[
            if (!block && !banner)
              const ModalBarrier(dismissible: false, color: Color(0x70000000)),
            switch (data) {
              UpdatePolicy() => HostNotice(
                blocking: block,
                bodyLocale: data.message == null ? null : data.locale,
                title: '${labels.version} ${data.latestVersion}',
                body:
                    data.message ??
                    (block ? labels.requiredTitle : labels.optionalTitle),
                primary: labels.update,
                onPrimary: controller.openStore,
                secondary: block ? labels.retry : labels.later,
                onSecondary: block ? controller.refresh : close,
                error: controller.storeFailed
                    ? labels.storeError
                    : controller.buildUnavailable ||
                          controller.unavailableFeatures.contains(
                            ControlFeature.update,
                          )
                    ? labels.offline
                    : null,
              ),
              Maintenance() => HostNotice(
                blocking: true,
                bodyLocale: data.locale,
                title: labels.maintenance,
                body: data.message,
                detail: '${labels.returnTime} · ${localTime(data.endsAt)}',
                primary: labels.retry,
                onPrimary: controller.refresh,
                error:
                    controller.unavailableFeatures.contains(
                      ControlFeature.maintenance,
                    )
                    ? labels.offline
                    : null,
              ),
              Announcement() => HostNotice(
                titleLocale: data.locale,
                bodyLocale: data.locale,
                title: data.title,
                body: data.body,
                banner: banner,
                primary: labels.dismiss,
                onPrimary: close,
              ),
              ReleaseNotes() => HostNotice(
                titleLocale: data.locale,
                bodyLocale: data.locale,
                title: data.title,
                body: data.body,
                primary: labels.continueLabel,
                onPrimary: close,
              ),
            },
          ],
        ],
      );
    },
  );
}

class HostNotice extends StatelessWidget {
  const HostNotice({
    super.key,
    required this.title,
    required this.body,
    required this.primary,
    required this.onPrimary,
    this.titleLocale,
    this.bodyLocale,
    this.detail,
    this.secondary,
    this.onSecondary,
    this.error,
    this.banner = false,
    this.blocking = false,
  });
  final String title, body, primary;
  final String? secondary, error, titleLocale, bodyLocale, detail;
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;
  final bool banner, blocking;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final card = SafeArea(
      child: Align(
        alignment: banner ? Alignment.topCenter : Alignment.center,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 440,
              maxHeight:
                  MediaQuery.sizeOf(context).height * (banner ? 0.48 : 1),
            ),
            child: Material(
              color: const Color(0xff102f35),
              elevation: 6,
              borderRadius: BorderRadius.circular(24),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!banner) ...[
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(
                          Icons.auto_stories_outlined,
                          size: 40,
                          color: Color(0xff91ead6),
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                    Semantics(
                      header: true,
                      child: AppControlText(
                        title,
                        locale: titleLocale,
                        style: text.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppControlText(
                      body,
                      locale: bodyLocale,
                      style: text.bodyLarge?.copyWith(
                        color: const Color(0xffdaf1f0),
                      ),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        detail!,
                        style: text.bodyMedium?.copyWith(
                          color: const Color(0xffdaf1f0),
                        ),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            error!,
                            style: const TextStyle(color: Color(0xffffbba4)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: onPrimary,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xff91ead6),
                        foregroundColor: const Color(0xff102f35),
                        minimumSize: const Size(0, 48),
                      ),
                      child: Text(primary),
                    ),
                    if (onSecondary != null)
                      TextButton(
                        onPressed: onSecondary,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                        ),
                        child: Text(secondary!),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (!blocking) return card;
    return ColoredBox(color: const Color(0xffe6f4f0), child: card);
  }
}
