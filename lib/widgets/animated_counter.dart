import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class AnimatedCounter extends ImplicitlyAnimatedWidget {
  final num value;
  final TextStyle? style;
  final String prefix;
  final String suffix;
  final NumberFormat? formatter;

  const AnimatedCounter({
    super.key,
    required this.value,
    required super.duration,
    this.style,
    this.prefix = '',
    this.suffix = '',
    this.formatter,
    super.curve = Curves.easeOut,
  });

  @override
  ImplicitlyAnimatedWidgetState<AnimatedCounter> createState() =>
      _AnimatedCounterState();
}

class _AnimatedCounterState extends AnimatedWidgetBaseState<AnimatedCounter> {
  Tween<double>? _counter;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _counter = visitor(
      _counter,
      widget.value.toDouble(),
      (dynamic value) => Tween<double>(begin: value as double),
    ) as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) {
    final value = _counter?.evaluate(animation) ?? widget.value;
    final formatted = widget.formatter != null
        ? widget.formatter!.format(value)
        : value.toStringAsFixed(2);

    return Text(
      '${widget.prefix}$formatted${widget.suffix}',
      style: widget.style,
    );
  }
}
