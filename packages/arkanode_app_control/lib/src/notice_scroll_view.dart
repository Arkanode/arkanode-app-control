import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// On iOS the native scroll element needs its own name. An outer Semantics
/// widget labels a separate element (flutter/flutter#99011).
class NoticeScrollView extends StatelessWidget {
  const NoticeScrollView({
    super.key,
    required this.label,
    required this.padding,
    required this.child,
  });
  final String label;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return SingleChildScrollView(padding: padding, child: child);
    }
    return Scrollable(
      // Supply the scroll semantics below, keeping every child accessible.
      excludeFromSemantics: true,
      viewportBuilder: (context, offset) => _ScrollRegion(
        label,
        Directionality.of(context),
        offset as ScrollPosition,
        child: ShrinkWrappingViewport(
          offset: offset,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(padding: padding, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrollRegion extends SingleChildRenderObjectWidget {
  const _ScrollRegion(
    this.label,
    this.direction,
    this.position, {
    required super.child,
  });
  final String label;
  final TextDirection direction;
  final ScrollPosition position;

  @override
  _RenderScrollRegion createRenderObject(BuildContext context) =>
      _RenderScrollRegion(this);
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScrollRegion renderObject,
  ) => renderObject.update(this);
}

class _RenderScrollRegion extends RenderProxyBox {
  _RenderScrollRegion(this.region);
  _ScrollRegion region;

  void update(_ScrollRegion next) {
    if (attached) region.position.removeListener(markNeedsSemanticsUpdate);
    region = next;
    if (attached) region.position.addListener(markNeedsSemanticsUpdate);
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    region.position.addListener(markNeedsSemanticsUpdate);
  }

  @override
  void detach() {
    region.position.removeListener(markNeedsSemanticsUpdate);
    super.detach();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..explicitChildNodes = true;
    final p = region.position;
    if (!p.hasContentDimensions || p.maxScrollExtent <= p.minScrollExtent) {
      return;
    }
    void go(double y) =>
        p.jumpTo(y.clamp(p.minScrollExtent, p.maxScrollExtent).toDouble());
    config
      ..label = region.label
      ..textDirection = region.direction
      ..hasImplicitScrolling = true
      ..scrollPosition = p.pixels
      ..scrollExtentMin = p.minScrollExtent
      ..scrollExtentMax = p.maxScrollExtent
      ..onScrollToOffset = (offset) => go(offset.dy);
    if (p.extentAfter > 0) {
      config.onScrollUp = () => go(p.pixels + p.viewportDimension * .8);
    }
    if (p.extentBefore > 0) {
      config.onScrollDown = () => go(p.pixels - p.viewportDimension * .8);
    }
  }
}
