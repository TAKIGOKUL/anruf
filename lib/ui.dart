import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Design tokens: a dusky "evening call" palette.
class C {
  static const bg = Color(0xFF0D1015);
  static const surface = Color(0xFF161A21);
  static const surface2 = Color(0xFF1E232C);
  static const line = Color(0xFF2A303B);
  static const text = Color(0xFFF1EDE6);
  static const muted = Color(0xFF9AA1AD);
  static const amber = Color(0xFFF2A65A); // accent: the 7 pm sunset
  static const green = Color(0xFF34C77B); // answer / correct
  static const red = Color(0xFFE5484D); // decline / missed
  static const blue = Color(0xFF7AA7FF); // learner bubbles
  static const levelColors = {'B1': Color(0xFF7FD6C6), 'B2': Color(0xFFF2A65A), 'C1': Color(0xFFC79BFF)};
}

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  final body = GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: C.text, displayColor: C.text);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(primary: C.amber, secondary: C.green, surface: C.surface, error: C.red),
    textTheme: body.copyWith(
      headlineLarge: GoogleFonts.fraunces(fontSize: 34, fontWeight: FontWeight.w600, color: C.text),
      headlineMedium: GoogleFonts.fraunces(fontSize: 26, fontWeight: FontWeight.w600, color: C.text),
      titleLarge: GoogleFonts.fraunces(fontSize: 21, fontWeight: FontWeight.w600, color: C.text),
    ),
    appBarTheme: const AppBarTheme(backgroundColor: C.bg, elevation: 0, scrolledUnderElevation: 0),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.surface,
      indicatorColor: C.amber.withValues(alpha: 0.18),
      labelTextStyle: WidgetStatePropertyAll(GoogleFonts.inter(fontSize: 12, color: C.muted)),
    ),
    sliderTheme: const SliderThemeData(activeTrackColor: C.amber, thumbColor: C.amber, inactiveTrackColor: C.line),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      hintStyle: const TextStyle(color: C.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: C.surface2, contentTextStyle: TextStyle(color: C.text)),
  );
}

class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: color ?? C.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
}

class Label extends StatelessWidget {
  final String text;
  const Label(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: const TextStyle(fontSize: 11.5, letterSpacing: 1.3, fontWeight: FontWeight.w600, color: C.muted));
}

class LevelChip extends StatelessWidget {
  final String level;
  final bool small;
  const LevelChip(this.level, {super.key, this.small = false});
  @override
  Widget build(BuildContext context) {
    final c = C.levelColors[level] ?? C.muted;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 7 : 10, vertical: small ? 2 : 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(99)),
      child: Text(level, style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: small ? 11 : 13)),
    );
  }
}

class Bar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  const Bar(this.value, {super.key, this.color = C.amber, this.height = 8});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: value.clamp(0, 1),
          minHeight: height,
          color: color,
          backgroundColor: C.line,
        ),
      );
}

String fmtDuration(int seconds) {
  final m = seconds ~/ 60, s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}


/// Which bottom tab the home screen shows. Set it to switch tabs from anywhere
/// (for example 2 = Progress after a call).
final homeTab = ValueNotifier<int>(0);

/// Breathes (a slow, small grow and shrink) and sends a soft shine across its
/// child now and then, to draw the eye to a button. Turns itself off when the
/// phone asks for reduced motion.
class Shimmer extends StatefulWidget {
  final Widget child;
  final BorderRadius radius;
  const Shimmer({super.key, required this.child, this.radius = const BorderRadius.all(Radius.circular(99))});
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return widget.child;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = _c.value;
          // Breathing: one slow in and out per cycle.
          final scale = 1 + 0.045 * (0.5 - 0.5 * _cos(t * 2 * 3.141592653589793));
          // Shine: a light band sweeps across in the first 40 % of the cycle.
          final sweep = (t / 0.4).clamp(0.0, 1.0);
          return Transform.scale(
            scale: scale,
            child: Stack(children: [
              child!,
              if (t < 0.4)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: widget.radius,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(-1.6 + 3.2 * sweep, -0.4),
                            end: Alignment(-0.9 + 3.2 * sweep, 0.4),
                            colors: const [Color(0x00FFFFFF), Color(0x55FFFFFF), Color(0x00FFFFFF)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }

  static double _cos(double x) {
    // Small cosine without importing dart:math into the UI tokens file.
    x = x % (2 * 3.141592653589793);
    var term = 1.0, sum = 1.0;
    for (var n = 1; n < 10; n++) {
      term *= -x * x / ((2 * n - 1) * (2 * n));
      sum += term;
    }
    return sum;
  }
}
