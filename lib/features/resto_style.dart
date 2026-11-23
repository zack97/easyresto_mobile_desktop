import 'dart:ui';

import 'package:flutter/material.dart';

const restoGreen = Color(0xff235748);
const restoInk = Color(0xff172226);

class RestoBackdrop extends StatelessWidget {
  const RestoBackdrop({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Image.asset(
        'assets/espace-restaurant-japonais.webp',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xcc102521), Color(0x55182d28), Color(0x99132723)],
          ),
        ),
      ),
      child,
    ],
  );
}

class RestoLogo extends StatelessWidget {
  const RestoLogo({this.size = 44, super.key});
  final double size;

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

class RestoGlass extends StatelessWidget {
  const RestoGlass({required this.child, this.dark = false, super.key});
  final Widget child;
  final bool dark;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0x99122924) : const Color(0xedf9fbf6),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: dark ? const Color(0x66d6ede0) : const Color(0xbfffffff),
          ),
        ),
        child: child,
      ),
    ),
  );
}
