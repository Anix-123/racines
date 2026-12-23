import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// Adresse de l'API, fixée au moment de la compilation :
/// flutter build web --dart-define=API_URL=https://moncompte.alwaysdata.net/api/index.php
/// (facultatif : l'adresse se règle aussi dans l'écran de connexion).
const String kApiUrl = String.fromEnvironment('API_URL', defaultValue: '');

String defaultApiUrl() {
  if (kApiUrl.isNotEmpty) return kApiUrl;
  if (kIsWeb) {
    // Le site web et le dossier /api sont sur le même hébergement Alwaysdata.
    return Uri.base.resolve('api/index.php').toString();
  }
  return '';
}

class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, this.status);
  @override
  String toString() => message;
}

class ApiClient {
  String baseUrl = '';
  String? token;

  ApiClient();

  Uri _uri(String action, [Map<String, String>? query]) {
    final String base = baseUrl.trim();
    Uri uri;
    if (base.endsWith('.php')) {
      uri = Uri.parse(base);
    } else {
      final b = base.endsWith('/') ? base : '$base/';
      uri = Uri.parse('${b}index.php');
    }
    final q = <String, String>{...uri.queryParameters, 'action': action, ...?query};
    return uri.replace(queryParameters: q);
  }

  Future<Map<String, dynamic>> _call(
    String action,
    Map<String, dynamic>? body, {
    bool auth = true,
    String method = 'POST',
  }) async {
    if (baseUrl.trim().isEmpty) {
      throw ApiException("Indiquez l'adresse du serveur (API) dans les réglages.", 0);
    }
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
    if (auth && token != null && token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
      headers['X-Jeton'] = token!;
    }
    final uri = _uri(action);
    try {
      late http.Response res;
      if (method == 'GET') {
        res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      } else {
        res = await http.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(const Duration(seconds: 30));
      }
      Map<String, dynamic> json;
      try {
        json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        throw ApiException('Réponse du serveur illisible (code ${res.statusCode}). Vérifiez l\'adresse de l\'API.', res.statusCode);
      }
      if (res.statusCode >= 400) {
        throw ApiException((json['erreur'] ?? 'Erreur du serveur (${res.statusCode}).').toString(), res.statusCode);
      }
      return json;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Le serveur ne répond pas. Vérifiez votre connexion Internet.', 0);
    } catch (e) {
      throw ApiException('Connexion impossible au serveur. Vérifiez l\'adresse de l\'API.', 0);
    }
  }

  Future<Map<String, dynamic>> sante() => _call('sante', null, auth: false, method: 'GET');

  Future<Map<String, dynamic>> inscription({
    required String email,
    required String motDePasse,
    String nom = '',
    String nomFamille = '',
  }) =>
      _call('inscription', {
        'email': email,
        'mot_de_passe': motDePasse,
        'nom': nom,
        'nom_famille': nomFamille,
      }, auth: false);

  Future<Map<String, dynamic>> connexion({required String email, required String motDePasse}) =>
      _call('connexion', {'email': email, 'mot_de_passe': motDePasse}, auth: false);

  Future<void> deconnexion() async {
    try {
      await _call('deconnexion', {});
    } catch (_) {
      // La session locale est effacée même si le serveur ne répond pas.
    }
  }

  Future<Map<String, dynamic>> moi() => _call('moi', null, method: 'GET');

  Future<Map<String, dynamic>> lireArbre() => _call('arbre_lire', null, method: 'GET');

  Future<Map<String, dynamic>> enregistrerArbre(Map<String, dynamic> donnees, {String? nomFamille}) =>
      _call('arbre_enregistrer', {'donnees': donnees, if (nomFamille != null) 'nom_famille': nomFamille});

  Future<Map<String, dynamic>> membresLister() => _call('membres_lister', null, method: 'GET');

  Future<Map<String, dynamic>> membreAjouter(String email, String role) =>
      _call('membre_ajouter', {'email': email, 'role': role});

  Future<Map<String, dynamic>> membreRetirer(int utilisateurId) =>
      _call('membre_retirer', {'utilisateur_id': utilisateurId});

  Future<Map<String, dynamic>> changerMotDePasse(String ancien, String nouveau) =>
      _call('mot_de_passe_changer', {'ancien': ancien, 'nouveau': nouveau});
}
