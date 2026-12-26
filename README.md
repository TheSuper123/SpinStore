# SpinStore

Aplikacje iOS uruchamiane **w środku SpinStore**, bez instalowania każdej osobno. Odświeżanie podpisu odbywa się na samym iPhonie przez wbudowany SideStore i tunel lokalny.

SpinStore to zmodyfikowany [LiveContainer](https://github.com/LiveContainer/LiveContainer) w wariancie z wbudowanym [SideStore](https://github.com/SideStore/SideStore).

**IPA do pobrania:** https://github.com/TheSuper123/SpinStore/releases/latest/download/SpinStore.ipa

> Nie testowano jeszcze na fizycznym urządzeniu. Przed instalacją zrób kopię danych (krok 0).

## Co jest inne niż w LiveContainerze

- Nazwa i ikona SpinStore.
- **Ustawienia → Zarządzanie Danymi → Importuj z LiveContainera.**
- Wbudowany SideStore bierze aktualizacje z wydań tego repozytorium, więc oficjalny LiveContainer nie nadpisze SpinStore przez to źródło.
- Identyfikator aplikacji celowo pozostał `com.kdt.livecontainer`. Dzięki temu SpinStore instaluje się **na** istniejącego LiveContainera i zachowuje dane, a SideInstaller rozpoznaje go i sam przekazuje plik parowania.

## Instalacja

iPhone nie zainstaluje IPA prosto z Safari. Wybierz drogę, która pasuje do Twojej sytuacji. Żadna z dwóch pierwszych nie wymaga komputera, iLoadera ani AltServera.

### 0. Kopia zapasowa (jeśli masz LiveContainera)

1. W LiveContainerze: Ustawienia → Zarządzanie Danymi → **Przenieś Pliki z Dzielonej Grupy aplikacji do Prywatnego Katalogu Dokumentów** (jeśli używasz aplikacji współdzielonych).
2. Zamknij go. W aplikacji **Pliki** → Na moim iPhonie → przytrzymaj folder **LiveContainer** → Kompresuj.

### A. Masz już LiveContainer + SideStore

1. Pobierz `SpinStore.ipa` z linku wyżej (Safari zapisze go w Plikach).
2. Włącz tunel (LocalDevVPN, jeśli go masz, albo Loopback w WireGuard).
3. W wbudowanym SideStore → My Apps → **+** → wybierz `SpinStore.ipa`. Użyj tego samego Apple ID co wcześniej.

SpinStore zastąpi LiveContainera, a dane zostaną na miejscu.

### B. Czysty iPhone z iOS 27 lub nowszym

Korzysta z zewnętrznego, niezależnego narzędzia [SideInstaller](https://github.com/FrizzleM/SideInstaller). Loguje ono Twoje Apple ID na telefonie, więc pobieraj je tylko z tego repozytorium lub sideinstaller.net. Jeśli kroki się różnią, [jego instrukcja](https://github.com/FrizzleM/SideInstaller#how-to-use-it) jest ważniejsza niż ta.

1. Z App Store zainstaluj **a-Shell mini** i **WireGuard**.
2. Pobierz [Loopback.conf](https://sideinstaller.net/loopback) i w WireGuard wybierz **+** → Utwórz z pliku. Włącz tunel.
3. Ustawienia → Prywatność i ochrona → **Tryb dewelopera** → włącz i uruchom ponownie. Jeśli opcji jeszcze nie ma, pojawi się w kroku 4.
4. W a-Shell mini wklej:
   ```sh
   curl -fsSL https://raw.githubusercontent.com/FrizzleM/siboot/main/ashell/install.sh | sh
   ```
   Wybierz SideInstaller → **Install** → **Start pairing**. W Ustawieniach, na dole ekranu Trybu dewelopera, stuknij **Pair with siboot** i wpisz kod. Zaloguj się Apple ID. Potem zaufaj profilowi w Ustawienia → Ogólne → VPN i zarządzanie urządzeniem.
5. Wklej w Safari ten adres i potwierdź instalację w SideInstaller (wymagana wersja 2.7.1 lub nowsza):
   ```
   sideinstaller://install?url=https%3A%2F%2Fgithub.com%2FTheSuper123%2FSpinStore%2Freleases%2Flatest%2Fdownload%2FSpinStore.ipa
   ```

### C. iOS starszy niż 27, bez działającego SideStore

Tu **potrzebny jest jednorazowo komputer**, żeby utworzyć plik parowania. Tego ograniczenia SpinStore nie obejdzie. Zobacz [zgodność SideInstallera](https://github.com/FrizzleM/SideInstaller#compatibility).

## Po instalacji

1. Otwórz SpinStore → wbudowany SideStore → zaloguj się tym samym Apple ID i odśwież (**Refresh**) przy włączonym tunelu.
2. W Ustawieniach SpinStore wybierz **Zaimportuj Certyfikat z SideStore**. Bez tego aplikacje nie uruchomią się w trybie bez JIT.
3. Na karcie aplikacji stuknij **+**, wybierz IPA i uruchom.

Podpis z darmowego Apple ID wygasa po 7 dniach. Odświeżaj przed upływem tego czasu, na Wi-Fi i z włączonym tunelem.

### Tunel: LocalDevVPN lub Loopback

Według dokumentacji SideInstallera LocalDevVPN zniknął z App Store w grudniu 2026. Jeśli masz go zainstalowanego, działa dalej. Jeśli nie, użyj WireGuard z Loopback.conf i włącz w ustawieniach SideStore opcję **EMProxy (WireGuard) Server**.

## Przenoszenie danych

Po instalacji drogą A nic nie trzeba robić. Import przydaje się, gdy przywracasz dane z kopii lub masz drugą, osobną instalację LiveContainera (np. z innego Apple ID):

Ustawienia → Zarządzanie Danymi → **Importuj z LiveContainera** → wskaż folder, który zawiera `Applications` → zamknij i otwórz SpinStore.

Import niczego nie nadpisuje. Zapisane logowania (pęk kluczy) nie są kopiowane.

## Częste problemy

- **Błąd logowania -29004:** Apple odrzuca część nowych tożsamości logowania. Użyj SideInstaller 2.7.1 lub nowszego i spróbuj ponownie.
- **Aplikacja się nie uruchamia:** ponownie zaimportuj certyfikat z SideStore. Nie wszystkie aplikacje działają w kontenerze.
- **Nie łączy się:** sprawdź, czy tunel jest włączony i czy jesteś na Wi-Fi.

## Budowanie

Każdy push uruchamia [workflow](.github/workflows/release.yml), który buduje IPA na macOS i publikuje wydanie. Jeśli GitHub ma wyłączone Actions, włącz je w zakładce **Actions**.

## Pochodzenie i licencja

Kod na licencji [AGPLv3](LICENSE). Bazuje na LiveContainer, commit `8db91242de6e8aba139bbb97dcd897dc7ea6294b` (autorzy: khanhduytran0, hugeBlack i współtwórcy). Zmiany SpinStore pochodzą z grudnia 2026. Wcześniejsza wersja SpinStore oparta na AltStore jest na gałęzi `development/spinstore`.
