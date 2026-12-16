import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Flutter equivalents of the Astryx semantic radius scale.
class Corners {
  static const control = BorderRadius.all(Radius.circular(8));
  static const panel = BorderRadius.all(Radius.circular(14));
  static const sheet = BorderRadius.vertical(top: Radius.circular(20));
}

/// One set of colours per appearance. Same "mission control" style in both:
/// neutral surfaces, a launch-orange accent, and semantic status colors.
class Palette {
  final Brightness brightness;
  final Color bg,
      surface,
      line,
      outline,
      text,
      muted,
      accent,
      onAccent,
      ok,
      warn,
      danger;

  /// Department identity: telemetry cyan (avionics), anodized violet (mechanical)
  final Color avionics, mechanical;
  const Palette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.line,
    required this.outline,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.ok,
    required this.warn,
    required this.danger,
    required this.avionics,
    required this.mechanical,
  });
}

const darkPalette = Palette(
  brightness: Brightness.dark,
  bg: Color(0xFF171717),
  surface: Color(0xFF242424),
  line: Color(0xFF3C3C3C),
  outline: Color(0xFF909090),
  text: Color(0xFFF4F4F4),
  muted: Color(0xFFAFAFAF),
  accent: Color(0xFFFF8658),
  onAccent: Color(0xFF0E0E0C),
  ok: Color(0xFF7BC47F),
  warn: Color(0xFFE5B33B),
  danger: Color(0xFFFF8C90),
  avionics: Color(0xFF4CC2E6),
  mechanical: Color(0xFFB59CFF),
);

const lightPalette = Palette(
  brightness: Brightness.light,
  bg: Color(0xFFF6F6F6),
  surface: Color(0xFFFFFFFF),
  line: Color(0xFFDCDCDC),
  outline: Color(0xFF727272),
  text: Color(0xFF202020),
  muted: Color(0xFF5C5C5C),
  accent: Color(0xFFAE360C),
  onAccent: Color(0xFFFFFFFF),
  ok: Color(0xFF256C2A),
  warn: Color(0xFF805400),
  danger: Color(0xFFC62828),
  avionics: Color(0xFF096688),
  mechanical: Color(0xFF6A4BD6),
);

/// Current colours. main.dart swaps [p] and rebuilds the app when the appearance changes.
class C {
  static Palette p = darkPalette;
  static Color get bg => p.bg;
  static Color get surface => p.surface;
  static Color get line => p.line;
  static Color get outline => p.outline;
  static Color get text => p.text;
  static Color get muted => p.muted;
  static Color get accent => p.accent;
  static Color get ok => p.ok;
  static Color get warn => p.warn;
  static Color get danger => p.danger;
  static const dangerFill = Color(0xFFA22129);
  static const onDangerFill = Colors.white;
  static ButtonStyle get dangerButtonStyle =>
      filledButtonStyle(dangerFill, onDangerFill);

  /// A colour washed into the card surface, for icon tiles and track backgrounds.
  static Color tint(Color c, [double amount = 0.16]) =>
      Color.lerp(p.surface, c, amount)!;

  static Color dept(String department) => department == 'Mechanical'
      ? p.mechanical
      : (department == 'Avionics' ? p.avionics : p.muted);
}

IconData deptIcon(String department) => department == 'Mechanical'
    ? Icons.precision_manufacturing_outlined
    : Icons.memory_outlined;

/// Category icons by what the word usually means in a rocketry store; folder otherwise.
IconData categoryIcon(String category) {
  final c = category.toLowerCase();
  if (c.contains('sensor')) return Icons.sensors;
  if (c.contains('radio') || c.contains('telemetry') || c.contains('antenna')) {
    return Icons.settings_input_antenna;
  }
  if (c.contains('computer') ||
      c.contains('board') ||
      c.contains('electronic')) {
    return Icons.developer_board;
  }
  if (c.contains('batter') || c.contains('power')) {
    return Icons.battery_charging_full;
  }
  if (c.contains('fasten') || c.contains('screw') || c.contains('bolt')) {
    return Icons.hardware_outlined;
  }
  if (c.contains('tool')) return Icons.handyman_outlined;
  if (c.contains('motor') || c.contains('propuls')) {
    return Icons.local_fire_department_outlined;
  }
  if (c.contains('recovery') || c.contains('parachute')) {
    return Icons.paragliding;
  }
  if (c.contains('structure') || c.contains('airframe') || c.contains('tube')) {
    return Icons.view_in_ar_outlined;
  }
  if (c == 'uncategorized') return Icons.inbox_outlined;
  return Icons.folder_outlined;
}

