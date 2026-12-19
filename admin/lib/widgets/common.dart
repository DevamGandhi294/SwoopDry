import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/admin_api.dart';
import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';

class SdLogo extends StatelessWidget {
  const SdLogo({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.28),
    child: Image.asset('assets/brand/logo.png', width: size, height: size, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
  );
}

/// White rounded card with an optional title row.
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(20)});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: SdColors.border),
      ),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: SdColors.night),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 14),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 12,
        spacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: SdColors.night, letterSpacing: -0.4),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: const TextStyle(color: SdColors.muted, fontSize: 14)),
              ],
            ],
          ),
          Wrap(spacing: 10, runSpacing: 10, children: actions),
        ],
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.bg = SdColors.aquaSoft, this.fg = SdColors.teal});
  final String text;
  final Color bg;
  final Color fg;

  factory Pill.status(String status) {
    final (bg, fg) = switch (status) {
      'awaitingLaundry' => (SdColors.warnSoft, SdColors.warn),
      'riderToPickup' || 'pickedUp' || 'outForDelivery' => (SdColors.aquaSoft, SdColors.teal),
      'receivedAtLaundry' || 'washing' || 'drying' || 'ironing' => (SdColors.violetSoft, SdColors.violet),
      'packed' => (SdColors.limeSoft, SdColors.teal),
      'delivered' => (const Color(0xFFE8F5E9), const Color(0xFF2E7D32)),
      'cancelled' => (SdColors.bg, SdColors.muted),
      _ => (SdColors.bg, SdColors.muted),
    };
    return Pill(statusLabel(status), bg: bg, fg: fg);
  }
  factory Pill.warn(String t) => Pill(t, bg: SdColors.warnSoft, fg: SdColors.warn);
  factory Pill.danger(String t) => Pill(t, bg: SdColors.dangerSoft, fg: SdColors.danger);
  factory Pill.ok(String t) => Pill(t, bg: SdColors.limeSoft, fg: SdColors.teal);
  factory Pill.grey(String t) => Pill(t, bg: SdColors.bg, fg: SdColors.muted);
  factory Pill.express() => const Pill('Express', bg: SdColors.lime, fg: SdColors.night);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

/// Label on the left, value on the right.
class KV extends StatelessWidget {
  const KV(this.label, this.value, {super.key, this.valueWidget, this.labelWidth = 130});
  final String label;
  final String? value;
  final Widget? valueWidget;
  final double labelWidth;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(label, style: const TextStyle(color: SdColors.muted, fontSize: 14)),
        ),
        Expanded(
          child:
              valueWidget ??
              SelectableText(
                value ?? '—',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: SdColors.text),
              ),
        ),
      ],
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(fontSize: 11.5, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: SdColors.muted),
    ),
  );
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.note, this.noteColor = SdColors.muted, this.onTap});
  final String label;
  final String value;
  final String? note;
  final Color noteColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: SdColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(fontSize: 11.5, letterSpacing: 0.6, color: SdColors.muted, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: SdColors.night),
              ),
              if (note != null) ...[
                const SizedBox(height: 4),
                Text(
                  note!,
                  style: TextStyle(fontSize: 13, color: noteColor, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Photo from an upload URL. Mock URLs and broken images show a placeholder.
class PhotoThumb extends StatelessWidget {
  const PhotoThumb(this.url, {super.key, this.size = 72, this.label});
  final String? url;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final u = url;
    final placeholder = Container(
      width: size,
      height: size,
      color: SdColors.bg,
      alignment: Alignment.center,
      child: const Icon(Icons.photo_camera_outlined, color: SdColors.faint),
    );
    final img = u == null || u.startsWith('mock://')
        ? placeholder
        : Image.network(
            photoSrc(u),
            width: size,
            height: size,
            fit: BoxFit.cover,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, _, _) => placeholder,
          );
    final tile = ClipRRect(borderRadius: BorderRadius.circular(12), child: img);
    final withTap = u == null || u.startsWith('mock://')
        ? tile
        : InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => Dialog(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.network(photoSrc(u), fit: BoxFit.contain, webHtmlElementStrategy: WebHtmlElementStrategy.fallback),
                ),
              ),
            ),
            child: tile,
          );
    if (label == null) return withTap;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        withTap,
        const SizedBox(height: 4),
        SizedBox(
          width: size,
          child: Text(
            label!,
            style: const TextStyle(fontSize: 12, color: SdColors.muted),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      children: [
        Icon(icon, color: SdColors.faint, size: 32),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: SdColors.muted),
        ),
      ],
    ),
  );
}

class ErrorNote extends StatelessWidget {
  const ErrorNote(this.error, {super.key, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_outlined, color: SdColors.danger, size: 32),
        const SizedBox(height: 8),
        Text(
          '$error',
          textAlign: TextAlign.center,
          style: const TextStyle(color: SdColors.text),
        ),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    ),
  );
}

/// Runs an API call, shows a snackbar on success/failure and signs out on 401.
Future<T?> runAction<T>(BuildContext context, Future<T> Function() call, {String? success}) async {
  final messenger = ScaffoldMessenger.of(context);
  final session = SessionScope.read(context);
  try {
    final r = await call();
    if (success != null) messenger.showSnackBar(SnackBar(content: Text(success)));
    return r;
  } on ApiException catch (e) {
    if (e.unauthorized) {
      await session.signOut();
    } else {
      messenger.showSnackBar(SnackBar(content: Text(e.message), backgroundColor: SdColors.danger));
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e'), backgroundColor: SdColors.danger));
  }
  return null;
}

Future<bool> confirm(BuildContext context, {required String title, String? body, String ok = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
      content: body == null ? null : ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(body)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: SdColors.danger) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Asks for a line of text (e.g. a reject reason). Null when cancelled.
Future<String?> askText(BuildContext context, {required String title, String? hint, String ok = 'Save', String initial = ''}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(hintText: hint),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Back')),
        FilledButton(
          onPressed: () {
            final t = ctrl.text.trim();
            if (t.isNotEmpty) Navigator.pop(c, t);
          },
          child: Text(ok),
        ),
      ],
    ),
  );
}

/// Loads data with [load], shows a spinner / error, and rebuilds with [builder].
/// Call [AsyncViewState.reload] (via a GlobalKey) or pass [refreshEvery].
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder, this.refreshEvery});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final Duration? refreshEvery;

  @override
  State<AsyncView<T>> createState() => AsyncViewState<T>();
}

class AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    reload();
    if (widget.refreshEvery != null) {
      _timer = Timer.periodic(widget.refreshEvery!, (_) => reload(quiet: true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> reload({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = _data == null);
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.unauthorized) {
        await SessionScope.read(context).signOut();
        return;
      }
      if (!quiet || _data == null) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (!quiet || _data == null) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _data == null) return ErrorNote(_error!, onRetry: reload);
    return widget.builder(context, _data as T, reload);
  }
}
