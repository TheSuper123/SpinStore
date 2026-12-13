# Pierwsza instalacja SpinStore

## Własny build w Xcode

1. Przygotuj repozytorium według README. W Xcode otwórz workspace i wybierz schemat AltStore. Najpierw wykonaj Product → Test na symulatorze iPhone’a. Symulator nie sprawdza podpisywania na urządzeniu.
2. Podłącz własny iPhone lub iPad do Maca, zatwierdź relację zaufania i włącz tryb deweloperski, jeśli iOS tego wymaga. W Xcode → Settings → Accounts dodaj własne konto Apple.
3. Dla AltStore i AltWidgetExtension wybierz własny Team i automatyczne podpisywanie. Podstawowe identyfikatory to `com.marcel.spinstore` i `com.marcel.spinstore.widget`. Jeżeli zespół nie może ich zarejestrować, potrzebna jest spójna lokalna zmiana identyfikatorów, App Groups i stałych odpowiedzialnych za odnowienie. Sama zmiana pojedynczego pola w Xcode może uniemożliwić odnowienie własnej aplikacji.
4. W Window → Devices and Simulators skopiuj identyfikator własnego urządzenia. Dodaj lokalne ustawienie kompilacji `SPIN_ALTDEVICEID` dla targetu AltStore. Opcjonalne `SPIN_ALTSERVERID` wskazuje preferowany AltServer. Nie zatwierdzaj tych danych w Git. Do kompilacji z terminala możesz przekazać je jako ustawienia xcodebuild bez edycji projektu.
5. Użyj Product → Run na urządzeniu. Sprawdź zgodność profilu z App Groups i Siri. Personal Team może nie obsługiwać wymaganych możliwości. Jeżeli Xcode odrzuca podpis, potrzebny jest zespół z prawidłowymi uprawnieniami. Nie modyfikuj wygenerowanego profilu. Instalacja na darmowym koncie nie została potwierdzona.
6. Uruchom zaufany AltServer, sparuj urządzenie z komputerem, włącz synchronizację Wi-Fi w Finderze i zezwól SpinStore na dostęp do sieci lokalnej. Do testów użyj własnego, nieszkodliwego IPA. Sprawdź datę ważności profilu po Refresh All oraz historię. Odnowienie samego SpinStore może zamknąć aplikację. Istniejące certyfikaty nie są automatycznie unieważniane. Po wyczerpaniu limitu Apple użyj urządzenia z właściwym kluczem albo zarządzaj certyfikatami na swoim koncie.

## Artefakty deweloperskie

Po udanym zadaniu unsigned pobierz archiwum SpinStore-unsigned z Actions. Rozpakuj je i wykonaj w jego katalogu `shasum -a 256 -c SHA256SUMS.txt`. Sprawdź, czy artefakt pochodzi z oczekiwanego commita własnego zaufanego workflow. Suma wykrywa uszkodzenie pliku. Sama w sobie nie uwierzytelnia wydawcy. SpinStore.ipa jest niepodpisany i wymaga prawidłowego podpisu przed instalacją. Nie publikuj go jako gotowego wydania.

## Dlaczego Safari nie wystarcza

- GitHub Releases udostępnia pliki. Safari nie może stworzyć klucza deweloperskiego i indywidualnego profilu Personal Team wyłącznie na podstawie linku do IPA.
- Manifest OTA wskazuje już podpisany pakiet. Ad Hoc wymaga właściwego programu, zarejestrowanych urządzeń i profilu dystrybucyjnego. Profil konfiguracyjny nie zastępuje podpisu. Certyfikat Enterprise służy wyłącznie właściwej dystrybucji wewnętrznej.
- Alternatywna dystrybucja internetowa i sklepy podlegają wymaganiom Apple dotyczącym regionu, kwalifikacji podmiotu, uprawnień, domeny i notaryzacji. Nie można domniemywać zgody na dystrybucję tego forka. TestFlight również wymaga odrębnego procesu Apple.

