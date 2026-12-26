// The charts of the Insights page. They are drawn with normal Flutter widgets,
// so they need no extra package. Every value is also written as text.
import 'dart:math';

import 'package:flutter/material.dart';

import 'styles.dart';

// These two blues stay different for colour-blind people.
const strong = Color(0xFF0B4FA8); // the main value, for example people who came
const pale = Color(0xFFBFD6EE); // the rest, for example people who did not come

const _small = TextStyle(fontSize: 13, height: 1.35, color: slate);
const _value = TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w700, color: ink);

/// A card with a title, one line that explains the chart, and the chart.
class ChartCard extends StatelessWidget {
  final String title;
  final String note;
  final Widget child;
  final List<LegendItem> legend;
  const ChartCard({
    required this.title,
    required this.note,
    required this.child,
    this.legend = const [],
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(title, style: cardTitle)),
            const SizedBox(height: 4),
            Text(note, style: quietText),
            if (legend.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 16, runSpacing: 4, children: legend),
            ],
            const SizedBox(height: 20),
            child,
          ],
        ),
      ),
    );
  }
}

/// A small coloured square with its meaning.
class LegendItem extends StatelessWidget {
  final Color color;
  final String text;
  const LegendItem(this.color, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          TextSpan(text: text),
        ],
      ),
      style: _small,
    );
  }
}

/// Lets a chart grow when it appears. [builder] gets a number from 0 to 1.
class Grow extends StatelessWidget {
  final Widget Function(double part) builder;
  const Grow(this.builder, {super.key});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: still ? 0 : 700),
      curve: Curves.easeOutCubic,
      builder: (_, part, _) => builder(part),
    );
  }
}

/// One horizontal bar with its name and value above it.
/// [value] is the dark part and [whole] the pale part behind it, both from 0 to 1.
class BarRow extends StatelessWidget {
  final String name;
  final String text;
  final String? detail;
  final double value;
  final double? whole;
  final bool centered;
  final VoidCallback? onTap;
  const BarRow({
    required this.name,
    required this.text,
    this.detail,
    required this.value,
    this.whole,
    this.centered = false,
    this.onTap,
    super.key,
  });

