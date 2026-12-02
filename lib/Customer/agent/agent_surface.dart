import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Explicit UI capabilities. A model cannot grant itself access to other widgets.
enum AgentCapability { click, input, handoff }

class AgentSurface extends StatefulWidget {
  final String name;
  final bool ready, localChoices, primaryList;
  final Map<String, String?>? bookingSelection;
  final Widget child;
  const AgentSurface({
    super.key,
    required this.name,
    required this.child,
    this.bookingSelection,
    this.primaryList = false,
    this.ready = true,
    this.localChoices = false,
  });
  static final Set<AgentSurfaceState> mountedSurfaces = {};
  static AgentSurfaceState? get current {
    final visible = mountedSurfaces.where(
      (s) =>
          s.mounted &&
          ModalRoute.of(s.context)?.isCurrent == true &&
          s.box?.attached == true,
    );
    return visible.isEmpty ? null : visible.last;
  }

  @override
  State<AgentSurface> createState() => AgentSurfaceState();
}

class AgentSurfaceState extends State<AgentSurface> {
  final _scroll = ScrollController();
  ScrollPosition? get listPosition {
    if (!widget.primaryList || _scroll.positions.length != 1) return null;
    final position = _scroll.position;
    return position.hasContentDimensions &&
            position.axisDirection == AxisDirection.down
        ? position
        : null;
  }

  final _key = GlobalKey();
  RenderBox? get box => _key.currentContext?.findRenderObject() as RenderBox?;
  @override
  void initState() {
    super.initState();
    AgentSurface.mountedSurfaces.add(this);
  }

  @override
  void dispose() {
    AgentSurface.mountedSurfaces.remove(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: _key,
    child: widget.primaryList
        ? PrimaryScrollController(controller: _scroll, child: widget.child)
        : widget.child,
  );
}

class AgentTarget extends StatefulWidget {
  final String label;
  final Widget child;
  final AgentCapability capability;
  final TextEditingController? controller;
  final ValueChanged<String>? onInput;
  final int maxLength;
  final bool enabled;
  const AgentTarget({
    super.key,
    required this.label,
    required this.child,
    this.capability = AgentCapability.click,
    this.controller,
    this.onInput,
    this.maxLength = 120,
    this.enabled = true,
  });
  static final Set<AgentTargetState> targets = {};
  @override
  State<AgentTarget> createState() => AgentTargetState();
}

class AgentTargetState extends State<AgentTarget> {
  final _key = GlobalKey();
  RenderBox? get box => _key.currentContext?.findRenderObject() as RenderBox?;
  Rect? get bounds {
    final b = box;
    if (!mounted ||
        !widget.enabled ||
        ModalRoute.of(context)?.isCurrent != true ||
        b == null ||
        !b.attached ||
        !b.hasSize) {
      return null;
    }
    return b.localToGlobal(Offset.zero) & b.size;
  }

  @override
  void initState() {
    super.initState();
    AgentTarget.targets.add(this);
  }

  @override
  void dispose() {
    AgentTarget.targets.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _TargetBox(key: _key, child: widget.child);
}

class _TargetBox extends SingleChildRenderObjectWidget {
  const _TargetBox({super.key, required super.child});
  @override
  RenderProxyBox createRenderObject(BuildContext context) => RenderProxyBox();
}

extension AgentWidget on Widget {
  Widget agent(
    String label, {
    AgentCapability capability = AgentCapability.click,
    TextEditingController? controller,
    ValueChanged<String>? onInput,
    int maxLength = 120,
    bool enabled = true,
  }) => AgentTarget(
    label: label,
    capability: capability,
    controller: controller,
    onInput: onInput,
    maxLength: maxLength,
    enabled: enabled,
    child: this,
  );
}
