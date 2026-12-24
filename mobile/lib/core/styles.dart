// Colours, theme and small widgets that several screens share.
import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';

const ink = Color(0xFF143C53);
const ocean = Color(0xFF087F7A);
const pale = Color(0xFFE2F2F0);
const muted = Color(0xFF5F6F7A);
const danger = Color(0xFFB3403A);

ThemeData eventTheme() {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: ocean),
    scaffoldBackgroundColor: const Color(0xFFF6F8F9),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    ),
    cardTheme: const CardThemeData(color: Colors.white, elevation: 1),
  );
}

// ---------------------------------------------------------------- messages

/// Attached to the root of the app, so a message can be shown from anywhere.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

void showMessage(String text, {bool error = false}) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? danger : ink));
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
    final color = switch (status) {
      'published' || 'confirmed' => ocean,
      'completed' => ink,
      'pending' || 'waitlist' => const Color(0xFF8A5A00),
      _ => danger,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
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
