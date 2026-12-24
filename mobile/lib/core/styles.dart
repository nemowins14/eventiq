// Colours, theme and small widgets that several screens share.
import 'dart:async';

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

// Names from the first design. They disappear when the last screens are restyled.
const ocean = navy;
const pale = skyTint;
const muted = slate;

// ---------------------------------------------------------------- shapes and text

const corner = 16.0;

/// Soft shadow with a little navy in it.
const softShadow = [
  BoxShadow(color: Color(0x14001871), blurRadius: 24, offset: Offset(0, 8)),
  BoxShadow(color: Color(0x0A001871), blurRadius: 4, offset: Offset(0, 1)),
];

const cardTitle = TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: ink);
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

  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: mist,
    appBarTheme: const AppBarTheme(
      backgroundColor: navy,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 72,
      shape: RoundedRectangleBorder(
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
    badgeTheme: const BadgeThemeData(
      backgroundColor: orange,
      textColor: ink,
      textStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIconColor: slate,
      hintStyle: const TextStyle(color: slate),
      labelStyle: const TextStyle(color: slate),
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
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? danger : navy));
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

Future<bool> confirm(BuildContext context, String title, String text, String action) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Go back')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(action)),
      ],
    ),
  );
  return answer ?? false;
}

/// Ask for one or more short texts. Returns null if the user cancels.
Future<List<String>?> askTexts(BuildContext context, String title, List<String> labels) {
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
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  decoration: InputDecoration(labelText: labels[i]),
                  obscureText: labels[i].contains('password'),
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
    if (data != null) return widget.builder(data as T, reload);
    if (error != null) {
      return [
        const SizedBox(height: 80),
        const Icon(Icons.cloud_off, size: 48, color: muted),
        const SizedBox(height: 12),
        Text(error!, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Center(
          child: OutlinedButton(onPressed: reload, child: const Text('Try again')),
        ),
      ];
    }
    return [
      const SizedBox(height: 120),
      const Center(child: CircularProgressIndicator()),
      const SizedBox(height: 16),
      if (slow)
        const Text(
          'The server is starting. This can take up to a minute.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: content(),
      ),
    );
  }
}

// ---------------------------------------------------------------- small widgets

class Heading extends StatelessWidget {
  final String title;
  final VoidCallback? onAdd; // shows a + button when it is given
  const Heading(this.title, {this.onAdd, super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: ink),
            ),
          ),
          if (onAdd != null)
            IconButton(
              tooltip: 'Add to $title',
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_outline, color: ocean),
            ),
        ],
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(text, style: const TextStyle(color: muted)),
    );
  }
}

/// A large number with a label, used on the dashboards.
class NumberCard extends StatelessWidget {
  final String label;
  final Object value;
  const NumberCard(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(
                '$value',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: ocean),
              ),
              Text(label, style: const TextStyle(color: muted)),
            ],
          ),
        ),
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
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              status,
              style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// A white card that shrinks a little while it is pressed.
class PressCard extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  const PressCard({required this.onTap, required this.child, super.key});

  @override
  State<PressCard> createState() => _PressCardState();
}

class _PressCardState extends State<PressCard> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context); // the reduced-motion setting
    return AnimatedScale(
      scale: pressed && !still ? 0.98 : 1,
      duration: still ? Duration.zero : const Duration(milliseconds: 120),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(corner),
          boxShadow: softShadow,
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(corner),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (value) => setState(() => pressed = value),
            splashColor: sky.withValues(alpha: 0.12),
            highlightColor: sky.withValues(alpha: 0.06),
            child: widget.child,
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
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
      child: Text(busy ? 'Please wait...' : widget.label),
    );
  }
}

/// A rating from 1 to 5 as stars.
class Stars extends StatelessWidget {
  final int rating;
  const Stars(this.rating, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var star = 1; star <= 5; star++)
          Icon(star <= rating ? Icons.star : Icons.star_border, size: 20, color: ocean),
      ],
    );
  }
}

// ---------------------------------------------------------------- dates

/// The server sends UTC. Show it in the local time of the phone.
String dateText(String utc) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final time = DateTime.parse(utc).toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${days[time.weekday - 1]} ${time.day}/${time.month}/${time.year}, '
      '${two(time.hour)}:${two(time.minute)}';
}
