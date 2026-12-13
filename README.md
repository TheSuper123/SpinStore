# SpinStore

**Install once. Stay signed.**
Free. Open source. Powered by AltStore.

SpinStore 1.0.0 jest rozwijanym forkiem [AltStore Classic](https://github.com/altstoreio/AltStore/tree/5a0f2de). Kod na gałęzi `development/spinstore` jest przeznaczony do testowania na iPhonie i iPadzie. Nie ma jeszcze zweryfikowanego wydania ani podpisanego IPA.

## Co można sprawdzić

- W My Apps wybierz plik IPA, zmień nazwę lub identyfikator i zaznacz rozszerzenia do zachowania. Zmiana identyfikatora może odciąć dostęp do danych poprzedniej instalacji.
- Dodaj własne źródło HTTPS w Sources. Link `spinstore://install?url=https%3A%2F%2Fexample.org%2Fapp.ipa` ilustruje format importu. Używaj zaufanego adresu IPA.
- W Settings → SpinStore ustaw interwał SpinRefresh od 1 do 6 dni, sprawdź historię lub włącz pobieranie przez sieć komórkową. Domyślnie po 5 dniach lub dobę przed wygaśnięciem aplikacja próbuje odnowić aktywne podpisy, w tym własny. iOS decyduje o czasie wykonania. Domyślnie wymagany jest AltServer. [Tryb eksperymentalny iOS 17+](docs/INSTALL.md#tryb-lokalny-ios-17) używa pliku RP, wbudowanego SpinTunnel i Anisette v3. W razie opóźnień otwórz aplikację i użyj Refresh All.
- Devices zawiera eksperymentalne parowanie Apple TV przez sieć lokalną. Po sparowaniu można wybrać IPA już podpisane dla tego TV. Instalacja wymaga testów sprzętowych. Dostępna jest opcjonalna rejestracja TV i App ID przy podpisywaniu.

## Beta 2

[SpinTunnel Native](docs/SPINTUNNEL.md) wymaga prawidłowych profili dla aplikacji i rozszerzenia. [SpinInstall Web i macierz zgodności](docs/DISTRIBUTION.md) opisują blokady instalacji z Safari. [Źródła witryny](web/) działają bez formularza logowania.

## Beta i weryfikacja

Przed instalacją wykonaj [procedurę testową](HARDWARE-TESTS.md). W katalogu pięciu plików wydania uruchom skrypt [verify-beta.sh](Scripts/verify-beta.sh) z osobnego zaufanego klonu i podaj pełny SHA sprawdzonego commita. Skrypt wymaga aktualnego GitHub CLI. Atestacja potwierdza pochodzenie artefaktu. Instalacja nadal wymaga podpisania przez Apple.

## Budowanie

Wymagany jest Mac z Xcode 16 lub nowszym, SDK iOS oraz Git. W istniejącym klonie przejdź do katalogu repozytorium i wykonaj poniższe polecenia.

```sh
git switch development/spinstore
git submodule update --init --recursive
cmp Podfile.lock Pods/Manifest.lock
open AltStore.xcworkspace
```

Wybierz schemat **AltStore**. Wewnętrzne nazwy modułów, schematu i storyboardów zachowano dla zgodności z kodem Classic. Nazwa na ekranie to SpinStore. Projekt zawiera zależności CocoaPods, a Swift Package Manager pobierze przypięte pakiety. Nie aktualizuj ich przy pierwszym uruchomieniu.

[Instrukcja instalacji](docs/INSTALL.md) · [Stan funkcji](PROGRESS.md) · [Architektura i ograniczenia](docs/ARCHITECTURE.md) · [Zgłoś błąd](https://github.com/TheSuper123/SpinStore/issues/new/choose)

## Testy

`Scripts/check.sh` uruchamia testy Swift i sprawdza składnię, strukturę projektu i wybrane reguły bezpieczeństwa. Na Linuksie z Swift 6.1.2 można dodatkowo uruchomić `SPIN_BUILD_ROOT="$HOME/.cache/spin-pairing" Scripts/test-pairing-linux.sh` z zapisywalnym katalogiem roboczym. Na macOS wykonaj `swift test --package-path Packages/TVPairCore` i Product → Test w Xcode. Workflow [SpinStore](.github/workflows/spinstore.yml) buduje niezależny artefakt deweloperski i nie publikuje wydań.

## Licencja

Obowiązuje [GNU AGPLv3](LICENSE). Oryginalny AltStore stworzył Riley Testut wraz ze współtwórcami. Zachowano [informacje autorów Classic](docs/ALTSTORE-ORIGINAL.md), nagłówki źródłowe i licencje komponentów. Zmiany SpinStore z grudnia 2026 obejmują identyfikację, harmonogram, import IPA, bezpieczeństwo i parowanie. Kod TVPairCore pochodzi z [SideStore-tvOS](https://github.com/hubzzzgr/SideStore-tvOS/tree/5ee5fb3e36b36c239557a8d5906c298688dc34ca/Packages/TVPairCore) na licencji [MIT](Packages/TVPairCore/LICENSE). Klient urządzenia i Anisette v3 pochodzą z [Classic](https://github.com/altstoreio/AltStore/tree/96adc5d). [IDevice](https://github.com/altstoreio/idevice/tree/ad4a0ea) jest na licencji [MIT](Packages/IDevice/LICENSE.txt). Zobacz [informacje o zależnościach](AltStore/Spin/SpinNotices.txt). Przy dystrybucji dołącz odpowiednie licencje i zapewnij dostęp do odpowiadającego kodu źródłowego oraz instrukcji budowania.
