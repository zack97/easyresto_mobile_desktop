/// Navigation : Client HTTP et modeles partages avec le backend.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

typedef Json = Map<String, Object?>;

final class ApiError implements Exception {
  const ApiError(this.code);
  final String code;

  String get message => switch (code) {
    'unauthenticated' => 'Votre session a expiré. Reconnectez-vous.',
    'invalid_credentials' => 'Adresse e-mail ou mot de passe incorrect.',
    'temporary_password_expired' =>
      'Demandez à votre responsable de renvoyer vos identifiants.',
    'password_reuse' => 'Choisissez un mot de passe différent du temporaire.',
    'invalid_details' => 'Vérifiez les informations saisies.',
    'restaurant_suspended' => 'Cet établissement est suspendu.',
    'restaurant_pending_approval' => 'Cet établissement attend la validation du super administrateur.',
    'restaurant_rejected' => 'L’accès de cet établissement a été refusé. Contactez EasyRestos.',
    'subscription_inactive' => 'L’abonnement est inactif. Contactez le propriétaire.',
    'restaurant_not_found' => 'Vous n’avez plus accès à cet établissement.',
    'forbidden' => 'Votre rôle ne permet pas cette action.',
    'conflict' => 'Les données ont changé. Actualisez et réessayez.',
    'duplicate' => 'Ce nom est déjà utilisé dans cet établissement.',
    'service_extension_required' => 'Cette fonction n’est pas disponible pour cet établissement.',
    'order_payment_schema_required' => 'Le serveur doit être mis à jour pour enregistrer le mode de paiement.',
    'payment_confirmation_required' => 'Confirmez l’encaissement avant d’envoyer la commande.',
    'order_total_changed' => 'Le montant de la commande a changé. Vérifiez le règlement avant de recréer la commande.',
    'order_already_paid' => 'Cette commande a déjà été réglée.',
    'too_many_attempts' => 'Trop de tentatives. Réessayez plus tard.',
    _ => 'EasyRestos est momentanément indisponible.',
  };
}

Uri apiOrigin() {
  const configured = String.fromEnvironment('EASYRESTO_API_URL');
  final uri = Uri.parse(
    configured.isNotEmpty
        ? configured
        : Platform.isAndroid
        ? 'http://10.0.2.2:3001'
        : 'http://127.0.0.1:3001',
  );
  if (!{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw ArgumentError('EASYRESTO_API_URL doit être une origine HTTP(S).');
  }
  return uri;
}

abstract interface class EasyRestoApi {
  /// signIn : traite l action utilisateur ou metier et coordonne les changements associes.
  Future<Account> signIn(String email, String password);
  /// changeTemporaryPassword : traite l action utilisateur ou metier et coordonne les changements associes.
  Future<Account> changeTemporaryPassword(String password);
  /// workspace : charge ou actualise les donnees necessaires a cette partie.
  Future<Workspace> workspace(int id, {String? section, int page = 1});
  /// action : regroupe le traitement de action dans ce flux.
  Future<Json> action(int id, String name, Json body);
  /// signOut : traite l action utilisateur ou metier et coordonne les changements associes.
  Future<void> signOut();
  /// close : traite l action utilisateur ou metier et coordonne les changements associes.
  void close();
}

final class HttpEasyRestoApi implements EasyRestoApi {
  HttpEasyRestoApi(this.origin, {HttpClient? client})
    : _client = client ?? HttpClient();
  final Uri origin;
  final HttpClient _client;
  String? _token;

  /// _request : regroupe le traitement de _request dans ce flux.
  Future<Json> _request(
    String path, {
    Json? body,
    Map<String, String>? query,
  }) async {
    try {
      final request = await _client
          .openUrl(
            body == null ? 'GET' : 'POST',
            origin.replace(path: '/api/auth/$path', queryParameters: query),
          )
          .timeout(const Duration(seconds: 10));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final token = _token;
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode == 204) return const {};
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 401 && token != null) {
        if (_token == token) _token = null;
        throw const ApiError('unauthenticated');
      }
      final data = jsonDecode(text) as Json;
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw ApiError(data['code'] as String? ?? 'service_unavailable');
      }
      return data;
    } on ApiError {
      rethrow;
    } on Exception {
      throw const ApiError('service_unavailable');
    } on TypeError {
      throw const ApiError('service_unavailable');
    }
  }

  /// signIn : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  Future<Account> signIn(String email, String password) async {
    final data = await _request(
      'native/login',
      body: {'email': email.trim(), 'password': password},
    );
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiError('service_unavailable');
    }
    _token = token;
    try {
      return Account.fromJson(await _request('me'));
    } on Object {
      _token = null;
      rethrow;
    }
  }

  /// changeTemporaryPassword : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  Future<Account> changeTemporaryPassword(String password) async {
    await _request('change-password', body: {'password': password});
    return Account.fromJson(await _request('me'));
  }

  /// workspace : charge ou actualise les donnees necessaires a cette partie.
  @override
  Future<Workspace> workspace(int id, {String? section, int page = 1}) async {
    return Workspace.fromJson(
      await _request(
        'restaurants/$id',
        query: section == null ? null : {'section': section, 'page': '$page'},
      ),
    );
  }

  Stream<void> workspaceChanges(int id) async* {
    while (_token != null) {
      try {
        final request = await _client
            .getUrl(
              origin.replace(
                path: '/api/auth/restaurants/$id',
                queryParameters: {'watch': '1'},
              ),
            )
            .timeout(const Duration(seconds: 10));
        final token = _token;
        if (token == null) {
          request.abort();
          return;
        }
        request.followRedirects = false;
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
        final response = await request.close().timeout(
          const Duration(seconds: 10),
        );
        await response.drain<void>().timeout(const Duration(seconds: 35));
        yield null;
        if (response.statusCode == 200 &&
            response.headers.contentType?.mimeType == 'text/event-stream') {
          continue;
        }
      } on Exception {
        yield null;
      }
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  /// action : regroupe le traitement de action dans ce flux.
  @override
  Future<Json> action(int id, String name, Json body) =>
      _request('restaurants/$id/actions/$name', body: body);

  /// signOut : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  Future<void> signOut() async {
    try {
      await _request('logout', body: const {});
    } finally {
      _token = null;
    }
  }

  /// close : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  void close() => _client.close(force: true);
}

