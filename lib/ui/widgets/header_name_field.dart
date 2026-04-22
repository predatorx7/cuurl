import 'package:flutter/material.dart';
import '../../services/header_suggestions.dart';

/// Text field with autocomplete for standard HTTP header names.
class HeaderNameField extends StatefulWidget {
  final String initialValue;
  final ValueChanged<String> onChanged;

  const HeaderNameField({
    super.key,
    required this.initialValue,
    required this.onChanged,
  });

  @override
  State<HeaderNameField> createState() => _HeaderNameFieldState();
}

class _HeaderNameFieldState extends State<HeaderNameField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(covariant HeaderNameField old) {
    super.didUpdateWidget(old);
    if (old.initialValue != widget.initialValue && _controller.text != widget.initialValue) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: _controller,
      focusNode: FocusNode(),
      optionsBuilder: (value) {
        if (value.text.isEmpty) return const Iterable<String>.empty();
        return suggestHeaders(value.text).take(8);
      },
      onSelected: (sel) {
        _controller.text = sel;
        widget.onChanged(sel);
      },
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: const InputDecoration(hintText: 'Header name'),
          style: const TextStyle(fontSize: 13),
          onChanged: widget.onChanged,
          onSubmitted: (_) => onFieldSubmitted(),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(6),
            color: Theme.of(context).colorScheme.surface,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, maxWidth: 280),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final opt = options.elementAt(index);
                  return InkWell(
                    onTap: () => onSelected(opt),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      child: Text(opt, style: const TextStyle(fontSize: 13)),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
