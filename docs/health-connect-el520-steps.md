# Health Connect / EL520 — zasady integracji

## Cel
- Zapisuj trening orbitreka do Health Connect jako ćwiczenie eliptyczne z czasem, dystansem, energią i tętnem, jeśli są dostępne.
- Pokazuj osobno liczbę cykli/kroków treningowych obliczoną z rzeczywistej kadencji i czasu; nie nazywaj jej zweryfikowanymi krokami pieszymi.
- **Nie zapisuj** kroków orbitreka jako `StepsRecord` ani `StepsCadenceRecord` do Health Connect.
- Odczyt kroków dziennych wyłącznie po świadomym udzieleniu uprawnienia; nie sumuj źródeł bez deduplikacji.
- W historii treningu zachowuj start/end, źródło danych, kadencję, liczbę cykli i ewentualne kroki odczytane w przedziale treningu, z wyraźnym oznaczeniem źródła.
- Nie usuwaj ani nie modyfikuj danych pochodzących z GloryFit lub zegarka.

## Kryteria akceptacji
1. Trening orbitreka 30 min jest widoczny jako trening, bez dodanych przez QZ kroków dziennych.
2. QZ pokazuje liczbę cykli treningowych, także bez zgody na odczyt kroków.
3. Brak uprawnień Health Connect nie przerywa treningu.
4. Powtórny eksport tego samego treningu nie tworzy duplikatu.
5. Kroki zegarka zarejestrowane podczas treningu są oznaczone jako zewnętrzne i nie są automatycznie odejmowane od dziennego wyniku.

## Do sprawdzenia przed implementacją
- Obecny most Qt/Java i istniejące ścieżki Health Connect.
- Czy EL520 raportuje kadencję, oraz czy oznacza pełne obroty czy pojedyncze kroki.
- Czy GloryFit publikuje kroki w Health Connect i z jakim identyfikatorem źródła.
