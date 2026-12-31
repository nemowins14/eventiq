// Colours, theme and small widgets that several screens share.
import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'api.dart';

// ---------------------------------------------------------------- colours

const navy = Color(0xFF001871); // headers and main buttons
const sky = Color(0xFF00A9E0); // selected, active and progress. Put navy on it, never white
const orange = Color(0xFFED8B00); // small highlights only. Put ink on it, never white
const mist = Color(0xFFF6F7FB); // screen background
const ink = Color(0xFF1D1D1B); // main text
const slate = Color(0xFF54597A); // secondary text
const success = Color(0xFF1E7A46);
const danger = Color(0xFFB3261E);
const line = Color(0xFFDFE3F0); // quiet borders
const skyTint = Color(0xFFE3F5FC); // soft background behind navy icons

// ---------------------------------------------------------------- shapes and text

const corner = 16.0;

/// Buttons that cancel, block or remove something.
final dangerButton = OutlinedButton.styleFrom(
  foregroundColor: danger,
  side: BorderSide(color: danger.withValues(alpha: 0.5)),
);

/// Soft shadow with a little navy in it.
const softShadow = [
  BoxShadow(color: Color(0x14001871), blurRadius: 24, offset: Offset(0, 8)),
  BoxShadow(color: Color(0x0A001871), blurRadius: 4, offset: Offset(0, 1)),
];

const cardTitle = TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: ink);
const bigTitle = TextStyle(fontSize: 26, height: 1.25, fontWeight: FontWeight.w800, color: ink);
const rowTitle = TextStyle(fontSize: 16, height: 1.35, fontWeight: FontWeight.w600, color: ink);
const quietText = TextStyle(fontSize: 14, height: 1.45, color: slate);

// ---------------------------------------------------------------- theme

ThemeData eventTheme() {
  final colors = ColorScheme.fromSeed(seedColor: navy).copyWith(
    primary: navy,
    onPrimary: Colors.white,
    secondary: sky,
    onSecondary: navy,
    secondaryContainer: skyTint,
    onSecondaryContainer: navy,
    tertiary: orange,
    onTertiary: ink,
    error: danger,
    onError: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: slate,
    outline: slate,
    outlineVariant: line,
    surfaceTint: Colors.transparent,
  );
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(corner),
    borderSide: BorderSide(color: color, width: width),
  );

  final fonts = ThemeData().textTheme; // the current font of each platform
  final buttonText = fonts.labelLarge!.copyWith(fontSize: 15, fontWeight: FontWeight.w700);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 12);

  // The content of every button gets a little smaller while it is pressed.
  Widget press(BuildContext context, Set<WidgetState> states, Widget? child) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: states.contains(WidgetState.pressed) && !still ? 0.95 : 1,
      duration: Duration(milliseconds: still ? 0 : 120),
      child: child,
    );
  }

  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: mist,
    // Comfortable tap targets of at least 48 px on every platform.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: mist),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(backgroundColor: mist),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(backgroundColor: mist),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
        disabledBackgroundColor: skyTint,
        disabledForegroundColor: navy,
        foregroundBuilder: press,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFB9C1DD)),
        foregroundBuilder: press,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: buttonShape,
        textStyle: buttonText,
        foregroundBuilder: press,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: skyTint,
      labelStyle: fonts.labelLarge!.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: navy,
      ),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: fonts.titleLarge!.copyWith(
        fontSize: 22,
        height: 1.3,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
      contentTextStyle: fonts.bodyMedium!.copyWith(fontSize: 15, height: 1.45, color: slate),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner)),
      insetPadding: const EdgeInsets.all(16),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      shadowColor: navy,
      elevation: 6,
      iconColor: slate,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner)),
    ),
    checkboxTheme: CheckboxThemeData(
      checkColor: const WidgetStatePropertyAll(navy),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? sky : Colors.white,
      ),
      side: const BorderSide(color: slate, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 72,
      titleTextStyle: fonts.titleLarge!.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(HeaderArt.radius)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: sky,
      elevation: 8,
      shadowColor: navy,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? navy : slate),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          color: selected ? navy : slate,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        );
      }),
    ),
    badgeTheme: BadgeThemeData(
      backgroundColor: orange,
      textColor: ink,
      textStyle: fonts.labelSmall!.copyWith(fontSize: 11, fontWeight: FontWeight.w800),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIconColor: slate,
      hintStyle: const TextStyle(color: slate),
      labelStyle: const TextStyle(color: slate),
      floatingLabelStyle: const TextStyle(color: navy, fontWeight: FontWeight.w700),
      border: border(line),
      enabledBorder: border(line),
      focusedBorder: border(sky, 2),
      errorBorder: border(danger),
      focusedErrorBorder: border(danger, 2),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      shadowColor: navy.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: sky),
  );
}

