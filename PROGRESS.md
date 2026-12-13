# SpinStore 1.0.0 · development/spinstore

Tested oznacza wyłącznie zakres sprawdzony w podanym środowisku. Implemented oznacza obecność kodu bez pełnego testu urządzenia. Experimental wymaga dalszej integracji lub walidacji. Blocked oznacza konkretną zależność zewnętrzną. Not implemented oznacza brak funkcji.

| Funkcja | Status | Dowód lub ograniczenie |
|---|---|---|
| Classic, submoduły, CocoaPods | Tested | 9 rekursywnych wpisów Git, zgodne locki i referencje workspace |
| Nazwa, ikona, wersja, Bundle ID, widżet, grupa | Implemented | Identyfikatory sprawdzone statycznie. Wewnętrzny schemat AltStore |
| iOS, iPadOS, tryby jasny i ciemny | Experimental | UIKit i rodziny 1,2. Brak testu UI |
| Pięć zakładek i dostęp do News | Implemented | News przez Settings → SpinStore |
| PL i EN, pełny rebranding ekranów | Experimental | Nowe ekrany dwujęzyczne, część Classic pozostaje angielska i zawiera oznaczenia upstream |
| Liquid Glass | Not implemented | Natywne kontrolki bez osobnego wdrożenia lub testu efektów |
| Brak opłat za SpinStore, reklam i AppCenter | Implemented | Usunięty SDK, ukryta sekcja Patreon. Zewnętrzne źródła mogą mieć własne ograniczenia |
| SpinRefresh co 5 dni, interwał 1–6, próg i odstępy ponowień | Tested | Swift na Linuksie i macOS, testy granic czasu |
| BGAppRefreshTask, start, powrót, anulowanie, limit czasu | Experimental | Brak testu harmonogramu iOS |
| Refresh, Refresh All, odnowienie siebie i Skróty | Experimental | Classic lub IDevice. Brak testu podpisu i zachowania danych |
| Historia, ostrzeżenia, błędy, szczegóły My Apps | Implemented | Historia automatyczna i ręczna. Kod powiadomień i UI bez testu urządzenia |
| Apple TV, identyfikacja typu, format danych | Tested | Modele, walidacja adresów i OPACK na Linuksie i macOS |
| Weryfikacja poprawnego i błędnego PIN oraz błędnego wyzwania | Tested | Trzy testy XCTest z syntetycznym SRP na Linuksie i macOS |
| Wykrywanie LAN, PIN, wiele urządzeń, usuwanie i Keychain | Experimental | Bez testu na Apple TV |
| Walidacja pliku MuTube | Tested | Linux, syntetyczny Mach-O arm64, błędna platforma i obcięte dane |
| Instalacja podpisanego IPA tvOS | Experimental | Weryfikacja sparowania, prywatny IPv4, IDevice. Bez testu urządzenia |
| Profil tvOS, podpisanie i odnowienie | Experimental | Opcjonalna jawna rejestracja App ID i TV, bez rozszerzeń. Odnowienie przy wykryciu na dowolnej karcie aktywnej aplikacji. Brak testu usług Apple i sprzętu |
| Transport OnDeviceClient i Anisette v3 | Experimental | iOS 17+, import RP, serwer wybrany przez użytkownika. Bez testu logowania, instalacji, odnowienia |
| Parowanie RP iOS w samej aplikacji | Not implemented | Potrzebny plik z zaufanego narzędzia. Classic używa nowszego protokołu AltServer |
| Pierwsza instalacja bez komputera z Safari | Blocked | GitHub nie zapewnia indywidualnego podpisu ani autoryzacji dystrybucji |
| Pierwsza instalacja przez Xcode | Experimental | Instrukcja w docs/INSTALL.md. Potrzebny Mac i właściwe profile |
| Instalacja i odnowienie po Wi-Fi | Experimental | Classic lub transport lokalny z natywnym VPN |
| Zgoda na LTE/5G dla pobierania | Implemented | Sesje URLSession dla IPA, zależności, źródeł i GitHuba |
| Pełna instalacja i odnowienie wyłącznie przez LTE/5G | Not implemented | Brak potwierdzenia trasy tunelu i kontroli wszystkich sesji usług Apple |
| IPA z Plików, adresu HTTPS, własne repozytoria | Implemented | Import Classic i schemat spinstore |
| Zmiana nazwy, Bundle ID i usuwanie wybranych rozszerzeń | Tested | Syntetyczny pakiet, podrzędne ID, manifest i granice katalogu. Bez testu podpisywania |
| Apple Account, App IDs, Anisette, diagnostyka | Implemented | Classic i ekran ustawień, bez użycia prawdziwych kont |
| Certyfikaty | Experimental | Ponowne użycie klucza, tworzenie i stan lokalny. Bez automatycznego unieważniania i pełnego menedżera |
| JIT | Experimental | Mechanizm Classic zależny od systemu i AltServera |
| LiveContainer | Experimental | Eksport P12 z hasłem po uwierzytelnieniu. Bez testu importu, JIT i JIT-less |
| JSON preferencji bez sekretów | Tested | Lista pól i odrzucanie niepoprawnego interwału. Interfejs Plików nieprzetestowany |
| Sprawdzanie aktualizacji GitHub | Implemented | Opcjonalne metadane i tekst zmian |
| Automatyczne pobranie, weryfikacja i aktualizacja samego SpinStore | Not implemented | Weryfikacja pochodzenia IPA w CI i skrypcie zewnętrznym. Brak automatycznej instalacji w aplikacji |
| Keychain, HTTPS, brak telemetrii i automatycznej revokacji | Experimental | Kontrole statyczne, brak pełnego audytu zależności i ruchu |
| CI macOS, jakość, kontrole bezpieczeństwa, testy, artefakty | Implemented | [Kontrole i testy parowania na macOS](https://github.com/TheSuper123/SpinStore/actions/runs/49112242499/job/151074469760) przeszły. Stan kompilacji poniżej |
| Pakowanie i SHA-256 | Tested | Syntetyczny katalog aplikacji, sprawdzenie archiwum i odrzucenie profilu |
| Kompilacja Release na iOS i IPA | Tested | [Artefakt CI c600e65](https://github.com/TheSuper123/SpinStore/actions/runs/49112526909) bez podpisu, bez instalacji na urządzeniu |
| 63 testy AltTests na symulatorze iPhone | Tested | [Wynik xcresult 147557b](https://github.com/TheSuper123/SpinStore/actions/runs/49113036010/job/151076965906) potwierdził 63 zaliczone, 0 błędów, 0 pominiętych. Usunięto błędną kontrolę formatu logu z CI |
| README, instalacja, licencje, zgłaszanie błędów | Implemented | Dokumenty i szablon GitHub |
| Stabilne wydanie | Not implemented | Brak publikacji. [Artefakt testowy 147557b](https://github.com/TheSuper123/SpinStore/actions/runs/49113036010/artifacts/16675773279) wymaga podpisania |

## Faza 3

| Obszar | Status | Zakres |
|---|---|---|
| SpinRefresh | Experimental | Odczyt Misagent po odnowieniu, diagnostyka dat i ponowienia przy odzyskaniu sieci |
| Walidacja plików RP | Implemented | Kontrola klucza publicznego Ed25519 przy imporcie |
| Wydanie beta | Experimental | Wymaga przejścia kontroli, symulatora, kompilacji, weryfikacji pochodzenia i zgodności SHA z gałęzią |
| Próby na sprzęcie | Not implemented | Scenariusze w HARDWARE-TESTS.md. Brak wyników sprzętowych |

## Faza 4 · beta.2

| Funkcja | Status | Dowód i ograniczenie |
|---|---|---|
| SpinTunnel Native | Experimental | Target NEPacketTunnelProvider i zarządzanie sesją. Brak testu podpisanego urządzenia |
| Filtrowanie pakietów, czas życia | Tested | Syntetyczne pakiety i granice czasowe w Swift. Bez testu systemowego VPN |
| SpinRefresh przez SpinTunnel | Experimental | Używa lokalnego klienta po przygotowaniu profili. Brak testu LTE/5G i samoodnowienia |
| SpinInstall Web | Blocked | Brak autoryzacji Apple i podpisanej dystrybucji internetowej |
| GitHub Pages | Blocked | Pliki web i workflow gotowe. Tworzenie witryny zwróciło 403, wymagana aktywacja przez administratora |
| Rozpoznawanie urządzenia | Tested | Testy Node dla iPhone, iPad i Mac. Brak potwierdzenia kwalifikacji Apple |
| Aktualizacje | Experimental | Porównanie wersji beta, powiadomienia i SHA-256 w aplikacji. Atestacja w CI i skrypcie, bez automatycznej instalacji |
