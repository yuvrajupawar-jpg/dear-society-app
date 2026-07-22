import 'package:flutter/material.dart';

/// Dear Society brand system — premium amber + charcoal.
/// Central place for colours, gradients, shadows, the app [ThemeData] and a
/// small set of reusable premium widgets (AppCard, StatTile, GradientButton…).
class Brand {
  // ---- Core palette ----
  static const amber = Color(0xFFF5A623);
  static const amberDark = Color(0xFFE4930C);
  static const amberDeep = Color(0xFFC97A00);
  static const amberTint = Color(0xFFFFF4DE); // soft amber wash for surfaces
  static const charcoal = Color(0xFF1C1C22);
  static const ink = Color(0xFF17181D);
  static const bg = Color(0xFFF4F5F8); // app background (cool off-white)
  static const surface = Colors.white;
  static const muted = Color(0xFF808697);
  static const line = Color(0xFFE8EAEF); // hairline borders

  // ---- Accent / status ----
  static const green = Color(0xFF16A46B);
  static const greenTint = Color(0xFFE4F7EE);
  static const coral = Color(0xFFF0524B);
  static const coralTint = Color(0xFFFDEAE9);
  static const blue = Color(0xFF3B82F6);
  static const blueTint = Color(0xFFE8F0FE);

  // ---- Gradients ----
  static const amberGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFBB43D), amberDark],
  );
  static const inkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2A2B33), Color(0xFF15151A)],
  );

  // ---- Shadows ----
  static List<BoxShadow> get softShadow => [
        BoxShadow(color: const Color(0xFF1C1C22).withOpacity(0.05), blurRadius: 18, offset: const Offset(0, 8)),
        BoxShadow(color: const Color(0xFF1C1C22).withOpacity(0.03), blurRadius: 4, offset: const Offset(0, 1)),
      ];
  static List<BoxShadow> get glowShadow => [
        BoxShadow(color: amber.withOpacity(0.35), blurRadius: 20, offset: const Offset(0, 10)),
      ];

  static const radius = 18.0;

  static ThemeData theme() {
    final base = ThemeData(useMaterial3: true, scaffoldBackgroundColor: bg);
    final scheme = ColorScheme.fromSeed(
      seedColor: amber,
      primary: amberDark,
      surface: Colors.white,
      brightness: Brightness.light,
    );
    return base.copyWith(
      colorScheme: scheme,
      textTheme: _textTheme(base.textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: amberDark,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: 0.1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: amberDeep,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: const TextStyle(color: muted, fontWeight: FontWeight.w500),
        labelStyle: const TextStyle(color: muted, fontWeight: FontWeight.w600),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: line, width: 1.4),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: line, width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: amberDark, width: 1.8),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        elevation: 0,
        height: 68,
        indicatorColor: amberTint,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: MaterialStateProperty.resolveWith((s) => TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: s.contains(MaterialState.selected) ? amberDeep : muted,
            )),
        iconTheme: MaterialStateProperty.resolveWith((s) => IconThemeData(
              color: s.contains(MaterialState.selected) ? amberDeep : muted,
            )),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
    );
  }

  static TextTheme _textTheme(TextTheme b) => b.copyWith(
        headlineSmall: b.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.5),
        titleLarge: b.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.3),
        titleMedium: b.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: ink),
        bodyLarge: b.bodyLarge?.copyWith(color: ink),
        bodyMedium: b.bodyMedium?.copyWith(color: const Color(0xFF3D404A)),
        labelLarge: b.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      );
}

/// Rounded white surface with a soft shadow — the base building block.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding, this.onTap, this.gradient, this.color, this.border});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final Color? color;
  final Border? border;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? Brand.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(Brand.radius),
        border: border ?? (gradient == null && color == null ? Border.all(color: Brand.line) : null),
        boxShadow: Brand.softShadow,
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Brand.radius),
        child: content,
      ),
    );
  }
}

/// Small uppercase section label.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.muted, fontSize: 11.5, letterSpacing: 0.8)),
      );
}

/// Premium KPI tile — icon chip, big value, label, coloured accent.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, required this.icon, required this.color, required this.tint});
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Brand.surface,
        borderRadius: BorderRadius.circular(Brand.radius),
        border: Border.all(color: Brand.line),
        boxShadow: Brand.softShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 20),
        ),
        const Spacer(),
        Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Brand.ink, letterSpacing: -1, height: 1.0)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12, color: Brand.muted, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// Full-width amber gradient primary button, with optional loading + icon.
class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, required this.onPressed, this.loading = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || loading;
    return Opacity(
      opacity: disabled ? 0.7 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            decoration: BoxDecoration(
              gradient: Brand.amberGradient,
              borderRadius: BorderRadius.circular(14),
              boxShadow: disabled ? null : Brand.glowShadow,
            ),
            child: Container(
              height: 52,
              alignment: Alignment.center,
              child: loading
                  ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (icon != null) ...[Icon(icon, color: Colors.white, size: 20), const SizedBox(width: 8)],
                      Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5, letterSpacing: 0.2)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Leading icon chip used on list/action cards.
class IconChip extends StatelessWidget {
  const IconChip(this.icon, {super.key, this.color = Brand.amberDark, this.tint = Brand.amberTint, this.size = 44});
  final IconData icon;
  final Color color;
  final Color tint;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(13)),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}