/// Durations collapse to zero when the phone's "remove animations" setting is on.
Duration motion(BuildContext context, int ms) =>
    MediaQuery.of(context).disableAnimations
    ? Duration.zero
    : Duration(milliseconds: ms);

/// Confident deceleration for arrivals (no bounce).
const easeOutExpo = Cubic(0.16, 1, 0.3, 1);

/// Appearance setting (System / Dark / Light), saved on the device. Light until changed.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);
const _themeKey = 'theme_mode';

Future<void> loadThemeMode() async {
  final saved = (await SharedPreferences.getInstance()).getString(_themeKey);
  themeMode.value = ThemeMode.values.firstWhere(
    (m) => m.name == saved,
    orElse: () => ThemeMode.light,
  );
}

Future<void> setThemeMode(ThemeMode mode) async {
  themeMode.value = mode;
  await (await SharedPreferences.getInstance()).setString(_themeKey, mode.name);
}

/// Monospace for numbers (quantities, times) so columns line up like instrument readouts.
const mono = TextStyle(
  fontFamily: 'monospace',
  fontFeatures: [FontFeature.tabularFigures()],
);

WidgetStateProperty<BorderSide> controlBorder(Color focus, BorderSide rest) =>
    WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return BorderSide.none;
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: focus, width: 2);
      }
      return rest;
    });

ButtonStyle filledButtonStyle(Color fill, Color foreground) =>
    ElevatedButton.styleFrom(
      backgroundColor: fill,
      foregroundColor: foreground,
    ).copyWith(side: controlBorder(foreground, BorderSide.none));

ThemeData buildTheme(Palette p) {
  const radius = Corners.control;
  final hairline = BorderSide(color: p.line);
  final controlEdge = BorderSide(color: p.outline);
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.accent,
    onSecondary: p.onAccent,
    tertiary: p.accent,
    onTertiary: p.onAccent,
    surface: p.surface,
    onSurface: p.text,
    onSurfaceVariant: p.muted,
    error: p.danger,
    onError: p.brightness == Brightness.dark
        ? const Color(0xFF201010)
        : Colors.white,
    outline: p.outline,
    outlineVariant: p.line,
    surfaceContainerHighest: Color.lerp(p.surface, p.text, 0.07),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);

  return base.copyWith(
    scaffoldBackgroundColor: p.bg,
    cardColor: p.surface,
    hintColor: p.muted,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.25),
      selectionHandleColor: p.accent,
    ),
    textTheme: text,
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      shape: Border(bottom: hairline),
      systemOverlayStyle: p.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: Corners.panel,
        side: hairline,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      labelStyle: TextStyle(color: p.muted),
      hintStyle: TextStyle(color: p.muted),
      border: OutlineInputBorder(borderRadius: radius, borderSide: hairline),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: controlEdge,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: p.accent, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: p.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: p.danger, width: 2),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: filledButtonStyle(p.accent, p.onAccent).copyWith(
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.text,
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ).copyWith(side: controlBorder(p.accent, controlEdge)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
      ).copyWith(side: controlBorder(p.accent, BorderSide.none)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        side: controlBorder(p.accent, BorderSide.none),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: Corners.control),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: p.accent,
      indicatorShape: const RoundedRectangleBorder(
        borderRadius: Corners.control,
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? p.onAccent : p.muted,
          size: 22,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          color: states.contains(WidgetState.selected) ? p.text : p.muted,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      useIndicator: true,
      indicatorColor: p.accent,
      indicatorShape: const RoundedRectangleBorder(
        borderRadius: Corners.control,
      ),
      selectedIconTheme: IconThemeData(color: p.onAccent),
      unselectedIconTheme: IconThemeData(color: p.muted),
      selectedLabelTextStyle: text.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: text.labelLarge?.copyWith(color: p.muted),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Corners.panel,
        side: hairline,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(borderRadius: Corners.sheet),
      clipBehavior: Clip.antiAlias,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      shape: RoundedRectangleBorder(borderRadius: radius, side: hairline),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.brightness == Brightness.dark ? p.surface : p.text,
      contentTextStyle: const TextStyle(color: Colors.white),
      actionTextColor: Colors.white,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius, side: hairline),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      dayShape: WidgetStateProperty.resolveWith(
        (states) => CircleBorder(
          side: states.contains(WidgetState.focused)
              ? BorderSide(
                  color: states.contains(WidgetState.selected)
                      ? p.onAccent
                      : p.accent,
                  width: 2,
                )
              : BorderSide.none,
        ),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: p.surface,
      hourMinuteColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? p.accent
            : scheme.surfaceContainerHighest,
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected) ? p.onAccent : p.text,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        hintStyle: TextStyle(color: p.muted),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: controlEdge,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: p.onAccent, width: 2),
        ),
      ),
    ),
  );
}

