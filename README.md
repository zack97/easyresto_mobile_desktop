# EasyRestos Android et Windows

Cette application Flutter partage l’API Express et les données MySQL d’EasyRestos avec le frontend web.

| Dossier | Contenu |
| --- | --- |
| `lib/core` | Client HTTP, authentification et modèles de l’API |
| `lib/features` | Connexion, changement du mot de passe temporaire et espace de travail |
| `android`, `windows` | Projets natifs Flutter |
| `test` | Tests des rôles, du parcours de connexion et du contrat HTTP |

## Démarrer

Installe Flutter 3.50.1 et le SDK Android pour la cible mobile. Démarre ensuite le [backend](../../backend/README.md). Les adresses de développement par défaut sont `http://127.0.0.1:3001` sur Windows et `http://10.0.2.2:3001` dans l’émulateur Android.

```sh
cd apps/native
flutter pub get
flutter devices
flutter run -d emulator-5554
```

Remplace `emulator-5554` par l’identifiant affiché par `flutter devices`. Sur Windows, avec le SDK Flutter Windows et les outils Visual Studio pour C++, lance `flutter run -d windows` depuis le même dossier. Sur un téléphone physique ou pour un serveur distant, indique une origine HTTPS accessible depuis l’appareil avec `--dart-define=EASYRESTO_API_URL=https://api.example.com`.

```sh
flutter analyze
flutter test
```

Les comptes collaborateurs sont créés depuis le web. Le jeton de session est conservé en mémoire pendant l’utilisation de l’application.
