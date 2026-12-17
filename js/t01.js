// Peppol BIS 3 -> KROS OMEGA, import Fakturácie (typ údajov T01) s položkami.
// Štruktúra stĺpcov overená exportom a importom v OMEGE 29.70 (Firma -> Export/Import -> textový súbor).
(function (global) {
  'use strict';
  const NS = {
    cac: 'urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2',
    cbc: 'urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2'
  };
  // vzorové riadky (hodnoty, ktoré OMEGA sama zapisuje pri exporte)
  const R01 = ["R01","","","","","","","0.0000","0","0.0000","0.0000","19","23","0.0000","0","0","0","0","OF","OF","","","","","","","","","","","","","","","","","","","","EUR","1","1","","","","","","","","","","","","","","","","","","","-2","3","0","-2","","0.0000","0","0","","0","","","","","","","","","","","","","","","0","0","","","0","","","","0","0","5","0.0000","0.0000","0","0","0","","","","","-1"];
  const R02 = ["R02","","","","","V","","","0","V","","","","","","","","","","","X","(Nedefinované)","X","(Nedefinované)","X","(Nedefinované)","X","(Nedefinované)","","","0","0","0","0","0","0","0","","","","","","","","-2","3","2","","","0","","0","0","","","","","0,0000","0"];

  const S_OUT = { '23': ['03', '2403'], '19': ['01', '2401'], '5': ['01a', '2401a'] };
  const S_IN = { '23': ['bA', 'bAo'], '19': ['A', 'Ao'], '5': ['aA', 'aAo'] };
  const SADZBA = { '23': 'V', '19': 'N', '5': 'Y' };
  const MJ = { H87: 'ks', C62: 'ks', HUR: 'h', KGM: 'kg', MTR: 'm', LTR: 'l', DAY: 'deň', MON: 'mes', MTK: 'm2', MTQ: 'm3', TNE: 't' };

  const kids = (el, ns, name) => el ? [...el.children].filter(c => c.namespaceURI === NS[ns] && c.localName === name) : [];
  const kid = (el, ns, name) => kids(el, ns, name)[0] || null;
  const path = (el, ...steps) => { for (const s of steps) { const [ns, n] = s.split(':'); el = kid(el, ns, n); if (!el) return null; } return el; };
  const txt = el => el ? el.textContent.trim() : '';
  const t = (el, ...steps) => txt(path(el, ...steps));
  const num = s => { const v = parseFloat(s); return isNaN(v) ? 0 : v; };
  const n = x => {
    x = Math.round(x * 1e6) / 1e6;
    if (Object.is(x, -0) || x === 0) return '0';
    return String(x);
  };
  const pct = s => { const v = num(s); return String(Math.round(v * 100) / 100); };
  const datum = s => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(s || ''); return m ? `${m[3]}.${m[2]}.${m[1]}` : ''; };
  const clean = s => (s || '').replace(/[\t\r\n]+/g, ' ').trim();

  function ico(party) {
    const pid = kids(party, 'cac', 'PartyIdentification').map(p => kid(p, 'cbc', 'ID')).find(e => e && e.getAttribute('schemeID') === '0158');
    return txt(pid) || t(party, 'cac:PartyLegalEntity', 'cbc:CompanyID');
  }

  /**
   * doc: Document (Invoice / CreditNote), mojeIco: IČO firmy, opt: { rad:{OF,OD,DF,DD}, vynos, naklad }
   * Vracia { riadky: [..], druh, poznamky: [..] }
   */
  function prevod(doc, mojeIco, opt) {
    opt = opt || {};
    const rad = Object.assign({ OF: 'OF', OD: 'OD', DF: 'DF', DD: 'DF' }, opt.rad || {});
    const u = { vynos: opt.vynos || '604', naklad: opt.naklad || '518', zalPrij: '324', zalPosk: '314' };
    const root = doc.documentElement;
    const isCn = root.localName === 'CreditNote';
    const kod = t(root, 'cbc:InvoiceTypeCode') || t(root, 'cbc:CreditNoteTypeCode');
    const sup = path(root, 'cac:AccountingSupplierParty', 'cac:Party');
    const cus = path(root, 'cac:AccountingCustomerParty', 'cac:Party');
    const vydany = ico(sup) === mojeIco;
    const P = vydany ? cus : sup;
    const dobropis = isCn || ['381', '261', '396'].includes(kod);
    const tarchopis = kod === '383';
    const oprava = dobropis || tarchopis;
    const zaloha = kod === '388';
    const druh = vydany ? (dobropis ? 'OD' : 'OF') : (dobropis ? 'DD' : 'DF');
    const sg = (dobropis && !vydany) ? -1 : 1;   // došlý dobropis = záporné sumy v došlých faktúrach

    const cislo = t(root, 'cbc:ID');
    const dVyst = datum(t(root, 'cbc:IssueDate'));
    const dSplat = datum(t(root, 'cbc:DueDate') || t(root, 'cac:PaymentMeans', 'cbc:PaymentDueDate')) || dVyst;
    const dDuzp = datum(t(root, 'cbc:TaxPointDate') || t(root, 'cac:Delivery', 'cbc:ActualDeliveryDate')) || dVyst;
    const nazov = clean(t(P, 'cac:PartyLegalEntity', 'cbc:RegistrationName') || t(P, 'cac:PartyName', 'cbc:Name'));
    const vatEl = kids(P, 'cac', 'PartyTaxScheme').find(ts => t(ts, 'cac:TaxScheme', 'cbc:ID') === 'VAT');
    const icdph = t(vatEl, 'cbc:CompanyID');
    const ep = kid(P, 'cbc', 'EndpointID');
    const dic = (ep && ep.getAttribute('schemeID') === '0245') ? txt(ep) : (icdph.length > 2 ? icdph.slice(2) : '');
    const krajina = icdph.length > 2 ? icdph.slice(0, 2) : (t(P, 'cac:PostalAddress', 'cac:Country', 'cbc:IdentificationCode') || 'SK');
    const kvS = oprava ? (vydany ? 'C1' : 'C2') : (vydany ? (icdph ? 'A1' : 'D2') : 'B2');
    const tuzemsky = krajina === 'SK';
    const nulova = cat => vydany && ['AE', 'K', 'G', 'E'].includes(cat);   // 0 % (oslobodené plnenia)

    // sumy podľa sadzieb
    const zakl = {}, dph = {}, cats = new Set();
    const tt = kids(root, 'cac', 'TaxTotal').find(x => kid(x, 'cac', 'TaxSubtotal'));
    for (const st of kids(tt, 'cac', 'TaxSubtotal')) {
      const cat = t(st, 'cac:TaxCategory', 'cbc:ID');
      cats.add(cat);
      const k = cat === 'S' ? pct(t(st, 'cac:TaxCategory', 'cbc:Percent')) : (nulova(cat) ? '0' : '-');
      zakl[k] = (zakl[k] || 0) + num(t(st, 'cbc:TaxableAmount'));
      dph[k] = (dph[k] || 0) + num(t(st, 'cbc:TaxAmount'));
    }
    const lmt = kid(root, 'cac', 'LegalMonetaryTotal');
    const spolu = num(t(lmt, 'cbc:TaxInclusiveAmount'));
    const preddavok = num(t(lmt, 'cbc:PrepaidAmount'));

    const r = R01.slice();
    r[1] = cislo; r[2] = nazov; r[3] = ico(P);
    r[4] = dVyst; r[5] = dSplat; r[6] = dDuzp;
    r[7] = n(sg * (zakl['19'] || 0)); r[8] = n(sg * (zakl['23'] || 0));
    r[9] = n(sg * (zakl['0'] || 0)); r[10] = n(sg * (zakl['-'] || 0));
    r[13] = n(sg * (dph['19'] || 0)); r[14] = n(sg * (dph['23'] || 0));
    r[16] = n(sg * spolu);
    r[17] = { OF: '0', OD: '4', DF: '14', DD: '14' }[druh];
    r[18] = r[19] = rad[druh];
    const adr = kid(P, 'cac', 'PostalAddress');
    const ulica = clean([t(adr, 'cbc:StreetName'), t(adr, 'cbc:AdditionalStreetName')].filter(Boolean).join(' '));
    const psc = t(adr, 'cbc:PostalZone'), mesto = clean(t(adr, 'cbc:CityName'));
    r[24] = ulica; r[25] = psc; r[26] = mesto;
    r[27] = dic; r[47] = krajina; r[48] = dic;
    r[30] = clean(t(root, 'cbc:Note')).slice(0, 250);
    const povodna = t(root, 'cac:BillingReference', 'cac:InvoiceDocumentReference', 'cbc:ID');
    if (oprava) r[32] = povodna;
    r[33] = t(root, 'cac:OrderReference', 'cbc:ID');
    r[37] = 'Prevodný príkaz';
    r[39] = t(root, 'cbc:DocumentCurrencyCode') || 'EUR';
    r[42] = r[16];
    r[54] = nazov.slice(0, 15);
    r[72] = nazov; r[75] = ulica; r[76] = psc; r[77] = mesto;
    r[70] = (t(root, 'cac:PaymentMeans', 'cbc:PaymentID') || cislo).replace(/\s+/g, '');
    if (!vydany) { r[68] = dVyst; r[43] = cislo; }       // dátum vystavenia a externé číslo došlej faktúry
    r[95] = n(sg * (zakl['5'] || 0)); r[96] = n(sg * (dph['5'] || 0));
    const poznamky = [];
    if (preddavok) poznamky.push('Uhradené nezdaneným preddavkom ' + n(preddavok) + ' EUR – odpočet preddavku spárujte v OMEGE.');
    if (zaloha) poznamky.push('Daňový doklad k prijatej platbe – úhradu spárujte s preddavkom v OMEGE.');
    if (!vydany && (cats.has('AE') || cats.has('K')))
      poznamky.push((cats.has('K') ? 'Nadobudnutie tovaru z EÚ' : 'Prenesenie daňovej povinnosti') + ' – samozdanenie DPH zaúčtujte v účtovných dokladoch.');
    r[44] = poznamky.join(' ').slice(0, 250);
    const riadky = [r.join('\t')];

    const maOdpocet = !oprava && !zaloha && !!povodna;
    for (const ln of [...kids(root, 'cac', 'InvoiceLine'), ...kids(root, 'cac', 'CreditNoteLine')]) {
      const qEl = kid(ln, 'cbc', 'InvoicedQuantity') || kid(ln, 'cbc', 'CreditedQuantity');
      let q = num(txt(qEl)) || 1;
      const amt = num(t(ln, 'cbc:LineExtensionAmount'));
      const cat = t(ln, 'cac:Item', 'cac:ClassifiedTaxCategory', 'cbc:ID');
      const p = cat === 'S' ? pct(t(ln, 'cac:Item', 'cac:ClassifiedTaxCategory', 'cbc:Percent')) : '0';
      if (amt < 0 && q > 0) q = -q;
      q = sg * q;
      const c = Math.abs(amt / q);
      const s = R02.slice();
      s[1] = clean(t(ln, 'cac:Item', 'cbc:Name')).slice(0, 100);
      const mj = MJ[(qEl && qEl.getAttribute('unitCode')) || ''] || '';
      s[2] = s[38] = n(q); s[3] = s[37] = mj;
      s[4] = s[7] = n(c); s[6] = '0';
      const o = oprava ? 1 : 0;
      let ts, kv;
      if (cat === 'S') {
        s[5] = SADZBA[p] || '';
        ts = ((vydany ? S_OUT : S_IN)[p] || ['', ''])[o]; kv = kvS;
      } else if (vydany && nulova(cat)) {
        s[5] = '0';
        if (cat === 'AE') { ts = !tuzemsky ? 'Osv' : (oprava ? 'OC1' : 'OA2'); kv = !tuzemsky ? 'X' : (oprava ? 'C1' : 'A2'); }
        else { ts = { K: ['14', '14o'], G: ['15t', '15o'], E: ['13', '13o'] }[cat][o]; kv = 'X'; }
      } else {
        s[5] = ''; ts = 'V'; kv = 'X';          // neobsahuje DPH (O, Z; prijaté E, AE, K)
      }
      s[29] = ts; s[53] = kv;
      const zal = zaloha || (maOdpocet && amt < 0 && cat === 'S');
      s[13] = zal ? (vydany ? u.zalPrij : u.zalPosk) : (vydany ? u.vynos : u.naklad);
      s[14] = zal ? '200' : '000';
      const sadzbaPct = cat === 'S' ? num(p) : 0;
      s[48] = s[50] = n(c * (1 + sadzbaPct / 100)).replace('.', ',');
      riadky.push(s.join('\t'));
    }
    return { riadky, druh, poznamky };
  }

  global.BIS3T01 = { prevod };
})(typeof window !== 'undefined' ? window : globalThis);
