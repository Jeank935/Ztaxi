import 'package:flutter/material.dart';

import 'ztaxi_theme.dart';

/// How far the map runs under the sheet, so its rounded corners show map.
const mapUnderSheet = 28.0;

const _floatingShadow = [
  BoxShadow(color: Color(0x73000000), blurRadius: 16, offset: Offset(0, 4)),
];

/// The map on top and the sheet at the bottom; the map ends just under the
/// sheet's rounded corners, so its centre stays in the visible part.
class MapWithSheet extends StatelessWidget {
  const MapWithSheet({super.key, required this.map, required this.sheet});

  final Widget map;
  final Widget sheet;

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
    delegate: _MapWithSheetLayout(),
    children: [
      LayoutId(id: _Slot.map, child: map),
      LayoutId(id: _Slot.sheet, child: sheet),
    ],
  );
}

enum _Slot { map, sheet }

class _MapWithSheetLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final sheet = layoutChild(
      _Slot.sheet,
      BoxConstraints(
        minWidth: size.width,
        maxWidth: size.width,
        maxHeight: size.height,
      ),
    );
    final mapHeight = (size.height - sheet.height + mapUnderSheet).clamp(
      0.0,
      size.height,
    );
    layoutChild(_Slot.map, BoxConstraints.tight(Size(size.width, mapHeight)));
    positionChild(_Slot.map, Offset.zero);
    positionChild(_Slot.sheet, Offset(0, size.height - sheet.height));
  }

  @override
  bool shouldRelayout(_MapWithSheetLayout oldDelegate) => false;
}

/// The dark sheet under the map. Scrolls when its content does not fit.
class MapSheet extends StatelessWidget {
  const MapSheet({super.key, required this.child, this.maxHeight = 0.62});

  final Widget child;

  /// Fraction of the screen height the sheet may take.
  final double maxHeight;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: ZColors.night,
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      boxShadow: [
        BoxShadow(
          color: Color(0x80000000),
          blurRadius: 28,
          offset: Offset(0, -8),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * maxHeight,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xff2f3944),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                layoutBuilder:
                    (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [...previous, if (current != null) current],
                    ),
                child: child,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Dark, slightly see-through surface for controls over the map.
class MapGlass extends StatelessWidget {
  const MapGlass({super.key, required this.child, this.circle = false});

  final Widget child;
  final bool circle;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(24),
      boxShadow: _floatingShadow,
    ),
    child: Material(
      color: ZColors.glass,
      clipBehavior: Clip.antiAlias,
      shape:
          circle
              ? const CircleBorder(side: BorderSide(color: ZColors.line))
              : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: ZColors.line),
              ),
      child: child,
    ),
  );
}

/// Round 48 px button over the map.
class MapButton extends StatelessWidget {
  const MapButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color = ZColors.ink,
    this.busy = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color color;

  /// Shows a spinner instead of the icon.
  final bool busy;

  @override
  Widget build(BuildContext context) => MapGlass(
    circle: true,
    child: IconButton(
      tooltip: tooltip,
      onPressed: busy ? null : onPressed,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon:
          busy
              ? SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
              : Icon(icon, color: color, size: 22),
    ),
  );
}

/// Pill over the map with a short status, such as the taxis nearby.
class MapPill extends StatelessWidget {
  const MapPill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MapGlass(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [Flexible(child: child)],
        ),
      ),
    ),
  );
}

/// Small coloured dot with a soft halo, for "connected" or "available".
class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: 0.35), spreadRadius: 4),
      ],
    ),
  );
}

/// Pin fixed at the centre of the map: the map moves under it. Its tip is
/// exactly on the centre; it lifts while the map moves.
class CenterPin extends StatelessWidget {
  const CenterPin({
    super.key,
    required this.label,
    required this.lifted,
    this.destination = false,
  });

  final String label;
  final bool lifted;

  /// A square coral head instead of the round green pickup one.
  final bool destination;

  static const _lift = 12.0;

  @override
  Widget build(BuildContext context) {
    final color = destination ? ZColors.destination : ZColors.go;
    return IgnorePointer(
      child: Stack(
        children: [
          Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: lifted ? 10 : 14,
              height: lifted ? 4 : 5,
              decoration: BoxDecoration(
                color: Color(lifted ? 0x59000000 : 0x8c000000),
                borderRadius: const BorderRadius.all(Radius.elliptical(7, 3)),
              ),
            ),
          ),
          Center(
            child: FractionalTranslation(
              translation: const Offset(0, -0.5),
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                padding: EdgeInsets.only(bottom: lifted ? _lift : 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: lifted ? 0 : 1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: ZColors.ink,
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: _floatingShadow,
                        ),
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: ZColors.night,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    Container(width: 2, height: 8, color: ZColors.ink),
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: color,
                        shape:
                            destination ? BoxShape.rectangle : BoxShape.circle,
                        borderRadius:
                            destination ? BorderRadius.circular(7) : null,
                        border: Border.all(color: ZColors.ink, width: 4),
                        boxShadow: _floatingShadow,
                      ),
                    ),
                    Container(
                      width: 3,
                      height: 16,
                      decoration: BoxDecoration(
                        color: ZColors.ink,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
