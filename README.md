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

## Instalacja naszym instalatorem (za darmo, bez komputera)

Działa w darmowej aplikacji **a-Shell** z darmowym Apple ID. Potrzebne: iOS 27 lub nowszy (na iOS 17.4–26 trzeba raz utworzyć na komputerze plik parowania, [jak](https://github.com/barismd/BariStore/blob/main/docs/pairing.md#below-ios-27-a-file-from-a-computer)) i Wi-Fi.

> Nie testowano na iPhonie. Instalator prosi o hasło Apple ID. **Użyj osobnego Apple ID.** Jeśli masz już LiveContainera, najpierw zrób kopię (krok 0 niżej): SpinStore zainstalowany z tym samym Apple ID może go zastąpić. Darmowe konto pozwala na 3 aplikacje naraz.

1. Z App Store zainstaluj [a-Shell mini](https://apps.apple.com/app/id1543537943) i [Clash Mi](https://apps.apple.com/app/id6744321968).
2. W Clash Mi → **Add Profile Link** → wklej, wybierz profil i połącz:
   ```
   https://raw.githubusercontent.com/TheSuper123/SpinStore/claude/compassionate-fermat-s89doy/installer/loopback.yaml
   ```
   (LocalDevVPN, jeśli go masz, też działa.)
3. Włącz **Tryb dewelopera** (Ustawienia → Prywatność i ochrona). Jeśli go nie widać, pojawi się podczas parowania.
4. W a-Shell mini:
   ```sh
   curl -fsSL https://github.com/TheSuper123/SpinStore/releases/latest/download/spinstall.sh | sh
   ```
5. Wpisz `spinstall`. Otworzy się strona po angielsku (nazywa się jeszcze BariStore): przejdź parowanie i logowanie, a potem zainstaluj **SpinStore**.
6. Zaufaj kontu w Ustawienia → Ogólne → VPN i zarządzanie urządzeniem. Otwórz SpinStore i w Ustawieniach zaimportuj certyfikat z SideStore, jeśli nie zrobił tego instalator.

Podpis wygasa po 7 dniach: włącz tunel i przed tym terminem wpisz `spinstall refresh`.

Instalator to [BariStore](https://github.com/barismd/BariStore) (MIT, commit `435d196`) ze zmianami z [patch.py](installer/patch.py): bez samoaktualizacji od autora, bez zdalnej listy serwerów anisette i katalogu modułów, z jednym źródłem aplikacji (SpinStore). Hasło nie jest wysyłane (logowanie SRP); dane identyfikacyjne urządzenia trafiają do publicznych serwerów anisette. Pełnego audytu kodu nie było.

## Instalacja prosto z GitHuba (bez SideStore, bez komputera)

iPhone instaluje z linku tylko aplikacje podpisane certyfikatem, któremu ufa dla Twojego urządzenia. Tu potrzebne jest **płatne konto Apple Developer (99 USD rocznie)**. Z darmowym Apple ID tej drogi nie ma.

> Ta ścieżka nie została sprawdzona z prawdziwym certyfikatem ani na urządzeniu. CI ćwiczy sam skrypt podpisywania bez certyfikatu.
>
> Repozytorium jest publiczne: w wydanym IPA każdy zobaczy **UDID Twojego iPhone'a i nazwę z certyfikatu**.

### Jednorazowe przygotowanie (w Safari na iPhonie)

1. Kup członkostwo na [developer.apple.com](https://developer.apple.com/programs/).
2. Utwórz klucz i żądanie certyfikatu, np. w aplikacji a-Shell z App Store:
   ```sh
   openssl req -new -newkey rsa:2048 -nodes -keyout spin.key -out spin.csr -subj "/CN=SpinStore"
   ```
3. W [Certificates](https://developer.apple.com/account/resources/certificates/list) utwórz **Apple Development** z pliku `spin.csr` i pobierz `.cer`.
4. Zrób z nich `.p12` (podmień nazwę `development.cer`, jeśli jest inna; podaj własne hasło):
   ```sh
   openssl x509 -inform der -in development.cer -out spin.pem
   ```
   ```sh
   openssl pkcs12 -export -legacy -inkey spin.key -in spin.pem -out spin.p12
   ```
   Jeśli `openssl` nie zna opcji `-legacy`, usuń ją.
5. W [Devices](https://developer.apple.com/account/resources/devices/list) dodaj UDID iPhone'a.
6. W [Identifiers](https://developer.apple.com/account/resources/identifiers/list) nic nie dodawaj. W [Profiles](https://developer.apple.com/account/resources/profiles/list) utwórz **iOS App Development**, z App ID **Wildcard (\*)**, swoim certyfikatem i urządzeniem. Jeśli wildcarda nie ma na liście, utwórz go najpierw w Identifiers jako `*`.
7. Zamień pliki na tekst:
   ```sh
   base64 spin.p12 > p12.txt
   ```
   ```sh
   base64 *.mobileprovision > profile.txt
   ```
8. W GitHubie: repozytorium → Settings → Secrets and variables → Actions → dodaj `APPLE_P12_BASE64` (zawartość p12.txt), `APPLE_P12_PASSWORD` i `APPLE_PROFILE_BASE64` (profile.txt).
9. Actions → ostatni przebieg „SpinStore release” → **Re-run all jobs**.

### Instalacja

1. Ustawienia → Prywatność i ochrona → **Tryb dewelopera** → włącz.
2. Wklej w Safari i potwierdź **Zainstaluj**:
   ```
   itms-services://?action=download-manifest&url=https://github.com/TheSuper123/SpinStore/releases/latest/download/manifest.plist
   ```
3. W SpinStore: Ustawienia → **Importuj certyfikat** → wybierz `spin.p12` i wpisz hasło.

Podpis jest ważny, dopóki ważny jest profil (zwykle rok). Potem powtórz kroki 6–9 i zainstaluj ponownie z tego samego linku. Ta wersja nie ma SideStore ani rozszerzenia udostępniania. Dane ze starego LiveContainera przenieś przyciskiem importu (patrz niżej).

## Instalacja bez płatnego konta (wymaga SideStore)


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
