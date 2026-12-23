import 'package:flutter/material.dart';

import '../media.dart';
import '../store.dart';
import '../widgets.dart';
import 'calendar_view.dart';
import 'members_dialog.dart';
import 'person_form_page.dart';
import 'places_view.dart';
import 'relation_dialog.dart';
import 'tree_view.dart';

class HomeShell extends StatefulWidget {
  final AppStore store;
  const HomeShell({super.key, required this.store});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _exporting = false;

  Future<void> _exporterJson() async {
    try {
      await exportJson(widget.store.state);
      if (mounted) showToast(context, 'Sauvegarde exportée.');
    } catch (_) {
      if (mounted) showToast(context, 'Export impossible sur cet appareil.');
    }
  }

  Future<void> _exporterZip() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final total = await exportZip(widget.store.state);
      if (mounted) showToast(context, 'Arbre exporté en ZIP ($total).');
    } on StateError catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, 'Export ZIP impossible sur cet appareil.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _importer() async {
    try {
      final imported = await importJson();
      if (imported == null) return;
      if (!mounted) return;
      if (widget.store.state.persons.isNotEmpty) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Importer cette sauvegarde ?'),
            content: const Text("Importer cette sauvegarde remplacera l'arbre actuel. Continuer ?"),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Importer')),
            ],
          ),
        );
        if (ok != true) return;
      }
      await widget.store.remplacerArbre(imported);
      if (!mounted) return;
      final n = imported.persons.length;
      showToast(context, n == 0 ? 'Sauvegarde importée, mais elle ne contient personne.' : 'Arbre importé : $n personne${n > 1 ? 's' : ''}.');
    } on FormatException catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, "Ce fichier n'est pas une sauvegarde Racines valide.");
    }
  }

  Future<void> _changerMotDePasse() async {
    final ancien = TextEditingController();
    final nouveau = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Changer mon mot de passe'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: ancien, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe actuel')),
            const SizedBox(height: 10),
            TextField(controller: nouveau, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe (8 caractères minimum)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Changer')),
        ],
      ),
    );
    if (ok != true) {
      ancien.dispose();
      nouveau.dispose();
      return;
    }
    try {
      await widget.store.changerMotDePasse(ancien.text, nouveau.text);
      if (mounted) showToast(context, 'Mot de passe changé. Les autres appareils devront se reconnecter.');
    } catch (e) {
      if (mounted) showToast(context, e.toString());
    } finally {
      ancien.dispose();
      nouveau.dispose();
    }
  }

  Future<void> _deconnexion() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text("Vos données restent enregistrées sur le serveur. Vous les retrouverez à la prochaine connexion."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (ok == true) await widget.store.deconnexion();
  }

  void _openRelation() => openRelationDialog(context, widget.store);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final user = store.user;
        final nom = store.state.familyName.isNotEmpty ? store.state.familyName : 'Ma famille';
        final email = (user?['email'] ?? '').toString();
        final roleTexte = store.role == 'proprietaire' ? '' : (store.role == 'editeur' ? ' · membre' : ' · lecture seule');

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 12,
            title: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: kGreen, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.park_rounded, color: kCream, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Racines · $nom', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kGreen)),
                      if (email.isNotEmpty)
                        Text('$email$roleTexte', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: kMuted)),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: store.error != null && store.connected
                    ? 'Enregistrement impossible : ${store.error} (touchez pour réessayer)'
                    : (store.saving ? 'Enregistrement…' : (store.saved ? 'Tout est enregistré' : 'Modifications non enregistrées')),
                onPressed: () {
                  if (store.error != null && store.connected) {
                    store.saveNow();
                  }
                },
                icon: store.error != null && store.connected
                    ? const Icon(Icons.cloud_off, color: Color(0xFFB3261E), size: 21)
                    : (store.saving
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(store.saved ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined, color: kGreen, size: 21)),
              ),
              IconButton(
                tooltip: 'Quel lien ?',
                onPressed: _openRelation,
                icon: const Icon(Icons.link, size: 22),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (v) async {
                  switch (v) {
                    case 'membres':
                      await openMembersDialog(context, widget.store);
                      break;
                    case 'refresh':
                      await store.recharger();
                      if (context.mounted) showToast(context, 'Arbre rechargé depuis le serveur.');
                      break;
                    case 'json':
                      await _exporterJson();
                      break;
                    case 'zip':
                      await _exporterZip();
                      break;
                    case 'import':
                      await _importer();
                      break;
                    case 'password':
                      await _changerMotDePasse();
                      break;
                    case 'logout':
                      await _deconnexion();
                      break;
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(value: 'membres', child: ListTile(leading: Icon(Icons.group_outlined), title: Text('Membres de la famille'), contentPadding: EdgeInsets.zero)),
                  const PopupMenuItem(value: 'refresh', child: ListTile(leading: Icon(Icons.refresh), title: Text('Recharger depuis le serveur'), contentPadding: EdgeInsets.zero)),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'json', child: ListTile(leading: Icon(Icons.download_outlined), title: Text('Exporter mes données (JSON)'), contentPadding: EdgeInsets.zero)),
                  const PopupMenuItem(value: 'zip', child: ListTile(leading: Icon(Icons.folder_zip_outlined), title: Text("Exporter l'arbre en ZIP"), contentPadding: EdgeInsets.zero)),
                  if (store.canEdit)
                    const PopupMenuItem(value: 'import', child: ListTile(leading: Icon(Icons.upload_outlined), title: Text('Importer une sauvegarde'), contentPadding: EdgeInsets.zero)),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'password', child: ListTile(leading: Icon(Icons.password), title: Text('Changer mon mot de passe'), contentPadding: EdgeInsets.zero)),
                  const PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('Se déconnecter'), contentPadding: EdgeInsets.zero)),
                ],
              ),
            ],
          ),
          body: IndexedStack(
            index: _tab,
            children: [
              TreeView(store: store),
              CalendarView(store: store),
              PlacesView(store: store),
            ],
          ),
          floatingActionButton: store.canEdit
              ? FloatingActionButton.extended(
                  onPressed: () => openPersonForm(context, store),
                  backgroundColor: kGreen,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter'),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            backgroundColor: Colors.white,
            indicatorColor: const Color(0xFFE6F0E9),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.account_tree_outlined), selectedIcon: Icon(Icons.account_tree, color: kGreen), label: 'Arbre'),
              NavigationDestination(icon: Icon(Icons.cake_outlined), selectedIcon: Icon(Icons.cake, color: kGreen), label: 'Calendrier'),
              NavigationDestination(icon: Icon(Icons.place_outlined), selectedIcon: Icon(Icons.place, color: kGreen), label: 'Lieux'),
            ],
          ),
        );
      },
    );
  }
}
