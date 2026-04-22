import 'package:flutter/material.dart';

/// A two-pane split with a draggable divider.
///
/// [fraction] is the fraction of the available main-axis length occupied by
/// the first child. [minFirst]/[minSecond] clamp the drag in logical pixels.
class SplitView extends StatefulWidget {
  final Axis axis;
  final Widget first;
  final Widget second;
  final double initialFraction;
  final double minFirst;
  final double minSecond;
  final ValueChanged<double>? onFractionChanged;

  const SplitView({
    super.key,
    required this.first,
    required this.second,
    this.axis = Axis.horizontal,
    this.initialFraction = 0.5,
    this.minFirst = 120,
    this.minSecond = 120,
    this.onFractionChanged,
  });

  @override
  State<SplitView> createState() => _SplitViewState();
}

class _SplitViewState extends State<SplitView> {
  late double _fraction;

  @override
  void initState() {
    super.initState();
    _fraction = widget.initialFraction;
  }

  @override
  void didUpdateWidget(covariant SplitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFraction != widget.initialFraction) {
      _fraction = widget.initialFraction;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final total = widget.axis == Axis.horizontal
          ? constraints.maxWidth
          : constraints.maxHeight;
      if (!total.isFinite || total <= 0) return const SizedBox.shrink();

      const handle = 6.0;
      final usable = (total - handle).clamp(0.0, double.infinity);
      double firstSize = (_fraction * usable)
          .clamp(widget.minFirst, (usable - widget.minSecond).clamp(widget.minFirst, usable));
      final secondSize = (usable - firstSize).clamp(0.0, usable);

      final children = <Widget>[
        SizedBox(
          width: widget.axis == Axis.horizontal ? firstSize : null,
          height: widget.axis == Axis.vertical ? firstSize : null,
          child: widget.first,
        ),
        _DividerHandle(
          axis: widget.axis,
          thickness: handle,
          onDelta: (delta) {
            setState(() {
              firstSize = (firstSize + delta).clamp(
                widget.minFirst,
                (usable - widget.minSecond).clamp(widget.minFirst, usable),
              );
              _fraction = usable > 0 ? firstSize / usable : _fraction;
            });
            widget.onFractionChanged?.call(_fraction);
          },
        ),
        SizedBox(
          width: widget.axis == Axis.horizontal ? secondSize : null,
          height: widget.axis == Axis.vertical ? secondSize : null,
          child: widget.second,
        ),
      ];

      return widget.axis == Axis.horizontal
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    });
  }
}

class _DividerHandle extends StatefulWidget {
  final Axis axis;
  final double thickness;
  final ValueChanged<double> onDelta;

  const _DividerHandle({
    required this.axis,
    required this.thickness,
    required this.onDelta,
  });

  @override
  State<_DividerHandle> createState() => _DividerHandleState();
}

class _DividerHandleState extends State<_DividerHandle> {
  bool _hover = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cursor = widget.axis == Axis.horizontal
        ? SystemMouseCursors.resizeColumn
        : SystemMouseCursors.resizeRow;

    final active = _hover || _dragging;
    final color = active ? theme.colorScheme.primary.withValues(alpha: 0.35) : theme.dividerColor;

    return MouseRegion(
      cursor: cursor,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: widget.axis == Axis.horizontal ? (_) => setState(() => _dragging = true) : null,
        onHorizontalDragEnd: widget.axis == Axis.horizontal ? (_) => setState(() => _dragging = false) : null,
        onHorizontalDragUpdate: widget.axis == Axis.horizontal
            ? (d) => widget.onDelta(d.delta.dx)
            : null,
        onVerticalDragStart: widget.axis == Axis.vertical ? (_) => setState(() => _dragging = true) : null,
        onVerticalDragEnd: widget.axis == Axis.vertical ? (_) => setState(() => _dragging = false) : null,
        onVerticalDragUpdate: widget.axis == Axis.vertical
            ? (d) => widget.onDelta(d.delta.dy)
            : null,
        child: SizedBox(
          width: widget.axis == Axis.horizontal ? widget.thickness : null,
          height: widget.axis == Axis.vertical ? widget.thickness : null,
          child: Center(
            child: Container(
              width: widget.axis == Axis.horizontal ? 1 : double.infinity,
              height: widget.axis == Axis.vertical ? 1 : double.infinity,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
