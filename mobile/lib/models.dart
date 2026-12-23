import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Personne de l'arbre. Les clés JSON sont les mêmes que la version web
/// (index.html / app.js) pour que les sauvegardes restent compatibles.
class Person {
  String id;
  String first;
  String last;
  String gender; // 'M', 'F' ou '?'
  String birth; // AAAA-MM-JJ ou ''
  String birthPlace;
  String death;
  String deathPlace;
  String bio;
  String photo; // URL de données (data:image/...) ou ''
  String audio; // URL de données (data:audio/...) ou ''
  List<String> parents;
  List<String> spouses;
  List<Map<String, dynamic>> history;
  int createdAt;
  int updatedAt;

  Person({
    required this.id,
    this.first = '',
    this.last = '',
    this.gender = '?',
    this.birth = '',
    this.birthPlace = '',
    this.death = '',
    this.deathPlace = '',
    this.bio = '',
    this.photo = '',
    this.audio = '',
    List<String>? parents,
    List<String>? spouses,
    List<Map<String, dynamic>>? history,
    int? createdAt,
    int? updatedAt,
  })  : parents = parents ?? [],
        spouses = spouses ?? [],
        history = history ?? [],
        createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch,
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  String get fullName => '$first $last'.trim().isEmpty ? 'Sans nom' : '$first $last'.trim();

  String get initials {
    final a = first.isNotEmpty ? first[0] : '';
    final b = last.isNotEmpty ? last[0] : '';
    final s = (a + b).toUpperCase();
    return s.isEmpty ? '?' : s;
  }

  String get yearsText {
    final y1 = birth.length >= 4 ? birth.substring(0, 4) : '';
    final y2 = death.length >= 4 ? death.substring(0, 4) : '';
    if (y1.isNotEmpty && y2.isNotEmpty) return '$y1 – $y2';
    if (y1.isNotEmpty) return (gender == 'F' ? 'Née en ' : 'Né en ') + y1;
    if (y2.isNotEmpty) return '† $y2';
    return '';
  }

  void addHistory(String text) {
    history.insert(0, {'t': DateTime.now().millisecondsSinceEpoch, 'text': text});
    if (history.length > 60) history.removeRange(60, history.length);
  }

