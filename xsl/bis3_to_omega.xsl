<?xml version="1.0" encoding="UTF-8"?>
<!--
  bis3_to_omega.xsl  (XSLT 1.0)
  Peppol BIS Billing 3.0 (UBL Invoice / CreditNote)  ->  KROS OMEGA import
  "Import z textového súboru", typ údajov T00 = účtovné doklady (EUD).

  Štruktúra riadkov odvodená z exportu OMEGA (Fakturacia.2021.txt, 2026):
    R00 <TAB> T00
    R01  hlavička dokladu, 73 stĺpcov
    R02  účtovný zápis,     33 stĺpcov
  Výstup: text, TAB oddeľovač, CRLF; súbor ukladať v UTF-8 s BOM (OMEGA ho načíta správne
  na každom Windows; windows-1250 funguje len pri slovenskom/českom nastavení systému).

  Podporované typy dokladov (BT-3): 380 faktúra, 381 dobropis, 383 ťarchopis, 388 daňový doklad k prijatej platbe,
    389/261 samofakturácia, 393 faktoringová faktúra, 396 faktoringový dobropis.
    Preskočené: 384 opravná faktúra (bez finančného dopadu), 386 zálohová faktúra (výzva na platbu), iné typy.
  Doklady OMEGA: vydaná faktúra OF (100), vydaný dobropis OD (120), prijatá faktúra DF (130), prijatý dobropis DD (150).
    Ťarchopis a doklad k platbe sa importujú ako OF/DF; ťarchopis s opravnými typmi súm a KV C1/C2.
  Kategórie DPH: S 23/19/5 %; AE prenesenie (vydané OA2/Osv, prijaté samozdanenie 09b/10b + bB/19bB);
    K dodanie / nadobudnutie tovaru v EÚ (vydané 14, prijaté 07/08 + bC/19bC); G vývoz (vydané 15t);
    E oslobodené (vydané 13, prijaté V); O nepodlieha a Z 0 % -> V (mimo DPH).
  Preddavky: 388 -> základ na 324/314, vyúčtovanie typ P; PrepaidAmount na konečnej faktúre -> typ P;
    záporné riadky konečnej faktúry s odkazom (BT-25) = odpočet zdaneného preddavku -> účet preddavku.
  Typy súm overené v číselníku OMEGA 29.70 (Výber Typ sumy) a v exporte OMEGA; mena len EUR.

  Smer (vydaná / prijatá) sa určí podľa IČO dodávateľa: ak = $moje-ico, je to vydaný doklad.
