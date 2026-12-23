import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets.dart';
import 'person_detail_page.dart';

class PlacesView extends StatelessWidget {
  final AppStore store;
  const PlacesView({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final state = store.state;
        final map = <String, _Group>{};
        for (final p in state.persons) {
          final place = p.birthPlace.trim();
          if (place.isEmpty) continue;
          final key = place.toLowerCase();
          map.putIfAbsent(key, () => _Group(place, [])).persons.add(p);
        }
        final groups = map.values.toList()
          ..sort((a, b) {
            final c = b.persons.length.compareTo(a.persons.length);
            return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text("D'où vient la famille", style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kInk)),
                  const SizedBox(height: 2),
                  const Text('Les lieux de naissance rassemblés, génération après génération.', style: TextStyle(fontSize: 13, color: kMuted)),
                  const SizedBox(height: 14),
                  if (groups.isEmpty)
                    const EmptyCard(
                      icon: '📍',
                      title: 'Aucun lieu pour le moment',
                      text: "Ajoutez un lieu de naissance sur une fiche : il apparaîtra ici.",
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 900 ? 3 : (constraints.maxWidth >= 600 ? 2 : 1);
                        final w = (constraints.maxWidth - (cols - 1) * 12) / cols;
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final g in groups)
                              SizedBox(
                                width: w,
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '📍 ${g.name}',
                                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(color: const Color(0xFFF3ECE1), borderRadius: BorderRadius.circular(10)),
                                              child: Text(
                                                '${g.persons.length} proche${g.persons.length > 1 ? 's' : ''}',
                                                style: const TextStyle(fontSize: 11.5, color: kMuted, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            for (final p in g.persons)
                                              PersonChip(
                                                person: p,
                                                onTap: () => Navigator.of(context).push(
                                                  MaterialPageRoute(builder: (_) => PersonDetailPage(store: store, personId: p.id)),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Group {
  final String name;
  final List<Person> persons;
  _Group(this.name, this.persons);
}
