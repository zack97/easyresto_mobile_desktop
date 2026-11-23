import 'package:flutter/material.dart';

import 'core/easyresto_api.dart';
import 'features/session_screen.dart';
import 'features/resto_style.dart';
import 'features/workspace_screen.dart';

void main() {
  runApp(EasyRestoApp(api: HttpEasyRestoApi(apiOrigin())));
}

class EasyRestoApp extends StatefulWidget {
  const EasyRestoApp({required this.api, super.key});
  final EasyRestoApi api;

  @override
  State<EasyRestoApp> createState() => _EasyRestoAppState();
}

class _EasyRestoAppState extends State<EasyRestoApp> {
  Account? _account;
  bool _busy = false;
  String? _error;

  Future<void> _authenticate(Future<Account> Function() request) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = await request();
      if (mounted) setState(() => _account = account);
    } on ApiError catch (error) {
      if (mounted)
        setState(() {
          if (error.code == 'unauthenticated' ||
              error.code == 'temporary_password_expired')
            _account = null;
          _error = error.message;
        });
    } catch (_) {
      if (mounted)
        setState(() => _error = const ApiError('service_unavailable').message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _expire() {
    setState(() {
      _account = null;
      _error = 'Votre session a expiré. Reconnectez-vous.';
    });
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.signOut();
    } on ApiError {
      // The client clears the local session even if the API is offline.
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _account = null;
          _error = null;
        });
    }
  }

  @override
  void dispose() {
    widget.api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'EasyResto',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: restoGreen,
          primary: restoGreen,
          onSurface: restoInk,
        ),
        scaffoldBackgroundColor: const Color(0xffeeeae2),
        cardTheme: CardThemeData(
          color: const Color(0xcfffffff),
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationThemeData(
          filled: true,
          fillColor: const Color(0xccffffff),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xffb8c9bd)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(44, 46)),
        ),
      ),
      home: account == null || account.mustChangePassword
          ? SessionScreen(
              key: ValueKey(account?.mustChangePassword),
              changeRequired: account?.mustChangePassword ?? false,
              busy: _busy,
              error: _error,
              onLogin: (email, password) =>
                  _authenticate(() => widget.api.signIn(email, password)),
              onChange: (password) => _authenticate(
                () => widget.api.changeTemporaryPassword(password),
              ),
              onSignOut: _signOut,
            )
          : WorkspaceScreen(
              api: widget.api,
              account: account,
              onSignOut: _signOut,
              onExpired: _expire,
              signingOut: _busy,
            ),
    );
  }
}