-->
<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:inv="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
    xmlns:cn="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2"
    xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
    xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"
    exclude-result-prefixes="inv cn cac cbc">

  <xsl:output method="text" encoding="UTF-8"/>

  <!-- ===== PARAMETRE (dajú sa prepísať pri spustení) ===== -->
  <xsl:param name="moje-ico" select="''"/>          <!-- IČO vašej firmy, povinné -->
  <xsl:param name="hlavicka" select="'1'"/>          <!-- 1 = vypísať R00 T00 (pri spájaní viacerých súborov len pri prvom) -->
  <xsl:param name="vystavil" select="'(Nedefinovaný)'"/>

  <xsl:param name="rad-of" select="'OF'"/>
  <xsl:param name="rad-df" select="'DF'"/>
  <xsl:param name="rad-dd" select="'DD'"/>
  <xsl:param name="rad-od" select="'OD'"/>

  <!-- predkontácie: syntetický účet + analytika -->
  <xsl:param name="ucet-odb"     select="'311'"/> <xsl:param name="an-odb"     select="'000'"/>
  <xsl:param name="ucet-dod"     select="'321'"/> <xsl:param name="an-dod"     select="'000'"/>
  <xsl:param name="ucet-vynos"   select="'604'"/> <xsl:param name="an-vynos"   select="'000'"/>
  <xsl:param name="ucet-naklad"  select="'518'"/> <xsl:param name="an-naklad"  select="'000'"/>
  <xsl:param name="ucet-dph"     select="'343'"/>
  <!-- analytiky DPH podľa vzoru OMEGA -->
  <xsl:param name="an-dph-out-23" select="'223'"/> <xsl:param name="an-dph-in-23" select="'023'"/>
  <xsl:param name="an-dph-out-19" select="'219'"/> <xsl:param name="an-dph-in-19" select="'019'"/>
  <xsl:param name="an-dph-out-5"  select="'205'"/> <xsl:param name="an-dph-in-5"  select="'005'"/>

  <!-- preddavky: prijaté (vydaný doklad k platbe) 324, poskytnuté (prijatý doklad k platbe) 314; analytika .200 = základ DPH, .100 = preddavok -->
  <xsl:param name="ucet-zal-prij" select="'324'"/> <xsl:param name="an-zal-prij" select="'100'"/> <xsl:param name="an-zal-prij-dph" select="'200'"/>
  <xsl:param name="ucet-zal-posk" select="'314'"/> <xsl:param name="an-zal-posk" select="'100'"/> <xsl:param name="an-zal-posk-dph" select="'200'"/>
  <!-- samozdanenie príjemcu (AE, K): sadzba dane a analytiky 343 (vzor OMEGA: prenesenie 223/023, EÚ 323/123) -->
  <xsl:param name="prenos-sadzba" select="'23'"/>
  <xsl:param name="an-ae-out" select="'223'"/> <xsl:param name="an-ae-in" select="'023'"/>
  <xsl:param name="an-eu-out" select="'323'"/> <xsl:param name="an-eu-in" select="'123'"/>

  <xsl:variable name="T" select="'&#9;'"/>
  <xsl:variable name="NL" select="'&#13;&#10;'"/>
  <xsl:variable name="NED" select="'(Nedefinovaný)'"/>

  <!-- ===== VSTUP ===== -->
  <xsl:template match="/">
    <xsl:if test="$hlavicka = '1'">
      <xsl:value-of select="concat('R00', $T, 'T00', $NL)"/>
    </xsl:if>
    <xsl:apply-templates select="inv:Invoice | cn:CreditNote"/>
  </xsl:template>

  <xsl:template match="inv:Invoice | cn:CreditNote">
    <xsl:variable name="is-cn" select="boolean(self::cn:CreditNote)"/>
    <xsl:variable name="typkod" select="normalize-space(cbc:InvoiceTypeCode | cbc:CreditNoteTypeCode)"/>
    <xsl:variable name="sup" select="cac:AccountingSupplierParty/cac:Party"/>
    <xsl:variable name="cus" select="cac:AccountingCustomerParty/cac:Party"/>
    <xsl:variable name="sup-ico">
      <xsl:call-template name="ico"><xsl:with-param name="p" select="$sup"/></xsl:call-template>
    </xsl:variable>
    <xsl:variable name="vydana" select="$moje-ico != '' and normalize-space($sup-ico) = normalize-space($moje-ico)"/>
    <xsl:variable name="mena" select="normalize-space(cbc:DocumentCurrencyCode)"/>
    <!-- podporované kategórie DPH: S 23/19/5, AE, K, E, O, Z; G len pri vydanom doklade -->
    <xsl:variable name="ine-dph" select="cac:TaxTotal/cac:TaxSubtotal[not(
        (cac:TaxCategory/cbc:ID = 'S' and (number(cac:TaxCategory/cbc:Percent) = 23 or number(cac:TaxCategory/cbc:Percent) = 19 or number(cac:TaxCategory/cbc:Percent) = 5))
        or ((cac:TaxCategory/cbc:ID = 'AE' or cac:TaxCategory/cbc:ID = 'K' or cac:TaxCategory/cbc:ID = 'E' or cac:TaxCategory/cbc:ID = 'O' or cac:TaxCategory/cbc:ID = 'Z'
             or ($vydana and cac:TaxCategory/cbc:ID = 'G')) and not(number(cbc:TaxAmount) != 0)))]"/>

    <xsl:choose>
      <xsl:when test="$moje-ico = ''">
        <xsl:message terminate="yes">Chýba parameter moje-ico (IČO vašej firmy).</xsl:message>
      </xsl:when>
      <xsl:when test="$typkod = '384'">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: opravná faktúra 384 (oprava bez vplyvu na sumy a DPH) sa neúčtuje.</xsl:message>
      </xsl:when>
      <xsl:when test="$typkod = '386'">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: zálohová faktúra 386 (výzva na platbu) sa neúčtuje; účtuje sa až daňový doklad k platbe 388.</xsl:message>
      </xsl:when>
      <xsl:when test="not(contains(' 380 381 383 388 389 261 393 396 ', concat(' ', $typkod, ' ')))">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: typ dokladu <xsl:value-of select="$typkod"/> nie je podporovaný.</xsl:message>
      </xsl:when>
      <xsl:when test="$mena != 'EUR'">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: mena <xsl:value-of select="$mena"/> (podporované len EUR).</xsl:message>
      </xsl:when>
      <xsl:when test="$ine-dph">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: kategória DPH <xsl:value-of select="$ine-dph[1]/cac:TaxCategory/cbc:ID"/> <xsl:value-of select="$ine-dph[1]/cac:TaxCategory/cbc:Percent"/> % nie je podporovaná.</xsl:message>
      </xsl:when>
      <xsl:otherwise>
        <xsl:call-template name="doklad">
          <xsl:with-param name="druh">
            <xsl:choose>
              <xsl:when test="$vydana and $is-cn">OD</xsl:when>
              <xsl:when test="$vydana">OF</xsl:when>
              <xsl:when test="$is-cn">DD</xsl:when>
              <xsl:otherwise>DF</xsl:otherwise>
            </xsl:choose>
          </xsl:with-param>
          <xsl:with-param name="typkod" select="$typkod"/>
          <xsl:with-param name="partner" select="$sup[not($vydana)] | $cus[$vydana]"/>
        </xsl:call-template>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <!-- ===== DOKLAD ===== -->
  <xsl:template name="doklad">
    <xsl:param name="druh"/>
    <xsl:param name="typkod"/>
    <xsl:param name="partner"/>

    <xsl:variable name="vydany" select="$druh = 'OF' or $druh = 'OD'"/>
    <xsl:variable name="dobropis" select="$druh = 'OD' or $druh = 'DD'"/>
    <xsl:variable name="tarchopis" select="$typkod = '383'"/>
    <xsl:variable name="oprava" select="$dobropis or $tarchopis"/>       <!-- opravný doklad -> opravné typy súm, KV C1/C2 -->
    <xsl:variable name="zaloha" select="$typkod = '388'"/>              <!-- daňový doklad k prijatej platbe -->
    <xsl:variable name="sg">
      <xsl:choose><xsl:when test="$dobropis">-1</xsl:when><xsl:otherwise>1</xsl:otherwise></xsl:choose>
    </xsl:variable>
    <xsl:variable name="typ">
      <xsl:choose>
        <xsl:when test="$druh = 'OF'">100</xsl:when>
        <xsl:when test="$druh = 'OD'">120</xsl:when>
        <xsl:when test="$druh = 'DD'">150</xsl:when>
        <xsl:otherwise>130</xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="rad">
      <xsl:choose>
        <xsl:when test="$druh = 'OF'"><xsl:value-of select="$rad-of"/></xsl:when>
        <xsl:when test="$druh = 'OD'"><xsl:value-of select="$rad-od"/></xsl:when>
        <xsl:when test="$druh = 'DD'"><xsl:value-of select="$rad-dd"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$rad-df"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>

    <xsl:variable name="cislo" select="normalize-space(cbc:ID)"/>
    <xsl:variable name="d-vyst" select="cbc:IssueDate"/>
    <xsl:variable name="d-splat">
      <xsl:choose>
        <xsl:when test="cbc:DueDate"><xsl:value-of select="cbc:DueDate"/></xsl:when>
        <xsl:when test="cac:PaymentMeans/cbc:PaymentDueDate"><xsl:value-of select="cac:PaymentMeans/cbc:PaymentDueDate"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="cbc:IssueDate"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="d-duzp">
      <xsl:choose>
        <xsl:when test="cbc:TaxPointDate"><xsl:value-of select="cbc:TaxPointDate"/></xsl:when>
        <xsl:when test="cac:Delivery/cbc:ActualDeliveryDate"><xsl:value-of select="cac:Delivery/cbc:ActualDeliveryDate"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="cbc:IssueDate"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="dni">
      <xsl:call-template name="dni-medzi">
        <xsl:with-param name="od" select="$d-vyst"/><xsl:with-param name="do" select="$d-splat"/>
      </xsl:call-template>
    </xsl:variable>

    <!-- ===== sumy podľa kategórií DPH (z TaxSubtotal) ===== -->
    <xsl:variable name="st" select="cac:TaxTotal[cac:TaxSubtotal][1]/cac:TaxSubtotal"/>
    <xsl:variable name="sS" select="$st[cac:TaxCategory/cbc:ID = 'S']"/>
    <xsl:variable name="z23" select="sum($sS[number(cac:TaxCategory/cbc:Percent) = 23]/cbc:TaxableAmount)"/>
    <xsl:variable name="d23" select="sum($sS[number(cac:TaxCategory/cbc:Percent) = 23]/cbc:TaxAmount)"/>
    <xsl:variable name="z19" select="sum($sS[number(cac:TaxCategory/cbc:Percent) = 19]/cbc:TaxableAmount)"/>
    <xsl:variable name="d19" select="sum($sS[number(cac:TaxCategory/cbc:Percent) = 19]/cbc:TaxAmount)"/>
    <xsl:variable name="z5"  select="sum($sS[number(cac:TaxCategory/cbc:Percent) = 5]/cbc:TaxableAmount)"/>
    <xsl:variable name="d5"  select="sum($sS[number(cac:TaxCategory/cbc:Percent) = 5]/cbc:TaxAmount)"/>
    <xsl:variable name="zAE" select="sum($st[cac:TaxCategory/cbc:ID = 'AE']/cbc:TaxableAmount)"/>   <!-- prenesenie daňovej povinnosti -->
    <xsl:variable name="zK"  select="sum($st[cac:TaxCategory/cbc:ID = 'K']/cbc:TaxableAmount)"/>    <!-- dodanie tovaru v rámci EÚ -->
    <xsl:variable name="zG"  select="sum($st[cac:TaxCategory/cbc:ID = 'G']/cbc:TaxableAmount)"/>    <!-- vývoz -->
    <xsl:variable name="zE"  select="sum($st[cac:TaxCategory/cbc:ID = 'E']/cbc:TaxableAmount)"/>    <!-- oslobodené -->
    <xsl:variable name="zOZ" select="sum($st[cac:TaxCategory/cbc:ID = 'O' or cac:TaxCategory/cbc:ID = 'Z']/cbc:TaxableAmount)"/>
    <!-- daň, ktorú si pri prenesení / nadobudnutí z EÚ vypočíta príjemca -->
    <xsl:variable name="dAE" select="round($zAE * number($prenos-sadzba)) div 100"/>
    <xsl:variable name="dK"  select="round($zK * number($prenos-sadzba)) div 100"/>
    <xsl:variable name="spolu" select="number(cac:LegalMonetaryTotal/cbc:TaxInclusiveAmount)"/>
    <xsl:variable name="preddavok" select="number(concat('0', cac:LegalMonetaryTotal/cbc:PrepaidAmount))"/>

    <!-- odpočet zdaneného preddavku na konečnej faktúre: záporné riadky s odkazom na doklad k platbe (FS FAQ príklad 38) -->
    <xsl:variable name="ma-odpocet" select="not($oprava) and not($zaloha) and cac:BillingReference"/>
    <xsl:variable name="lin" select="cac:InvoiceLine[$ma-odpocet][number(cbc:LineExtensionAmount) &lt; 0 and cac:Item/cac:ClassifiedTaxCategory/cbc:ID = 'S']"/>
    <xsl:variable name="o23" select="-sum($lin[number(cac:Item/cac:ClassifiedTaxCategory/cbc:Percent) = 23]/cbc:LineExtensionAmount)"/>
    <xsl:variable name="o19" select="-sum($lin[number(cac:Item/cac:ClassifiedTaxCategory/cbc:Percent) = 19]/cbc:LineExtensionAmount)"/>
    <xsl:variable name="o5"  select="-sum($lin[number(cac:Item/cac:ClassifiedTaxCategory/cbc:Percent) = 5]/cbc:LineExtensionAmount)"/>

    <xsl:variable name="p-nazov">
      <xsl:choose>
        <xsl:when test="$partner/cac:PartyLegalEntity/cbc:RegistrationName"><xsl:value-of select="normalize-space($partner/cac:PartyLegalEntity/cbc:RegistrationName)"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="normalize-space($partner/cac:PartyName/cbc:Name)"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="p-ico"><xsl:call-template name="ico"><xsl:with-param name="p" select="$partner"/></xsl:call-template></xsl:variable>
    <xsl:variable name="p-icdph" select="normalize-space($partner/cac:PartyTaxScheme[cac:TaxScheme/cbc:ID = 'VAT']/cbc:CompanyID)"/>
    <xsl:variable name="p-dic">
      <xsl:choose>
        <xsl:when test="$partner/cbc:EndpointID[@schemeID = '0245']"><xsl:value-of select="normalize-space($partner/cbc:EndpointID)"/></xsl:when>
        <xsl:when test="string-length($p-icdph) &gt; 2"><xsl:value-of select="substring($p-icdph, 3)"/></xsl:when>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="p-krajina">
      <xsl:choose>
        <xsl:when test="string-length($p-icdph) &gt; 2"><xsl:value-of select="substring($p-icdph, 1, 2)"/></xsl:when>
        <xsl:when test="$partner/cac:PostalAddress/cac:Country/cbc:IdentificationCode"><xsl:value-of select="$partner/cac:PostalAddress/cac:Country/cbc:IdentificationCode"/></xsl:when>
        <xsl:otherwise>SK</xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="tuzemsky" select="$p-krajina = 'SK'"/>

    <!-- KV DPH -->
    <xsl:variable name="kv-s">              <!-- riadky s DPH (kategória S) -->
      <xsl:choose>
        <xsl:when test="$oprava and $vydany">C1</xsl:when>
        <xsl:when test="$oprava">C2</xsl:when>
        <xsl:when test="$vydany and $p-icdph != ''">A1</xsl:when>
        <xsl:when test="$vydany">D2</xsl:when>
        <xsl:otherwise>B2</xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="kv-pren">           <!-- prijaté plnenie, daň platí príjemca (AE, K) -->
      <xsl:choose><xsl:when test="$oprava">C2</xsl:when><xsl:otherwise>B1</xsl:otherwise></xsl:choose>
    </xsl:variable>

    <xsl:variable name="vs">
      <xsl:choose>
        <xsl:when test="cac:PaymentMeans/cbc:PaymentID"><xsl:value-of select="translate(normalize-space(cac:PaymentMeans/cbc:PaymentID[1]), ' ', '')"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$cislo"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="iban" select="translate(normalize-space(cac:PaymentMeans/cac:PayeeFinancialAccount/cbc:ID[1]), ' ', '')"/>
    <xsl:variable name="povodna" select="normalize-space(cac:BillingReference[1]/cac:InvoiceDocumentReference/cbc:ID)"/>
    <xsl:variable name="text">
      <xsl:choose>
        <xsl:when test="cbc:Note"><xsl:value-of select="substring(normalize-space(cbc:Note[1]), 1, 100)"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="substring(normalize-space((cac:InvoiceLine | cac:CreditNoteLine)[1]/cac:Item/cbc:Name), 1, 100)"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <!-- R01 stĺpec 24: plnenia oslobodené / s prenesením (vydané); 25: mimo DPH a základ samozdanenia (prijaté) -->
    <xsl:variable name="h24">
      <xsl:choose><xsl:when test="$vydany"><xsl:value-of select="$zAE + $zK + $zG + $zE"/></xsl:when><xsl:otherwise>0</xsl:otherwise></xsl:choose>
    </xsl:variable>
    <xsl:variable name="h25">
      <xsl:choose><xsl:when test="$vydany"><xsl:value-of select="$zOZ"/></xsl:when><xsl:otherwise><xsl:value-of select="$zOZ + $zE + $zAE + $zK"/></xsl:otherwise></xsl:choose>
    </xsl:variable>

    <!-- ===== R01 (73 stĺpcov, index 0..72) ===== -->
    <xsl:value-of select="concat(
      'R01', $T,
      $typ, $T,
      $rad, $T, $rad, $T,
      $T,
      $cislo, $T,
      $p-nazov, $T, $p-ico, $T, $p-dic, $T)"/>     <!-- 6,7,8 -->
    <xsl:call-template name="datum"><xsl:with-param name="d" select="$d-vyst"/></xsl:call-template><xsl:value-of select="$T"/>   <!-- 9 vystavenie -->
    <xsl:if test="not($vydany)"><xsl:call-template name="datum"><xsl:with-param name="d" select="$d-vyst"/></xsl:call-template></xsl:if><xsl:value-of select="$T"/> <!-- 10 prijatie -->
    <xsl:call-template name="datum"><xsl:with-param name="d" select="$d-splat"/></xsl:call-template><xsl:value-of select="$T"/>  <!-- 11 splatnosť -->
    <xsl:call-template name="datum"><xsl:with-param name="d" select="$d-duzp"/></xsl:call-template><xsl:value-of select="$T"/>   <!-- 12 DUZP -->
    <xsl:call-template name="datum"><xsl:with-param name="d" select="$d-duzp"/></xsl:call-template><xsl:value-of select="$T"/>   <!-- 13 dátum účtovania/odpočtu -->
    <xsl:value-of select="concat(
      'EUR', $T, '1', $T, '1', $T,
      number($vydany), $T)"/>                      <!-- 17 (OF=1, DF=0 podľa vzoru) -->
    <xsl:call-template name="suma"><xsl:with-param name="v" select="$spolu"/></xsl:call-template><xsl:value-of select="$T"/>    <!-- 18 suma v mene -->
    <xsl:call-template name="suma"><xsl:with-param name="v" select="$spolu"/></xsl:call-template><xsl:value-of select="$T"/>    <!-- 19 suma EUR -->
    <xsl:value-of select="concat('19', $T, '23', $T)"/>                                                                          <!-- 20,21 sadzby -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$z19"/></xsl:call-template><xsl:value-of select="$T"/>     <!-- 22 základ 19 -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$z23"/></xsl:call-template><xsl:value-of select="$T"/>     <!-- 23 základ 23 -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$h24"/></xsl:call-template><xsl:value-of select="$T"/>     <!-- 24 oslobodené / prenesenie -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$h25"/></xsl:call-template><xsl:value-of select="$T"/>     <!-- 25 mimo DPH -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$d19"/></xsl:call-template><xsl:value-of select="$T"/>     <!-- 26 DPH 19 -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$d23"/></xsl:call-template><xsl:value-of select="$T"/>     <!-- 27 DPH 23 -->
    <xsl:value-of select="concat(
      '0.0000', $T,
      $vystavil, $T,
      $T, $T, $T, $T, $T, $T,
      $T,
      $T,
      '00:00:00', $T, $T,
      $text, $T,
      $dni, $T, $T,
      $p-krajina, $T, $p-dic, $T,
      '0.0000', $T, '0', $T,
      'X', $T, $NED, $T, 'X', $T, '0', $T, 'X', $T, $NED, $T,
      $cislo, $T,
      $povodna, $T, $T,
      '/', $T, '0', $T, $T, $T,
      '0', $T, substring($iban, 1, number(not($vydany)) * string-length($iban)), $T, '0', $T,
      $T, $T, $T,
      '0', $T, '0', $T, '5', $T)"/>                <!-- 66,67,68 sadzba 5 -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$z5"/></xsl:call-template><xsl:value-of select="$T"/>      <!-- 69 základ 5 -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$d5"/></xsl:call-template>                                <!-- 70 DPH 5 -->
    <xsl:value-of select="concat($T, '0', $T, '0', $NL)"/>                                                                       <!-- 71,72 -->

    <!-- ===== R02 účtovné zápisy ===== -->
    <!-- 1) saldokonto (typ sumy S): faktúra/ťarchopis/doklad k platbe kladne na MD 311 / DAL 321; dobropis na opačnej strane (vzor OMEGA) -->
    <xsl:choose>
      <xsl:when test="$druh = 'OD'">
        <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-odb"/><xsl:with-param name="dala" select="$an-odb"/>
          <xsl:with-param name="suma" select="$spolu"/><xsl:with-param name="text" select="$p-nazov"/><xsl:with-param name="typ" select="'S'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      </xsl:when>
      <xsl:when test="$vydany">
        <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-odb"/><xsl:with-param name="mda" select="$an-odb"/>
          <xsl:with-param name="suma" select="$spolu"/><xsl:with-param name="text" select="$p-nazov"/><xsl:with-param name="typ" select="'S'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      </xsl:when>
      <xsl:when test="$druh = 'DD'">
        <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-dod"/><xsl:with-param name="mda" select="$an-dod"/>
          <xsl:with-param name="suma" select="$spolu"/><xsl:with-param name="text" select="$p-nazov"/><xsl:with-param name="typ" select="'S'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      </xsl:when>
      <xsl:otherwise>
        <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-dod"/><xsl:with-param name="dala" select="$an-dod"/>
          <xsl:with-param name="suma" select="$spolu"/><xsl:with-param name="text" select="$p-nazov"/><xsl:with-param name="typ" select="'S'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      </xsl:otherwise>
    </xsl:choose>

    <!-- 2) kategória S: základ + DPH po sadzbách
         vydané: 23 % 03/04, 19 % 01/02, 5 % 01a/02a; opravy 2403/2504, 2401/2502, 2401a/2502a
         prijaté: 23 % bA/19bA, 19 % A/18A, 5 % aA/18aA; opravy bAo/28bAo, Ao/28Ao, aAo/28aAo
         doklad k prijatej platbe (388): základ na účet preddavkov 324/314 (vzor OMEGA) -->
    <xsl:variable name="u-zaklad">
      <xsl:choose>
        <xsl:when test="$zaloha and $vydany"><xsl:value-of select="$ucet-zal-prij"/></xsl:when>
        <xsl:when test="$zaloha"><xsl:value-of select="$ucet-zal-posk"/></xsl:when>
        <xsl:when test="$vydany"><xsl:value-of select="$ucet-vynos"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$ucet-naklad"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="a-zaklad">
      <xsl:choose>
        <xsl:when test="$zaloha and $vydany"><xsl:value-of select="$an-zal-prij-dph"/></xsl:when>
        <xsl:when test="$zaloha"><xsl:value-of select="$an-zal-posk-dph"/></xsl:when>
        <xsl:when test="$vydany"><xsl:value-of select="$an-vynos"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$an-naklad"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:call-template name="sadzba">
      <xsl:with-param name="vydany" select="$vydany"/><xsl:with-param name="oprava" select="$oprava"/><xsl:with-param name="sg" select="$sg"/>
      <xsl:with-param name="u" select="$u-zaklad"/><xsl:with-param name="ua" select="$a-zaklad"/><xsl:with-param name="odp" select="$o23"/>
      <xsl:with-param name="z" select="$z23"/><xsl:with-param name="d" select="$d23"/><xsl:with-param name="txt" select="$text"/><xsl:with-param name="pct" select="'23'"/><xsl:with-param name="kv" select="$kv-s"/>
      <xsl:with-param name="t" select="'03|04|2403|2504|bA|19bA|bAo|28bAo'"/>
      <xsl:with-param name="an-out" select="$an-dph-out-23"/><xsl:with-param name="an-in" select="$an-dph-in-23"/>
    </xsl:call-template>
    <xsl:call-template name="sadzba">
      <xsl:with-param name="vydany" select="$vydany"/><xsl:with-param name="oprava" select="$oprava"/><xsl:with-param name="sg" select="$sg"/>
      <xsl:with-param name="u" select="$u-zaklad"/><xsl:with-param name="ua" select="$a-zaklad"/><xsl:with-param name="odp" select="$o19"/>
      <xsl:with-param name="z" select="$z19"/><xsl:with-param name="d" select="$d19"/><xsl:with-param name="txt" select="$text"/><xsl:with-param name="pct" select="'19'"/><xsl:with-param name="kv" select="$kv-s"/>
      <xsl:with-param name="t" select="'01|02|2401|2502|A|18A|Ao|28Ao'"/>
      <xsl:with-param name="an-out" select="$an-dph-out-19"/><xsl:with-param name="an-in" select="$an-dph-in-19"/>
    </xsl:call-template>
    <xsl:call-template name="sadzba">
      <xsl:with-param name="vydany" select="$vydany"/><xsl:with-param name="oprava" select="$oprava"/><xsl:with-param name="sg" select="$sg"/>
      <xsl:with-param name="u" select="$u-zaklad"/><xsl:with-param name="ua" select="$a-zaklad"/><xsl:with-param name="odp" select="$o5"/>
      <xsl:with-param name="z" select="$z5"/><xsl:with-param name="d" select="$d5"/><xsl:with-param name="txt" select="$text"/><xsl:with-param name="pct" select="'5'"/><xsl:with-param name="kv" select="$kv-s"/>
      <xsl:with-param name="t" select="'01a|02a|2401a|2502a|aA|18aA|aAo|28aAo'"/>
      <xsl:with-param name="an-out" select="$an-dph-out-5"/><xsl:with-param name="an-in" select="$an-dph-in-5"/>
    </xsl:call-template>

    <!-- 3) vydané plnenia bez DPH: AE tuzemsko OA2 (KV A2) / opr. OC1 (C1); AE do zahraničia Osv; K 14/14o; G 15t/15o; E 13/13o -->
    <xsl:if test="$vydany">
      <xsl:variable name="t-ae">
        <xsl:choose>
          <xsl:when test="not($tuzemsky)">Osv</xsl:when>
          <xsl:when test="$oprava">OC1</xsl:when>
          <xsl:otherwise>OA2</xsl:otherwise>
        </xsl:choose>
      </xsl:variable>
      <xsl:variable name="kv-ae">
        <xsl:choose>
          <xsl:when test="not($tuzemsky)">X</xsl:when>
          <xsl:when test="$oprava">C1</xsl:when>
          <xsl:otherwise>A2</xsl:otherwise>
        </xsl:choose>
      </xsl:variable>
      <xsl:call-template name="vynos-bez-dph"><xsl:with-param name="z" select="$zAE"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/>
        <xsl:with-param name="typ" select="$t-ae"/><xsl:with-param name="kv" select="$kv-ae"/></xsl:call-template>
      <xsl:call-template name="vynos-bez-dph"><xsl:with-param name="z" select="$zK"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/>
        <xsl:with-param name="typ" select="substring('14 14o', 1 + 3 * number($oprava), 3 - number(not($oprava)))"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      <xsl:call-template name="vynos-bez-dph"><xsl:with-param name="z" select="$zG"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/>
        <xsl:with-param name="typ" select="substring('15t15o', 1 + 3 * number($oprava), 3)"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      <xsl:call-template name="vynos-bez-dph"><xsl:with-param name="z" select="$zE"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/>
        <xsl:with-param name="typ" select="substring('13 13o', 1 + 3 * number($oprava), 3 - number(not($oprava)))"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      <xsl:call-template name="vynos-bez-dph"><xsl:with-param name="z" select="$zOZ"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/>
        <xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
    </xsl:if>

    <!-- 4) prijaté plnenia: bez DPH (E, O, Z) -> V; AE a K -> samozdanenie (vzor OMEGA: DF tuzemské samozdanenie, zDF tovar z EÚ) -->
    <xsl:if test="not($vydany)">
      <xsl:if test="$zOZ + $zE != 0">
        <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-naklad"/><xsl:with-param name="mda" select="$an-naklad"/>
          <xsl:with-param name="suma" select="$sg * ($zOZ + $zE)"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      </xsl:if>
      <!-- kódy podľa sadzby príjemcu ($prenos-sadzba): 23 % / 19 % / 5 % -->
      <xsl:variable name="i" select="1 + number($prenos-sadzba = 19) + 2 * number($prenos-sadzba = 5)"/>
      <xsl:call-template name="samozdanenie">
        <xsl:with-param name="z" select="$zAE"/><xsl:with-param name="d" select="$dAE"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="kv" select="$kv-pren"/>
        <xsl:with-param name="nazov" select="'Prenesenie daňovej povinnosti §69'"/>
        <xsl:with-param name="i" select="$i"/><xsl:with-param name="oprava" select="$oprava"/>
        <xsl:with-param name="an-out" select="$an-ae-out"/><xsl:with-param name="an-in" select="$an-ae-in"/>
      </xsl:call-template>
      <xsl:call-template name="samozdanenie">
        <xsl:with-param name="z" select="$zK"/><xsl:with-param name="d" select="$dK"/><xsl:with-param name="sg" select="$sg"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="kv" select="$kv-pren"/>
        <xsl:with-param name="nazov" select="'Nadobudnutie tovaru z EÚ'"/>
        <xsl:with-param name="i" select="$i"/><xsl:with-param name="oprava" select="$oprava"/>
        <xsl:with-param name="an-out" select="$an-eu-out"/><xsl:with-param name="an-in" select="$an-eu-in"/>
        <xsl:with-param name="eu" select="true()"/>
      </xsl:call-template>
    </xsl:if>

    <!-- 5) preddavky (typ sumy P):
         388 daňový doklad k prijatej platbe: vydaný MD 324.100 / DAL 311, prijatý MD 321 / DAL 314.100 (vzor OMEGA)
         konečná faktúra s nezdaneným preddavkom (PrepaidAmount): rovnaké zúčtovanie na sumu preddavku -->
    <xsl:variable name="p-suma">
      <xsl:choose>
        <xsl:when test="$zaloha"><xsl:value-of select="$spolu"/></xsl:when>
        <xsl:when test="not($oprava)"><xsl:value-of select="$preddavok"/></xsl:when>
        <xsl:otherwise>0</xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:if test="number($p-suma) != 0">
      <xsl:choose>
        <xsl:when test="$vydany">
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-zal-prij"/><xsl:with-param name="mda" select="$an-zal-prij"/>
            <xsl:with-param name="dal" select="$ucet-odb"/><xsl:with-param name="dala" select="$an-odb"/>
            <xsl:with-param name="suma" select="$p-suma"/><xsl:with-param name="text" select="'Vyúčtovanie preddavku'"/><xsl:with-param name="typ" select="'P'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-dod"/><xsl:with-param name="mda" select="$an-dod"/>
            <xsl:with-param name="dal" select="$ucet-zal-posk"/><xsl:with-param name="dala" select="$an-zal-posk"/>
            <xsl:with-param name="suma" select="$p-suma"/><xsl:with-param name="text" select="'Vyúčtovanie preddavku'"/><xsl:with-param name="typ" select="'P'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:if>
  </xsl:template>

  <!-- základ + DPH jednej sadzby kategórie S; t = 'out|outDPH|outOpr|outOprDPH|in|inDPH|inOpr|inOprDPH'
       odp = odpočet zdaneného preddavku (kladné číslo): náklad/výnos sa zaúčtuje v plnej výške a odpočet na účet preddavku -->
  <xsl:template name="sadzba">
    <xsl:param name="vydany"/><xsl:param name="oprava"/><xsl:param name="sg"/><xsl:param name="u"/><xsl:param name="ua"/><xsl:param name="odp" select="0"/>
    <xsl:param name="z"/><xsl:param name="d"/><xsl:param name="txt"/><xsl:param name="pct"/><xsl:param name="kv"/><xsl:param name="t"/>
    <xsl:param name="an-out"/><xsl:param name="an-in"/>
    <xsl:if test="$z != 0 or $d != 0">
      <xsl:variable name="k" select="1 + 2 * number($oprava) + 4 * number(not($vydany))"/>
      <xsl:variable name="tz"><xsl:call-template name="pole"><xsl:with-param name="s" select="$t"/><xsl:with-param name="n" select="$k"/></xsl:call-template></xsl:variable>
      <xsl:variable name="td"><xsl:call-template name="pole"><xsl:with-param name="s" select="$t"/><xsl:with-param name="n" select="$k + 1"/></xsl:call-template></xsl:variable>
      <xsl:variable name="dtxt" select="concat('DPH ', $pct, ' %')"/>
      <xsl:choose>
        <xsl:when test="$vydany">
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$u"/><xsl:with-param name="dala" select="$ua"/>
            <xsl:with-param name="suma" select="$sg * ($z + $odp)"/><xsl:with-param name="text" select="$txt"/><xsl:with-param name="typ" select="$tz"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          <xsl:if test="$odp != 0">
            <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-zal-prij"/><xsl:with-param name="dala" select="$an-zal-prij-dph"/>
              <xsl:with-param name="suma" select="-$odp"/><xsl:with-param name="text" select="'Odpočet preddavku'"/><xsl:with-param name="typ" select="$tz"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          </xsl:if>
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-dph"/><xsl:with-param name="dala" select="$an-out"/>
            <xsl:with-param name="suma" select="$sg * $d"/><xsl:with-param name="text" select="$dtxt"/><xsl:with-param name="typ" select="$td"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$u"/><xsl:with-param name="mda" select="$ua"/>
            <xsl:with-param name="suma" select="$sg * ($z + $odp)"/><xsl:with-param name="text" select="$txt"/><xsl:with-param name="typ" select="$tz"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          <xsl:if test="$odp != 0">
            <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-zal-posk"/><xsl:with-param name="mda" select="$an-zal-posk-dph"/>
              <xsl:with-param name="suma" select="-$odp"/><xsl:with-param name="text" select="'Odpočet preddavku'"/><xsl:with-param name="typ" select="$tz"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          </xsl:if>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-dph"/><xsl:with-param name="mda" select="$an-in"/>
            <xsl:with-param name="suma" select="$sg * $d"/><xsl:with-param name="text" select="$dtxt"/><xsl:with-param name="typ" select="$td"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:if>
  </xsl:template>

  <!-- vydané plnenie bez DPH: DAL výnos s daným typom sumy -->
  <xsl:template name="vynos-bez-dph">
    <xsl:param name="z"/><xsl:param name="sg"/><xsl:param name="text"/><xsl:param name="typ"/><xsl:param name="kv"/>
    <xsl:if test="$z != 0">
      <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-vynos"/><xsl:with-param name="dala" select="$an-vynos"/>
        <xsl:with-param name="suma" select="$sg * $z"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="$typ"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
    </xsl:if>
  </xsl:template>

  <!-- samozdanenie príjemcu (AE prenesenie §69, K nadobudnutie z EÚ):
       náklad (V), základ + daň na výstupe (bez účtu / DAL 343), základ + odpočet (bez účtu / MD 343) -->
  <xsl:template name="samozdanenie">
    <xsl:param name="z"/><xsl:param name="d"/><xsl:param name="sg"/><xsl:param name="text"/><xsl:param name="kv"/><xsl:param name="nazov"/>
    <xsl:param name="i"/><xsl:param name="oprava"/><xsl:param name="an-out"/><xsl:param name="an-in"/><xsl:param name="eu" select="false()"/>
    <xsl:if test="$z != 0">
      <!-- tabuľka kódov: riadok = sadzba (23/19/5), stĺpce = výstup základ, výstup DPH, odpočet základ, odpočet DPH, to isté pre opravy -->
      <xsl:variable name="tab">
        <xsl:choose>
          <xsl:when test="$eu and $i = 1">07|08|bC|19bC|2407|2508|bCo|28bCo</xsl:when>
          <xsl:when test="$eu and $i = 2">05|06|C|18C|2405|2506|Co|28Co</xsl:when>
          <xsl:when test="$eu">05a|06a|aC|18aC|2405a|2506a|aCo|28aCo</xsl:when>
          <xsl:when test="$i = 1">09b|10b|bB|19bB|2409b|2510b|bBo|28bBo</xsl:when>
          <xsl:when test="$i = 2">09|10|B|18B|2409|2510|Bo|28Bo</xsl:when>
          <xsl:otherwise>09a|10a|aB|18aB|2409a|2510a|aBo|28aBo</xsl:otherwise>
        </xsl:choose>
      </xsl:variable>
      <xsl:variable name="o" select="4 * number($oprava)"/>
      <xsl:variable name="t1"><xsl:call-template name="pole"><xsl:with-param name="s" select="$tab"/><xsl:with-param name="n" select="$o + 1"/></xsl:call-template></xsl:variable>
      <xsl:variable name="t2"><xsl:call-template name="pole"><xsl:with-param name="s" select="$tab"/><xsl:with-param name="n" select="$o + 2"/></xsl:call-template></xsl:variable>
      <xsl:variable name="t3"><xsl:call-template name="pole"><xsl:with-param name="s" select="$tab"/><xsl:with-param name="n" select="$o + 3"/></xsl:call-template></xsl:variable>
      <xsl:variable name="t4"><xsl:call-template name="pole"><xsl:with-param name="s" select="$tab"/><xsl:with-param name="n" select="$o + 4"/></xsl:call-template></xsl:variable>
      <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-naklad"/><xsl:with-param name="mda" select="$an-naklad"/>
        <xsl:with-param name="suma" select="$sg * $z"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
      <xsl:call-template name="r02">
        <xsl:with-param name="suma" select="$sg * $z"/><xsl:with-param name="text" select="concat($nazov, ' - základ')"/><xsl:with-param name="typ" select="$t1"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
      <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-dph"/><xsl:with-param name="dala" select="$an-out"/>
        <xsl:with-param name="suma" select="$sg * $d"/><xsl:with-param name="text" select="concat($nazov, ' - DPH')"/><xsl:with-param name="typ" select="$t2"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
      <xsl:call-template name="r02">
        <xsl:with-param name="suma" select="$sg * $z"/><xsl:with-param name="text" select="'Odpočítanie dane - základ'"/><xsl:with-param name="typ" select="$t3"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
      <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-dph"/><xsl:with-param name="mda" select="$an-in"/>
        <xsl:with-param name="suma" select="$sg * $d"/><xsl:with-param name="text" select="'Odpočítanie dane - DPH'"/><xsl:with-param name="typ" select="$t4"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
    </xsl:if>
  </xsl:template>

  <!-- n-tá položka (od 1) reťazca oddeleného znakom | -->
  <xsl:template name="pole">
    <xsl:param name="s"/><xsl:param name="n"/>
    <xsl:choose>
      <xsl:when test="$n &lt;= 1">
        <xsl:choose>
          <xsl:when test="contains($s, '|')"><xsl:value-of select="substring-before($s, '|')"/></xsl:when>
          <xsl:otherwise><xsl:value-of select="$s"/></xsl:otherwise>
        </xsl:choose>
      </xsl:when>
      <xsl:otherwise>
        <xsl:call-template name="pole"><xsl:with-param name="s" select="substring-after($s, '|')"/><xsl:with-param name="n" select="$n - 1"/></xsl:call-template>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <!-- R02 účtovný zápis, 33 stĺpcov (index 0..32) -->
  <xsl:template name="r02">
    <xsl:param name="md" select="''"/><xsl:param name="mda" select="''"/>
    <xsl:param name="dal" select="''"/><xsl:param name="dala" select="''"/>
    <xsl:param name="suma"/><xsl:param name="text"/><xsl:param name="typ"/><xsl:param name="kv"/>
    <xsl:variable name="s"><xsl:call-template name="suma"><xsl:with-param name="v" select="$suma"/></xsl:call-template></xsl:variable>
    <xsl:value-of select="concat(
      'R02', $T, '0', $T,
      $md, $T, $mda, $T, $dal, $T, $dala, $T,
      $s, $T, $s, $T,
      substring($text, 1, 100), $T, $typ, $T,
      $T, $T,
      'X', $T, $NED, $T, 'X', $T, $NED, $T, 'X', $T, $NED, $T, 'X', $T, $NED, $T,
      $T, $T, $T, $T, $T,
      $kv, $T,
      $T, $T, $T,
      '0.0000', $T, '0', $T, $T,
      $NL)"/>                                       <!-- 32 -->
  </xsl:template>

  <!-- ===== POMOCNÉ ===== -->
  <xsl:template name="ico">
    <xsl:param name="p"/>
    <xsl:choose>
      <xsl:when test="$p/cac:PartyIdentification/cbc:ID[@schemeID = '0158']"><xsl:value-of select="normalize-space($p/cac:PartyIdentification/cbc:ID[@schemeID = '0158'])"/></xsl:when>
      <xsl:when test="$p/cac:PartyLegalEntity/cbc:CompanyID"><xsl:value-of select="normalize-space($p/cac:PartyLegalEntity/cbc:CompanyID)"/></xsl:when>
      <xsl:otherwise><xsl:value-of select="normalize-space($p/cac:PartyIdentification/cbc:ID)"/></xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <!-- YYYY-MM-DD -> DD.MM.YYYY -->
  <xsl:template name="datum">
    <xsl:param name="d"/>
    <xsl:if test="string-length($d) &gt;= 10">
      <xsl:value-of select="concat(substring($d, 9, 2), '.', substring($d, 6, 2), '.', substring($d, 1, 4))"/>
    </xsl:if>
  </xsl:template>

  <!-- suma: max. 2 desatinné miesta, bodka, bez núl na konci (napr. 348.59, 950, -50) -->
  <xsl:template name="suma">
    <xsl:param name="v"/>
    <xsl:value-of select="round(number($v) * 100) div 100"/>
  </xsl:template>
  <!-- suma v hlavičke: 0 sa píše ako 0.0000 (vzor OMEGA) -->
  <xsl:template name="suma4">
    <xsl:param name="v"/>
    <xsl:choose>
      <xsl:when test="number($v) = 0">0.0000</xsl:when>
      <xsl:otherwise><xsl:value-of select="round(number($v) * 100) div 100"/></xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <!-- počet dní medzi dvoma dátumami YYYY-MM-DD (Julian Day Number) -->
  <xsl:template name="jdn">
    <xsl:param name="d"/>
    <xsl:variable name="y" select="number(substring($d, 1, 4))"/>
    <xsl:variable name="m" select="number(substring($d, 6, 2))"/>
    <xsl:variable name="day" select="number(substring($d, 9, 2))"/>
    <xsl:variable name="a" select="floor((14 - $m) div 12)"/>
    <xsl:variable name="yy" select="$y + 4800 - $a"/>
    <xsl:variable name="mm" select="$m + 12 * $a - 3"/>
    <xsl:value-of select="$day + floor((153 * $mm + 2) div 5) + 365 * $yy + floor($yy div 4) - floor($yy div 100) + floor($yy div 400) - 32045"/>
  </xsl:template>
  <xsl:template name="dni-medzi">
    <xsl:param name="od"/><xsl:param name="do"/>
    <xsl:variable name="a"><xsl:call-template name="jdn"><xsl:with-param name="d" select="$od"/></xsl:call-template></xsl:variable>
    <xsl:variable name="b"><xsl:call-template name="jdn"><xsl:with-param name="d" select="$do"/></xsl:call-template></xsl:variable>
    <xsl:value-of select="number($b) - number($a)"/>
  </xsl:template>

</xsl:stylesheet>