  factory Person.fromJson(Map<String, dynamic> j) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return Person(
      id: j['id']?.toString() ?? newId('p'),
      first: (j['first'] ?? '').toString(),
      last: (j['last'] ?? '').toString(),
      gender: ['M', 'F', '?'].contains(j['gender']) ? j['gender'] as String : '?',
      birth: (j['birth'] ?? '').toString(),
      birthPlace: (j['birthPlace'] ?? '').toString(),
      death: (j['death'] ?? '').toString(),
      deathPlace: (j['deathPlace'] ?? '').toString(),
      bio: (j['bio'] ?? '').toString(),
      photo: (j['photo'] ?? '').toString(),
      audio: (j['audio'] ?? '').toString(),
      parents: _strList(j['parents']).take(2).toList(),
      spouses: _strList(j['spouses']),
      history: (j['history'] is List)
          ? (j['history'] as List)
              .whereType<Map>()
              .map((h) => {
                    't': (h['t'] is num) ? (h['t'] as num).toInt() : now,
                    'text': (h['text'] ?? '').toString(),
                  })
              .toList()
          : [],
      createdAt: (j['createdAt'] is num) ? (j['createdAt'] as num).toInt() : now,
      updatedAt: (j['updatedAt'] is num) ? (j['updatedAt'] as num).toInt() : now,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'first': first,
        'last': last,
        'gender': gender,
        'birth': birth,
        'birthPlace': birthPlace,
        'death': death,
        'deathPlace': deathPlace,
        'bio': bio,
        'photo': photo,
        'audio': audio,
        'parents': parents,
        'spouses': spouses,
        'history': history,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

class Union {
  String id;
  String a;
  String b;
  String date;
  String place;

  Union({required this.id, required this.a, required this.b, this.date = '', this.place = ''});

  factory Union.fromJson(Map<String, dynamic> j) => Union(
        id: (j['id'] ?? newId('u')).toString(),
        a: (j['a'] ?? '').toString(),
        b: (j['b'] ?? '').toString(),
        date: (j['date'] ?? '').toString(),
        place: (j['place'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'a': a, 'b': b, 'date': date, 'place': place};
}

class TreeState {
  List<Person> persons;
  List<Union> unions;
  String? rootId;
  String familyName;

  TreeState({List<Person>? persons, List<Union>? unions, this.rootId, this.familyName = ''})
      : persons = persons ?? [],
        unions = unions ?? [];

  factory TreeState.empty() => TreeState();

  factory TreeState.fromJson(Map<String, dynamic> j) {
    final out = TreeState.empty();
    final ps = j['persons'];
    if (ps is List) {
      out.persons = ps.whereType<Map>().where((p) => p['id'] != null).map((p) => Person.fromJson(Map<String, dynamic>.from(p))).toList();
    }
    final us = j['unions'];
    if (us is List) {
      out.unions = us
          .whereType<Map>()
          .where((u) => u['a'] != null && u['b'] != null)
          .map((u) => Union.fromJson(Map<String, dynamic>.from(u)))
          .toList();
    }
    out.rootId = j['rootId']?.toString();
    if (out.rootId != null && !out.persons.any((p) => p.id == out.rootId)) {
      out.rootId = out.persons.isEmpty ? null : out.persons.first.id;
    }
    if (out.rootId == null && out.persons.isNotEmpty) out.rootId = out.persons.first.id;
    final s = j['settings'];
    if (s is Map) out.familyName = (s['familyName'] ?? '').toString();
    return out;
  }

  Map<String, dynamic> toJson() => {
        'persons': persons.map((p) => p.toJson()).toList(),
        'unions': unions.map((u) => u.toJson()).toList(),
        'rootId': rootId,
        'settings': {'familyName': familyName},
      };

  Person? person(String? id) {
    if (id == null) return null;
    for (final p in persons) {
      if (p.id == id) return p;
    }
    return null;
  }
}

List<String> _strList(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];

String newId(String prefix) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random();
  final a = List.generate(7, (_) => chars[r.nextInt(chars.length)]).join();
  final b = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  return prefix + a + b.substring(max(0, b.length - 4));
}

/* ---------- Dates et affichage ---------- */

String pad2(int n) => n.toString().padLeft(2, '0');

String toIsoDate(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';

DateTime? parseIsoDate(String? iso) {
  if (iso == null) return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final da = int.parse(m.group(3)!);
  final d = DateTime(y, mo, da);
  if (d.year != y || d.month != mo || d.day != da) return null;
  return d;
}

const _moisLongs = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'
];

const _moisCourts = [
  'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin',
  'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'
];

String fmtDateLong(String? iso) {
  final d = parseIsoDate(iso);
  if (d == null) return '';
  return '${d.day} ${_moisLongs[d.month - 1]} ${d.year}';
}

String fmtDateShort(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.day} ${_moisCourts[d.month - 1]} ${d.year}';
}

String monthTitle(int y, int m) => '${_moisLongs[m - 1]} $y';
String monthShort(int m) => _moisLongs[m - 1];

int? ageAt(String? birthIso, DateTime? ref) {
  final b = parseIsoDate(birthIso);
  if (b == null || ref == null) return null;
  var a = ref.year - b.year;
  final m = ref.month - b.month;
  if (m < 0 || (m == 0 && ref.day < b.day)) a--;
  return a;
}

/* ---------- Données média (data URL) ---------- */

Uint8List? dataUrlToBytes(String dataUrl) {
  final i = dataUrl.indexOf(',');
  if (i < 0) return null;
  try {
    return base64Decode(dataUrl.substring(i + 1));
  } catch (_) {
    return null;
  }
}

String? dataUrlMime(String dataUrl) {
  final i = dataUrl.indexOf(',');
  if (i < 0) return null;
  final m = RegExp(r'^data:([^;,]+)').firstMatch(dataUrl.substring(0, i));
  return m?.group(1);
}

const extByMime = {
  'image/jpeg': 'jpg', 'image/jpg': 'jpg', 'image/png': 'png', 'image/webp': 'webp', 'image/gif': 'gif',
  'audio/wav': 'wav', 'audio/x-wav': 'wav', 'audio/webm': 'webm', 'audio/mp4': 'm4a', 'audio/mpeg': 'mp3',
  'audio/ogg': 'ogg', 'audio/opus': 'opus',
};

String slugify(String s) {
  const map = {'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c', 'ÿ': 'y', 'ñ': 'n'};
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final c = map[ch] ?? ch;
    if (RegExp(r'[a-z0-9]').hasMatch(c)) {
      b.write(c);
    } else {
      b.write('-');
    }
  }
  return b.toString().replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-|-$'), '');
}
