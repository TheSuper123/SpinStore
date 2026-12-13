# Architektura i granice zaufania

## Baza

Punktem wyjścia forka był commit 56854e6 z gałęzi marketplace. Zawierał warunki MARKETPLACE, CloudKit i uprawnienie marketplace.app-installation. W gałęzi development/spinstore zachowano jego historię i przeniesiono drzewo AltStore Classic z upstream main 5a0f2de (marzec 2024). Ta decyzja oznacza też starsze zależności i brak funkcji specyficznych dla PAL. Zmiany względem Classic można porównać poleceniem `git diff a1aa06a HEAD`.

AltStore to aplikacja UIKit, AltStoreCore przechowuje metadane przez Core Data, AltWidgetExtension korzysta z grupy aplikacji, AltTests zawiera XCTest. AltSign przypięto do rewizji d882f6b z poprawką wyszukiwania nagłówków dla Xcode 16. AppManager koordynuje operacje logowania, Anisette, generowania profili, podpisywania przez AltSign i przesyłania do AltServera. AltServer i narzędzia pomocnicze pozostają osobnymi targetami. Nie zmieniono rozpoznawalnych nazw modułów używanych przez archiwa storyboardów, encje i mosty Objective-C.

## SpinRefresh

SpinPolicy wybiera wcześniejszy termin spośród ostatniego podpisu plus wybrany interwał oraz 24 godzin przed końcem profilu. SpinRefresh używa BGAppRefreshTask, sprawdzeń na starcie i po powrocie na pierwszy plan. Po błędzie lub niepełnej partii odstępy wynoszą 1, 2, 4 i maksymalnie 6 godzin. Stan ponawiania dotyczy całej partii i jest przechowywany lokalnie. Ręczne odnowienie nie czeka na ten licznik. System może opóźniać lub całkowicie pomijać zadania. Anulowanie trafia do kolejki operacji, ale nie może wycofać wysłanej już instalacji. Istniejące Skróty i Refresh All korzystają ze ścieżki Classic. Samo przekazanie do AltServera nie zapisuje sukcesu w historii. Sprawdź datę profilu po ponownym uruchomieniu.

## SpinTunnel i dane komórkowe

Sprawdzono SideStore/StosVPN 010bc14 i SiamSadik/LocalDevVPN 1b9ff7a. Oba zawierają licencję StosVPN z dodatkowymi warunkami atrybucji i brandingu. Nie kopiowano kodu. Fork SiamSadik udostępnia Start i Stop przez App Intents, ale nie zwraca właściciela sesji. Obsługa w konkretnej wersji sklepowej wymaga sprawdzenia. SideStore 6133825 używa schematu enable. Nie ma gwarancji bezpiecznego zatrzymania po przerwaniu Skrótu. Menedżer profili aplikacji nie daje ogólnej kontroli nad VPN innych dostawców. Własny packet tunnel wymaga rozszerzenia, uprawnienia com.apple.developer.networking.networkextension z packet-tunnel-provider, profili i zgody użytkownika. Nie potwierdzono przyznania tych uprawnień Personal Team. Nie dodano fikcyjnego profilu, przekierowań ruchu ani rozłączania istniejących VPN.

SideStore/Core/Shortcuts/CellularRefreshManager.swift koordynuje Skróty wyłączające i włączające dane, a DeviceApi/MinimuxerWrapper.swift i kolejka instalacji korzystają z lokalnego transportu. Sam przełącznik VPN lub URL do Skrótów nie zastąpi AltServera. Bieżące ustawienie ogranicza sesje pobierania IPA, źródeł, zależności i sprawdzania wydań. Nie jest globalną zaporą dla obrazów, logowania, usług Apple ani WebKit. Nie udostępniaj AltServera w publicznym internecie.

## Apple TV

Zaadaptowano część TVPairCore, licencja MIT, z SideStore-tvOS 5ee5fb3. Kod nadrzędnej aplikacji AGPLv3 nie został skopiowany. Przeniesiono wykrywanie Bonjour, walidację, OPACK, ręczny protokół parowania, transport TCP i pamięć Keychain. Zmieniono nazwę usługi, usunięto alternatywny zapis do pliku, wydzielono testy Linux. Dodatkowo zaadaptowano AdvertisementIdentity i TVOSExecutable z poprawką kolejności bajtów liczby architektur FAT. IDevice obsługuje tunel RP, AFC i Installation Proxy osobno od wstępnej weryfikacji klucza TV. Wymaga testu ponownego połączenia i audytu powiązania tożsamości z sesją transportową. Pakiet źródłowy deklaruje iOS 17. Obniżony cel iOS 14 dla podzbioru wymaga potwierdzenia na Xcode. Ogłoszenia Bonjour są niezaufane. Parowanie wymaga kodu z telewizora, dowodu SRP i weryfikacji podpisanej tożsamości. Klucze są przechowywane z atrybutem WhenUnlockedThisDeviceOnly. Przesunięcie wiersza usuwa lokalny zapis. Nie dokonuje resetu po stronie Apple TV.

## Bezpieczeństwo i dalsza walidacja

- AppCenter usunięto z kodu, linkowania i drzewa Pods. Nie dodano analityki. Zapytania do źródeł aplikacji, usług Apple i opcjonalnie GitHuba ujawniają operatorom zwykłe metadane sieciowe. Nie wykonano audytu całego ruchu.
- KeychainAccess używa osobnej usługi SpinStore i AfterFirstUnlockThisDeviceOnly. Nie eksportuj katalogów aplikacji ani danych parowania. Kod AltServera zachowuje odziedziczony mechanizm lokalnego przechowywania zaszyfrowanego P12 przy pierwszej instalacji. Wymaga dalszego przeglądu przed dystrybucją. SpinStore przy odnowieniu nie kopiuje P12 do pakietu.
- BigInt 5.7.0 jest przypięty do rewizji e07e00fa, ale jego operacje mają zmienny czas wykonania. Niezależny przegląd kryptografii, aktualności OpenSSL, Sparkle, Nuke, bibliotek USB i kodu parsowania archiwów pozostaje wymagany. Kontrole CI są ograniczone i nie stanowią audytu podatności.
- Przed wydaniem sprawdź unikalność App ID, przyznane profile, zgodę na powiadomienia, rzeczywiste daty po odnowieniu, wygaśnięcie zadania, brak serwera, anulowanie, błędny kod, ponowne uruchomienie, wiele telewizorów i odrzucenie niezaufanego IPA. Nie używaj prywatnych danych w automatycznych testach.
