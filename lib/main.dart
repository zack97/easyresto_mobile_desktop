/// Navigation : Point entree Flutter : initialise l application native.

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

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  State<EasyRestoApp> createState() => _EasyRestoAppState();
}

class _EasyRestoAppState extends State<EasyRestoApp> {
  Account? _account;
  bool _busy = false;
  bool _darkMode = true;
  String _language = 'fr';
  String? _error;

  /// _theme : regroupe le traitement de _theme dans ce flux.
  ThemeData _theme(bool dark) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    return ThemeData(
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: restoTeal,
        brightness: brightness,
        primary: dark ? const Color(0xff8cdbb4) : restoGreen,
        onPrimary: dark ? const Color(0xff12231d) : Colors.white,
        onSurface: dark ? const Color(0xfff2f6f3) : restoInk,
        surface: dark ? const Color(0xff172821) : const Color(0xfff9fbf6),
      ),
      scaffoldBackgroundColor:
          dark ? const Color(0xff10201c) : const Color(0xffeeeae2),
      cardTheme: CardThemeData(
        color: dark ? const Color(0xb51a2a24) : Colors.white,
        elevation: 1,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: dark ? const Color(0x38121d19) : const Color(0xccffffff),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: dark ? const Color(0x558ca99a) : const Color(0xffb8c9bd),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(44, 46)),
      ),
    );
  }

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

  /// _expire : regroupe le traitement de _expire dans ce flux.
  void _expire() {
    setState(() {
      _account = null;
      _error = 'Votre session a expiré. Reconnectez-vous.';
    });
  }

  /// _signOut : regroupe le traitement de _signOut dans ce flux.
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

  /// Libere les ressources et ecouteurs detenus par le composant.
  @override
  void dispose() {
    widget.api.close();
    super.dispose();
  }

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final account = _account;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'EasyRestos',
      theme: _theme(false),
      darkTheme: _theme(true),
      themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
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
              darkMode: _darkMode,
              language: _language,
              onThemeChanged: (value) => setState(() => _darkMode = value),
              onLanguageChanged: (value) => setState(() => _language = value),
            )
          : WorkspaceScreen(
              api: widget.api,
              account: account,
              onSignOut: _signOut,
              onExpired: _expire,
              signingOut: _busy,
              darkMode: _darkMode,
              onThemeChanged: (value) => setState(() => _darkMode = value),
            ),
    );
  }
}
