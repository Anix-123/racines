import 'package:flutter/material.dart';

import '../relations.dart';
import '../store.dart';
import '../widgets.dart';

Future<void> openRelationDialog(BuildContext context, AppStore store, {String? presetId}) {
  final s = store.state;
  if (s.rootId == null || s.persons.length < 2) {
    showToast(context, 'Ajoutez au moins une autre personne pour calculer un lien.');
    return Future.value();
  }
  return showDialog<void>(
    context: context,
    builder: (_) => _RelationDialog(store: store, presetId: presetId),
  );
}

class _RelationDialog extends StatefulWidget {
  final AppStore store;
  final String? presetId;
  const _RelationDialog({required this.store, this.presetId});

  @override
  State<_RelationDialog> createState() => _RelationDialogState();
}

class _RelationDialogState extends State<_RelationDialog> {
  String? _selected;

  @override
  void initState() {
    super.initState();
    final rootId = widget.store.state.rootId;
    final preset = widget.presetId;
    if (preset != null && preset != rootId) _selected = preset;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store.state;
    final root = s.person(s.rootId);
    final others = s.persons.where((p) => p.id != s.rootId).toList();
    final selected = (_selected != null && others.any((p) => p.id == _selected)) ? _selected : null;
    final res = selected != null ? relationTo(s, s.rootId, selected) : null;
    final other = selected != null ? s.person(selected) : null;

    return AlertDialog(
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Quel lien de parenté ?', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (root != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('Par rapport à vous, ${root.fullName}.', style: const TextStyle(fontSize: 13.5, color: kMuted)),
                ),
              DropdownButtonFormField<String>(
                value: selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Choisissez une personne'),
                hint: const Text('— Choisir —'),
                items: [
                  for (final p in others)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text('${p.fullName}${p.birth.isNotEmpty ? ' (${p.birth.substring(0, p.birth.length >= 4 ? 4 : p.birth.length)})' : ''}', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _selected = v),
              ),
              const SizedBox(height: 14),
              if (other != null && res != null) ...[
                if (res.name == null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: const Color(0xFFF7F1E8), borderRadius: BorderRadius.circular(12)),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Aucun lien de parenté trouvé pour le moment.', style: TextStyle(fontWeight: FontWeight.w700, color: kInk)),
                        SizedBox(height: 6),
                        Text(
                          'Ajoutez les parents, conjoints ou enfants qui les relient pour découvrir le lien.',
                          style: TextStyle(fontSize: 12.5, color: kMuted, height: 1.35),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: const Color(0xFFE6F0E9), borderRadius: BorderRadius.circular(12)),
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 15.5, color: kInk, height: 1.4),
                        children: [
                          TextSpan(text: other.first, style: const TextStyle(fontWeight: FontWeight.w800)),
                          const TextSpan(text: ' est '),
                          TextSpan(text: res.name!, style: const TextStyle(fontWeight: FontWeight.w800)),
                          const TextSpan(text: '.'),
                        ],
                      ),
                    ),
                  ),
                  if (res.path.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (var i = 0; i < res.path.length; i++) ...[
                          if (i > 0) const Icon(Icons.arrow_forward, size: 15, color: kMuted),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: res.path[i] == s.rootId ? kGreen : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: res.path[i] == s.rootId ? kGreen : kLine),
                            ),
                            child: Text(
                              res.path[i] == s.rootId ? 'Vous' : (s.person(res.path[i])?.fullName ?? ''),
                              style: TextStyle(fontSize: 12.5, color: res.path[i] == s.rootId ? Colors.white : kInk),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer')),
      ],
    );
  }
}
