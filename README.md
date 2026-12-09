# BIS3 → OMEGA konverter

Online prevod e-faktúr **Peppol BIS Billing 3.0** (UBL Invoice / CreditNote) na importný textový súbor pre **KROS OMEGA** (Firma → Import → Import z textového súboru) a voliteľne na XML so zoznamom partnerov (Firma → Import → Import z XML).

Všetko beží v prehliadači – faktúry sa nikam neodosielajú.

## Použitie
1. Otvorte stránku (GitHub Pages).
2. Zadajte IČO vašej firmy (podľa neho sa rozlíši vydaná / prijatá faktúra), prípadne účty nákladov a výnosov.
3. Pretiahnite BIS3 XML súbory a kliknite **Previesť**.
4. Stiahnite `omega_import_<dátum>.txt` (Windows-1250, CRLF) a naimportujte ho do OMEGY. Výsledok skontrolujte v protokole `.LOG`.

| BIS3 | Dodávateľ = moje IČO | OMEGA |
|---|---|---|
| Invoice | áno | OF – vydaná faktúra |
| CreditNote | áno | OD – dobropis vydaný |
| Invoice | nie | DF – prijatá faktúra |
| CreditNote | nie | DD – dobropis prijatý |

Podporované: mena EUR, kategória DPH S (23 %, 19 %, 5 %) a bez DPH O / E / Z (typ sumy V – mimo DPH), jeden účet nákladov/výnosov. Nepodporované: AE, K, G, iná mena. Ostatné doklady sa preskočia s uvedením dôvodu. Partner sa v OMEGE páruje podľa IČO.

## Obsah
- `index.html` – aplikácia
- `xsl/bis3_to_omega.xsl` – transformácia na OMEGA import (XSLT 1.0, dá sa použiť aj samostatne)
- `xsl/bis3_to_omega_partner.xsl` – transformácia na OMEGA partnerov
- `ukazky/` – testovacie BIS3 súbory (IČO vašej firmy = 12345678)
- `vendor/xslt-polyfill/` – libxslt vo WebAssembly ([xslt-polyfill](https://github.com/mfreed7/xslt_polyfill), BSD-3-Clause); Chrome natívne XSLT už nepodporuje

## Zverejnenie
Settings → Pages → Source: *Deploy from a branch*, Branch: `main` / `(root)` → Save.