Pierwsza instalacja z samego GitHuba przy darmowym podpisywaniu pozostaje niedostępna. Przed dystrybucją sprawdź [porównanie członkostw](https://developer.apple.com/support/compare-memberships/), [uprawnienia](https://developer.apple.com/support/app-capabilities/) i [Web Distribution](https://developer.apple.com/support/web-distribution-eu/). Dostęp do stron Apple z kontenera zwrócił HTTP 403. Aktualnej kwalifikacji konta nie potwierdzono.

## Tryb lokalny iOS 17+

1. Najpierw wykonaj instalację z Xcode na własnym iPhonie lub iPadzie. Zachowaj prawidłowy SPIN_ALTDEVICEID. Przygotuj własny plik Remote Pairing z zaufanego narzędzia obsługującego RP dla tego urządzenia. Plik lockdown USB nie jest obsługiwany. Nie wysyłaj pliku do serwisu WWW ani do zgłoszeń błędów.
2. W Settings → SpinStore → SpinTunnel zaimportuj plik RP. Włącz tryb lokalny. Bez wybrania Anisette v3 do logowania nadal potrzebny będzie AltServer.
3. W Anisette v3 wpisz adres własnego lub zaufanego serwera HTTPS bez ścieżki i parametrów. Serwer otrzyma losowy identyfikator oraz dane aktywacji ADI. Użytkownik odpowiada za wybór operatora. Ponowny zapis resetuje lokalną tożsamość ADI. Przy błędzie -45063 najpierw sprawdź konfigurację serwera. Nie ponawiaj w pętli logowania ani tworzenia certyfikatów.
4. Uruchom LocalDevVPN z domyślnym adresem usługi 10.7.0.1. Sprawdź dostęp do sieci lokalnej. Wyłącz AltServer. Wykonaj instalację własnego testowego IPA, Refresh oraz Refresh All. Porównaj termin profilu i dane aplikacji po restarcie. Powtórz na iPadzie. Sprawdź odnowienie SpinStore i historię po ponownym otwarciu. Wyłącz tryb lokalny, aby wrócić do Classic.
5. Osobno sprawdź odmowę dostępu do sieci, zerwanie VPN podczas transferu, anulowanie, błędne parowanie i niedostępny serwer. Po niepowodzeniu nie zakładaj, że urządzenie wycofało częściowo wykonaną operację. Sprawdź rzeczywiste daty profili. Ponów z wyłączonym Wi-Fi przy zgodzie na dane komórkowe. Pełna obsługa LTE/5G pozostaje niepotwierdzona.

## Skróty

Jeśli Twoja wersja LocalDevVPN udostępnia Start i Stop, możesz utworzyć osobisty skrót. Przed startem upewnij się, że nie działa inny VPN. Akcja „Check SpinTunnel interface” rozpoznaje adres interfejsu, nie właściciela połączenia. Jeśli interfejs był aktywny, pomiń oba kroki sterowania. W przeciwnym razie uruchom Start LocalDevVPN, następnie „Wait for LocalDevVPN and refresh with SpinStore”. Zachowaj wynik logiczny. Wywołaj Stop tylko dla połączenia rozpoczętego w tym skrócie i dopiero potem pokaż wynik. Po anulowaniu skrótu lub zakończeniu procesu przez iOS sprawdź VPN ręcznie. Zadania w tle nie uruchamiają tego skrótu.

## Apple TV i MuTube

Na jednej prywatnej sieci IPv4 sparuj Apple TV przez Devices. Po zakończeniu parowania wybierz zapisany TV i własny plik IPA już podpisany dla tego urządzenia. Potwierdź identyfikator com.marcel.mutube, nazwę TV i datę ważności. Sprawdź uruchomienie na TV. Zapisz dane testowe i ponów z nowszą wersją o tym samym identyfikatorze i zespole. Zweryfikuj zachowanie danych oraz brak zmian na drugim TV. Sprawdź też odmowę dla IPA symulatora, wygasłego profilu i niedostępnego TV.
Dla drugiego scenariusza zarejestruj TV w zespole Apple i przygotuj istniejący App ID lub wybierz osobną opcję rejestracji w SpinStore po sprawdzeniu limitów Apple. Wybierz czysty pakiet bez rozszerzeń i bez profilu innego zespołu. Użyj „Podpisz, zainstaluj i odnawiaj”. Wymagany jest odczyt UDID z rekordu parowania oraz prawidłowy profil obejmujący ten TV i certyfikat. Po udanej instalacji aplikacja zapamięta identyfikator i datę ważności osobno dla każdego TV. Gdy nadejdzie czas odnowienia, otwórz dowolną kartę SpinStore z włączonym odświeżaniem w tle. Sprawdź wykrycie, zmianę terminu i uruchomienie aplikacji na telewizorze. Po błędzie następna próba może nastąpić po godzinie przy ponownym wykryciu. Nie ma skanowania LAN w tle. Zmiana certyfikatu wymaga ponownego podpisania. Usunięcie parowania kasuje listę odnowień tego telewizora.

## LiveContainer

W Settings → SpinStore wybierz eksport P12. Potwierdź tożsamość i użyj odrębnego długiego hasła. Plik zawiera klucz prywatny. Wybierz lokalny katalog na urządzeniu, unikaj synchronizacji i udostępniania. W zaufanej wersji LiveContainer przetestuj import P12, następnie usuń kopię również z ostatnio usuniętych. Funkcja wymaga testu sprzętowego.
