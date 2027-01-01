# maia_flutter_client

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Run release version on android
w prawym dolnym rogu VSC wybrac platforme docelowa a nastepnie:
flutter run --release

## Run relase version on windows
flutter run -d windows --release

## Build web version

Zalecane (WebAssembly z automatycznym zapasowym JavaScriptem dla starszych przeglądarek):

flutter build web --wasm --base-href "/english_learner/flutter/"

Wersja tylko JavaScript (gdyby z Wasm był problem):

flutter build web --base-href "/english_learner/flutter/"



Uwagi:
- Optymalizacja jest domyślnie maksymalna (`--release`, `-O4`) - nie trzeba dodawać flag.
- Hosting: GitHub Pages (https://rafal-tarnow.github.io/english_learner/flutter/) sam kompresuje pliki (gzip).
  Wasm działa tam w trybie jednowątkowym (GitHub Pages nie pozwala ustawić nagłówków COOP/COEP) - to OK.
- Ekran ładowania (logo + kółko) jest w `web/index.html` i znika przy pierwszej klatce aplikacji
  (zdarzenie `flutter-first-frame`).


## Komendy ktore trzeba wywolac po swiezym pobranu repozytorium (windows)
1. flutter clean
2. flutter pub get
3. flutter doctor
4. flutter run -d windows

Wersja na Windows wymaga `nuget.exe` w PATH (używa go pakiet `flutter_tts`):
`winget install Microsoft.NuGet`, a potem nowe okno terminala / VS Code.

## Wymowa (text-to-speech)

Przycisk z głośnikiem czyta tłumaczenie głosem wbudowanym w urządzenie albo przeglądarkę (`lib/core/speech/`).
Gdy brakuje głosu dla języka, aplikacja pokazuje komunikat. Doinstalowanie na Windows:
Ustawienia -> Czas i język -> Mowa -> Dodaj głosy.
Akcent (amerykański / brytyjski) wybiera się w Settings; jest zapisany w profilu na serwerze (`english_accent`).

## Player

Zdania dodane z menu "⋮" (My Sentences, tryb nauki) czytane po kolei: `lib/features/player/`.
Lista i ustawienia (tempo, przerwa, powtarzanie) są w serwisie sentences (`/api/sentences/player`),
wspólne dla wszystkich urządzeń użytkownika.

Przerwa "Auto" = zmierzony czas czytania zdania × 1.2 + 1 s (stałe w `player_settings.dart`).

- Android: gra przy zgaszonym ekranie, z przyciskami w powiadomieniu (`audio_service`, usługa i uprawnienia
  w `AndroidManifest.xml`, `MainActivity` dziedziczy po `AudioServiceActivity`).
- Windows: gra też po zminimalizowaniu okna.
- Przeglądarka: gra w innej karcie, ale przy zgaszonym ekranie telefonu system może ją uciszyć.

## Nawigacja (go_router)

Każda strona ma adres URL (w wersji web: `.../flutter/#/projects/5`), historię i działający przycisk "wstecz".

- `lib/core/routing/app_router.dart` - składa trasy wszystkich modułów + strażnik (redirect):
  gość na stronie wymagającej logowania -> `/login?from=...`, nowy użytkownik -> `/onboarding`.
- `lib/core/routing/route_access.dart` - reguły strażnika (czysta funkcja, testy w `test/core/routing/`).
- `lib/features/<moduł>/<moduł>_routes.dart` - trasy danego modułu (ścieżki, nazwy, strony).
- `lib/core/widgets/app_scaffold.dart` - wspólny szkielet strony (AppBar + Drawer + przycisk konta);
  każda strona sama podaje tytuł i swoje przyciski w AppBarze.
- Sekcje z Drawera to gałęzie `StatefulShellRoute`: pamiętają swój stan i budują się przy pierwszym wejściu.

Nawigacja w kodzie: `context.goNamed(ProjectsRoutes.list)`, `ProjectsRoutes.openDetails(context, id)`, `context.pop()`.

### Jak dodać nową stronę
1. Strona zwraca `AppScaffold(title: ..., actions: [...], body: ...)`.
2. W module dodaj `<moduł>_routes.dart` z nazwą, ścieżką i `StatefulShellBranch` (sekcja Drawera)
   albo zwykłym `GoRoute` (strona poza Drawerem, jak logowanie).
3. Dopisz gałąź w `app_router.dart` (i ewentualnie pozycję w `core/widgets/main_drawer.dart`).
4. Jeśli strona wymaga logowania - dopisz jej ścieżkę do `routeAccessRules.loginRequiredPaths`.
