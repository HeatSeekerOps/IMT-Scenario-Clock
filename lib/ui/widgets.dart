import 'package:flutter/material.dart';

import 'theme.dart';

/// Coloured status label ("RUNNING", "PAUSED", "TIME EXPIRED").
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text, required this.fill, required this.ink});

  final String text;
  final Color fill;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(3)),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.fade,
        softWrap: false,
        style: TextStyle(color: ink, fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 13),
      ),
    );
  }
}

/// Text that scales down (never up past [maxSize]) to fit its box.
class FitText extends StatelessWidget {
  const FitText(
    this.text, {
    super.key,
    required this.style,
    this.alignment = Alignment.center,
  });

  final String text;
  final TextStyle style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.contain,
      alignment: alignment,
      child: Text(text, maxLines: 1, style: style.copyWith(fontFeatures: tabular)),
    );
  }
}

/// One of the lower panels: stopwatch or a countdown timer.
class ClockPanel extends StatelessWidget {
  const ClockPanel({
    super.key,
    required this.title,
    required this.time,
    required this.timeColor,
    required this.pill,
    this.onTap,
  });

  final String title;
  final String time;
  final Color timeColor;
  final StatusPill pill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Palette.panel,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: Palette.panelHeader,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Palette.white, fontWeight: FontWeight.w800, letterSpacing: 1.1, fontSize: 15),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: FitText(
                  time,
                  style: TextStyle(color: timeColor, fontWeight: FontWeight.w800, fontSize: 96, height: 1.0),
                ),
              ),
            ),
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Center(child: pill)),
          ],
        ),
      ),
    );
  }
}
