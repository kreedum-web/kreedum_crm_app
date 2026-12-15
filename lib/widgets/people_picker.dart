import 'package:flutter/material.dart';

import 'ui.dart';

/// Pick one or more people (ticket assignees). [people] items: {id, name, department?, photoUrl?}.
class PeoplePickerField extends FormField<List<String>> {
  PeoplePickerField({
    super.key,
    required String label,
    required List<Map<String, dynamic>> people,
    required List<String> value,
    required ValueChanged<List<String>> onChanged,
    String? meId,
    bool required = true,
  }) : super(
          initialValue: value,
          validator: (v) => required && (v == null || v.isEmpty) ? 'Choose at least one person' : null,
          builder: (state) {
            final context = state.context;
            final theme = Theme.of(context);
            final selected = state.value ?? const <String>[];
            String nameOf(String id) {
              for (final p in people) {
                if (p['id'].toString() == id) return id == meId ? '${p['name']} (me)' : p['name'] as String;
              }
              return '…';
            }

            Future<void> open() async {
              final result = await showModalBottomSheet<List<String>>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => _PeopleSheet(people: people, selected: selected, meId: meId, title: label),
              );
              if (result != null) {
                state.didChange(result);
                onChanged(result);
              }
            }

            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: people.isEmpty ? null : open,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: label,
                  errorText: state.errorText,
                  suffixIcon: const Icon(Icons.group_add_outlined),
                ),
                isEmpty: selected.isEmpty,
                child: selected.isEmpty
                    ? Text(people.isEmpty ? 'Loading…' : 'Choose people', style: TextStyle(color: theme.hintColor))
                    : Wrap(spacing: 6, runSpacing: 4, children: [
                        for (final id in selected)
                          Chip(
                            label: Text(nameOf(id)),
                            visualDensity: VisualDensity.compact,
                            onDeleted: () {
                              final next = [...selected]..remove(id);
                              state.didChange(next);
                              onChanged(next);
                            },
                          ),
                      ]),
              ),
            );
          },
        );
}

class _PeopleSheet extends StatefulWidget {
  const _PeopleSheet({required this.people, required this.selected, required this.title, this.meId});
  final List<Map<String, dynamic>> people;
  final List<String> selected;
  final String title;
  final String? meId;

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  late final List<String> _picked = [...widget.selected];
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.people.where((p) {
      final q = _q.toLowerCase();
      return q.isEmpty || (p['name'] as String).toLowerCase().contains(q) || (p['department'] as String? ?? '').toLowerCase().contains(q);
    }).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              Expanded(child: Text(widget.title.replaceAll(' *', ''), style: Theme.of(context).textTheme.titleLarge)),
              Text('${_picked.length} selected'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name or department', isDense: true),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final p in list)
                CheckboxListTile(
                  value: _picked.contains(p['id'].toString()),
                  onChanged: (on) => setState(() {
                    final id = p['id'].toString();
                    on == true ? _picked.add(id) : _picked.remove(id);
                  }),
                  secondary: PersonAvatar(name: p['name'] as String, photoUrl: p['photoUrl'] as String?, radius: 18),
                  title: Text(p['id'].toString() == widget.meId ? '${p['name']} (me)' : p['name'] as String),
                  subtitle: p['department'] != null ? Text(p['department'] as String) : null,
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked),
              child: Text(_picked.length <= 1 ? 'Done' : 'Done (${_picked.length} people)'),
            ),
          ),
        ]),
      ),
    );
  }
}
