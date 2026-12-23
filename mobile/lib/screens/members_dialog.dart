import 'package:flutter/material.dart';

import '../api.dart';
import '../store.dart';
import '../widgets.dart';

Future<void> openMembersDialog(BuildContext context, AppStore store) {
  return showDialog<void>(
    context: context,
    builder: (_) => _MembersDialog(store: store),
  );
}

class _MembersDialog extends StatefulWidget {
  final AppStore store;
  const _MembersDialog({required this.store});

  @override
  State<_MembersDialog> createState() => _MembersDialogState();
}

class _MembersDialogState extends State<_MembersDialog> {
  List<Map<String, dynamic>> _membres = [];
  bool _loading = true;
  bool _owner = false;
  String? _erreur;
  final _email = TextEditingController();
  String _role = 'editeur';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _loading = true;
      _erreur = null;
    });
    try {
      final r = await widget.store.api.membresLister();
      if (!mounted) return;
      setState(() {
        _membres = (r['membres'] as List? ?? []).map((m) => Map<String, dynamic>.from(m as Map)).toList();
        _owner = (r['role'] ?? '') == 'proprietaire';
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erreur = 'Impossible de charger les membres.';
        _loading = false;
      });
    }
  }

  Future<void> _ajouter() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _erreur = 'Adresse e-mail invalide.');
      return;
    }
    setState(() => _erreur = null);
    try {
      await widget.store.api.membreAjouter(email, _role);
      _email.clear();
      if (!mounted) return;
      await _charger();
      if (mounted) showToast(context, 'Membre ajouté : ses appareils verront maintenant l\'arbre.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    }
  }

  Future<void> _retirer(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retirer ce membre ?'),
        content: Text('${m['email']} n\'aura plus accès à cet arbre.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.store.api.membreRetirer((m['id'] as num).toInt());
      await _charger();
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.group_outlined, color: kGreen),
          SizedBox(width: 8),
          Text('Membres de la famille', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "Les membres voient le même arbre, sur tous leurs appareils. Un éditeur peut tout modifier ; un lecteur peut seulement consulter.",
                style: TextStyle(fontSize: 12.5, color: kMuted, height: 1.35),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                for (final m in _membres)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (m['email'] ?? '').toString(),
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kInk),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                _roleLabel((m['role'] ?? '').toString()),
                                style: const TextStyle(fontSize: 12, color: kMuted),
                              ),
                            ],
                          ),
                        ),
                        if (_owner && m['role'] != 'proprietaire')
                          IconButton(
                            tooltip: 'Retirer ce membre',
                            onPressed: () => _retirer(m),
                            icon: const Icon(Icons.person_remove_outlined, size: 20),
                          ),
                      ],
                    ),
                  ),
                if (_owner) ...[
                  const Divider(color: kLine),
                  const SizedBox(height: 4),
                  const Text('Ajouter un membre', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: kInk)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'E-mail du compte Racines',
                      hintText: 'exemple@mail.com',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _role,
                          decoration: const InputDecoration(labelText: 'Rôle'),
                          items: const [
                            DropdownMenuItem(value: 'editeur', child: Text('Éditeur (peut modifier)')),
                            DropdownMenuItem(value: 'lecteur', child: Text('Lecteur (consultation)')),
                          ],
                          onChanged: (v) => setState(() => _role = v ?? 'editeur'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(onPressed: _ajouter, child: const Text('Ajouter')),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "La personne doit d'abord créer son compte Racines avec cette adresse e-mail (écran de connexion → « Créer un compte »).",
                    style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
                  ),
                ] else
                  const Text("Seul le propriétaire de l'arbre peut inviter ou retirer des membres.", style: TextStyle(fontSize: 12.5, color: kMuted)),
              ],
              if (_erreur != null) ...[
                const SizedBox(height: 10),
                Text(_erreur!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 13)),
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

  String _roleLabel(String role) {
    switch (role) {
      case 'proprietaire':
        return 'Propriétaire';
      case 'editeur':
        return 'Éditeur';
      default:
        return 'Lecteur';
    }
  }
}
