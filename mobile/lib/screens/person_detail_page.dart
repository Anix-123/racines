import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import '../media.dart';
import '../models.dart';
import '../relations.dart';
import '../store.dart';
import '../widgets.dart';
import 'person_form_page.dart';
import 'relation_dialog.dart';

class PersonDetailPage extends StatefulWidget {
  final AppStore store;
  final String personId;
  const PersonDetailPage({super.key, required this.store, required this.personId});

  @override
  State<PersonDetailPage> createState() => _PersonDetailPageState();
}

class _PersonDetailPageState extends State<PersonDetailPage> {
  final AudioPlayer _player = AudioPlayer();
  final VoiceRecorder _recorder = VoiceRecorder();
  bool _playing = false;
  bool _recording = false;
  final bool _busyMedia = false;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    _recorder.cancel();
    super.dispose();
  }

  Future<void> _pickPhoto(Person p) async {
    try {
      final url = await pickPhotoDataUrl();
      if (url == null) return;
      widget.store.mutate((s) {
        final target = s.person(widget.personId);
        if (target == null) return;
        target.photo = url;
        target.updatedAt = DateTime.now().millisecondsSinceEpoch;
        target.addHistory('Photo ajoutée');
      });
      if (mounted) showToast(context, 'Photo gardée dans sa fiche.');
    } catch (_) {
      if (mounted) showToast(context, 'Impossible de lire cette image.');
    }
  }

  Future<void> _toggleRecord(Person p) async {
    if (_recording) {
      setState(() => _recording = false);
      final url = await _recorder.stopAsDataUrl();
      if (url == null) {
        if (mounted) showToast(context, 'Aucun son enregistré.');
        return;
      }
      widget.store.mutate((s) {
        final target = s.person(widget.personId);
        if (target == null) return;
        target.audio = url;
        target.updatedAt = DateTime.now().millisecondsSinceEpoch;
        target.addHistory('Enregistrement vocal ajouté');
      });
      if (mounted) showToast(context, 'La voix est gardée dans sa fiche.');
      return;
    }
    final ok = await _recorder.start();
    if (!mounted) return;
    if (!ok) {
      showToast(context, 'Micro inaccessible. Autorisez le micro puis réessayez.');
      return;
    }
    setState(() => _recording = true);
  }

  Future<void> _togglePlay(Person p) async {
    if (_playing) {
      await _player.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    final bytes = dataUrlToBytes(p.audio);
    if (bytes == null) {
      if (mounted) showToast(context, 'Enregistrement illisible.');
      return;
    }
    try {
      await _player.stop();
      await _player.play(BytesSource(bytes, mimeType: dataUrlMime(p.audio)));
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (mounted) showToast(context, 'Lecture impossible sur cet appareil.');
    }
  }

  Future<void> _delete(Person p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette personne ?'),
        content: Text('Supprimer définitivement ${p.fullName} et ses souvenirs (photo, voix) ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    widget.store.mutate((s) {
      final before = s.person(widget.personId);
      s.persons.removeWhere((x) => x.id == widget.personId);
      for (final x in s.persons) {
        if (x.parents.contains(widget.personId)) {
          x.parents.remove(widget.personId);
          x.updatedAt = DateTime.now().millisecondsSinceEpoch;
          if (before != null) x.addHistory('${before.fullName} retiré(e) des parents');
        }
        if (x.spouses.contains(widget.personId)) {
          x.spouses.remove(widget.personId);
          x.updatedAt = DateTime.now().millisecondsSinceEpoch;
          if (before != null) x.addHistory('${before.fullName} retiré(e) des conjoints');
        }
      }
      s.unions.removeWhere((u) => u.a == widget.personId || u.b == widget.personId);
      if (s.rootId == widget.personId) s.rootId = s.persons.isEmpty ? null : s.persons.first.id;
    });
    if (!mounted) return;
    Navigator.of(context).pop();
    showToast(context, '${p.fullName} a été retiré(e) de l\'arbre.');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final s = store.state;
        final p = s.person(widget.personId);
        if (p == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Fiche')),
            body: const Center(child: Text('Cette personne n\'est plus dans l\'arbre.', style: TextStyle(color: kMuted))),
          );
        }
        final g = Graph(s)[p.id];
        final isRoot = p.id == s.rootId;
        final age = p.birth.isNotEmpty ? ageAt(p.birth, p.death.isNotEmpty ? parseIsoDate(p.death) : DateTime.now()) : null;
        final facts = <MapEntry<String, String>>[];
        if (p.birth.isNotEmpty || p.birthPlace.isNotEmpty) {
          facts.add(MapEntry('Naissance', [fmtDateLong(p.birth), p.birthPlace].where((e) => e.isNotEmpty).join(' · ')));
        }
        if (p.death.isNotEmpty || p.deathPlace.isNotEmpty) {
          facts.add(MapEntry('Décès', [fmtDateLong(p.death), p.deathPlace].where((e) => e.isNotEmpty).join(' · ')));
        }
        if (age != null && age >= 0) {
          facts.add(MapEntry(p.death.isNotEmpty ? 'Âge au décès' : 'Âge', '$age an${age > 1 ? 's' : ''}'));
        }
        if (p.gender == 'F' || p.gender == 'M') {
          facts.add(MapEntry('Genre', p.gender == 'F' ? 'Femme' : 'Homme'));
        }
        final photoBytes = p.photo.startsWith('data:') ? dataUrlToBytes(p.photo) : null;

        return Scaffold(
          appBar: AppBar(
            title: Text(p.fullName, overflow: TextOverflow.ellipsis),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // En-tête
                    Row(
                      children: [
                        Avatar(person: p, size: 78),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (isRoot)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(color: kGreen, borderRadius: BorderRadius.circular(10)),
                                  child: const Text('Vous', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                                ),
                              Text(p.fullName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
                              const SizedBox(height: 2),
                              Text(
                                '${p.yearsText.isEmpty ? 'Dates inconnues' : p.yearsText}${p.birthPlace.isNotEmpty ? ' · ${p.birthPlace}' : ''}',
                                style: const TextStyle(fontSize: 13.5, color: kMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (store.canEdit)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () => openPersonForm(context, store, id: p.id),
                            icon: const Icon(Icons.edit, size: 17),
                            label: const Text('Modifier'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => openPersonForm(context, store, relation: RelationTarget(RelType.parent, p.id)),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('Parent'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => openPersonForm(context, store, relation: RelationTarget(RelType.spouse, p.id)),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('Conjoint(e)'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => openPersonForm(context, store, relation: RelationTarget(RelType.child, p.id)),
                            icon: const Icon(Icons.add, size: 17),
                            label: const Text('Enfant'),
                          ),
                          if (!isRoot)
                            OutlinedButton.icon(
                              onPressed: () => openRelationDialog(context, store, presetId: p.id),
                              icon: const Icon(Icons.link, size: 17),
                              label: const Text('Lien avec moi'),
                            ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB3261E)),
                            onPressed: () => _delete(p),
                            icon: const Icon(Icons.delete_outline, size: 17),
                            label: const Text('Supprimer'),
                          ),
                        ],
                      ),
                    if (facts.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      _Section(title: 'Repères', child: _Facts(facts: facts)),
                    ],
                    if (p.bio.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      _Section(
                        title: 'Histoire',
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Text(p.bio, style: const TextStyle(fontSize: 14.5, height: 1.5, color: kInk)),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    _Section(
                      title: 'Photo & voix',
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: SizedBox(
                                      width: 112,
                                      height: 112,
                                      child: photoBytes != null
                                          ? Image.memory(photoBytes, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => Avatar(person: p, size: 112))
                                          : Container(
                                              color: const Color(0xFFF3ECE1),
                                              alignment: Alignment.center,
                                              child: Avatar(person: p, size: 76),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (store.canEdit)
                                          OutlinedButton.icon(
                                            onPressed: _busyMedia ? null : () => _pickPhoto(p),
                                            icon: const Icon(Icons.photo_camera_outlined, size: 17),
                                            label: Text(p.photo.isNotEmpty ? 'Changer la photo' : 'Ajouter une photo'),
                                          ),
                                        if (p.photo.isNotEmpty && store.canEdit) ...[
                                          const SizedBox(height: 6),
                                          TextButton(
                                            onPressed: () {
                                              store.mutate((s) {
                                                final t = s.person(p.id);
                                                if (t == null) return;
                                                t.photo = '';
                                                t.updatedAt = DateTime.now().millisecondsSinceEpoch;
                                                t.addHistory('Photo retirée');
                                              });
                                            },
                                            child: const Text('Retirer la photo'),
                                          ),
                                        ],
                                        const Text(
                                          'Photo : format carré conseillé.',
                                          style: TextStyle(fontSize: 12, color: kMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 26, color: kLine),
                              Row(
                                children: [
                                  if (p.audio.isNotEmpty)
                                    IconButton.filledTonal(
                                      onPressed: () => _togglePlay(p),
                                      tooltip: _playing ? 'Arrêter' : 'Écouter',
                                      icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
                                    ),
                                  if (p.audio.isNotEmpty) const SizedBox(width: 6),
                                  if (store.canEdit)
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _recording ? const Color(0xFFB3261E) : kTerracotta,
                                      ),
                                      onPressed: () => _toggleRecord(p),
                                      icon: Icon(_recording ? Icons.stop : Icons.mic, size: 17),
                                      label: Text(
                                        _recording
                                            ? 'Arrêter'
                                            : (p.audio.isNotEmpty ? 'Réenregistrer sa voix' : 'Enregistrer sa voix'),
                                      ),
                                    ),
                                  if (p.audio.isNotEmpty && store.canEdit) ...[
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: 'Retirer l\'audio',
                                      onPressed: () async {
                                        await _player.stop();
                                        if (mounted) setState(() => _playing = false);
                                        store.mutate((s) {
                                          final t = s.person(p.id);
                                          if (t == null) return;
                                          t.audio = '';
                                          t.updatedAt = DateTime.now().millisecondsSinceEpoch;
                                          t.addHistory('Enregistrement vocal retiré');
                                        });
                                      },
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _recording
                                    ? '● Enregistrement en cours… Touchez « Arrêter » pour terminer.'
                                    : 'Un chant, une histoire, une bénédiction : sa voix restera.',
                                style: TextStyle(fontSize: 12.5, color: _recording ? const Color(0xFFB3261E) : kMuted, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _Section(
                      title: 'Famille',
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _RelGroup(label: 'Parents', ids: g?.parents ?? const [], store: store),
                              const SizedBox(height: 10),
                              _RelGroup(label: 'Conjoint(e)s', ids: g?.spouses ?? const [], store: store),
                              const SizedBox(height: 10),
                              _RelGroup(label: 'Enfants', ids: g?.children ?? const [], store: store),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (p.history.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      _Section(
                        title: 'Historique de la fiche',
                        child: Card(
                          child: Column(
                            children: [
                              for (final h in p.history.take(15))
                                ListTile(
                                  dense: true,
                                  visualDensity: VisualDensity.compact,
                                  leading: const Icon(Icons.history, size: 16, color: kMuted),
                                  title: Text((h['text'] ?? '').toString(), style: const TextStyle(fontSize: 13, color: kInk)),
                                  trailing: Text(
                                    fmtDateShort((h['t'] is num) ? (h['t'] as num).toInt() : DateTime.now().millisecondsSinceEpoch),
                                    style: const TextStyle(fontSize: 11.5, color: kMuted),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: kMuted)),
        ),
        child,
      ],
    );
  }
}

class _Facts extends StatelessWidget {
  final List<MapEntry<String, String>> facts;
  const _Facts({required this.facts});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            for (final f in facts)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.key, style: const TextStyle(fontSize: 11.5, color: kMuted)),
                  const SizedBox(height: 2),
                  Text(f.value, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kInk)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _RelGroup extends StatelessWidget {
  final String label;
  final List<String> ids;
  final AppStore store;
  const _RelGroup({required this.label, required this.ids, required this.store});

  @override
  Widget build(BuildContext context) {
    final valid = ids.map((id) => store.state.person(id)).whereType<Person>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kMuted)),
        const SizedBox(height: 6),
        if (valid.isEmpty)
          const Text('Aucun', style: TextStyle(fontSize: 13, color: kMuted))
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final per in valid)
                PersonChip(
                  person: per,
                  onTap: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => PersonDetailPage(store: store, personId: per.id)),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
