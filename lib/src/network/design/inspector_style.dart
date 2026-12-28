import 'package:flutter/material.dart';

const inspectorMono = TextStyle(
  fontFamily: 'monospace',
  fontSize: 12,
  height: 1.5,
);

class InspectorPill extends StatelessWidget {
  const InspectorPill(this.label, {required this.color, super.key});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      label,
      style: inspectorMono.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
        fontSize: 11,
      ),
    ),
  );
}
