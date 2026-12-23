import 'models.dart';

/// Liens familiaux calculés à partir des parents et conjoints.
class Graph {
  final Map<String, EdgeInfo> edges = {};

  Graph(TreeState state) {
    for (final p in state.persons) {
      edges[p.id] = EdgeInfo();
    }
    for (final p in state.persons) {
      final me = edges[p.id]!;
      for (final pid in p.parents) {
        if (!edges.containsKey(pid) || pid == p.id) continue;
        if (!me.parents.contains(pid)) me.parents.add(pid);
        final pr = edges[pid]!;
        if (!pr.children.contains(p.id)) pr.children.add(p.id);
      }
      for (final sid in p.spouses) {
        if (!edges.containsKey(sid) || sid == p.id) continue;
        if (!me.spouses.contains(sid)) me.spouses.add(sid);
        final sp = edges[sid]!;
        if (!sp.spouses.contains(p.id)) sp.spouses.add(p.id);
      }
    }
  }

  EdgeInfo? operator [](String id) => edges[id];
}

class EdgeInfo {
  final List<String> parents = [];
  final List<String> children = [];
  final List<String> spouses = [];
}

class RelationResult {
  final String? name;
  final List<String> path;
  RelationResult(this.name, this.path);
}

/* ---------- Noms de parenté (en français) ---------- */

String _spouseWord(String gender) => gender == 'F' ? 'épouse' : 'époux';

String _upLabel(int d, String g) {
  if (d == 1) return g == 'F' ? 'votre mère' : 'votre père';
  final base = g == 'F' ? 'grand-mère' : 'grand-père';
  return 'votre ${'arrière-' * (d - 2 < 0 ? 0 : d - 2)}$base';
}

String _downLabel(int d, String g) {
  if (d == 1) return g == 'F' ? 'votre fille' : 'votre fils';
  final base = g == 'F' ? 'petite-fille' : 'petit-fils';
  return 'votre ${'arrière-' * (d - 2 < 0 ? 0 : d - 2)}$base';
}

String _uncleLabel(int da, String g) {
  final f = g == 'F';
  if (da == 2) return f ? 'votre tante' : 'votre oncle';
  final base = f ? 'grand-tante' : 'grand-oncle';
  return 'votre ${'arrière-' * (da - 3 < 0 ? 0 : da - 3)}$base';
}

String _nephewLabel(int db, String g) {
  final f = g == 'F';
  if (db == 2) return f ? 'votre nièce' : 'votre neveu';
  final base = f ? 'petite-nièce' : 'petit-neveu';
  return 'votre ${'arrière-' * (db - 3 < 0 ? 0 : db - 3)}$base';
}

String _cousinLabel(int da, int db, String g) {
  final deg = (da < db ? da : db) - 1;
  final rem = (da - db).abs();
  final f = g == 'F';
  String base;
  if (deg == 1) {
    base = f ? 'cousine' : 'cousin';
  } else if (deg == 2) {
    base = f ? 'cousine issue de germain' : 'cousin issu de germain';
  } else {
    base = '${f ? 'cousine' : 'cousin'} au $deg e degré';
  }
  if (rem > 0) base += ' ($rem génération${rem > 1 ? 's' : ''} d\'écart)';
  return 'votre $base';
}

class _Info {
  final Map<String, int> depth;
  final Map<String, String> prev;
  _Info(this.depth, this.prev);
}

_Info _ancInfo(String id, Graph g) {
  final depth = <String, int>{id: 0};
  final prev = <String, String>{};
  final queue = <String>[id];
  while (queue.isNotEmpty) {
    final cur = queue.removeAt(0);
    final d = depth[cur]!;
    for (final par in g[cur]?.parents ?? const <String>[]) {
      if (!depth.containsKey(par)) {
        depth[par] = d + 1;
        prev[par] = cur;
        queue.add(par);
      }
    }
  }
  return _Info(depth, prev);
}

_Info _descInfo(String id, Graph g) {
  final depth = <String, int>{id: 0};
  final prev = <String, String>{};
  final queue = <String>[id];
  while (queue.isNotEmpty) {
    final cur = queue.removeAt(0);
    final d = depth[cur]!;
    for (final ch in g[cur]?.children ?? const <String>[]) {
      if (!depth.containsKey(ch)) {
        depth[ch] = d + 1;
        prev[ch] = cur;
        queue.add(ch);
      }
    }
  }
  return _Info(depth, prev);
}

