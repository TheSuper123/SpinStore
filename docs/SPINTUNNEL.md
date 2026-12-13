# SpinTunnel Native · beta.2

**Experimental.** Kod nie jest dowodem przyznania uprawnień ani zgodności zastosowania z zasadami Apple. W szczególności TN3120 ogranicza oczekiwane zastosowania packet tunnel. Lokalna komunikacja usług deweloperskich wymaga weryfikacji z Apple przed dystrybucją.

## Budowanie i podpisywanie

SpinStore i com.marcel.spinstore.tunnel wymagają com.apple.developer.networking.networkextension z wartością packet-tunnel-provider. Skonfiguruj w Xcode tego samego uprawnionego właściciela obu targetów oraz widżetu. Sprawdź każdy profil osobno. Nie modyfikuj profili. Na Macu dla aplikacji podpisanej przez własny zespół użyj poniższych poleceń, podstawiając lokalną ścieżkę. Nie publikuj wyników.

```sh
for bundle in "$APP" "$APP/PlugIns/SpinTunnel.appex"; do
  codesign --verify --strict "$bundle"
  codesign -d --entitlements :- "$bundle"
  security cms -D -i "$bundle/embedded.mobileprovision" | plutil -extract Entitlements xml1 -o - -
done
```

Porównaj identyfikatory, Team ID, ważność, urządzenia oraz capability w podpisie i profilu. Brak uprawnienia oznacza niekompatybilny kanał. Build unsigned z Actions nie ma tych podpisów.

## Sesja

Włącz tryb lokalny i zaimportuj własne parowanie RP. Do pracy bez AltServera potrzebna jest także Anisette v3. Pierwszą konfigurację rozpocznij na pierwszym planie, aby iOS mógł zapytać o zgodę. Native nie uruchamia aplikacji zewnętrznej ani Skrótów. Po przygotowaniu IPA lub profili klient pobiera konfigurację tylko dla konkretnego bundle ID. Przed startem sprawdza aktywne interfejsy tunelowe. iOS nie udostępnia pełnej listy cudzych VPN. Wykrywanie jest zachowawcze i nie gwarantuje braku kolizji z innym dostawcą, zwłaszcza w trakcie równoczesnej zmiany sieci.

Każdy transfer IPA oraz każda partia profili jednej aplikacji dostaje własną sesję. Refresh All może uruchomić kilka kolejnych sesji. Po stronie urządzenia konfiguracja pozostaje zapisana, a aktywne połączenie ma być zamknięte. Błędy logowania, pobierania i podpisywania przed transferem nie uruchamiają VPN. Apple TV używa osobnego połączenia LAN.

Provider obsługuje wyłącznie IPv4 TCP od 10.7.0.0 do 10.7.0.1 przez trasę /32. Zamienia miejscami adresy przy zachowaniu portów i sum kontrolnych. Brak transportu do zewnętrznego serwera VPN, zmian DNS i trasy domyślnej. Fragmenty i opcje nagłówka IPv4 są odrzucane. To niezależna implementacja. Porównano StosVPN 010bc14, LocalDevVPN 1b9ff7a, SideStore 6133825 i Classic 96adc5d. Nie przeniesiono kodu dostawców VPN. Klient Classic i IDevice zachowują dotychczasowe licencje.

Identyfikator sesji jest losowy i przechowywany w pamięci. Provider przyjmuje zakończenie tylko z tym identyfikatorem. Heartbeat następuje co 10 sekund. Brak przez 30 sekund lub osiągnięcie 180 sekund powoduje próbę zamknięcia przez provider. Po restarcie klient czeka na wygaszenie starej sesji. Timery zależą od wykonania procesu przez system. Wywołań blokujących IDevice nie można bezpiecznie przerwać w dowolnej instrukcji. Po błędzie sprawdź stan VPN i faktyczne profile. Testy znajdują się w HARDWARE-TESTS.md.
