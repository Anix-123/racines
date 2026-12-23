import 'package:flutter/material.dart';

import '../api.dart';
import '../store.dart';
import '../widgets.dart';

class AuthScreen extends StatefulWidget {
  final AppStore store;
  const AuthScreen({super.key, required this.store});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nom = TextEditingController();
  final _famille = TextEditingController();
  final _apiUrl = TextEditingController();
  bool _inscription = false;
  bool _obscure = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _apiUrl.text = widget.store.api.baseUrl;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _nom.dispose();
    _famille.dispose();
    _apiUrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _erreur = null);
    if (!_formKey.currentState!.validate()) return;
    if (_apiUrl.text.trim().isEmpty) {
      setState(() => _erreur = "Indiquez l'adresse du serveur (API).");
      return;
    }
    final url = _apiUrl.text.trim();
    await widget.store.setApiUrl(url);
    try {
      if (_inscription) {
        await widget.store.inscription(
          email: _email.text.trim(),
          motDePasse: _password.text,
          nom: _nom.text.trim(),
          nomFamille: _famille.text.trim(),
        );
      } else {
        await widget.store.connexion(_email.text.trim(), _password.text);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreur = e.message);
    } catch (_) {
      if (mounted) setState(() => _erreur = 'Connexion impossible. Réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.store.busy;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: kGreen,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: const [BoxShadow(color: Color(0x331F5C3A), blurRadius: 12, offset: Offset(0, 4))],
                        ),
                        child: const Icon(Icons.park_rounded, color: kCream, size: 32),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Racines', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: kGreen)),
                          Text("L'arbre de votre famille", style: TextStyle(fontSize: 13, color: kMuted)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(value: false, label: Text('Connexion'), icon: Icon(Icons.login)),
                                ButtonSegment(value: true, label: Text('Créer un compte'), icon: Icon(Icons.person_add_alt)),
                              ],
                              selected: {_inscription},
                              onSelectionChanged: busy
                                  ? null
                                  : (v) => setState(() {
                                        _inscription = v.first;
                                        _erreur = null;
                                      }),
                            ),
                            const SizedBox(height: 16),
                            if (_inscription) ...[
                              TextFormField(
                                controller: _nom,
                                textInputAction: TextInputAction.next,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(labelText: 'Votre nom (facultatif)'),
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _famille,
                                textInputAction: TextInputAction.next,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(
                                  labelText: 'Nom de la famille (facultatif)',
                                  hintText: 'Ex. : Ndab',
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              decoration: const InputDecoration(labelText: 'Adresse e-mail', prefixIcon: Icon(Icons.mail_outline)),
                              validator: (v) {
                                final s = (v ?? '').trim();
                                if (s.isEmpty || !s.contains('@') || !s.contains('.')) return 'Adresse e-mail invalide.';
                                return null;
                              },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _password,
                              obscureText: _obscure,
                              textInputAction: _inscription ? TextInputAction.next : TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!_inscription) _submit();
                              },
                              decoration: InputDecoration(
                                labelText: 'Mot de passe',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                  tooltip: _obscure ? 'Afficher' : 'Masquer',
                                ),
                              ),
                              validator: (v) {
                                final s = v ?? '';
                                if (s.isEmpty) return 'Indiquez votre mot de passe.';
                                if (_inscription && s.length < 8) return 'Au moins 8 caractères.';
                                return null;
                              },
                            ),
                            if (_erreur != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFDECEA),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFFF3C1BB)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.error_outline, color: Color(0xFFB3261E), size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(_erreur!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 13))),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: busy ? null : _submit,
                              child: busy
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : Text(_inscription ? 'Créer mon compte et mon arbre' : 'Se connecter'),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _inscription
                                  ? 'Vous serez le propriétaire de l\'arbre familial. Vous pourrez inviter d\'autres comptes ensuite.'
                                  : 'Connectez-vous pour retrouver votre arbre sur tous vos appareils.',
                              style: const TextStyle(fontSize: 12.5, color: kMuted, height: 1.35),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 6),
                      childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                      leading: const Icon(Icons.cloud_outlined, size: 20, color: kMuted),
                      title: const Text('Adresse du serveur', style: TextStyle(fontSize: 13.5, color: kMuted)),
                      children: [
                        TextFormField(
                          controller: _apiUrl,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'API PHP',
                            hintText: 'https://moncompte.alwaysdata.net/api/index.php',
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            "Sur le web, l'adresse par défaut est celle du site (dossier /api). Sur téléphone, indiquez l'adresse complète de votre API Alwaysdata.",
                            style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Vos données sont enregistrées dans votre base MySQL, sur votre hébergement. Aucun autre service n\'y a accès.',
                    style: TextStyle(fontSize: 12, color: kMuted, height: 1.35),
                    textAlign: TextAlign.center,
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