/// Faint circuit lines in the navy header. Decoration only.
class HeaderArt extends StatelessWidget {
  static const radius = 24.0;
  const HeaderArt({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(radius)),
        child: CustomPaint(painter: CircuitPainter(), size: Size.infinite),
      ),
    );
  }
}

class CircuitPainter extends CustomPainter {
  const CircuitPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final wire = Paint()
      ..color = sky.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final node = Paint()..color = sky.withValues(alpha: 0.45);

    // Each wire runs along the bottom, bends once and ends in a small node.
    void draw(double startX, double startY, double run, double rise, double end) {
      final bend = Offset(startX + run, startY);
      final top = bend + Offset(rise.abs(), -rise);
      final last = top + Offset(end, 0);
      canvas.drawPath(
        Path()
          ..moveTo(startX, startY)
          ..lineTo(bend.dx, bend.dy)
          ..lineTo(top.dx, top.dy)
          ..lineTo(last.dx, last.dy),
        wire,
      );
      canvas.drawCircle(last, 3, node);
    }

    final h = size.height;
    draw(-8, h - 14, 40, 22, 34);
    draw(-8, h - 30, 18, 18, 22);
    draw(24, h + 4, 34, 18, 40);
    // The same pattern, mirrored on the other side.
    canvas.save();
    canvas.translate(size.width, 0);
    canvas.scale(-1, 1);
    draw(-8, h - 10, 64, 14, 40);
    draw(24, h + 4, 70, 20, 28);
    if (h > 120) {
      // Larger panels have room for more wires in the upper corner.
      draw(-8, h * 0.52, 22, 24, 48);
      draw(-8, h * 0.52 - 18, 12, 20, 24);
      draw(-8, h * 0.52 + 16, 44, 26, 18);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CircuitPainter oldDelegate) => false;
}

// ---------------------------------------------------------------- messages

/// Attached to the root of the app, so a message can be shown from anywhere.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

