import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Small number box used in tables and forms.
class NumBox extends StatefulWidget {
  const NumBox({
    super.key,
    required this.value,
    required this.onChanged,
    this.prefix,
    this.suffix,
    this.width = 110,
    this.decimal = false,
    this.allowEmpty = false,
    this.hint,
  });
  final num? value;
  final ValueChanged<num?> onChanged;
  final String? prefix;
  final String? suffix;
  final double width;
  final bool decimal;
  final bool allowEmpty;
  final String? hint;

  @override
  State<NumBox> createState() => _NumBoxState();
}

class _NumBoxState extends State<NumBox> {
  late final _c = TextEditingController(text: widget.value == null ? '' : _fmt(widget.value!));

  String _fmt(num v) => widget.decimal ? (v % 1 == 0 ? v.toInt().toString() : v.toString()) : v.round().toString();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: _c,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(widget.decimal ? r'[0-9.\-]' : r'[0-9]'))],
        decoration: InputDecoration(prefixText: widget.prefix, suffixText: widget.suffix, hintText: widget.hint),
        onChanged: (s) {
          final v = widget.decimal ? double.tryParse(s) : int.tryParse(s);
          if (v != null || (widget.allowEmpty && s.isEmpty)) widget.onChanged(v);
        },
      ),
    );
  }
}

class TextBox extends StatefulWidget {
  const TextBox({super.key, required this.value, required this.onChanged, this.width, this.hint});
  final String value;
  final ValueChanged<String> onChanged;
  final double? width;
  final String? hint;
  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  late final _c = TextEditingController(text: widget.value);
  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: TextField(
      controller: _c,
      decoration: InputDecoration(hintText: widget.hint),
      onChanged: widget.onChanged,
    ),
  );
}

/// Form row: label + help on the left, control on the right.
class FieldRow extends StatelessWidget {
  const FieldRow({super.key, required this.label, this.help, required this.child});
  final String label;
  final String? help;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: SdColors.text),
        ),
        if (help != null) Text(help!, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: narrow
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [text, const SizedBox(height: 6), child])
          : Row(
              children: [
                Expanded(child: text),
                const SizedBox(width: 16),
                child,
              ],
            ),
    );
  }
}
