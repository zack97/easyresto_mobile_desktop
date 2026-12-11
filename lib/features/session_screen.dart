/// Navigation : Connexion native et choix de langue ou de theme.

import 'package:flutter/material.dart';

import 'resto_style.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({
    required this.changeRequired,
    required this.busy,
    required this.error,
    required this.onLogin,
    required this.onChange,
    required this.onSignOut,
    required this.darkMode,
    required this.language,
    required this.onThemeChanged,
    required this.onLanguageChanged,
    super.key,
  });

  final bool changeRequired;
  final bool busy;
  final String? error;
  final Future<void> Function(String email, String password) onLogin;
  final Future<void> Function(String password) onChange;
  final Future<void> Function() onSignOut;
  final bool darkMode;
  final String language;
  final ValueChanged<bool> onThemeChanged;
  final ValueChanged<String> onLanguageChanged;

  /// createState : traite l action utilisateur ou metier et coordonne les changements associes.
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late bool _formVisible = widget.changeRequired;
  bool _showPassword = false;
  bool _showConfirmation = false;

  bool get _english => widget.language == 'en';
  /// _text : regroupe le traitement de _text dans ce flux.
  String _text(String french, String english) => _english ? english : french;

  /// _submit : regroupe le traitement de _submit dans ce flux.
  Future<void> _submit() async {
    if (widget.busy || !_form.currentState!.validate()) return;
    if (widget.changeRequired) {
      await widget.onChange(_password.text);
    } else {
      await widget.onLogin(_email.text, _password.text);
    }
  }

  /// _selectMenu : regroupe le traitement de _selectMenu dans ce flux.
  void _selectMenu(String value) {
    switch (value) {
      case 'fr':
      case 'en':
        widget.onLanguageChanged(value);
      case 'dark':
        widget.onThemeChanged(true);
      case 'light':
        widget.onThemeChanged(false);
    }
  }

  /// Libere les ressources et ecouteurs detenus par le composant.
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = restoTextColor(context);
    final mutedColor = restoMutedColor(context);
    final change = widget.changeRequired;
    final content = AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: !_formVisible && !change
          ? Column(
              key: const ValueKey('login-intro'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _text('Votre espace de gestion', 'Your restaurant workspace'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _text(
                    'La salle, les commandes et la cuisine réunies au même endroit.',
                    'Your dining room, orders, and kitchen in one place.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedColor, height: 1.45),
                ),
                const SizedBox(height: 28),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _formVisible = true),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                  label: Text(_text('Se connecter', 'Sign in')),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor: restoTextColor(context),
                    side: BorderSide(
                      color: restoPanelBorder(context),
                      width: 1.2,
                    ),
                    minimumSize: const Size.fromHeight(54),
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ],
            )
          : Form(
              key: _form,
              child: Column(
                key: const ValueKey('login-form'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (change) ...[
                    Text(
                      _text('Sécurisez votre compte', 'Secure your account'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    change
                        ? _text(
                            'Remplacez le mot de passe temporaire reçu par e-mail pour continuer.',
                            'Replace the temporary password from your email to continue.',
                          )
                        : _text(
                            'Connectez-vous pour retrouver votre équipe et votre service.',
                            'Sign in to pick up where your team left off.',
                          ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: mutedColor, height: 1.45),
                  ),
                  const SizedBox(height: 28),
                  if (!change) ...[
                    TextFormField(
                      controller: _email,
                      enabled: !widget.busy,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      decoration: InputDecoration(
                        labelText: _text('Adresse e-mail', 'Email address'),
                        prefixIcon: const Icon(Icons.mail_outline),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 18,
                        ),
                      ),
                      validator: (value) => (value ?? '').trim().contains('@')
                          ? null
                          : _text(
                              'Saisissez une adresse e-mail.',
                              'Enter an email address.',
                            ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextFormField(
                    controller: _password,
                    enabled: !widget.busy,
                    obscureText: !_showPassword,
                    textInputAction: change
                        ? TextInputAction.next
                        : TextInputAction.done,
                    autofillHints: [
                      change
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    decoration: InputDecoration(
                      labelText: change
                          ? _text('Nouveau mot de passe', 'New password')
                          : _text('Mot de passe', 'Password'),
                      prefixIcon: const Icon(Icons.lock_outline),
                      contentPadding: const EdgeInsets.symmetric(vertical: 18),
                      suffixIcon: IconButton(
                        tooltip: _showPassword
                            ? _text('Masquer le mot de passe', 'Hide password')
                            : _text(
                                'Afficher le mot de passe',
                                'Show password',
                              ),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                    validator: (value) => (value?.length ?? 0) >= 8
                        ? null
                        : _text(
                            'Saisissez au moins huit caractères.',
                            'Enter at least eight characters.',
                          ),
                    onFieldSubmitted: (_) {
                      if (!change) _submit();
                    },
                  ),
                  if (change) ...[
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _confirmation,
                      enabled: !widget.busy,
                      obscureText: !_showConfirmation,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: _text(
                          'Confirmer le mot de passe',
                          'Confirm password',
                        ),
                        prefixIcon: const Icon(Icons.verified_user_outlined),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 18,
                        ),
                        suffixIcon: IconButton(
                          tooltip: _showConfirmation
                              ? _text(
                                  'Masquer le mot de passe',
                                  'Hide password',
                                )
                              : _text(
                                  'Afficher le mot de passe',
                                  'Show password',
                                ),
                          onPressed: () => setState(
                            () => _showConfirmation = !_showConfirmation,
                          ),
                          icon: Icon(
                            _showConfirmation
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value == _password.text
                          ? null
                          : _text(
                              'Les mots de passe doivent être identiques.',
                              'Passwords must match.',
                            ),
                      onFieldSubmitted: (_) => _submit(),
                    ),
                  ],
                  if (widget.error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: theme.colorScheme.onErrorContainer,
                            size: 19,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              widget.error!,
                              style: TextStyle(
                                color: theme.colorScheme.onErrorContainer,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: widget.busy ? null : _submit,
                      child: widget.busy
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: theme.colorScheme.onPrimary,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Text(
                                  _text('Connexion en cours…', 'Signing in…'),
                                ),
                              ],
                            )
                          : Text(
                              change
                                  ? _text(
                                      'Enregistrer et continuer',
                                      'Save and continue',
                                    )
                                  : _text('Se connecter', 'Sign in'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                  if (change)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton(
                        onPressed: widget.busy ? null : widget.onSignOut,
                        child: Text(_text('Se déconnecter', 'Sign out')),
                      ),
                    ),
                ],
              ),
            ),
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RestoBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: SizedBox(
                  height: 68,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const RestoLogo(size: 42),
                          const SizedBox(width: 11),
                          RestoBrandText(
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: textColor,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: PopupMenuButton<String>(
                          tooltip: _text('Opções', 'Options'),
                          icon: const Icon(Icons.menu_rounded, size: 25),
                          onSelected: _selectMenu,
                          itemBuilder: (context) => [
                            PopupMenuItem<String>(
                              enabled: false,
                              child: Text(_text('Langue', 'Language')),
                            ),
                            PopupMenuItem(
                              value: 'fr',
                              child: _menuChoice(
                                _text('Français', 'French'),
                                widget.language == 'fr',
                              ),
                            ),
                            PopupMenuItem(
                              value: 'en',
                              child: _menuChoice(
                                'English',
                                widget.language == 'en',
                              ),
                            ),
                            const PopupMenuDivider(),
                            PopupMenuItem<String>(
                              enabled: false,
                              child: Text(_text('Thème', 'Theme')),
                            ),
                            PopupMenuItem(
                              value: 'dark',
                              child: _menuChoice(
                                _text('Sombre', 'Dark'),
                                widget.darkMode,
                              ),
                            ),
                            PopupMenuItem(
                              value: 'light',
                              child: _menuChoice(
                                _text('Clair', 'Light'),
                                !widget.darkMode,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth >= 700 ? 440 : 400,
                        ),
                        child: content,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// _menuChoice : regroupe le traitement de _menuChoice dans ce flux.
  Widget _menuChoice(String label, bool selected) => Row(
    children: [
      Icon(selected ? Icons.check_rounded : Icons.circle_outlined, size: 18),
      const SizedBox(width: 10),
      Text(label),
    ],
  );
}
