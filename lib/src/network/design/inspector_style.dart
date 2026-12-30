import 'package:flutter/material.dart';

/// iOS, macOS and Windows have no font called monospace.
const inspectorMono = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
  fontSize: 12,
  height: 1.5,
  // Otherwise Material adds some, and text no longer matches its measured size.
  letterSpacing: 0,
);

Color jsonKeyColor(ColorScheme scheme) => scheme.brightness == Brightness.dark
    ? const Color(0xffa9c7ff)
    : const Color(0xff3858a0);

Color jsonValueColor(ColorScheme scheme, Object? value) {
  final dark = scheme.brightness == Brightness.dark;
  return switch (value) {
    String() => dark ? Colors.greenAccent.shade100 : Colors.teal.shade800,
    num() => dark ? Colors.orange.shade200 : Colors.deepOrange.shade800,
    bool() => scheme.primary,
    _ => scheme.onSurfaceVariant,
  };
}

/// A dotted underline marks values that the actions can decode or explain.
TextStyle recognizedStyle(Color color) => TextStyle(
  decoration: TextDecoration.underline,
  decorationStyle: TextDecorationStyle.dotted,
  decorationColor: color.withValues(alpha: .6),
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