void showMessage(String text, {bool error = false}) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: error ? danger : navy,
        content: Row(
          children: [
            Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
}

/// Run an action. Show the success message, or the reason why it failed.
Future<bool> attempt(Future<void> Function() action, [String? success]) async {
  try {
    await action();
    if (success != null) showMessage(success);
    return true;
  } on ApiException catch (error) {
    showMessage(error.message, error: true);
    return false;
  }
}

// ---------------------------------------------------------------- pages and dialogs

Future<T?> openPage<T>(BuildContext context, Widget page) {
  return Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String text,
  String action, {
  IconData icon = Icons.warning_amber_outlined,
  Color color = danger,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      icon: Center(child: IconTile(icon, color: color)),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(text, textAlign: TextAlign.center),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Go back')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color),
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Ask for one or more short texts. Returns null if the user cancels.
Future<List<String>?> askTexts(
  BuildContext context,
  String title,
  List<String> labels, {
  bool hidePasswords = true,
}) {
  final values = List.filled(labels.length, '');
  return showDialog<List<String>>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: TextField(
                  decoration: InputDecoration(labelText: labels[i]),
                  obscureText: hidePasswords && labels[i].contains('password'),
                  onChanged: (text) => values[i] = text.trim(),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close')),
        FilledButton(onPressed: () => Navigator.pop(dialog, values), child: const Text('OK')),
      ],
    ),
  );
}

// ---------------------------------------------------------------- loading data

/// Loads data and shows a spinner, an error, or the content.
/// Pull down to load it again, or call reload() from the content.
class DataView<T> extends StatefulWidget {
  /// With a name, the last data is shown at once while the new data is loading.
  final String? name;
  final Future<T> Function() load;
  final List<Widget> Function(T data, Future<void> Function() reload) builder;
  const DataView({this.name, required this.load, required this.builder, super.key});

  @override
  State<DataView<T>> createState() => _DataViewState<T>();
}

class _DataViewState<T> extends State<DataView<T>> {
  T? data;
  String? error;
  bool slow = false;
  Timer? timer;
  final age = Stopwatch(); // how long the content is on the screen

  @override
  void initState() {
    super.initState();
    final last = EventApi.instance.cache[widget.name];
    if (last is T) data = last;
    timer = Timer(const Duration(seconds: 5), () => setState(() => slow = true));
    reload();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> reload() async {
    try {
      final result = await widget.load();
      if (!mounted) return;
      if (widget.name != null) EventApi.instance.cache[widget.name!] = result;
      setState(() {
        data = result;
        error = null;
      });
    } on ApiException catch (problem) {
      if (!mounted) return;
      if (data != null) return showMessage(problem.message, error: true);
      setState(() => error = problem.message);
    } finally {
      timer?.cancel();
    }
  }

  List<Widget> content() {
    if (data != null) {
      age.start();
      final items = widget.builder(data as T, reload);
      return [for (var i = 0; i < items.length; i++) Appear(index: i, age: age, child: items[i])];
    }
    if (error != null) {
      return [
        const SizedBox(height: 64),
        const Center(child: IconTile(Icons.cloud_off_outlined, color: danger, size: 88)),
        const SizedBox(height: 24),
        Text(error!, textAlign: TextAlign.center, style: rowTitle),
        const SizedBox(height: 24),
        Center(
          child: OutlinedButton(onPressed: reload, child: const Text('Try again')),
        ),
      ];
    }
    return [
      if (slow)
        const Padding(
          padding: EdgeInsets.only(top: 8, bottom: 24),
          child: Text(
            'The server is starting. This can take up to a minute.',
            textAlign: TextAlign.center,
            style: quietText,
          ),
        ),
      for (var i = 0; i < 4; i++) const LoadingCard(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: navy,
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: pagePadding(context),
        children: content(),
      ),
    );
  }
}

// ---------------------------------------------------------------- small widgets

/// 16 px at the sides. On a wide window the content stays in the middle.
EdgeInsets pagePadding(BuildContext context) {
  final side = max(16.0, (MediaQuery.sizeOf(context).width - 760) / 2);
  return EdgeInsets.fromLTRB(side, 16, side, 32);
}

/// Fades in and moves up a little when a page opens, one item after the other.
class Appear extends StatefulWidget {
  final int index;
  final Stopwatch age;
  final Widget child;
  const Appear({required this.index, required this.age, required this.child, super.key});

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final delay = min(widget.index, 8) * 45;
  late final controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 320 + delay),
  );
  late final motion = CurvedAnimation(
    parent: controller,
    curve: Interval(delay / (320 + delay), 1, curve: Curves.easeOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Items that are reached later by scrolling are simply there.
    if (MediaQuery.disableAnimationsOf(context) || widget.age.elapsedMilliseconds > 500) {
      controller.value = 1;
    } else if (controller.value == 0) {
      controller.forward();
    }
  }

  @override
  void dispose() {
    motion.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: motion,
      child: AnimatedBuilder(
        animation: motion,
        builder: (_, child) =>
            Transform.translate(offset: Offset(0, 20 * (1 - motion.value)), child: child),
        child: widget.child,
      ),
    );
  }
}

/// The outline of a card that pulses softly while the data is loading.
class LoadingCard extends StatefulWidget {
  const LoadingCard({super.key});

  @override
  State<LoadingCard> createState() => _LoadingCardState();
}

class _LoadingCardState extends State<LoadingCard> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = 1;
    } else {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Widget bar(double width) {
    return FractionallySizedBox(
      widthFactor: width,
      child: Container(
        height: 12,
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(6)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: FadeTransition(
        opacity: controller,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(corner)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [bar(0.8), bar(0.55), bar(0.4)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A white card with a soft shadow.
class Panel extends StatelessWidget {
  final Widget child;
  final Color color;
  const Panel({required this.child, this.color = Colors.white, super.key});

  /// Several rows in one card, with thin lines between them.
  Panel.rows(List<Widget> rows, {super.key})
    : color = Colors.white,
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            rows[i],
          ],
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(corner), boxShadow: softShadow),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(corner),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// A navy panel with circuit lines, for the most important part of a page.
class NavyPanel extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const NavyPanel({required this.child, this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [navy, Color(0xFF0B2F9A)],
        ),
        boxShadow: softShadow,
      ),
      child: CustomPaint(
        painter: const CircuitPainter(),
        child: onTap == null
            ? Padding(padding: const EdgeInsets.all(24), child: child)
            : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  focusColor: sky.withValues(alpha: 0.3),
                  child: Padding(padding: const EdgeInsets.all(24), child: child),
                ),
              ),
      ),
    );
  }
}

