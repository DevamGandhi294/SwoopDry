import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Placeholder logo until Devv's own logo is ready (swap in assets later).
class SdLogo extends StatelessWidget {
  const SdLogo({super.key, this.size = 56, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: onDark ? SdColors.lime : SdColors.teal,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: Text(
        'S',
        style: TextStyle(
          fontSize: size * 0.55,
          fontWeight: FontWeight.w800,
          color: onDark ? SdColors.night : SdColors.lime,
          height: 1,
        ),
      ),
    );
  }
}

class SdCard extends StatelessWidget {
  const SdCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = SdColors.card,
    this.borderColor = SdColors.border,
    this.margin,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  final Color? borderColor;
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(18);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color,
        borderRadius: r,
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class Badge2 extends StatelessWidget {
  const Badge2(this.text,
      {super.key, this.bg = SdColors.limeSoft, this.fg = SdColors.teal});
  final String text;
  final Color bg;
  final Color fg;

  factory Badge2.lime(String t) =>
      Badge2(t, bg: SdColors.lime, fg: SdColors.night);
  factory Badge2.warn(String t) =>
      Badge2(t, bg: SdColors.warnSoft, fg: SdColors.warn);
  factory Badge2.danger(String t) =>
      Badge2(t, bg: SdColors.dangerSoft, fg: SdColors.danger);
  factory Badge2.muted(String t) =>
      Badge2(t, bg: SdColors.bg, fg: SdColors.muted);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Text(text,
            style: TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
      );
}

class Overline extends StatelessWidget {
  const Overline(this.text, {super.key, this.color = SdColors.muted});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w700,
          color: color));
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Row(children: [
          Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: SdColors.night))),
          ?trailing,
        ]),
      );
}

class ScreenIntro extends StatelessWidget {
  const ScreenIntro(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: SdColors.night,
                  height: 1.2)),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(subtitle!,
                style: const TextStyle(
                    fontSize: 14.5, color: SdColors.muted, height: 1.45)),
          ],
        ]),
      );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 14),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: SdColors.text)),
      );
}

/// Pill chips, single or multi select.
class PillChoice<T> extends StatelessWidget {
  const PillChoice({
    super.key,
    required this.options,
    required this.isSelected,
    required this.onTap,
    required this.label,
    this.isDisabled,
  });

  final List<T> options;
  final bool Function(T) isSelected;
  final bool Function(T)? isDisabled;
  final void Function(T) onTap;
  final String Function(T) label;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in options)
            _Pill(
              text: label(o),
              selected: isSelected(o),
              disabled: isDisabled?.call(o) ?? false,
              onTap: () => onTap(o),
            ),
        ],
      );
}

class _Pill extends StatelessWidget {
  const _Pill(
      {required this.text,
      required this.selected,
      required this.disabled,
      required this.onTap});
  final String text;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = disabled
        ? SdColors.faint
        : selected
            ? Colors.white
            : SdColors.text;
    return Material(
      color: selected ? SdColors.teal : Colors.white,
      shape: StadiumBorder(
          side: BorderSide(color: selected ? SdColors.teal : SdColors.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: disabled ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          child: Text(text,
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: fg,
                  decoration: disabled ? TextDecoration.lineThrough : null)),
        ),
      ),
    );
  }
}

/// − 3 + stepper.
class Counter extends StatelessWidget {
  const Counter({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, VoidCallback? f, {bool filled = false}) => SizedBox(
          width: 34,
          height: 34,
          child: Material(
            color: filled ? SdColors.teal : Colors.white,
            shape: CircleBorder(
                side: BorderSide(
                    color: filled ? SdColors.teal : SdColors.border)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: f,
              child: Icon(i,
                  size: 18,
                  color: filled
                      ? Colors.white
                      : (f == null ? SdColors.faint : SdColors.teal)),
            ),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      btn(Icons.remove, value > 0 ? () => onChanged(value - 1) : null),
      SizedBox(
        width: 34,
        child: Text('$value',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      ),
      btn(Icons.add, () => onChanged(value + 1), filled: true),
    ]);
  }
}

/// Fixed area at the bottom of a screen for the main button(s).
class BottomActions extends StatelessWidget {
  const BottomActions({super.key, required this.children, this.top});
  final List<Widget> children;
  final Widget? top;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: SdColors.bg,
          border: Border(top: BorderSide(color: SdColors.border)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (top != null) ...[top!, const SizedBox(height: 10)],
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              children[i],
            ],
          ]),
        ),
      );
}

/// Filled button that shows a spinner while [onPressed] runs.
class BusyButton extends StatefulWidget {
  const BusyButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.outlined = false});
  final String label;
  final Future<void> Function()? onPressed;
  final bool outlined;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onPressed == null || _busy ? null : _run;
    final child = _busy
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: widget.outlined ? SdColors.teal : Colors.white))
        : Text(widget.label);
    return widget.outlined
        ? OutlinedButton(onPressed: onTap, child: child)
        : FilledButton(
            onPressed: onTap,
            style: _busy
                ? FilledButton.styleFrom(
                    disabledBackgroundColor: SdColors.teal)
                : null,
            child: child);
  }
}

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(e.toString())));
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Round avatar with initials.
class Initials extends StatelessWidget {
  const Initials(this.text,
      {super.key, this.size = 44, this.bg = SdColors.aquaSoft});
  final String text;
  final double size;
  final Color bg;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Text(text,
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: SdColors.teal,
                fontSize: size * 0.34)),
      );
}

/// Icon in a soft rounded square, used in lists.
class IconTile extends StatelessWidget {
  const IconTile(this.icon,
      {super.key, this.bg = SdColors.aquaSoft, this.fg = SdColors.teal});
  final IconData icon;
  final Color bg;
  final Color fg;
  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: fg, size: 21),
      );
}

/// A row inside a settings/account list.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.onTap,
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            if (icon != null) ...[
              Icon(icon, color: SdColors.teal, size: 22),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 15)),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle!,
                            style: const TextStyle(
                                color: SdColors.muted, fontSize: 13)),
                      ),
                  ]),
            ),
            trailing ??
                (onTap != null
                    ? const Icon(Icons.chevron_right, color: SdColors.faint)
                    : const SizedBox()),
          ]),
        ),
      );
}

/// Grouped list card with dividers.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SdCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(indent: 16, endIndent: 16),
              children[i],
            ]
          ]),
        ),
      );
}

/// Small "demo only" button shown when running on the mock backend.
class DemoButton extends StatelessWidget {
  const DemoButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Center(
          child: TextButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.science_outlined, size: 18),
            label: Text('Demo: $label'),
            style: TextButton.styleFrom(foregroundColor: SdColors.violet),
          ),
        ),
      );
}

/// Generic loader for a Future with error + retry.
class FutureView<T> extends StatefulWidget {
  const FutureView({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;

  @override
  State<FutureView<T>> createState() => _FutureViewState<T>();
}

class _FutureViewState<T> extends State<FutureView<T>> {
  late Future<T> _f = widget.load();

  void _reload() => setState(() => _f = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _f,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.wifi_off_rounded,
                      size: 40, color: SdColors.faint),
                  const SizedBox(height: 12),
                  Text('${snap.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: _reload, child: const Text('Try again')),
                ]),
              ),
            );
          }
          if (!snap.hasData) {
            return const Center(
                child: CircularProgressIndicator(color: SdColors.teal));
          }
          return widget.builder(context, snap.data as T, _reload);
        },
      );
}
