import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ztaxi_theme.dart';

/// The Ztaxi mark: a bold Z on a taxi-yellow tile.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 52});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ZColors.taxi,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Text(
        'Z',
        style: TextStyle(
          color: ZColors.onTaxi,
          fontSize: size * 0.62,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
    ),
  );
}

/// Mark, name and tagline at the top of the access screens.
class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    children: [
      BrandMark(),
      SizedBox(width: 14),
      Flexible(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ztaxi',
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                height: 1.1,
              ),
            ),
            Text(
              'Muévete por Zamora.',
              style: TextStyle(color: ZColors.muted, fontSize: 15),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Title of a sheet or a screen, with an optional line under it.
class SheetHeading extends StatelessWidget {
  const SheetHeading(this.title, {super.key, this.detail, this.trailing});

  final String title;
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 12),
            trailing,
          ],
        ],
      ),
      if (detail case final detail?) ...[
        const SizedBox(height: 6),
        Text(
          detail,
          style: const TextStyle(
            color: ZColors.muted,
            fontSize: 15,
            height: 1.35,
          ),
        ),
      ],
    ],
  );
}

enum NoticeTone { info, problem }

/// Something to know next to the action: a cancelled trip, a lost signal.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.text,
    this.tone = NoticeTone.info,
    this.onClose,
    this.action,
  });

  final String text;
  final NoticeTone tone;
  final VoidCallback? onClose;

  /// A button under the text, such as «Abrir Ajustes».
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final problem = tone == NoticeTone.problem;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 12, onClose == null ? 14 : 4, 12),
        decoration: BoxDecoration(
          color: problem ? const Color(0xff2c1a19) : ZColors.raised,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: problem ? const Color(0xff5a2a26) : ZColors.line,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                problem
                    ? Icons.error_outline_rounded
                    : Icons.info_outline_rounded,
                color: problem ? ZColors.danger : ZColors.taxi,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: const TextStyle(color: ZColors.ink, height: 1.35),
                  ),
                  if (action case final action?) action,
                ],
              ),
            ),
            if (onClose case final close?)
              IconButton(
                tooltip: 'Cerrar aviso',
                onPressed: close,
                icon: const Icon(Icons.close_rounded, size: 20),
                color: ZColors.muted,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rings that spread from an icon, for "looking for a taxi" or "waiting
/// for requests".
class RadarPulse extends StatefulWidget {
  const RadarPulse({
    super.key,
    this.size = 64,
    this.color = ZColors.taxi,
    this.icon = Icons.local_taxi_rounded,
  });

  final double size;
  final Color color;
  final IconData icon;

  @override
  State<RadarPulse> createState() => _RadarPulseState();
}

class _RadarPulseState extends State<RadarPulse>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    // Animations off (accessibility setting or tests): a still ring.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
      _controller.repeat();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _RadarPainter(_controller, widget.color),
        child: Center(
          child: Container(
            width: widget.size * 0.5,
            height: widget.size * 0.5,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.icon,
              color: ZColors.onTaxi,
              size: widget.size * 0.28,
            ),
          ),
        ),
      ),
    ),
  );
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.animation, this.color) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final inner = size.shortestSide * 0.25;
    final outer = size.shortestSide / 2;
    for (var ring = 0; ring < 2; ring++) {
      final t = (animation.value + ring / 2) % 1;
      final radius = inner + (outer - inner) * t;
      final alpha = (1 - t) * 0.45;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = color.withValues(alpha: math.max(0, alpha)),
      );
    }
  }

  @override
  bool shouldRepaint(_RadarPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.animation != animation;
}
