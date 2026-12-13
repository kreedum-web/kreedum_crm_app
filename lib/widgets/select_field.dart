import 'package:flutter/material.dart';

/// One choice in a [SelectField].
class SelectOption<T> {
  const SelectOption(this.value, this.label, {this.subtitle, this.icon});
  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
}

/// Our own "dropdown": looks exactly like the app's text fields, and opens a
/// bottom sheet with the options (big touch targets, a check on the chosen one,
/// search when the list is long). Used everywhere instead of Flutter's default
/// dropdown so every picker matches the app's style.
class SelectField<T> extends FormField<T> {
  SelectField({
    super.key,
    required String label,
    required List<SelectOption<T>> options,
    T? value,
    ValueChanged<T?>? onChanged,
    String hint = 'Choose',
    String? helperText,
    super.validator,
    bool enabled = true,
    IconData? prefixIcon,
  }) : super(
          initialValue: value,
          enabled: enabled,
          builder: (state) {
            final context = state.context;
            final theme = Theme.of(context);
            SelectOption<T>? selected;
            for (final o in options) {
              if (o.value == state.value) selected = o;
            }
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: !enabled
                  ? null
                  : () async {
                      final picked = await _openSheet<T>(context, label, options, state.value);
                      if (picked == null) return;
                      state.didChange(picked.value);
                      onChanged?.call(picked.value);
                    },
              child: InputDecorator(
                isEmpty: selected == null,
                decoration: InputDecoration(
                  labelText: label,
                  helperText: helperText,
                  errorText: state.errorText,
                  enabled: enabled,
                  prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
                  suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
                child: Text(
                  selected?.label ?? hint,
                  style: selected == null ? theme.textTheme.bodyLarge?.copyWith(color: theme.hintColor) : theme.textTheme.bodyLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
          },
        );

  @override
  FormFieldState<T> createState() => _SelectFieldState<T>();
}

class _SelectFieldState<T> extends FormFieldState<T> {
  @override
  void didUpdateWidget(covariant SelectField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep in sync when the parent changes the value (e.g. after loading data).
    if (widget.initialValue != oldWidget.initialValue) setValue(widget.initialValue);
  }
}

Future<SelectOption<T>?> _openSheet<T>(BuildContext context, String title, List<SelectOption<T>> options, T? current) {
  return showModalBottomSheet<SelectOption<T>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _OptionSheet<T>(title: title, options: options, current: current),
  );
}

class _OptionSheet<T> extends StatefulWidget {
  const _OptionSheet({required this.title, required this.options, required this.current});
  final String title;
  final List<SelectOption<T>> options;
  final T? current;

  @override
  State<_OptionSheet<T>> createState() => _OptionSheetState<T>();
}

class _OptionSheetState<T> extends State<_OptionSheet<T>> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = widget.options.where((o) => _q.isEmpty || o.label.toLowerCase().contains(_q.toLowerCase())).toList();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(widget.title, style: theme.textTheme.titleLarge),
          ),
          if (widget.options.length > 8)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: false,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search', isDense: true),
                onChanged: (v) => setState(() => _q = v.trim()),
              ),
            ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final o in list)
                ListTile(
                  leading: o.icon == null ? null : Icon(o.icon),
                  title: Text(o.label, style: TextStyle(fontWeight: o.value == widget.current ? FontWeight.w600 : null)),
                  subtitle: o.subtitle == null ? null : Text(o.subtitle!),
                  trailing: o.value == widget.current ? Icon(Icons.check_circle, color: theme.colorScheme.primary) : null,
                  onTap: () => Navigator.pop(context, o),
                ),
              if (list.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing matches'))),
            ]),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}
