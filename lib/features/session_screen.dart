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
    this.darkMode = true,
    this.onThemeChanged,
    super.key,
  });

  final bool changeRequired;
  final bool busy;
  final String? error;
  final Future<void> Function(String email, String password) onLogin;
  final Future<void> Function(String password) onChange;
  final Future<void> Function() onSignOut;
  final bool darkMode;
  final ValueChanged<bool>? onThemeChanged;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  late bool _showLogin = true;
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  Future<void> _submit() async {
    if (widget.busy || !_form.currentState!.validate()) return;
    if (widget.changeRequired) {
      await widget.onChange(_password.text);
    } else {
      await widget.onLogin(_email.text, _password.text);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = restoTextColor(context);
    final mutedColor = restoMutedColor(context);
    final change = widget.changeRequired;
    final showForm = change || _showLogin;
    final login = RestoGlass(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const RestoLogo(size: 42),
                const SizedBox(width: 12),
                Text('EasyRestos', style: theme.textTheme.titleLarge?.copyWith(
                  color: textColor, fontWeight: FontWeight.w900,
                )),
                const Spacer(),
                RestoThemeSelector(
                  darkMode: widget.darkMode,
                  onChanged: widget.onThemeChanged,
                ),
              ]),              const SizedBox(height: 24),
              Text(
                change ? 'Choisissez votre mot de passe' : 'Connexion',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (!change)
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Connectez-vous pour acceder a votre espace EasyRestos.',
                    style: TextStyle(color: mutedColor),
                  ),
                ),
              if (change)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Remplacez le mot de passe reçu par e-mail pour accéder à votre espace.',
                  ),
                ),
              const SizedBox(height: 20),
              if (!change) ...[
                TextFormField(
                  controller: _email,
                  enabled: !widget.busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Adresse e-mail',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: (value) => (value ?? '').trim().contains('@')
                      ? null
                      : 'Saisissez une adresse e-mail.',
                ),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _password,
                enabled: !widget.busy,
                obscureText: true,
                autofillHints: [
                  change ? AutofillHints.newPassword : AutofillHints.password,
                ],
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.lock_outline),
                  labelText: change ? 'Nouveau mot de passe' : 'Mot de passe',
                ),
                validator: (value) => (value?.length ?? 0) >= 8
                    ? null
                    : 'Saisissez au moins huit caractères.',
                onFieldSubmitted: (_) {
                  if (!change) _submit();
                },
              ),
              if (change) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _confirmation,
                  enabled: !widget.busy,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirmer le mot de passe',
                  ),
                  validator: (value) => value == _password.text
                      ? null
                      : 'Les mots de passe doivent être identiques.',
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
              if (widget.error != null) ...[
                const SizedBox(height: 14),
                Text(
                  widget.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: widget.busy ? null : _submit,
                child: Text(
                  widget.busy
                      ? 'Veuillez patienter…'
                      : change
                      ? 'Enregistrer'
                      : 'Se connecter',
                ),
              ),
              if (change)
                TextButton(
                  onPressed: widget.busy ? null : widget.onSignOut,
                  child: const Text('Se déconnecter'),
                ),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RestoBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 850;
              final welcome = _WelcomePanel(
                onLogin: showForm
                    ? null
                    : () => setState(() => _showLogin = true),
              );
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1080 : 460),
                    child: wide && showForm
                        ? Row(
                            // The row sits inside a vertical scroll view, which
                            // gives it unbounded height. Stretching children on
                            // that axis leaves their render boxes without size.
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: welcome),
                              const SizedBox(width: 20),
                              Expanded(child: login),
                            ],
                          )
                        : showForm
                        ? login
                        : welcome,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );  }
}

class _WelcomePanel extends StatelessWidget {
  const _WelcomePanel({this.onLogin});
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff079da4), Color(0xff087985), Color(0xff075c70)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(color: Color(0x220c5960), blurRadius: 28, offset: Offset(0, 14)),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -54,
            top: -62,
            child: Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .08),
              ),
            ),
          ),
          Positioned(
            right: 82,
            bottom: -112,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: .12), width: 28),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(34),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const RestoLogo(size: 64),
                const SizedBox(height: 28),
                const Text(
                  'VOTRE RESTAURANT,\nBIEN ORGANISE.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'EasyRestos',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.6,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'La salle, les commandes et la cuisine reunies dans un seul espace.',
                  style: TextStyle(color: Color(0xffe2f7f5), fontSize: 17, height: 1.45),
                ),
                const SizedBox(height: 28),
                const Wrap(
                  spacing: 18,
                  runSpacing: 14,
                  children: [
                    _WelcomeFeature(icon: Icons.table_restaurant_outlined, text: 'Salle'),
                    _WelcomeFeature(icon: Icons.receipt_long_outlined, text: 'Commandes'),
                    _WelcomeFeature(icon: Icons.soup_kitchen_outlined, text: 'Cuisine'),
                  ],
                ),
                if (onLogin != null) ...[
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onLogin,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xff087f88),
                      ),
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('Acceder a mon espace'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
class _WelcomeFeature extends StatelessWidget {
  const _WelcomeFeature({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 19, color: Colors.white),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(color: Colors.white)),
    ],
  );
}
