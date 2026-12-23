import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'models.dart';

class AppStore extends ChangeNotifier {
  final ApiClient api = ApiClient();

  TreeState state = TreeState.empty();
  Map<String, dynamic>? user;
  String role = 'proprietaire';
  bool loading = true;
  bool busy = false;
  bool saving = false;
  bool saved = true;
  String? error;

  SharedPreferences? _prefs;
  Timer? _saveTimer;

  bool get connected => api.token != null && api.token!.isNotEmpty;
  bool get canEdit => role == 'proprietaire' || role == 'editeur';

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final storedUrl = _prefs!.getString('api_url');
    api.baseUrl = (storedUrl != null && storedUrl.isNotEmpty) ? storedUrl : defaultApiUrl();
    api.token = _prefs!.getString('jeton');
    if (!connected) {
      loading = false;
      notifyListeners();
      return;
    }
    try {
      final r = await api.moi();
      user = Map<String, dynamic>.from(r['utilisateur'] as Map);
      _applyArbre(Map<String, dynamic>.from(r['arbre'] as Map));
    } on ApiException catch (e) {
      if (e.status == 401) {
        await _clearSession();
      } else {
        error = e.message;
      }
    } catch (_) {
      error = 'Impossible de charger votre arbre.';
    }
    loading = false;
    notifyListeners();
  }

  Future<void> setApiUrl(String url) async {
    api.baseUrl = url.trim();
    await _prefs?.setString('api_url', api.baseUrl);
  }

  void _applyArbre(Map<String, dynamic> arbre) {
    final d = arbre['donnees'];
    state = TreeState.fromJson(d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{});
    role = (arbre['role'] ?? 'proprietaire').toString();
    final nom = (arbre['nom_famille'] ?? '').toString();
    if (state.familyName.isEmpty && nom.isNotEmpty) state.familyName = nom;
  }

  Future<void> _startSession(Map<String, dynamic> r) async {
    api.token = (r['jeton'] ?? '').toString();
    user = Map<String, dynamic>.from(r['utilisateur'] as Map);
    _applyArbre(Map<String, dynamic>.from(r['arbre'] as Map));
    await _prefs?.setString('jeton', api.token!);
    saved = true;
    error = null;
    notifyListeners();
  }

  Future<void> connexion(String email, String motDePasse) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final r = await api.connexion(email: email, motDePasse: motDePasse);
      await _startSession(r);
    } on ApiException catch (e) {
      error = e.message;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> inscription({required String email, required String motDePasse, String nom = '', String nomFamille = ''}) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final r = await api.inscription(email: email, motDePasse: motDePasse, nom: nom, nomFamille: nomFamille);
      await _startSession(r);
    } on ApiException catch (e) {
      error = e.message;
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _clearSession() async {
    api.token = null;
    user = null;
    state = TreeState.empty();
    role = 'proprietaire';
    _saveTimer?.cancel();
    await _prefs?.remove('jeton');
  }

  Future<void> deconnexion() async {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      await saveNow();
    }
    await api.deconnexion();
    await _clearSession();
    saved = true;
    saving = false;
    error = null;
    notifyListeners();
  }

  Future<void> recharger() async {
    if (!connected) return;
    busy = true;
    notifyListeners();
    try {
      final r = await api.lireArbre();
      _applyArbre(Map<String, dynamic>.from(r['arbre'] as Map));
      error = null;
    } on ApiException catch (e) {
      error = e.message;
      if (e.status == 401) await _clearSession();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Applique une modification à l'arbre, prévient l'interface et planifie
  /// l'enregistrement sur le serveur.
  void mutate(void Function(TreeState s) fn) {
    fn(state);
    saved = false;
    notifyListeners();
    scheduleSave();
  }

  void scheduleSave() {
    _saveTimer?.cancel();
    saving = true;
    saved = false;
    notifyListeners();
    _saveTimer = Timer(const Duration(milliseconds: 700), saveNow);
  }

  void touch() {
    saved = false;
    scheduleSave();
  }

  Future<void> saveNow() async {
    _saveTimer?.cancel();
    if (!connected) return;
    saving = true;
    notifyListeners();
    try {
      await api.enregistrerArbre(state.toJson(), nomFamille: state.familyName);
      saved = true;
      error = null;
    } on ApiException catch (e) {
      saved = false;
      error = e.message;
      if (e.status == 401) await _clearSession();
    } catch (_) {
      saved = false;
      error = 'Enregistrement impossible. Vérifiez la connexion.';
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  Future<void> changerMotDePasse(String ancien, String nouveau) async {
    try {
      final r = await api.changerMotDePasse(ancien, nouveau);
      final jeton = (r['jeton'] ?? '').toString();
      if (jeton.isNotEmpty) {
        api.token = jeton;
        await _prefs?.setString('jeton', jeton);
      }
    } on ApiException catch (e) {
      throw Exception(e.message);
    }
  }

  /// Remplace tout l'arbre (import d'une sauvegarde).
  Future<void> remplacerArbre(TreeState nouveau) async {
    state = nouveau;
    saved = false;
    notifyListeners();
    await saveNow();
  }
}
