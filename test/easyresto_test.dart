import 'package:easyresto_native/core/easyresto_api.dart';
import 'package:easyresto_native/main.dart';
import 'package:easyresto_native/features/workspace_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  Future<Json> action(int id, String name, Json body) async {
    expect(id, 3);
    expect(name, 'ticket');
    ticketAction = body;
    return const {};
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
  bool rejectNextReservation = false;
  Json? checkoutOrder;

  @override
  Future<Workspace> workspace(int id, {String? section, int page = 1}) async {
    return Workspace(
      restaurant: restaurant,
      pagination: const {},
      options: {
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
          {'id': 4, 'name': 'Table 4', 'seats': 4},
          {'id': 5, 'name': 'Table 5', 'seats': 4},
        ],
        'areas': [
          {'id': 3, 'name': 'Salle principale'},
        ],
        'categories': [
          {'id': 7, 'name': 'Plats'},
        ],
        'features': {'details': true},
        'settings': {
          'timezone': 'Europe/Brussels',
          'currency': 'EUR',
          'language': 'fr',
        },
      },
      sections: {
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
          {
            'id': 5,
            'name': 'Table 5',
            'seats': 4,
            'occupied': 1,
            'held': 1,
            'hasActiveOrder': 0,
          },
        ],
        'reservations': [
          {
            'id': 19,
            'name': 'Alex',
            'tableId': 4,
            'tableName': 'Table 4',
            'guests': 2,
            'status': 'booked',
          },
        ],
        'menu': [],
        'checkout': [if (checkoutOrder case final order?) order],
        'movements': [],
        'report': [],
        'stock': [],
        'team': [],
      },
    );
  }

  @override
  Future<Json> action(int id, String name, Json body) async {
    expect(id, restaurant.id);
    actions.add((name, body));
    if (name == 'reservation' && rejectNextReservation) {
      rejectNextReservation = false;
      throw const ApiError('conflict');
    }
    if (checkoutOrder case final order? when name == 'order-payment') {
      checkoutOrder = {...order, 'paymentConfirmed': true};
    }
    if (name == 'order')
      return {
        'receipt': {
          'number': '44',
          'paymentMethod': body['paymentMethod'],
          'paymentConfirmed': body['paymentConfirmed'],
        },
      };
    return const {};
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

  for (final payByCard in [false, true]) {
    testWidgets(
      'both payment choices are available without Stripe (pay by card: $payByCard)',
      (tester) async {
        final api = _ServiceApi(
          const Restaurant(id: 3, name: 'Yamato', role: 'floor'),
        );
        await tester.binding.setSurfaceSize(const Size(390, 790));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const channel = MethodChannel('net.nfet.printing');
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final printJobs = <Map<Object?, Object?>>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'printPdf');
          expect(api.actions.single.$1, 'order');
          printJobs.add(call.arguments as Map<Object?, Object?>);
          return 1;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await tester.pumpWidget(api.buildWorkspace());
        await tester.pumpAndSettle();
        expect(find.text('Camille Durand'), findsOneWidget);
        expect(find.text('Ramen'), findsNothing);
        await tester.tap(find.text('Table 4'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ramen'));
        await tester.pump();
        await tester.tap(find.text('Ramen'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Boissons'));
        await tester.tap(find.text('Boissons'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thé vert'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Votre commande · 3'));
        await tester.pumpAndSettle();
        expect(find.text('31,00 €'), findsOneWidget);
        await tester.tap(find.text('Choisir le paiement'));
        await tester.pumpAndSettle();
        expect(find.text('Paiement par carte'), findsOneWidget);
        expect(find.text('Paiement après le service'), findsOneWidget);
        expect(find.textContaining('au comptoir ou régler à table'), findsOneWidget);
        expect(find.textContaining('Paiement reçu'), findsNothing);
        if (payByCard) {
          await tester.tap(find.text('Paiement par carte'));
          await tester.pumpAndSettle();
        }
        final send = find.widgetWithText(FilledButton, payByCard
            ? 'Valider la carte et envoyer' : 'Envoyer en cuisine');
        expect(api.actions, isEmpty);
        expect(printJobs, isEmpty);
        await tester.tap(send);
        await tester.pumpAndSettle();
        if (payByCard) {
          expect(printJobs.single['name'], 'ADD-000044');
          await messenger.handlePlatformMessage(
            channel.name,
            channel.codec.encodeMethodCall(MethodCall('onCompleted', {
              'job': printJobs.single['job'],
              'completed': true,
            })),
            (_) {},
          );
          await tester.pumpAndSettle();
        } else {
          expect(printJobs, isEmpty);
        }
        final (name, body) = api.actions.single;
        expect(name, 'order');
        expect(body['table'], '4');
        expect(body['paymentMethod'], payByCard ? 'card' : 'counter');
        expect(body['paymentConfirmed'], payByCard ? isTrue : isNull);
        expect(body['expectedTotalCents'], 3100);
        expect(body['currency'], 'EUR');
        expect(body['items'], [
          {'id': '7', 'quantity': 2, 'note': ''},
          {'id': '8', 'quantity': 1, 'note': ''},
        ]);
        expect(body['requestId'], matches(RegExp(r'^[a-f0-9-]{36}$')));
      },
    );
  }

  testWidgets('a served addition can be printed and marked paid afterwards', (tester) async {
    final api = _ServiceApi(const Restaurant(id: 3, name: 'Yamato', role: 'floor'))
      ..checkoutOrder = {
        'number': '52', 'status': 'served', 'tableName': 'Table 4',
        'paymentMethod': 'counter', 'paymentConfirmed': false, 'total': '14.00', 'currency': 'EUR',
      };
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(api.buildWorkspace());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Additions'));
    await tester.pumpAndSettle();
    expect(find.text('Imprimer l’addition'), findsOneWidget);
    expect(find.text('TOTAL À PAYER'), findsOneWidget);
    await tester.tap(find.text('Marquer comme réglée'));
    await tester.pumpAndSettle();
    expect(api.actions, isEmpty);
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    final (action, body) = api.actions.single;
    expect(action, 'order-payment');
    expect(body, {'order': '52'});
    expect(find.text('TOTAL RÉGLÉ'), findsOneWidget);
    expect(find.text('Marquer comme réglée'), findsNothing);
  });

  testWidgets('the restaurant owner can use both operational views', (
    tester,
  ) async {
    final api = _ServiceApi(
      const Restaurant(id: 3, name: 'Yamato', role: 'owner'),
    );
    await tester.binding.setSurfaceSize(const Size(1100, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(api.buildWorkspace());
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle commande'), findsOneWidget);
    await tester.tap(find.text('Commande #44'));
    await tester.pumpAndSettle();
    expect(find.text('2 x Ramen'), findsOneWidget);
    expect(find.text('Modifier la note'), findsOneWidget);
    await tester.tap(find.text('Cuisine'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('2 × Ramen'), findsOneWidget);
    expect(find.text('Préparer'), findsOneWidget);
    expect(find.text('Équipe'), findsNothing);
    expect(api.actions, isEmpty);
  });

  testWidgets(
    'validates input and requires a permanent password before opening the kitchen',
    (tester) async {
      final api = _FakeApi();
      await tester.pumpWidget(EasyRestoApp(api: api));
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

  testWidgets('the floor can release a held table and seat a reservation', (
    tester,
  ) async {
    final api = _ServiceApi(
      const Restaurant(id: 3, name: 'Yamato', role: 'floor'),
    );
    await tester.binding.setSurfaceSize(const Size(1100, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(api.buildWorkspace());
    await tester.pumpAndSettle();
    expect(find.text('Ajouter une table'), findsNothing);
    await tester.tap(find.byTooltip('Actions : Table 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Libérer la table'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(api.actions.single.$1, 'table-release');
    expect(api.actions.single.$2, {'table': 5});
    await tester.ensureVisible(find.text('Réservations'));
    await tester.tap(find.text('Réservations'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle réservation'), findsOneWidget);
    await tester.tap(find.byTooltip('Actions de réservation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Installer'));
    await tester.pumpAndSettle();
    expect(api.actions.last.$1, 'reservation-status');
    expect(api.actions.last.$2, {'reservation': 19, 'status': 'seated'});
  });

  testWidgets('a booking conflict preserves the reservation form for retry', (
    tester,
  ) async {
    final api = _ServiceApi(
      const Restaurant(id: 3, name: 'Yamato', role: 'floor'),
    )..rejectNextReservation = true;
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(api.buildWorkspace());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Réservations'));
    await tester.tap(find.text('Réservations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouvelle réservation'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom de la réservation'),
      'Camille',
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Table 4 · 4 places').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Camille'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(const ApiError('conflict').message),
      ),
      findsOneWidget,
    );
    final payload = api.actions.single.$2;
    expect(payload['table'], '4');
    expect(payload['guests'], '2');
    expect((payload['endsAt'] as int) - (payload['startsAt'] as int), 3600);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(api.actions.last.$2, payload);
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final (role, sections, checkout) in [
    (
      'owner',
      [
        'Commandes',
        'Cuisine',
        'Tables',
        'Réservations',
        'Stocks',
        'Paramètres',
      ],
      true,
    ),
    (
      'manager',
      [
        'Commandes',
        'Cuisine',
        'Tables',
        'Réservations',
        'Stocks',
        'Paramètres',
      ],
      true,
    ),
    ('floor', ['Commandes', 'Tables', 'Réservations', 'Paramètres'], true),
    ('kitchen', ['Cuisine', 'Paramètres'], false),
    ('inventory', ['Stocks', 'Paramètres'], false),
  ]) {
    testWidgets('$role only sees its authorized native sections', (
      tester,
    ) async {
      final api = _ServiceApi(Restaurant(id: 3, name: 'Yamato', role: role));
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(api.buildWorkspace());
      await tester.pumpAndSettle();
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      expect(chips.map((chip) => (chip.label as Text).data), sections);
      expect(find.text('Additions'), checkout ? findsOneWidget : findsNothing);
      await tester.ensureVisible(find.text('Paramètres'));
      await tester.tap(find.text('Paramètres'));
      await tester.pumpAndSettle();
      expect(find.text('Apparence'), findsOneWidget);
      expect(
        find.text('Modifier'),
        role == 'owner' || role == 'manager' ? findsOneWidget : findsNothing,
      );
    });
  }
}