  Widget bar(double size, Color color) {
    return FractionallySizedBox(
      alignment: centered ? Alignment.center : Alignment.centerLeft,
      widthFactor: size.clamp(0, 1).toDouble(),
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: centered
              ? BorderRadius.circular(4)
              : const BorderRadius.horizontal(right: Radius.circular(4)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final below = MediaQuery.textScalerOf(context).scale(10) > 14; // very large text
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(name, style: _value.copyWith(fontWeight: FontWeight.w600)),
              ),
              if (!below) ...[const SizedBox(width: 12), Text(text, style: _value)],
              if (onTap != null) const Icon(Icons.chevron_right_outlined, size: 20, color: slate),
            ],
          ),
          if (below) Text(text, style: _value),
          if (detail != null) Text(detail!, style: _small),
          const SizedBox(height: 6),
          SizedBox(
            height: 14,
            child: Grow(
              (part) => Stack(
                fit: StackFit.expand,
                children: [if (whole != null) bar(whole! * part, pale), bar(value * part, strong)],
              ),
            ),
          ),
        ],
      ),
    );
    return MergeSemantics(
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

/// Standing bars with the value on top, for a few groups with a natural order.
class ColumnChart extends StatelessWidget {
  final List<(String, int)> values;
  const ColumnChart(this.values, {super.key});

  @override
  Widget build(BuildContext context) {
    final sum = values.fold(0, (sum, item) => sum + item.$2);
    final highest = max(1, values.map((item) => item.$2).reduce(max));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (name, value) in values)
          Expanded(
            child: MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    FittedBox(
                      child: Text('${sum == 0 ? 0 : (100 * value / sum).round()}%', style: _value),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 120,
                      alignment: Alignment.bottomCenter,
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: line)),
                      ),
                      child: Grow(
                        (part) => Container(
                          width: 24,
                          height: 119 * part * value / highest,
                          decoration: BoxDecoration(
                            color: value == highest ? strong : pale,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(name, textAlign: TextAlign.center, style: _small),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One month in the [TrendChart].
typedef TrendPoint = ({String label, String name, int events, int registered, int attended});

/// Two lines over time. Touch the chart, or move the mouse over it, to read one month.
class TrendChart extends StatefulWidget {
  final List<TrendPoint> points;
  const TrendChart(this.points, {super.key});

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  int? touched;

  void choose(double x, double width) {
    final index = (x / width * widget.points.length).floor();
    setState(() => touched = index.clamp(0, widget.points.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final selected = min(touched ?? points.length - 1, points.length - 1);
    final month = points[selected];
    final highest = points.fold(0, (top, point) => max(top, point.registered));
    final top = niceTop(highest);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            month.events == 0
                ? '${month.name}: no events'
                : '${month.name}: ${month.registered} registered, ${month.attended} attended',
            style: _value,
          ),
        ),
        const SizedBox(height: 12),
        Text('$top people', style: _small),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (_, box) => MouseRegion(
            onHover: (event) => choose(event.localPosition.dx, box.maxWidth),
            child: GestureDetector(
              onTapDown: (event) => choose(event.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (event) => choose(event.localPosition.dx, box.maxWidth),
              child: Semantics(
                label: [
                  for (final point in points)
                    '${point.name}: ${point.registered} registered, ${point.attended} attended',
                ].join('. '),
                child: Grow(
                  (part) => CustomPaint(
                    size: Size(box.maxWidth, 160),
                    painter: _TrendPainter(points, top, selected, part),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final (index, point) in points.indexed)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(point.label, style: index == selected ? _value : _small),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The next round number for the top of the chart: 47 becomes 50.
int niceTop(int highest) {
  if (highest <= 4) return 4;
  final step = pow(10, highest.toString().length - 1).toInt();
  for (final factor in [1, 2, 3, 4, 5, 6, 8, 10]) {
    if (step * factor >= highest) return step * factor;
  }
  return step * 10;
}

class _TrendPainter extends CustomPainter {
  final List<TrendPoint> points;
  final int top;
  final int selected;
  final double part;
  _TrendPainter(this.points, this.top, this.selected, this.part);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = line;
    for (final height in [0.0, 0.5, 1.0]) {
      canvas.drawLine(
        Offset(0, size.height * height),
        Offset(size.width, size.height * height),
        grid,
      );
    }
    Offset place(int index, int value) =>
        Offset((index + 0.5) * size.width / points.length, size.height * (1 - part * value / top));
    final x = place(selected, 0).dx;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = slate);

    void draw(Color color, int Function(TrendPoint) value) {
      final spots = [for (var i = 0; i < points.length; i++) place(i, value(points[i]))];
      final path = Path()..addPolygon(spots, false);
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      for (final (index, spot) in spots.indexed) {
        canvas.drawCircle(spot, index == selected ? 7 : 5, Paint()..color = Colors.white);
        canvas.drawCircle(spot, index == selected ? 5 : 3, Paint()..color = color);
      }
    }

    draw(sky, (point) => point.registered);
    draw(strong, (point) => point.attended);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.points != points || old.selected != selected || old.part != part;
}

/// Attendance for each weekday and starting time. A darker square means more people came.
class TimeGrid extends StatelessWidget {
  /// (day, starting time) gives (attendance in percent, number of events).
  final Map<(int, int), (int, int)> cells;
  const TimeGrid(this.cells, {super.key});

  // The university closes at 17:00. The server uses the same four groups.
  static const parts = ['Before 10', '10–12', '12–14', 'From 14'];

  /// Sunday to Thursday. Friday and Saturday appear only if there was an event.
  List<int> get days => [
    for (final day in [6, 0, 1, 2, 3, 4, 5])
      if ((day != 4 && day != 5) || cells.keys.any((cell) => cell.$1 == day)) day,
  ];

  Widget cell(int day, int part) {
    final data = cells[(day, part)];
    if (data == null) {
      return ExcludeSemantics(
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: mist, borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
    final (attendance, events) = data;
    final color = Color.lerp(const Color(0xFFDCEAF8), strong, attendance / 100)!;
    final text =
        '${dayName(day)}, ${parts[part]}: $attendance% came '
        '($events ${events == 1 ? 'event' : 'events'})';
    return Semantics(
      label: text,
      child: Tooltip(
        message: text,
        excludeFromSemantics: true,
        triggerMode: TooltipTriggerMode.tap,
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$attendance%',
                style: _value.copyWith(
                  color: color.computeLuminance() < 0.179 ? Colors.white : Colors.black,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget label(String text) => ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(text, style: _small),
      ),
    );
    return Table(
      columnWidths: const {0: FixedColumnWidth(44)},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox(height: 28),
            for (final part in parts) Padding(padding: const EdgeInsets.all(2), child: label(part)),
          ],
        ),
        for (final day in days)
          TableRow(
            children: [
              Align(alignment: Alignment.centerLeft, child: label(dayName(day))),
              for (var part = 0; part < parts.length; part++) cell(day, part),
            ],
          ),
      ],
    );
  }
}
