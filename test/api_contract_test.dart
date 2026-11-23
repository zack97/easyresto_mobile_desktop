import 'dart:convert';
import 'dart:io';

import 'package:easyresto_native/core/easyresto_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'native session covers password change, workspace calls and logout',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final api = HttpEasyRestoApi(
        Uri.parse('http://127.0.0.1:${server.port}'),
      );
      addTearDown(() async {
        api.close();
        await server.close(force: true);
      });
      final captured = <(String, String?, Object?)>[];
      var temporary = true;

      server.listen((request) async {
        final path = request.uri.path;
        final body = await utf8.decoder.bind(request).join();
        captured.add((
          path,
          request.headers.value('authorization'),
          body.isEmpty ? null : jsonDecode(body),
        ));
        final response = request.response;
        response.headers.contentType = ContentType.json;
        switch (path) {
          case '/api/auth/native/login':
            response.write(
              jsonEncode({
                'token': 'native-session',
                'mustChangePassword': true,
              }),
            );
          case '/api/auth/me':
            response.write(
              jsonEncode({
                'user': {'name': 'Salle', 'mustChangePassword': temporary},
                'restaurants': temporary
                    ? []
                    : [
                        {'id': 10, 'name': 'Yamato', 'role': 'floor'},
                      ],
              }),
            );
          case '/api/auth/change-password':
            temporary = false;
            response.statusCode = 204;
          case '/api/auth/restaurants/10':
            response.write(
              jsonEncode({
                'restaurant': {'id': 10, 'name': 'Yamato', 'role': 'floor'},
                'sections': {'orders': []},
              }),
            );
          case '/api/auth/restaurants/10/actions/order-status':
          case '/api/auth/logout':
            response.statusCode = 204;
          default:
            response.statusCode = 404;
            response.write(jsonEncode({'code': 'restaurant_not_found'}));
        }
        await response.close();
      });

      expect(
        (await api.signIn(
          ' salle@example.test ',
          'temporary-pass',
        )).mustChangePassword,
        isTrue,
      );
      expect(
        (await api.changeTemporaryPassword('permanent-pass'))
            .restaurants
            .single
            .id,
        10,
      );
      expect((await api.workspace(10)).sections.keys, ['orders']);
      await api.action(10, 'order-status', {'order': '4', 'status': 'served'});
      await api.signOut();

      final (loginPath, loginAuthorization, loginBody) = captured.first;
      expect(loginPath, '/api/auth/native/login');
      expect(loginAuthorization, isNull);
      expect(loginBody, {
        'email': 'salle@example.test',
        'password': 'temporary-pass',
      });
      expect(
        captured.skip(1).every((entry) => entry.$2 == 'Bearer native-session'),
        isTrue,
      );
      expect(captured.last.$1, '/api/auth/logout');
    },
  );
}
