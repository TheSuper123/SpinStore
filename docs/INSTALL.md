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
