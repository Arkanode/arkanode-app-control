import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:material_ui/material_ui.dart';

/// These host-owned widgets can be mixed independently with the SDK views.
Widget customGate(AppControlController controller, Widget child) =>
    AppControlGate.controlled(
      controller: controller,
      updateBuilder: (_, data) => HostNotice(
        blocking: data.isRequired,
        title: 'Version ${data.latestVersion}',
        body: data.message ?? 'An update is available.',
        primary: 'Update',
        onPrimary: data.openStore,
        secondary: data.isRequired ? 'Check again' : 'Later',
        onSecondary: data.defer ?? data.retry,
        error: data.storeFailed
            ? 'The store is unavailable.'
            : data.unavailable
            ? 'Unable to refresh.'
            : null,
      ),
      maintenanceBuilder: (_, data) => HostNotice(
        blocking: true,
        title: 'Back soon',
        body: '${data.message}\n\nReturn · ${localTime(data.endsAt)}',
        primary: 'Check again',
        onPrimary: data.retry,
        error: data.unavailable ? 'Unable to refresh.' : null,
      ),
      messageBuilder: (_, data) => HostNotice(
        title: data.message.title,
        body: data.message.body,
        primary: 'Dismiss',
        onPrimary: data.dismiss,
        banner: data.message.style == MessageStyle.banner,
      ),
      whatsNewBuilder: (_, data) => HostNotice(
        title: data.notes.title,
        body: data.notes.body,
        primary: 'Continue',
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
      final decision = controller.decision;
      final data = decision.content;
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
            const Material(
              child: Center(
                child: CircularProgressIndicator(semanticsLabel: 'Checking…'),
              ),
            )
          else if (data != null) ...[
            if (!block && !banner)
              const ModalBarrier(dismissible: false, color: Color(0x70000000)),
            switch (data) {
              UpdatePolicy() => HostNotice(
                blocking: block,
                title: 'Version ${data.latestVersion}',
                body: data.message ?? 'An update is available.',
                primary: 'Update',
                onPrimary: controller.openStore,
                secondary: block ? 'Check again' : 'Later',
                onSecondary: block ? controller.refresh : close,
                error: controller.storeFailed
                    ? 'The store is unavailable.'
                    : null,
              ),
              Maintenance() => HostNotice(
                blocking: true,
                title: 'Back soon',
                body: '${data.message}\n\nReturn · ${localTime(data.endsAt)}',
                primary: 'Check again',
                onPrimary: controller.refresh,
              ),
              Announcement() => HostNotice(
                title: data.title,
                body: data.body,
                banner: banner,
                primary: 'Dismiss',
                onPrimary: close,
              ),
              ReleaseNotes() => HostNotice(
                title: data.title,
                body: data.body,
                primary: 'Continue',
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
    this.secondary,
    this.onSecondary,
    this.error,
    this.banner = false,
    this.blocking = false,
  });
  final String title, body, primary;
  final String? secondary, error;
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
                      child: Text(
                        title,
                        style: text.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      body,
                      style: text.bodyLarge?.copyWith(
                        color: const Color(0xffdaf1f0),
                      ),
                    ),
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