/// Paints a focus outline inside a Material control without changing its size.
class FocusOutline extends StatelessWidget {
  const FocusOutline({super.key, required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (Focus.maybeOf(context)?.hasPrimaryFocus != true) return child;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: Corners.control,
        border: Border.all(color: color ?? C.accent, width: 2),
      ),
      child: child,
    );
  }
}

class FocusInkWell extends InkWell {
  FocusInkWell({
    super.key,
    super.onTap,
    super.onLongPress,
    super.borderRadius,
    required Widget child,
  }) : super(child: FocusOutline(child: child));
}

/// Status label and icon on a subtle semantic tint.
class StatusTag extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const StatusTag(this.label, this.color, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(7, 4, 9, 4),
    decoration: BoxDecoration(
      color: C.tint(color, 0.09),
      borderRadius: Corners.control,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ],
    ),
  );
}

/// An icon on a soft wash of its own colour. The one decorative device in the app:
/// colour here always means something (department, status, destination).
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconTile(this.icon, this.color, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: C.tint(color),
      borderRadius: BorderRadius.circular(size * 0.25),
    ),
    child: Icon(icon, color: color, size: size * 0.55),
  );
}

/// Section heading in sentence case, with an optional muted count.
class SectionTitle extends StatelessWidget {
  final String title;
  final String? trailing;
  const SectionTitle(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12),
    child: Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: C.text,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Text(trailing!, style: mono.copyWith(color: C.muted, fontSize: 13)),
        ],
      ],
    ),
  );
}

/// Segmented ok / low / out bar that fills from the left when it first appears.
class HealthBar extends StatelessWidget {
  final int ok, low, out;
  final Color okColor;
  final double height;
  const HealthBar({
    super.key,
    required this.ok,
    required this.low,
    required this.out,
    required this.okColor,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    final total = ok + low + out;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: Container(
        height: height,
        color: C.tint(C.muted, 0.18),
        alignment: Alignment.centerLeft,
        child: total == 0
            ? null
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: motion(context, 700),
                curve: easeOutExpo,
                builder: (context, t, _) => FractionallySizedBox(
                  widthFactor: t,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (ok > 0)
                        Expanded(
                          flex: ok,
                          child: _segment(okColor, low > 0 || out > 0),
                        ),
                      if (low > 0)
                        Expanded(flex: low, child: _segment(C.warn, out > 0)),
                      if (out > 0)
                        Expanded(
                          flex: out,
                          child: Container(color: C.danger),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _segment(Color color, bool separate) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      border: separate ? Border(right: BorderSide(color: C.surface)) : null,
    ),
  );
}

class InlineFormError extends StatelessWidget {
  const InlineFormError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(message, style: TextStyle(color: C.danger)),
  );
}

/// A primary button that locks itself and shows a spinner until [onPressed] finishes,
/// so a slow network can't turn one tap into two submissions.
class SubmitButton extends StatefulWidget {
  final Future<void> Function()? onPressed;
  final Widget child;
  final ButtonStyle? style;
  const SubmitButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.style,
  });

  @override
  State<SubmitButton> createState() => _SubmitButtonState();
}

class _SubmitButtonState extends State<SubmitButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => ElevatedButton(
    style: widget.style,
    onPressed: _busy || widget.onPressed == null
        ? null
        : () async {
            setState(() => _busy = true);
            try {
              await widget.onPressed!();
            } finally {
              if (mounted) setState(() => _busy = false);
            }
          },
    child: _busy
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : widget.child,
  );
}
