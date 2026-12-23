import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../widgets.dart';

enum RelType { parent, spouse, child }

class RelationTarget {
  final RelType type;
  final String targetId;
  const RelationTarget(this.type, this.targetId);
}

Future<void> openPersonForm(
  BuildContext context,
  AppStore store, {
  String? id,
  RelationTarget? relation,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => PersonFormPage(store: store, personId: id, relation: relation)),
  );
}

class PersonFormPage extends StatefulWidget {
  final AppStore store;
  final String? personId;
  final RelationTarget? relation;
  const PersonFormPage({super.key, required this.store, this.personId, this.relation});

  @override
  State<PersonFormPage> createState() => _PersonFormPageState();
}

class _PersonFormPageState extends State<PersonFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _first;
  late final TextEditingController _last;
  late final TextEditingController _birthPlace;
  late final TextEditingController _deathPlace;
  late final TextEditingController _bio;
  late final TextEditingController _mPlace;
  String _gender = '?';
  String _birth = '';
  String _death = '';
  String _mDate = '';
  String? _erreur;
  bool _saving = false;

  bool get _editing => widget.personId != null;

  @override
  void initState() {
    super.initState();
    final p = widget.personId != null ? widget.store.state.person(widget.personId) : null;
    _first = TextEditingController(text: p?.first ?? '');
    _last = TextEditingController(text: p?.last ?? '');
    _birthPlace = TextEditingController(text: p?.birthPlace ?? '');
    _deathPlace = TextEditingController(text: p?.deathPlace ?? '');
    _bio = TextEditingController(text: p?.bio ?? '');
    _mPlace = TextEditingController();
    _gender = p?.gender ?? '?';
    _birth = p?.birth ?? '';
    _death = p?.death ?? '';
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _birthPlace.dispose();
    _deathPlace.dispose();
    _bio.dispose();
    _mPlace.dispose();
    super.dispose();
  }

  String get _title {
    if (_editing) return 'Modifier la fiche';
    final rel = widget.relation;
    if (rel != null) {
      if (rel.type == RelType.parent) return 'Ajouter un parent';
      if (rel.type == RelType.spouse) return 'Ajouter un conjoint';
      return 'Ajouter un enfant';
    }
    return 'Ajouter une personne';
  }

  String get _subtitle {
    if (_editing) {
      final p = widget.store.state.person(widget.personId);
      return p?.fullName ?? '';
    }
    final rel = widget.relation;
    if (rel != null) {
      final target = widget.store.state.person(rel.targetId);
      if (target != null) {
        if (rel.type == RelType.parent) return 'Parent de ${target.fullName}';
        if (rel.type == RelType.spouse) return 'Conjoint(e) de ${target.fullName}';
        return 'Enfant de ${target.fullName}';
      }
    }
    return 'Renseignez ce que vous savez. Le reste peut attendre.';
  }

  Future<void> _save() async {
    setState(() => _erreur = null);
    if (!_formKey.currentState!.validate()) return;
    final first = _first.text.trim();
    if (first.isEmpty) {
      setState(() => _erreur = 'Indiquez au moins un prénom.');
      return;
    }
    if (_birth.isNotEmpty && _death.isNotEmpty && _death.compareTo(_birth) < 0) {
      setState(() => _erreur = 'La date de décès est avant la naissance.');
      return;
    }
    final rel = widget.relation;
    final target = rel != null ? widget.store.state.person(rel.targetId) : null;
    if (!_editing && rel != null && target == null) {
      setState(() => _erreur = 'La personne liée n\'est plus dans l\'arbre.');
      return;
    }
    if (!_editing && rel != null && rel.type == RelType.parent && target != null) {
      final nb = target.parents.where((id) => widget.store.state.person(id) != null).length;
      if (nb >= 2) {
        setState(() => _erreur = 'Deux parents sont déjà enregistrés pour cette personne.');
        return;
      }
    }

    final store = widget.store;
    final now = DateTime.now().millisecondsSinceEpoch;
    final data = {
      'first': first,
      'last': _last.text.trim(),
      'gender': _gender,
      'birth': _birth,
      'birthPlace': _birthPlace.text.trim(),
      'death': _death,
      'deathPlace': _deathPlace.text.trim(),
      'bio': _bio.text.trim(),
    };

    setState(() => _saving = true);
    store.mutate((s) {
      if (_editing) {
        final p = s.person(widget.personId);
        if (p == null) return;
        final before = p.toJson()..remove('history');
        final labels = <String, String>{
          'first': 'Prénom',
          'last': 'Nom',
          'gender': 'Genre',
          'birth': 'Date de naissance',
          'birthPlace': 'Lieu de naissance',
          'death': 'Date de décès',
          'deathPlace': 'Lieu de décès',
          'bio': 'Histoire',
        };
        final changes = <String>[];
        for (final e in labels.entries) {
          final oldValue = (p.toJson()[e.key] ?? '').toString();
          final newValue = (data[e.key] ?? '').toString();
          if (oldValue != newValue) changes.add(e.value);
        }
        p.first = data['first']!;
        p.last = data['last']!;
        p.gender = data['gender']!;
        p.birth = data['birth']!;
        p.birthPlace = data['birthPlace']!;
        p.death = data['death']!;
        p.deathPlace = data['deathPlace']!;
        p.bio = data['bio']!;
        p.updatedAt = now;
        final after = p.toJson()..remove('history');
        if (after.toString() != before.toString()) {
          p.addHistory(changes.isNotEmpty ? 'Modifié : ${changes.join(', ')}' : 'Fiche mise à jour');
        }
        return;
      }

      final np = Person(
        id: newId('p'),
        first: data['first']!,
        last: data['last']!,
        gender: data['gender']!,
        birth: data['birth']!,
        birthPlace: data['birthPlace']!,
        death: data['death']!,
        deathPlace: data['deathPlace']!,
        bio: data['bio']!,
      );
      s.persons.add(np);
      s.rootId ??= np.id;
      var log = 'Fiche créée';
      final target = rel != null ? s.person(rel.targetId) : null;
      if (rel != null && target != null) {
        if (rel.type == RelType.parent) {
          if (!target.parents.contains(np.id)) target.parents.add(np.id);
          log = 'Ajouté comme parent de ${target.fullName}';
          target.updatedAt = now;
          target.addHistory('${np.fullName} ajouté(e) comme parent');
        } else if (rel.type == RelType.child) {
          np.parents.add(target.id);
          String? spouseId;
          for (final id in target.spouses) {
            if (s.person(id) != null) {
              spouseId = id;
              break;
            }
          }
          if (spouseId != null && np.parents.length < 2) np.parents.add(spouseId);
          target.updatedAt = now;
          target.addHistory('${np.fullName} ajouté(e) comme enfant');
        } else if (rel.type == RelType.spouse) {
          if (!target.spouses.contains(np.id)) target.spouses.add(np.id);
          np.spouses.add(target.id);
          target.updatedAt = now;
          target.addHistory('${np.fullName} ajouté(e) comme conjoint(e)');
          final mdate = _mDate;
          final mplace = _mPlace.text.trim();
          if (mdate.isNotEmpty || mplace.isNotEmpty) {
            s.unions.add(Union(id: newId('u'), a: target.id, b: np.id, date: mdate, place: mplace));
            log = 'Conjoint(e) de ${target.fullName}, mariage enregistré';
          }
        }
      }
      np.addHistory(log);
      if (s.familyName.isEmpty && np.last.isNotEmpty) s.familyName = np.last;
    });

    if (!mounted) return;
    Navigator.of(context).pop();
    final name = '$first ${_last.text.trim()}'.trim();
    showToast(context, _editing ? 'Fiche enregistrée.' : '$name a rejoint l\'arbre.');
  }

  @override
  Widget build(BuildContext context) {
    final rel = widget.relation;
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 12),
                      child: Text(_subtitle, style: const TextStyle(fontSize: 13.5, color: kMuted)),
                    ),
                  TextFormField(
                    controller: _first,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'Prénom *', counterText: ''),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Indiquez au moins un prénom.' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _last,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'Nom de famille', counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _gender,
                    decoration: const InputDecoration(labelText: 'Genre'),
                    items: const [
                      DropdownMenuItem(value: '?', child: Text('Non précisé')),
                      DropdownMenuItem(value: 'F', child: Text('Femme')),
                      DropdownMenuItem(value: 'M', child: Text('Homme')),
                    ],
                    onChanged: (v) => setState(() => _gender = v ?? '?'),
                  ),
                  const SizedBox(height: 12),
                  DateField(label: 'Date de naissance', value: _birth, onChanged: (v) => setState(() => _birth = v ?? '')),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _birthPlace,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Lieu de naissance', hintText: 'Village, ville, pays', counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  DateField(label: 'Date de décès', value: _death, onChanged: (v) => setState(() => _death = v ?? '')),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _deathPlace,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Lieu de décès', counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _bio,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Histoire, souvenirs, métier…',
                      hintText: 'Ce que vous voulez transmettre sur cette personne.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  if (!_editing && rel != null && rel.type == RelType.spouse) ...[
                    const SizedBox(height: 4),
                    const Text('Mariage (facultatif)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kMuted)),
                    const SizedBox(height: 8),
                    DateField(label: 'Date de mariage', value: _mDate, onChanged: (v) => setState(() => _mDate = v ?? '')),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _mPlace,
                      maxLength: 80,
                      decoration: const InputDecoration(labelText: 'Lieu du mariage', hintText: 'Ville, village', counterText: ''),
                    ),
                  ],
                  if (_erreur != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDECEA),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFF3C1BB)),
                      ),
                      child: Text(_erreur!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 13)),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: _saving ? null : () => Navigator.of(context).pop(),
                        child: const Text('Annuler'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(_editing ? 'Enregistrer' : 'Ajouter à l\'arbre'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
