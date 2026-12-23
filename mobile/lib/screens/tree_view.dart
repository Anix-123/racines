import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../relations.dart';
import '../store.dart';
import '../widgets.dart';
import 'person_detail_page.dart';
import 'person_form_page.dart';

const double _cardW = 196;
const double _cardH = 86;
const double _gapX = 18;
const double _gapY = 74;
const double _pad = 20;

class _Node {
  final Person p;
  Rect rect;
  _Node(this.p, this.rect);
}

class _Layout {
  final Map<String, _Node> nodes;
  final Size size;
  _Layout(this.nodes, this.size);
}

/// Calcule les générations, l'ordre des personnes et la position des cartes.
_Layout _computeLayout(TreeState state, double minWidth) {
  final g = Graph(state);
  final gen = <String, int>{};
  final queue = <String>[];

  void assign(String id, int v) {
    if (gen.containsKey(id)) return;
    gen[id] = v;
    queue.add(id);
  }

  if (state.rootId != null && g.edges.containsKey(state.rootId)) {
    assign(state.rootId!, 0);
  } else if (state.persons.isNotEmpty) {
    assign(state.persons.first.id, 0);
  }
  while (true) {
    while (queue.isNotEmpty) {
      final id = queue.removeAt(0);
      final v = gen[id]!;
      final e = g[id]!;
      for (final pid in e.parents) {
        assign(pid, v - 1);
      }
      for (final cid in e.children) {
        assign(cid, v + 1);
      }
      for (final sid in e.spouses) {
        assign(sid, v);
      }
    }
    Person? next;
    for (final p in state.persons) {
      if (!gen.containsKey(p.id)) {
        next = p;
        break;
      }
    }
    if (next == null) break;
    assign(next.id, 0);
  }

  final gens = gen.values.toSet().toList()..sort();
  final rows = <int, List<Person>>{for (final v in gens) v: <Person>[]};
  for (final p in state.persons) {
    rows[gen[p.id]]!.add(p);
  }

  // Ordonne chaque génération : parents au-dessus, conjoints côte à côte.
  for (var gi = 0; gi < gens.length; gi++) {
    final v = gens[gi];
    final row = rows[v]!;
    final prev = gi > 0 ? (rows[gens[gi - 1]] ?? <Person>[]) : <Person>[];
    final pos = <String, int>{for (var i = 0; i < prev.length; i++) prev[i].id: i};
    final index = <String, int>{for (var i = 0; i < row.length; i++) row[i].id: i};

    double? keyOf(Person p) {
      final ps = p.parents.where(pos.containsKey).toList();
      if (ps.isEmpty) return null;
      var sum = 0.0;
      for (final id in ps) {
        sum += pos[id]!;
      }
      return sum / ps.length;
    }

    row.sort((a, b) {
      final ka = keyOf(a);
      final kb = keyOf(b);
      if (ka == null && kb == null) return (index[a.id] ?? 0).compareTo(index[b.id] ?? 0);
      if (ka == null) return 1;
      if (kb == null) return -1;
      final c = ka.compareTo(kb);
      return c != 0 ? c : (index[a.id] ?? 0).compareTo(index[b.id] ?? 0);
    });

    final locked = <String>{};
    for (var i = 0; i < row.length; i++) {
      final p = row[i];
      if (locked.contains(p.id)) continue;
      for (final sid in p.spouses) {
        final j = row.indexWhere((x) => x.id == sid);
        if (j == -1 || j == i + 1 || j == i - 1 || locked.contains(sid)) continue;
        final sp = row.removeAt(j);
        if (j > i) {
          row.insert(i + 1, sp);
        } else {
          row.insert(i, sp);
        }
        locked.add(sid);
        break;
      }
    }
  }

  var maxRowW = 0.0;
  for (final v in gens) {
    final n = rows[v]!.length;
    if (n == 0) continue;
    final w = n * _cardW + (n - 1) * _gapX;
    if (w > maxRowW) maxRowW = w;
  }
  final canvasW = math.max(maxRowW + _pad * 2, minWidth);
  final canvasH = _pad * 2 + gens.length * _cardH + math.max(0, gens.length - 1) * _gapY;

  final nodes = <String, _Node>{};
  for (var gi = 0; gi < gens.length; gi++) {
    final row = rows[gens[gi]]!;
    final rowW = row.length * _cardW + math.max(0, row.length - 1) * _gapX;
    final startX = (canvasW - rowW) / 2;
    final y = _pad + gi * (_cardH + _gapY);
    for (var i = 0; i < row.length; i++) {
      final r = Rect.fromLTWH(startX + i * (_cardW + _gapX), y, _cardW, _cardH);
      nodes[row[i].id] = _Node(row[i], r);
    }
  }
  return _Layout(nodes, Size(canvasW, canvasH));
}

class _LinksPainter extends CustomPainter {
  final TreeState state;
  final _Layout layout;
  _LinksPainter(this.state, this.layout);

