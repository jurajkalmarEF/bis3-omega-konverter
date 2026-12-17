# BIS3 → OMEGA konverter

Online prevod e-faktúr **Peppol BIS Billing 3.0** (UBL Invoice / CreditNote) na importný textový súbor pre **KROS OMEGA** (Firma → Import → Import z textového súboru).

Všetko beží v prehliadači – faktúry sa nikam neodosielajú.

## Použitie

> **Obchodný partner musí byť v OMEGE už založený** (Číselníky → Partneri) s rovnakým IČO ako v e-faktúre. Konverter partnerov nezakladá.

1. Otvorte stránku (GitHub Pages).
2. Zadajte IČO vašej firmy (podľa neho sa rozlíši vydaná / prijatá faktúra), prípadne účty nákladov a výnosov.
3. Pretiahnite BIS3 XML súbory a kliknite **Previesť**.
4. Stiahnite `omega_import_<dátum>.txt` (UTF-8 s BOM, CRLF – OMEGA ho načíta správne na každom Windows) a naimportujte ho do OMEGY (Firma → Import → Import z textového súboru) podľa návodu so snímkami na stránke. Výsledok skontrolujte v protokole `.LOG`.

| BIS3 (typ) | Dodávateľ = moje IČO | OMEGA |
|---|---|---|
| Invoice 380 / 389 / 393 | áno | OF – vydaná faktúra |
| CreditNote 381 / 261 / 396 | áno | OD – dobropis vydaný |
| Invoice 380 / 389 / 393 | nie | DF – prijatá faktúra |
| CreditNote 381 / 261 / 396 | nie | DD – dobropis prijatý |
| Invoice 383 ťarchopis | áno / nie | OF / DF s opravnými typmi súm, KV C1 / C2 |
| Invoice 388 daňový doklad k prijatej platbe | áno / nie | OF / DF, základ na 324.200 / 314.200, vyúčtovanie typ P |

Neúčtujú sa (preskočia sa s dôvodom): 384 opravná faktúra bez vplyvu na sumy, 386 zálohová faktúra (výzva na platbu), iná mena ako EUR.

| Kategória DPH | Vydaný doklad (typ sumy) | Prijatý doklad (typ sumy) |
|---|---|---|
| S 23 / 19 / 5 % | 03/04, 01/02, 01a/02a | bA/19bA, A/18A, aA/18aA |
| AE prenesenie | OA2 (KV A2), zahraničie Osv | 09b/10b + bB/19bB (KV B1) |
| K EÚ | 14 | 07/08 + bC/19bC (KV B1) |
| G vývoz | 15t | nepodporované |
| E oslobodené | 13 | V |
| O, Z | V | V |

Dobropisy a ťarchopisy používajú opravné typy súm (2403/2504, bAo/28bAo, OC1, 2409b/2510b …). Typy súm sú overené importom do OMEGA 29.70 a podľa číselníka „Výber Typ sumy“. Zaplatený preddavok (PrepaidAmount) sa vyúčtuje typom P. Partner sa v OMEGE páruje podľa IČO.

## Obsah
- `index.html` – aplikácia
- `xsl/bis3_to_omega.xsl` – transformácia na OMEGA import (XSLT 1.0, dá sa použiť aj samostatne)
- `ukazky/` – testovacie BIS3 súbory (IČO vašej firmy = 12345678), `ukazky/rozsirene/` – ďalšie typy dokladov a DPH (IČO 36342591)
- `vendor/xslt-polyfill/` – libxslt vo WebAssembly ([xslt-polyfill](https://github.com/mfreed7/xslt_polyfill), BSD-3-Clause); Chrome natívne XSLT už nepodporuje

## Zverejnenie
Settings → Pages → Source: *Deploy from a branch*, Branch: `main` / `(root)` → Save.

## Fakturácia s položkami (import T01)

Na stránke zvoľte **Kam importovať → Fakturácia s položkami**. Výstupný súbor `omega_fakturacia_*.txt` (typ údajov T01, UTF-8 s BOM) sa importuje rovnako (Firma → Import → Import z textového súboru) a doklady sa objavia vo Fakturácii:

| Peppol doklad | OMEGA |
|---|---|
| vydaná faktúra, ťarchopis, 388, 389, 393 | Odoslané faktúry (typ 0) |
| vydaný dobropis (381, 261, 396) | Odoslané dobropisy (typ 4, kladné sumy, číslo pôvodnej faktúry) |
| prijatá faktúra, ťarchopis | Došlé faktúry (typ 14) |
| prijatý dobropis | Došlé faktúry (typ 14, záporné sumy) |

Každý riadok e-faktúry je voľná položka (množstvo, MJ, cena bez DPH, sadzba V/N/Y, typ sumy, oddiel KV DPH, účet). Vydané plnenia s 0 % (AE, K, G, E) majú sadzbu „nulová“ a typy súm OA2/Osv, 14, 15t, 13; plnenia mimo DPH sadzbu „neobsahuje“ a typ V. Do EUD sa doklady zapíšu v OMEGE tlačidlom **Zapíš označené do EUD**; overené v demo OMEGE 29.70 – zápisy sa zhodujú s importom účtovných dokladov.

Obmedzenia (v OMEGE sa nedajú zadať vo Fakturácii): samozdanenie pri prijatom AE a K (príde ako náklad bez DPH, DPH zaúčtujte v EUD) a vyúčtovanie preddavku typom P pri 388 a PrepaidAmount. Upozornenie je v poznámke dokladu.
