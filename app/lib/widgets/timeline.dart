import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

enum StepState2 { done, current, todo }

class TimelineStep {
  TimelineStep(this.title, {this.subtitle, this.state = StepState2.todo});
  final String title;
  final String? subtitle;
  final StepState2 state;
}

/// Vertical timeline: ✓ done, ● current, numbered todo.
class Timeline extends StatelessWidget {
  const Timeline({super.key, required this.steps});
  final List<TimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var i = 0; i < steps.length; i++)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 30,
              child: Column(children: [
                _dot(steps[i].state, i + 1),
                if (i < steps.length - 1)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: steps[i].state == StepState2.done
                          ? SdColors.aqua
                          : SdColors.border,
                    ),
                  ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16, top: 3),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(steps[i].title,
                          style: TextStyle(
                              fontWeight: steps[i].state == StepState2.todo
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color: steps[i].state == StepState2.todo
                                  ? SdColors.muted
                                  : SdColors.text)),
                      if (steps[i].subtitle != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(steps[i].subtitle!,
                              style: const TextStyle(
                                  color: SdColors.muted, fontSize: 12.5)),
                        ),
                    ]),
              ),
            ),
          ]),
        ),
    ]);
  }

  Widget _dot(StepState2 s, int n) {
    switch (s) {
      case StepState2.done:
        return Container(
          width: 24,
          height: 24,
          decoration:
              const BoxDecoration(color: SdColors.teal, shape: BoxShape.circle),
          child: const Icon(Icons.check, size: 15, color: Colors.white),
        );
      case StepState2.current:
        return Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
              color: SdColors.lime,
              shape: BoxShape.circle,
              border: Border.all(color: SdColors.teal, width: 2)),
        );
      case StepState2.todo:
        return Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: SdColors.border, width: 1.5)),
          child: Text('$n',
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: SdColors.muted)),
        );
    }
  }
}

/// Thin segmented progress bar (home "active order" strip).
class SegmentBar extends StatelessWidget {
  const SegmentBar({super.key, required this.total, required this.done, this.onDark = false});
  final int total;
  final int done;
  final bool onDark;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < done - 1
                    ? (onDark ? SdColors.aqua : SdColors.teal)
                    : i == done - 1
                        ? (onDark ? SdColors.lime : SdColors.aqua)
                        : (onDark ? Colors.white24 : SdColors.border),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ]
      ]);
}
