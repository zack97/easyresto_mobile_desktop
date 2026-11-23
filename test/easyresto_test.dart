import 'package:easyresto_native/core/easyresto_api.dart';
import 'package:easyresto_native/main.dart';
import 'package:easyresto_native/features/workspace_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _restaurant = Restaurant(id: 3, name: 'Yamato', role: 'kitchen');

class _FakeApi implements EasyRestoApi {
  bool loginCalled = false;
  bool passwordChanged = false;
  Json? ticketAction;

  @override
  Future<Account> signIn(String email, String password) async {
    loginCalled = true;
    expect(email.trim(), 'cuisine@example.test');
    expect(password, 'temporary-pass');
    return Account(name: 'Cuisine', mustChangePassword: true, restaurants: []);
  }

  @override
  Future<Account> changeTemporaryPassword(String password) async {
    expect(password, 'new-password');
    passwordChanged = true;
    return Account(
      name: 'Cuisine',
      mustChangePassword: false,
      restaurants: [_restaurant],
    );
  }

  @override
  Future<Workspace> workspace(int id, {String? section, int page = 1}) async {
    expect(id, 3);
    return Workspace(
      restaurant: _restaurant,
      pagination: {},
      sections: {
        'kitchen': [
          {
            'id': '9',
            'number': '44',
            'name': 'Ramen',
            'quantity': 2,
            'status': ticketAction == null ? 'queued' : 'preparing',
          },
        ],
      },
    );
  }

  @override
  Future<void> action(int id, String name, Json body) async {
    expect(id, 3);
    expect(name, 'ticket');
    ticketAction = body;
  }

  @override
  Future<void> signOut() async {}

  @override
  void close() {}
}

class _ServiceApi extends _FakeApi {
  _ServiceApi(this.restaurant);

  final Restaurant restaurant;
  final actions = <(String, Json)>[];

  @override
  Future<Workspace> workspace(int id, {String? section, int page = 1}) async {
    return Workspace(
      restaurant: restaurant,
      pagination: const {},
      options: const {
        'menu': [
          {'id': 7, 'name': 'Ramen', 'price': '14.00', 'category': 'Plats'},
          {
            'id': 8,
            'name': 'Thé vert',
            'price': '3.00',
            'category': 'Boissons chaudes',
          },
        ],
        'tables': [
          {'id': 4, 'name': 'Table 4'},
        ],
      },
      sections: const {
        'orders': [
          {
            'number': '44',
            'status': 'new',
            'version': '123',
            'items': [
              {'id': '9', 'name': 'Ramen', 'quantity': 2, 'status': 'queued'},
            ],
          },
        ],
        'kitchen': [
          {
            'id': '9',
            'number': '44',
            'name': 'Ramen',
            'quantity': 2,
            'status': 'queued',
          },
        ],
        'tables': [
          {'id': 4, 'name': 'Table 4', 'seats': 4, 'occupied': true},
        ],
        'team': [],
      },
    );
  }

  @override
  Future<void> action(int id, String name, Json body) async {
    expect(id, restaurant.id);
    actions.add((name, body));
  }

  Widget buildWorkspace() => MaterialApp(
    home: WorkspaceScreen(
      api: this,
      account: Account(
        name: 'Camille Durand',
        mustChangePassword: false,
        restaurants: [restaurant],
      ),
      onSignOut: () {},
      onExpired: () {},
      signingOut: false,
    ),
  );
}