  @override
  void paint(Canvas canvas, Size size) {
    final parentPaint = Paint()
      ..color = const Color(0xFFB08968)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final spousePaint = Paint()
      ..color = kTerracotta
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final dotFill = Paint()..color = kGold;
    final dotRing = Paint()
      ..color = const Color(0xFFFFFDF9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final seenSpouse = <String>{};
    for (final node in layout.nodes.values) {
      final r = node.rect;
      final parents = node.p.parents.where(layout.nodes.containsKey).toList();
      if (parents.isNotEmpty) {
        double sx;
        double sy;
        final a = layout.nodes[parents.first]!.rect;
        if (parents.length >= 2) {
          final b = layout.nodes[parents[1]]!.rect;
          sx = (a.center.dx + b.center.dx) / 2;
          sy = math.max(a.bottom, b.bottom);
        } else {
          sx = a.center.dx;
          sy = a.bottom;
        }
        final tx = r.center.dx;
        final ty = r.top;
        final midY = sy + (ty - sy) / 2;
        final path = Path()
          ..moveTo(sx, sy)
          ..cubicTo(sx, midY, tx, midY, tx, ty);
        canvas.drawPath(path, parentPaint);
      }
      for (final sid in node.p.spouses) {
        final key = node.p.id.compareTo(sid) < 0 ? '${node.p.id}|$sid' : '$sid|${node.p.id}';
        if (seenSpouse.contains(key)) continue;
        final other = layout.nodes[sid];
        if (other == null) continue;
        if ((other.rect.top - r.top).abs() > 8) continue;
        seenSpouse.add(key);
        final left = r.center.dx < other.rect.center.dx ? r : other.rect;
        final right = r.center.dx < other.rect.center.dx ? other.rect : r;
        canvas.drawLine(Offset(left.right, left.center.dy), Offset(right.left, right.center.dy), spousePaint);
        final mid = Offset((left.right + right.left) / 2, left.center.dy);
        canvas.drawCircle(mid, 4.5, dotFill);
        canvas.drawCircle(mid, 4.5, dotRing);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LinksPainter oldDelegate) => true;
}

class TreeView extends StatelessWidget {
  final AppStore store;
  const TreeView({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final state = store.state;
        if (state.persons.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: EmptyCard(
                icon: '🌱',
                title: 'Votre arbre commence ici',
                text: 'Ajoutez vos parents, vos enfants ou votre conjoint : l\'arbre se dessine tout seul.',
                action: store.canEdit
                    ? FilledButton.icon(
                        onPressed: () => openPersonForm(context, store),
                        icon: const Icon(Icons.add),
                        label: const Text('Ajouter une personne'),
                      )
                    : null,
              ),
            ),
          );
        }
        final n = state.persons.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'L\'arbre de la famille${state.familyName.isNotEmpty ? ' ${state.familyName}' : ''}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kInk),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    n == 1
                        ? 'Touchez une personne pour voir sa fiche, ou ajoutez un proche pour commencer.'
                        : '$n personnes dans l\'arbre. Touchez une personne pour voir sa fiche.',
                    style: const TextStyle(fontSize: 13, color: kMuted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final layout = _computeLayout(state, constraints.maxWidth);
                  return SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: layout.size.width,
                        height: layout.size.height,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(painter: _LinksPainter(state, layout)),
                            ),
                            for (final node in layout.nodes.values)
                              Positioned(
                                left: node.rect.left,
                                top: node.rect.top,
                                width: node.rect.width,
                                height: node.rect.height,
                                child: _PersonCard(
                                  person: node.p,
                                  isRoot: node.p.id == state.rootId,
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(builder: (_) => PersonDetailPage(store: store, personId: node.p.id)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PersonCard extends StatelessWidget {
  final Person person;
  final bool isRoot;
  final VoidCallback onTap;
  const _PersonCard({required this.person, required this.isRoot, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final deceased = person.death.isNotEmpty;
    final media = '${person.photo.isNotEmpty ? '📷' : ''}${person.audio.isNotEmpty ? '🎙️' : ''}';
    return Material(
      color: Colors.white,
      elevation: 1.5,
      shadowColor: const Color(0x33B08968),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: isRoot ? kGreen : kLine, width: isRoot ? 2 : 1),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Avatar(person: person, size: 40),
                  if (isRoot)
                    Positioned(
                      left: -6,
                      top: -10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(color: kGreen, borderRadius: BorderRadius.circular(8)),
                        child: const Text('Vous', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: deceased ? kMuted : kInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      person.yearsText.isEmpty ? 'Dates inconnues' : person.yearsText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: kMuted),
                    ),
                    if (person.birthPlace.isNotEmpty)
                      Text(
                        '📍 ${person.birthPlace}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: kMuted),
                      ),
                  ],
                ),
              ),
              if (media.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(message: 'Souvenirs', child: Text(media, style: const TextStyle(fontSize: 12))),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
