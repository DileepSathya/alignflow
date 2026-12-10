import 'package:flutter/material.dart';

/// Shared design tokens for the opportunity workspace.
abstract final class OpportunityTheme {
  static const primary = Color(0xFF0B6E75), hover = Color(0xFF08555B);
  static const tint = Color(0xFFE3F1F2), focus = Color(0xFFD4EBED);
  static const background = Color(0xFFF3F6F7), muted = Color(0xFFF7FAFB);
  static const outline = Color(0xFFE1E8EB), outlineStrong = Color(0xFFCFDADD);
  static const ink = Color(0xFF17262D),
      secondary = Color(0xFF566871),
      nav = Color(0xFF3D4F58);
  static const clientBg = Color(0xFFDDF1E6), clientText = Color(0xFF1E6B43);
  static const opportunityBg = Color(0xFFFCEFD3),
      opportunityText = Color(0xFF7A4B00);
  static final data = _build();
  static ThemeData _build() {
    final base = ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(seedColor: primary).copyWith(
            primary: primary,
            onPrimary: Colors.white,
            surface: Colors.white,
            surfaceContainerLowest: muted,
            onSurface: ink,
            onSurfaceVariant: secondary,
            outlineVariant: outline,
            outline: outlineStrong),
        scaffoldBackgroundColor: background);
    final button = ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        padding:
            const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
        textStyle: const WidgetStatePropertyAll(TextStyle(
            fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600)),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? focus
                : states.contains(WidgetState.hovered)
                    ? tint
                    : null),
        side: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.focused)
                ? const BorderSide(color: focus, width: 3)
                : null));
    return base.copyWith(
      extensions: const [OpportunityColors()],
      textTheme: base.textTheme
          .apply(bodyColor: ink, displayColor: ink)
          .copyWith(
              bodyMedium: const TextStyle(
                  fontFamily: 'Inter', fontSize: 14, color: ink),
              bodyLarge: const TextStyle(
                  fontFamily: 'Inter', fontSize: 14, color: ink),
              headlineSmall: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.52,
                  color: ink)),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          constraints: const BoxConstraints.tightFor(height: 44),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 44),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          hintStyle: const TextStyle(fontSize: 14, color: secondary),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: outlineStrong)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: outlineStrong)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: primary, width: 2))),
      filledButtonTheme: FilledButtonThemeData(
          style: button.copyWith(
              backgroundColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.hovered) ? hover : primary),
              foregroundColor: const WidgetStatePropertyAll(Colors.white))),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: button.copyWith(
              side: WidgetStateProperty.resolveWith((states) => BorderSide(
                  color: states.contains(WidgetState.focused)
                      ? primary
                      : outlineStrong,
                  width: states.contains(WidgetState.focused) ? 3 : 1)))),
      textButtonTheme: TextButtonThemeData(style: button),
    );
  }
}

@immutable
class OpportunityColors extends ThemeExtension<OpportunityColors> {
  const OpportunityColors(
      {this.clientBackground = OpportunityTheme.clientBg,
      this.clientForeground = OpportunityTheme.clientText,
      this.opportunityBackground = OpportunityTheme.opportunityBg,
      this.opportunityForeground = OpportunityTheme.opportunityText,
      this.tileBorder = OpportunityTheme.primary,
      this.tileSurface = Colors.white});
  final Color clientBackground,
      clientForeground,
      opportunityBackground,
      opportunityForeground,
      tileBorder,
      tileSurface;
  @override
  OpportunityColors copyWith(
          {Color? clientBackground,
          Color? clientForeground,
          Color? opportunityBackground,
          Color? opportunityForeground,
          Color? tileBorder,
          Color? tileSurface}) =>
      OpportunityColors(
          clientBackground: clientBackground ?? this.clientBackground,
          clientForeground: clientForeground ?? this.clientForeground,
          opportunityBackground:
              opportunityBackground ?? this.opportunityBackground,
          opportunityForeground:
              opportunityForeground ?? this.opportunityForeground,
          tileBorder: tileBorder ?? this.tileBorder,
          tileSurface: tileSurface ?? this.tileSurface);
  @override
  OpportunityColors lerp(covariant OpportunityColors? other, double t) =>
      other == null
          ? this
          : OpportunityColors(
              clientBackground:
                  Color.lerp(clientBackground, other.clientBackground, t)!,
              clientForeground:
                  Color.lerp(clientForeground, other.clientForeground, t)!,
              opportunityBackground: Color.lerp(
                  opportunityBackground, other.opportunityBackground, t)!,
              opportunityForeground: Color.lerp(
                  opportunityForeground, other.opportunityForeground, t)!,
              tileBorder: Color.lerp(tileBorder, other.tileBorder, t)!,
              tileSurface: Color.lerp(tileSurface, other.tileSurface, t)!);
}

/// Paints a focus halo without changing the field's layout or touch target.
class OpportunityFocusRing extends StatefulWidget {
  const OpportunityFocusRing({super.key, required this.child});
  final Widget child;
  @override
  State<OpportunityFocusRing> createState() => _OpportunityFocusRingState();
}

class _OpportunityFocusRingState extends State<OpportunityFocusRing> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => Focus(
      canRequestFocus: false,
      onFocusChange: (value) => setState(() => focused = value),
      child: DecoratedBox(
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              boxShadow: focused
                  ? const [
                      BoxShadow(color: OpportunityTheme.focus, spreadRadius: 3)
                    ]
                  : null),
          child: widget.child));
}