void main() {
  test('parses the temporary account supplied by the backend', () {
    final account = Account.fromJson({
      'user': {'name': 'André', 'mustChangePassword': true},
      'restaurants': [],
    });
    expect(account.mustChangePassword, isTrue);
    expect(account.restaurants, isEmpty);
    expect(account.name, 'André');
  });

  test('each operational role exposes only its own write actions', () {
    const floor = Restaurant(id: 1, name: 'Test', role: 'floor');
    const inventory = Restaurant(id: 1, name: 'Test', role: 'inventory');
    expect(floor.canServe, isTrue);
    expect(floor.canUpdateKitchen, isFalse);
    expect(inventory.canMoveStock, isTrue);
    expect(inventory.canServe, isFalse);
    expect(_restaurant.canUpdateKitchen, isTrue);
    expect(_restaurant.canMoveStock, isFalse);
  });

  testWidgets(
    'a server sends quantities and their selected table to the kitchen',
    (tester) async {
      final api = _ServiceApi(
        const Restaurant(id: 3, name: 'Yamato', role: 'floor'),
      );
      await tester.binding.setSurfaceSize(const Size(390, 790));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(api.buildWorkspace());
      await tester.pumpAndSettle();
      expect(find.text('Camille Durand'), findsOneWidget);
      await tester.tap(find.text('Nouvelle commande'));
      await tester.pumpAndSettle();
      expect(find.text('Ramen'), findsNothing);
      await tester.tap(find.text('Table 4'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voir le menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ajouter Ramen'));
      await tester.pump();
      await tester.tap(find.byTooltip('Ajouter Ramen'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Boissons'));
      await tester.tap(find.text('Boissons'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ajouter Thé vert'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Votre commande · 3'));
      await tester.pumpAndSettle();
      expect(find.text('31,00 €'), findsOneWidget);
      await tester.tap(find.text('Envoyer en cuisine'));
      await tester.pumpAndSettle();
      final (name, body) = api.actions.single;
      expect(name, 'order');
      expect(body['table'], '4');
      expect(body['items'], [
        {'id': '7', 'quantity': 2, 'note': ''},
        {'id': '8', 'quantity': 1, 'note': ''},
      ]);
      expect(body['requestId'], matches(RegExp(r'^[a-f0-9-]{36}$')));
    },
  );

  testWidgets(
    'the native admin opens both operational views without write controls',
    (tester) async {
      final api = _ServiceApi(
        const Restaurant(id: 3, name: 'Yamato', role: 'owner'),
      );
      await tester.binding.setSurfaceSize(const Size(1100, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(api.buildWorkspace());
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle commande'), findsNothing);
      await tester.tap(find.text('Commande #44'));
      await tester.pumpAndSettle();
      expect(find.text('2 × Ramen'), findsOneWidget);
      expect(find.text('Annuler la commande'), findsNothing);
      await tester.tap(find.text('Cuisine'));
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsOneWidget);
      expect(find.text('2 × Ramen'), findsOneWidget);
      expect(find.text('Préparer'), findsNothing);
      expect(find.text('Équipe'), findsNothing);
      expect(api.actions, isEmpty);
    },
  );

  testWidgets(
    'validates input and requires a permanent password before opening the kitchen',
    (tester) async {
      final api = _FakeApi();
      await tester.pumpWidget(EasyRestoApp(api: api));
      await tester.tap(find.text('Accéder à mon espace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Se connecter'));
      await tester.pumpAndSettle();
      expect(api.loginCalled, isFalse);
      expect(find.text('Saisissez une adresse e-mail.'), findsOneWidget);

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'cuisine@example.test',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'temporary-pass',
      );
      await tester.tap(find.text('Se connecter'));
      await tester.pumpAndSettle();
      expect(find.text('Choisissez votre mot de passe'), findsOneWidget);
      expect(find.text('2 × Ramen'), findsNothing);

      await tester.enterText(find.byType(TextFormField).at(0), 'new-password');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'invalid-confirmation',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(api.passwordChanged, isFalse);

      await tester.enterText(find.byType(TextFormField).at(1), 'new-password');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('2 × Ramen'), findsOneWidget);

      await tester.tap(find.text('Préparer'));
      await tester.pumpAndSettle();
      expect(api.ticketAction, {'item': '9', 'status': 'preparing'});
      expect(find.text('Marquer prêt'), findsOneWidget);
    },
  );
}