List<String> _chain(_Info info, String fromId, String toId) {
  final arr = <String>[toId];
  var cur = toId;
  var guard = 0;
  while (cur != fromId && guard++ < 100) {
    final nx = info.prev[cur];
    if (nx == null) break;
    arr.add(nx);
    cur = nx;
  }
  return arr.reversed.toList();
}

RelationResult? _bloodRel(TreeState state, Graph g, String aId, String bId) {
  if (aId == bId) return null;
  final gB = state.person(bId)?.gender ?? '?';
  final upA = _ancInfo(aId, g);
  if (upA.depth.containsKey(bId)) {
    final d = upA.depth[bId]!;
    return RelationResult(_upLabel(d, gB), _chain(upA, aId, bId));
  }
  final downA = _descInfo(aId, g);
  if (downA.depth.containsKey(bId)) {
    final d = downA.depth[bId]!;
    return RelationResult(_downLabel(d, gB), _chain(downA, aId, bId));
  }
  final upB = _ancInfo(bId, g);
  String? bestAnc;
  var bestD1 = 0, bestD2 = 0, bestScore = 0;
  for (final entry in upA.depth.entries) {
    final anc = entry.key;
    final d1 = entry.value;
    if (anc == aId || anc == bId || !upB.depth.containsKey(anc)) continue;
    final d2 = upB.depth[anc]!;
    final score = d1 + d2;
    if (bestAnc == null ||
        score < bestScore ||
        (score == bestScore && (d1 > d2 ? d1 : d2) < (bestD1 > bestD2 ? bestD1 : bestD2))) {
      bestAnc = anc;
      bestD1 = d1;
      bestD2 = d2;
      bestScore = score;
    }
  }
  if (bestAnc == null) return null;
  final up = _chain(upA, aId, bestAnc);
  final down = _chain(upB, bId, bestAnc).reversed.toList();
  final path = [...up, ...down.skip(1)];
  String name;
  if (bestD1 == 1 && bestD2 == 1) {
    final pa = g[aId]?.parents ?? <String>[];
    final pb = g[bId]?.parents ?? <String>[];
    final shared = pa.where(pb.contains).toList();
    final half = shared.length == 1 && pa.length > 1 && pb.length > 1;
    name = gB == 'F' ? (half ? 'votre demi-sœur' : 'votre sœur') : (half ? 'votre demi-frère' : 'votre frère');
  } else if (bestD1 == 1) {
    name = _nephewLabel(bestD2, gB);
  } else if (bestD2 == 1) {
    name = _uncleLabel(bestD1, gB);
  } else {
    name = _cousinLabel(bestD1, bestD2, gB);
  }
  return RelationResult(name, path);
}

RelationResult relationTo(TreeState state, String? rootId, String otherId) {
  if (rootId == null || rootId.isEmpty) return RelationResult(null, []);
  if (rootId == otherId) return RelationResult('vous-même', [rootId]);
  final root = state.person(rootId);
  final other = state.person(otherId);
  if (root == null || other == null) return RelationResult(null, []);
  final g = Graph(state);
  final rEdge = g[rootId]!;
  final oEdge = g[otherId]!;
  if (rEdge.spouses.contains(otherId)) {
    return RelationResult('votre ${_spouseWord(other.gender)}', [rootId, otherId]);
  }
  final direct = _bloodRel(state, g, rootId, otherId);
  if (direct != null) return direct;
  // Par alliance : parent de mon conjoint.
  for (final sid in rEdge.spouses) {
    final r = _bloodRel(state, g, sid, otherId);
    if (r != null) {
      final sp = state.person(sid);
      return RelationResult('${r.name} (du côté de votre ${_spouseWord(sp?.gender ?? '?')})', [rootId, ...r.path]);
    }
  }
  // Par alliance : conjoint de mon parent.
  for (final sid in oEdge.spouses) {
    final r = _bloodRel(state, g, rootId, sid);
    if (r == null) continue;
    final path = [...r.path, otherId];
    final fem = other.gender == 'F';
    final n = r.name ?? '';
    if (n == 'votre père' || n == 'votre mère') {
      return RelationResult(fem ? 'votre belle-mère' : 'votre beau-père', path);
    }
    if (n == 'votre fils' || n == 'votre fille') {
      return RelationResult(fem ? 'votre belle-fille' : 'votre gendre', path);
    }
    if (const ['votre frère', 'votre demi-frère', 'votre sœur', 'votre demi-sœur'].contains(n)) {
      return RelationResult(fem ? 'votre belle-sœur' : 'votre beau-frère', path);
    }
    return RelationResult('$n par alliance', path);
  }
  return RelationResult(null, []);
}
