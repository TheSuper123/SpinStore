# SpinStore 1.0.0 beta 1 — testy urządzeń

Status wszystkich prób sprzętowych pozostaje **niewykonany**. Użyj własnych urządzeń testowych, konta testowego i niepoufnych aplikacji. Zapisuj SHA, model, wersję systemu, godzinę, sieć, oczekiwany i rzeczywisty wynik. Nigdy nie załączaj plików RP, P12, profili, PIN, UDID, haseł ani danych ADI do raportu.

## iPhone i iPad

Powtórz osobno na obu urządzeniach z iOS lub iPadOS 17+.

1. Pobierz pięć plików wydania. W katalogu plików uruchom skrypt Scripts/verify-beta.sh z zaufanego klonu, podając pełny SHA sprawdzonej wersji jako argument. Wymaga aktualnego GitHub CLI z attestation verify. Przerwij, jeśli pochodzenie lub sumy się nie zgadzają. IPA wymaga podpisania. Wariant budowania i pierwszej instalacji z Xcode opisuje [INSTALL](docs/INSTALL.md).
2. Włącz tryb deweloperski, uruchom SpinStore i nadaj uprawnienia LAN i powiadomień. Zapisz datę ważności profilu w Diagnostics. Upewnij się, że działają dotychczasowe aplikacje na tym samym koncie.
3. Sprawdź logowanie Apple ID z własnym AltServerem i obsługę 2FA. Przerwij przy komunikacie o limicie certyfikatów. Nie unieważniaj innych certyfikatów.
4. W Settings → SpinStore zaimportuj własny plik Remote Pairing. Sprawdź odmowę dla uszkodzonej kopii. Włącz tryb lokalny i wskaż zaufany serwer Anisette v3 przez HTTPS. Operator otrzymuje dane aktywacji. Wyłącz AltServer i odłącz komputer.
5. Uruchom LocalDevVPN. Stuknij Diagnostics i porównaj listę dat z profilem osadzonym w aplikacji. Importuj testowe IPA z Plików. Zapisz dane testowe. Użyj Refresh i Refresh All. Po restarcie sprawdź zachowanie danych, identyfikatora oraz faktyczną datę profilu z urządzenia. Sprawdź odnowienie SpinStore. Porównaj z historią.
6. Powtórz bez Wi-Fi na LTE i 5G z włączonym pobieraniem komórkowym. Sprawdź osobno logowanie, serwer v3, pobranie IPA, podpis, instalację i odnowienie. Wyłącz zgodę i potwierdź blokadę pobrań. Zgoda aplikacji nie obejmuje wszystkich połączeń AltSign.
7. Pozostaw interwał pięciu dni. Sprawdź ostrzeżenia, wykonanie w tle i po powrocie. Po błędzie sprawdź termin ponowienia. iOS nie gwarantuje uruchomienia zadania. Nie czekaj na utratę podpisu, jeśli test nie powiedzie się.

## Skrót SpinTunnel

Wymaga wersji LocalDevVPN udostępniającej Start i Stop. Używaj wyłącznie własnego skrótu i nie uruchamiaj go w trakcie używania innego VPN. Akcja kontrolna sprawdza adres interfejsu i nie identyfikuje właściciela.

1. W Skrótach utwórz skrót o dokładnej nazwie SpinTunnel. Wywołaj Check SpinTunnel interface. Dla aktywnego interfejsu uruchom tylko Wait for LocalDevVPN and refresh with SpinStore i zakończ bez Stop.
2. Przy braku interfejsu i po upewnieniu się, że nie ma innego VPN, uruchom Start LocalDevVPN. Wywołaj Wait for LocalDevVPN and refresh with SpinStore i zapisz wynik logiczny. Wywołaj Stop LocalDevVPN dla rozpoczętej przez siebie sesji również dla wyniku fałszywego. Dopiero potem pokaż wynik. Nie używaj akcji odłączającej dowolny VPN.
3. W SpinStore włącz Refresh All → SpinTunnel. Naciśnij Refresh All. Zmierz stan VPN przed i po sukcesie oraz po błędzie serwera. Powtórz przy błędnym RP, utracie sieci, przekroczeniu czasu i anulowaniu. Przy przerwaniu całego skrótu lub zakończeniu procesu przez iOS Stop może się nie wykonać. Sprawdź ręcznie. Zadania w tle nie otwierają Skrótów.

## Apple TV i MuTube

1. Użyj tej samej sieci LAN z prywatnym IPv4 i wyłącz VPN. Na TV otwórz Remote App and Devices, w Devices wybierz parowanie i wprowadź PIN z ekranu. Sprawdź odmowę dla błędnego PIN, zapis prawidłowej pary i rozróżnienie drugiego TV.
2. Wybierz TV i własny pakiet tvOS arm64 bez rozszerzeń o ID com.marcel.mutube. Sprawdź odrzucenie wersji symulatora. Dla podpisanego IPA wybierz instalację z obecnym podpisem. Dla zarządzanej instalacji użyj podpisania i odnawiania. Jeśli App ID lub TV nie istnieje w zespole, osobna opcja rejestracji zużywa limity Apple. Sprawdź konto i urządzenie przed zatwierdzeniem.
3. Uruchom MuTube na TV. Zapisz dane, wgraj nowszą wersję z tym samym ID i zespołem, sprawdź zachowanie danych. Odłącz TV przed terminem odnowienia. Włącz ponownie przy otwartej karcie Browse. Sprawdź zmianę daty w Devices i działanie aplikacji. Po błędzie odczekaj co najmniej godzinę i ponów wykrycie. Sprawdź, że drugi TV pozostał bez zmian. Brak gwarancji odnowienia po uśpieniu telefonu.

## LiveContainer

Przetestuj odmowę autoryzacji eksportu i błędne powtórzenie hasła. Potem na własnym urządzeniu zatwierdź eksport P12 z unikalnym silnym hasłem. Zachowaj plik lokalnie, sprawdź import w zaufanej wersji LiveContainer i usuń kopię również z ostatnio usuniętych. Sprawdź osobno start testowego IPA z JIT i JIT-less, jeśli obsługuje je Twoja konfiguracja.