/// An outlined icon on a soft square. Decoration only: the text next to it has the meaning.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconTile(this.icon, {this.color = navy, this.size = 44, super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color == navy ? skyTint : color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, size: size * 0.52, color: color),
      ),
    );
  }
}

/// The first letters of a name in a circle.
class Avatar extends StatelessWidget {
  final String name;
  final double size;
  const Avatar(this.name, {this.size = 44, super.key});

  @override
  Widget build(BuildContext context) {
    final words = name.split(' ').where((word) => word.isNotEmpty);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.22),
        decoration: const BoxDecoration(color: sky, shape: BoxShape.circle),
        child: FittedBox(
          child: Text(
            words.take(2).map((word) => word.characters.first.toUpperCase()).join(),
            style: const TextStyle(color: navy, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

/// One row of a list. With very large text, [trailing] moves below the text.
class Tile extends StatelessWidget {
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const Tile({
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final below = MediaQuery.textScalerOf(context).scale(10) > 14;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 16)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(style: rowTitle, child: title),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  DefaultTextStyle.merge(style: quietText, child: subtitle!),
                ],
                if (trailing != null && below)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: DefaultTextStyle.merge(style: quietText, child: trailing!),
                  ),
              ],
            ),
          ),
          if (trailing != null && !below) ...[
            const SizedBox(width: 12),
            IconTheme.merge(
              data: const IconThemeData(color: slate),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.46),
                child: DefaultTextStyle.merge(style: quietText, child: trailing!),
              ),
            ),
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: onTap == null
            ? Align(alignment: Alignment.centerLeft, heightFactor: 1, child: row)
            : InkWell(onTap: onTap, child: row),
      ),
    );
  }
}

/// A thin bar that fills up. The same number is always written next to it.
class ProgressLine extends StatelessWidget {
  final double value; // 0 to 1
  const ProgressLine(this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
        duration: Duration(milliseconds: still ? 0 : 700),
        curve: Curves.easeOutCubic,
        builder: (_, shown, _) => LinearProgressIndicator(
          value: shown,
          minHeight: 6,
          color: sky,
          backgroundColor: line,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  final String title;
  final VoidCallback? onAdd; // shows a + button when it is given
  const Heading(this.title, {this.onAdd, super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: navy),
                ),
              ),
            ),
            if (onAdd != null)
              IconButton(
                tooltip: 'Add to $title',
                onPressed: onAdd,
                style: IconButton.styleFrom(
                  backgroundColor: skyTint,
                  foregroundColor: navy,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.add),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shown instead of an empty list.
class EmptyNote extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyNote(this.text, {this.icon = Icons.inbox_outlined, super.key});

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            IconTile(icon, size: 56),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: quietText),
          ],
        ),
      ),
    );
  }
}

/// One quiet line of text below or above a list.
class SmallNote extends StatelessWidget {
  final String text;
  const SmallNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Text(text, style: quietText),
    );
  }
}

/// A large number with a label, used on the dashboards.
class NumberCard extends StatelessWidget {
  final String label;
  final Object value;
  final IconData icon;
  final double? progress; // 0 to 1, shows a bar below the label
  const NumberCard(this.label, this.value, this.icon, {this.progress, super.key});

  static const style = TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: navy);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final number = value;
    return Expanded(
      child: Panel(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(icon, size: 40),
              const SizedBox(height: 12),
              FittedBox(
                child: number is int
                    ? TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: number.toDouble()),
                        duration: Duration(milliseconds: still ? 0 : 600),
                        curve: Curves.easeOutCubic,
                        builder: (_, shown, _) =>
                            Text('${shown.round()}', semanticsLabel: '$number', style: style),
                      )
                    : Text('$number', style: style),
              ),
              Text(label, style: quietText),
              if (progress != null) ...[const SizedBox(height: 8), ProgressLine(progress!)],
            ],
          ),
        ),
      ),
    );
  }
}

/// Two number cards of the same height.
class NumberRow extends StatelessWidget {
  final NumberCard first;
  final NumberCard second;
  const NumberRow(this.first, this.second, {super.key});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(width: 16), second],
      ),
    );
  }
}