final class Account {
  Account({
    required this.name,
    required this.mustChangePassword,
    required this.restaurants,
  });
  factory Account.fromJson(Json json) {
    final user = json['user'] as Json;
    return Account(
      name: user['name'] as String? ?? '',
      mustChangePassword: user['mustChangePassword'] == true,
      restaurants: (json['restaurants'] as List<Object?>)
          .map((entry) => Restaurant.fromJson(entry as Json))
          .toList(growable: false),
    );
  }
  final String name;
  final bool mustChangePassword;
  final List<Restaurant> restaurants;
}

final class Restaurant {
  const Restaurant({required this.id, required this.name, required this.role});
  factory Restaurant.fromJson(Json json) => Restaurant(
    id: int.parse(json['id'].toString()),
    name: json['name'] as String,
    role: json['role'] as String,
  );
  final int id;
  final String name;
  final String role;

  String get roleLabel => switch (role) {
    'owner' => 'Propriétaire',
    'manager' => 'Responsable',
    'floor' => 'Service en salle',
    'kitchen' => 'Cuisine',
    'inventory' => 'Gestion des stocks',
    _ => role,
  };

  bool get canManage => role == 'owner' || role == 'manager';
  bool get canUpdateKitchen => role == 'kitchen' || canManage;
  bool get canServe => role == 'floor' || canManage;
  bool get canMoveStock => role == 'inventory' || canManage;
}

final class Workspace {
  Workspace({
    required this.restaurant,
    required this.sections,
    required this.pagination,
    this.options = const {},
  });
  factory Workspace.fromJson(Json json) => Workspace(
    restaurant: Restaurant.fromJson(json['restaurant'] as Json),
    sections: (json['sections'] as Json).map(
      (key, value) => MapEntry(key, (value as List<Object?>).cast<Json>()),
    ),
    pagination: json['pagination'] as Json? ?? const {},
    options: json['options'] as Json? ?? const {},
  );
  final Restaurant restaurant;
  final Map<String, List<Json>> sections;
  final Json pagination;
  final Json options;

  /// choices : regroupe le traitement de choices dans ce flux.
  List<Json> choices(String key) =>
      (options[key] as List<Object?>?)?.cast<Json>() ?? const [];
}
