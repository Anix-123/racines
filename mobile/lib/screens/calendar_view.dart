import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets.dart';
import 'person_detail_page.dart';

class _CalEvent {
  final int day;
  final String type;
  final String icon;
  final bool big;
  final String personId;
  final String title;
  final String sub;
  _CalEvent({
    required this.day,
    required this.type,
    required this.icon,
    required this.big,
    required this.personId,
    required this.title,
    required this.sub,
  });
}

List<_CalEvent> _monthEvents(TreeState state, int y, int m) {
  final list = <_CalEvent>[];
  for (final p in state.persons) {
    final b = parseIsoDate(p.birth);
    if (b != null && b.month == m) {
      final age = y - b.year;
      final dead = parseIsoDate(p.death) != null;
      final big = !dead && age > 0 && age % 10 == 0 && age >= 10;
      list.add(_CalEvent(
        day: b.day,
        type: 'birth',
        icon: dead ? '🕯️' : '🎂',
        big: big,
        personId: p.id,
        title: dead ? '${p.fullName} aurait eu $age ans' : '${p.fullName} fête ses $age ans',
        sub: dead ? 'Anniversaire de naissance' : '$age an${age > 1 ? 's' : ''}${p.birthPlace.isNotEmpty ? ' · ${p.birthPlace}' : ''}',
      ));
    }
    final d = parseIsoDate(p.death);
    if (d != null && d.month == m) {
      final n = y - d.year;
      list.add(_CalEvent(
        day: d.day,
        type: 'memory',
        icon: '🕯️',
        big: false,
        personId: p.id,
        title: 'En mémoire de ${p.fullName}',
        sub: n > 0 ? '$n an${n > 1 ? 's' : ''} déjà' : 'Commémoration',
      ));
    }
  }
  for (final u in state.unions) {
    final d = parseIsoDate(u.date);
    if (d == null || d.month != m) continue;
    final a = state.person(u.a);
    final b = state.person(u.b);
    if (a == null || b == null) continue;
    final n = y - d.year;
    if (n < 1) continue;
    final big = n == 25 || n == 50 || n == 60 || n == 70 || (n % 10 == 0 && n >= 10);
    list.add(_CalEvent(
      day: d.day,
      type: 'union',
      icon: '💍',
      big: big,
      personId: a.id,
      title: '${a.fullName} et ${b.fullName} fêtent leurs $n ans de mariage',
      sub: n == 50 ? "Noces d'or · grand jour" : (u.place.isNotEmpty ? 'Mariage · ${u.place}' : 'Anniversaire de mariage'),
    ));
  }
  list.sort((a, b) {
    final c = a.day.compareTo(b.day);
    return c != 0 ? c : a.title.compareTo(b.title);
  });
  return list;
}

class CalendarView extends StatefulWidget {
  final AppStore store;
  const CalendarView({super.key, required this.store});

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  int _y = DateTime.now().year;
  int _m = DateTime.now().month;

  void _move(int delta) {
    setState(() {
      var m = _m + delta;
      var y = _y;
      if (m < 1) {
        m = 12;
        y--;
      } else if (m > 12) {
        m = 1;
        y++;
      }
      _y = y;
      _m = m;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final state = widget.store.state;
        final events = _monthEvents(state, _y, _m);
        final byDay = <int, List<_CalEvent>>{};
        for (final ev in events) {
          byDay.putIfAbsent(ev.day, () => []).add(ev);
        }
        final first = DateTime(_y, _m, 1);
        final offset = (first.weekday - 1) % 7; // lundi en premier
        final daysInMonth = DateTime(_y, _m + 1, 0).day;
        final today = DateTime.now();
        final cells = <int?>[];
        for (var i = 0; i < offset; i++) {
          cells.add(null);
        }
        for (var d = 1; d <= daysInMonth; d++) {
          cells.add(d);
        }
        while (cells.length % 7 != 0) {
          cells.add(null);
        }
        final weeks = <List<int?>>[];
        for (var i = 0; i < cells.length; i += 7) {
          weeks.add(cells.sublist(i, i + 7));
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Le calendrier de la famille', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kInk)),
                  const SizedBox(height: 2),
                  const Text('Anniversaires, mariages et commémorations, mois par mois.', style: TextStyle(fontSize: 13, color: kMuted)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        onPressed: () => _move(-1),
                        tooltip: 'Mois précédent',
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          monthTitle(_y, _m),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kGreen),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () => setState(() {
                          _y = today.year;
                          _m = today.month;
                        }),
                        child: const Text("Aujourd'hui"),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        onPressed: () => _move(1),
                        tooltip: 'Mois suivant',
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (final d in const ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'])
                                Expanded(
                                  child: Center(
                                    child: Text(d, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kMuted)),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          for (final week in weeks)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final d in week)
                                  Expanded(
                                    child: d == null
                                        ? const SizedBox(height: 46)
                                        : _DayCell(
                                            day: d,
                                            isToday: today.year == _y && today.month == _m && today.day == d,
                                            events: byDay[d] ?? const [],
                                          ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Padding(
                    padding: EdgeInsets.only(left: 4, bottom: 6),
                    child: Text('LES RENDEZ-VOUS DU MOIS', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: kMuted)),
                  ),
                  if (events.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: Text('Aucun anniversaire, mariage ou commémoration ce mois-ci.', style: TextStyle(color: kMuted), textAlign: TextAlign.center),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (final e in events)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: e.big ? const Color(0xFFFFF7E3) : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(color: e.big ? kGold : kLine),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => PersonDetailPage(store: widget.store, personId: e.personId)),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  child: Row(
                                    children: [
                                      Text(e.icon, style: const TextStyle(fontSize: 22)),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(e.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kInk)),
                                            const SizedBox(height: 2),
                                            Text(e.sub, style: const TextStyle(fontSize: 12, color: kMuted)),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('${e.day} ${monthShort(_m)}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTerracotta)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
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

class _DayCell extends StatelessWidget {
  final int day;
  final bool isToday;
  final List<_CalEvent> events;
  const _DayCell({required this.day, required this.isToday, required this.events});

  @override
  Widget build(BuildContext context) {
    final big = events.any((e) => e.big);
    return Container(
      height: 46,
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: big ? const Color(0xFFFFF3D6) : (events.isNotEmpty ? const Color(0xFFF1F6F2) : Colors.transparent),
        borderRadius: BorderRadius.circular(10),
        border: isToday ? Border.all(color: kGreen, width: 1.5) : null,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$day',
            style: TextStyle(
              fontSize: 13,
              fontWeight: isToday || events.isNotEmpty ? FontWeight.w800 : FontWeight.w500,
              color: isToday ? kGreen : kInk,
            ),
          ),
          if (events.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final e in events.take(3))
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: e.type == 'birth' ? kGreen : (e.type == 'union' ? kTerracotta : kMuted),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