/// The status of an event or a registration, for example "pending".
class StatusLabel extends StatelessWidget {
  final String status;
  const StatusLabel(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    // Colour is never the only sign: every status also has an icon and its name.
    final (color, icon) = switch (status) {
      'published' || 'confirmed' => (success, Icons.check_circle_outline),
      'completed' => (navy, Icons.flag_outlined),
      'pending' || 'waitlist' => (slate, Icons.hourglass_empty_outlined),
      _ => (danger, Icons.block_outlined),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.08), Colors.white),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              capitalized(status),
              style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// A white card that shrinks a little while it is pressed and lifts under the mouse.
class PressCard extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  const PressCard({required this.onTap, required this.child, super.key});

  @override
  State<PressCard> createState() => _PressCardState();
}

class _PressCardState extends State<PressCard> {
  bool pressed = false;
  bool active = false; // under the mouse, or chosen with the keyboard

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context); // the reduced-motion setting
    final time = Duration(milliseconds: still ? 0 : 140);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AnimatedScale(
        scale: pressed && !still ? 0.975 : 1,
        duration: time,
        child: AnimatedContainer(
          duration: time,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(corner),
            boxShadow: active
                ? const [BoxShadow(color: Color(0x2E001871), blurRadius: 32, offset: Offset(0, 12))]
                : softShadow,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(corner),
            border: Border.all(color: active ? sky : sky.withValues(alpha: 0), width: 1.5),
          ),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(corner),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (value) => setState(() => pressed = value),
              onHover: (value) => setState(() => active = value),
              onFocusChange: (value) => setState(() => active = value),
              splashColor: sky.withValues(alpha: 0.14),
              highlightColor: sky.withValues(alpha: 0.06),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A main button that cannot be pressed twice while it is working.
class ActionButton extends StatefulWidget {
  final String label;
  final Future<void> Function() onPressed;
  const ActionButton(this.label, {required this.onPressed, super.key});

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool busy = false;

  Future<void> press() async {
    setState(() => busy = true);
    await widget.onPressed();
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : press,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: navy),
            ),
            const SizedBox(width: 12),
          ],
          Flexible(
            child: Text(busy ? 'Please wait...' : widget.label, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

/// A rating from 1 to 5 as stars. Orange is only readable on navy, so they sit on a navy pill.
class Stars extends StatelessWidget {
  final int rating;
  const Stars(this.rating, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var star = 1; star <= 5; star++)
            Icon(star <= rating ? Icons.star : Icons.star_border, size: 18, color: orange),
        ],
      ),
    );
  }
}

/// The navy header of every page.
AppBar header(String title) => AppBar(flexibleSpace: const HeaderArt(), title: Text(title));

// ---------------------------------------------------------------- dates

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

String _clock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// "Wed 30 Dec, 12:00". The server sends UTC. Show it in the local time of the phone.
String dateText(String utc) {
  final time = DateTime.parse(utc).toLocal();
  final year = time.year == DateTime.now().year ? '' : ' ${time.year}';
  return '${_days[time.weekday - 1]} ${time.day} ${_months[time.month - 1]}$year, ${_clock(time)}';
}

/// "12:00 – 14:00", or only the start when there is no end.
String timeText(String start, String? end) {
  final from = _clock(DateTime.parse(start).toLocal());
  return end == null ? from : '$from – ${_clock(DateTime.parse(end).toLocal())}';
}

/// 1 becomes "Jan".
String monthName(int month) => _months[month - 1];

/// "7 Jan 2027".
String dayText(DateTime day) => '${day.day} ${monthName(day.month)} ${day.year}';

/// 0 becomes "Mon".
String dayName(int day) => _days[day];

/// "waitlist" becomes "Waitlist".
String capitalized(String word) =>
    word.isEmpty ? word : '${word[0].toUpperCase()}${word.substring(1)}';

/// The day of an event, large, like the stub of a ticket. Decoration only:
/// the same date is always written as text next to it.
class DateBlock extends StatelessWidget {
  final String utc;
  final Color color;
  final Color textColor;
  const DateBlock(this.utc, {this.color = navy, this.textColor = Colors.white, super.key});

  @override
  Widget build(BuildContext context) {
    final time = DateTime.parse(utc).toLocal();
    return ExcludeSemantics(
      child: Container(
        width: 64,
        height: 72,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(corner)),
        child: FittedBox(
          child: Column(
            children: [
              Text(
                '${time.day}',
                style: TextStyle(
                  fontSize: 28,
                  height: 1,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _months[time.month - 1],
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: textColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
