/// Navigation : Couleurs, theme et composants visuels natifs partages.

import 'dart:ui';

import 'package:flutter/material.dart';

const restoGreen = Color(0xff235748);
const restoTeal = Color(0xff079da4);
const restoInk = Color(0xff172226);
const restoBrandBlue = Color(0xff167fea);

bool restoIsDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;
Color restoTextColor(BuildContext context) => restoIsDark(context)
    ? const Color(0xfff2f6f3)
    : const Color(0xff172226);
Color restoMutedColor(BuildContext context) => restoIsDark(context)
    ? const Color(0xffc3d0c9)
    : const Color(0xff65736e);
Color restoPanelColor(BuildContext context) => restoIsDark(context)
    ? const Color(0xb51a2a24)
    : const Color(0xeef9fbf6);
Color restoPanelBorder(BuildContext context) => restoIsDark(context)
    ? const Color(0x558da99a)
    : const Color(0xffd9ded5);
Color restoAccentColor(BuildContext context) => restoIsDark(context)
    ? const Color(0xffa4ddc1)
    : const Color(0xff235748);

class RestoBackdrop extends StatelessWidget {
  const RestoBackdrop({required this.child, super.key});
  final Widget child;

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final dark = restoIsDark(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/espace-restaurant-japonais.webp',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [
                      Color(0xd9102521),
                      Color(0x88182d28),
                      Color(0xc8132723),
                    ]
                  : const [
                      Color(0xcdf3f5ef),
                      Color(0xaaf4f6f1),
                      Color(0xd9eef2e8),
                    ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class RestoLogo extends StatelessWidget {
  const RestoLogo({this.size = 44, super.key});
  final double size;

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .23),
    child: Image.asset(
      'assets/easyresto-logo.png',
      width: size,
      height: size,
      excludeFromSemantics: true,
    ),
  );
}

class RestoBrandText extends StatelessWidget {
  const RestoBrandText({this.style, super.key});
  final TextStyle? style;

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final base = (style ?? Theme.of(context).textTheme.titleMedium ?? const TextStyle())
        .copyWith(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w800,
          fontStyle: FontStyle.italic,
        );
    return Text.rich(TextSpan(
      style: base,
      children: [
        TextSpan(text: 'Easy', style: base.copyWith(color: restoTextColor(context))),
        TextSpan(
          text: 'Restos',
          style: base.copyWith(
            color: restoBrandBlue,
            fontFamily: 'Lobster',
            fontWeight: FontWeight.w400,
            fontStyle: FontStyle.normal,
            fontSize: (base.fontSize ?? 16) * 1.1,
          ),
        ),
      ],
    ));
  }
}

class RestoThemeSelector extends StatelessWidget {
  const RestoThemeSelector({
    required this.darkMode,
    required this.onChanged,
    super.key,
  });

  final bool darkMode;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<bool>(
    tooltip: 'Choisir le thème',
    initialValue: darkMode,
    onSelected: onChanged,
    icon: Icon(darkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined),
    itemBuilder: (context) => [
      const PopupMenuItem(
        value: false,
        child: Row(
          children: [
            Icon(Icons.light_mode_outlined),
            SizedBox(width: 10),
            Text('Thème clair'),
          ],
        ),
      ),
      const PopupMenuItem(
        value: true,
        child: Row(
          children: [
            Icon(Icons.dark_mode_outlined),
            SizedBox(width: 10),
            Text('Thème sombre'),
          ],
        ),
      ),
    ],
  );
}

class RestoGlass extends StatelessWidget {
  const RestoGlass({required this.child, this.dark, super.key});
  final Widget child;
  final bool? dark;

  /// Construit et retourne cette partie de l interface.
  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final isDark = dark ?? base.brightness == Brightness.dark;
    final glassTheme = isDark
        ? base.copyWith(
            brightness: Brightness.dark,
            colorScheme: base.colorScheme.copyWith(
              brightness: Brightness.dark,
              primary: const Color(0xff8cdbb4),
              onPrimary: const Color(0xff12231d),
              onSurface: const Color(0xfff2f6f3),
              surface: const Color(0xff172821),
              surfaceContainer: const Color(0xff20332b),
              surfaceContainerLow: const Color(0xff1b2c25),
              surfaceContainerHigh: const Color(0xff263b32),
              onSurfaceVariant: const Color(0xffc3d0c9),
            ),
            cardTheme: base.cardTheme.copyWith(
              color: const Color(0xb51a2a24),
              elevation: 2,
            ),
            inputDecorationTheme: base.inputDecorationTheme.copyWith(
              filled: true,
              fillColor: const Color(0x38121d19),
              labelStyle: const TextStyle(color: Color(0xffc3d0c9)),
              hintStyle: const TextStyle(color: Color(0xffa8b8af)),
              prefixIconColor: const Color(0xffa8ccb9),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0x558ca99a)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xff8cdbb4), width: 1.5),
              ),
            ),
            textTheme: base.textTheme.apply(
              bodyColor: const Color(0xfff2f6f3),
              displayColor: const Color(0xfff2f6f3),
            ),
          )
        : base;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xb812201c) : const Color(0xedf9fbf6),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? const Color(0x66d6ede0) : const Color(0xbfffffff),
            ),
          ),
          child: Theme(data: glassTheme, child: child),
        ),
      ),
    );
  }
}
