# SpinInstall Web i zgodność podpisywania

Stan beta.2. **Instalacja z Safari jest zablokowana.** Repozytorium publikuje niepodpisany build deweloperski. Atestacja GitHub wiąże go z workflow i commitem. iOS potrzebuje dodatkowo podpisu kodu oraz autoryzacji odpowiedniej dla każdego targetu. W czasie prac proxy odmówiło dostępu do stron Apple (HTTP 403). Poniższe odnośniki są źródłami do ponownej weryfikacji. Nie sprawdzono kwalifikacji zespołu w portalu Apple ani produkcyjnych profili.

| Kanał | VPN typu packet tunnel | Instalacja z Safari | Status SpinStore |
|---|---|---|---|
| Apple ID, Personal Team | Traktowany jako niekompatybilny. Nie potwierdzono możliwości nadania Network Extensions, wymagane są też inne możliwości aplikacji | Brak publicznego przepływu podpisywania z GitHuba | Zablokowany |
| Apple Developer Program, Development | Możliwy po włączeniu capability dla obu identyfikatorów i uzyskaniu odpowiednich profili | Sam profil development nie zapewnia publicznej dystrybucji | Do testów w Xcode |
| Ad Hoc, płatny zespół | Warunkowo, oba profile dystrybucyjne muszą zezwalać na rozszerzenie | Ograniczony zestaw zarejestrowanych urządzeń. Trzeba zweryfikować obsługiwany sposób dostarczenia dla wersji systemu | Brak podpisu i listy urządzeń |
| TestFlight / App Store | Możliwy dla uprawnionego zespołu z profilami i akceptacją Apple | Link do oficjalnego kanału, bez bezpośredniego IPA z Pages | Brak zatwierdzenia. Ocena VPN i instalowania innych aplikacji jest odrębna |
| UE, Web Distribution | Wymaga potwierdzenia capability w profilach dla tej dystrybucji. Sama kwalifikacja regionalna go nie nadaje | Warunkowo, zatwierdzony podmiot i domena, notaryzacja, pakiet alternatywnej dystrybucji i autoryzacja systemowa | Brak zatwierdzonego podmiotu, domeny i pakietu |
| UE, alternatywny sklep / MarketplaceKit | Odrębne uprawnienia operatora i Network Extension | Instalacja autoryzowanego sklepu wymaga własnego procesu Apple | Brak uprawnień operatora i infrastruktury |
| Enterprise / MDM | Tylko uprawnione wdrożenia organizacji | OTA dla dopuszczonych urządzeń organizacji | Niekompatybilny z publicznym wydaniem projektu |

## Co jest potrzebne

1. Uprawniony zespół rejestruje identyfikatory aplikacji, widżetu i providera. Włącza Network Extensions dla aplikacji i providera, wytwarza profile, podpisuje i sprawdza każdą część. Instrukcja jest w [SPINTUNNEL.md](SPINTUNNEL.md).
2. Dla natywnej dystrybucji webowej w UE należy potwierdzić aktualne warunki organizacji, ciągłość członkostwa, próg instalacji i warunki biznesowe w Apple. Potrzebne są rejestracja domeny w App Store Connect, notaryzacja i autoryzowany kanał dystrybucji. Region i User-Agent nie dowodzą kwalifikacji użytkownika. Sam MarketplaceKit nie nadaje uprawnień do dowolnych IPA.
3. Manifest OTA jedynie wskazuje już podpisane zasoby. Zwykły profil konfiguracyjny nie podpisuje kodu. Sign in with Apple identyfikuje użytkownika usługi. Nie udostępnia jego klucza ani uprawnień Apple Developer. Witryna nie zbiera danych Apple ani nie oferuje podpisywania na serwerze.
4. Uaktywnienie prawdziwej instalacji wymaga autoryzowanego adresu i testu od Safari przez dialog systemowy do uruchomienia aplikacji, a następnie testu uruchomienia i zatrzymania VPN. Do tego czasu przycisk wyświetla wyłącznie powód blokady.

## Pages

W Settings → Pages wybierz GitHub Actions. Jeżeli środowisko github-pages ogranicza gałęzie, zezwól na development/spinstore. Ponów workflow SpinStore Pages. Projekt używa względnych adresów zasobów. Dla domeny własnej najpierw zweryfikuj własność przez DNS, przypisz domenę w Settings → Pages, ustaw DNS według instrukcji GitHub i włącz HTTPS. Oddzielnie przeprowadź rejestrację w Apple. Użycie współdzielonej domeny github.io nie gwarantuje akceptacji. Nie ustawiono niezweryfikowanej domeny.

## Dokumentacja operatorów

- [Apple Developer — capabilities](https://developer.apple.com/support/app-capabilities/) i [porównanie członkostw](https://developer.apple.com/support/compare-memberships/)
- [Network Extension entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension) i [ograniczenia zastosowań packet tunnel](https://developer.apple.com/documentation/technotes/tn3120-expected-use-cases-for-network-extension-packet-tunnel-providers)
- [App Review Guidelines, sekcje 2.5 i 5.4](https://developer.apple.com/app-store/review/guidelines/)
- [Web Distribution w UE](https://developer.apple.com/support/web-distribution-eu/) i [MarketplaceKit](https://developer.apple.com/documentation/marketplacekit)
- [Profile Ad Hoc](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/) i [wdrożenia wewnętrzne](https://support.apple.com/guide/deployment/distribute-proprietary-in-house-apps-depce7cefc4d/web)
- [Sign in with Apple](https://developer.apple.com/sign-in-with-apple/) i [własna domena GitHub Pages](https://docs.github.com/pages/configuring-a-custom-domain-for-your-github-pages-site)
