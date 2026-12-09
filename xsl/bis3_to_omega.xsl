<?xml version="1.0" encoding="UTF-8"?>
<!--
  bis3_to_omega.xsl  (XSLT 1.0)
  Peppol BIS Billing 3.0 (UBL Invoice / CreditNote)  ->  KROS OMEGA import
  "Import z textového súboru", typ údajov T00 = účtovné doklady (EUD).

  Štruktúra riadkov odvodená z exportu OMEGA (Fakturacia.2021.txt, 2026):
    R00 <TAB> T00
    R01  hlavička dokladu, 73 stĺpcov
    R02  účtovný zápis,     33 stĺpcov
  Výstup: text, TAB oddeľovač, CRLF, kódovanie windows-1250.

  Podporované:  vydaná faktúra (OF, typ 100), vydaný dobropis (OD, typ 120),
                prijatá faktúra (DF, typ 130), prijatý dobropis (DD, typ 150), sadzby DPH 23 / 19 / 5 % (kategória S), mena EUR.
  Bez DPH (O nepodlieha, E oslobodené, Z 0 %) -> typ sumy V.
  Preskočené (xsl:message): iná mena ako EUR, iné kategórie DPH (AE, K, G, L, M).

  Smer (vydaná / prijatá) sa určí podľa IČO dodávateľa: ak = $moje-ico, je to vydaný doklad.
-->
<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:inv="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
    xmlns:cn="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2"
    xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
    xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"
    exclude-result-prefixes="inv cn cac cbc">

  <xsl:output method="text" encoding="windows-1250"/>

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
    <xsl:variable name="sup" select="cac:AccountingSupplierParty/cac:Party"/>
    <xsl:variable name="cus" select="cac:AccountingCustomerParty/cac:Party"/>
    <xsl:variable name="sup-ico">
      <xsl:call-template name="ico"><xsl:with-param name="p" select="$sup"/></xsl:call-template>
    </xsl:variable>
    <xsl:variable name="vydana" select="$moje-ico != '' and normalize-space($sup-ico) = normalize-space($moje-ico)"/>
    <xsl:variable name="mena" select="normalize-space(cbc:DocumentCurrencyCode)"/>
    <xsl:variable name="ine-dph" select="cac:TaxTotal/cac:TaxSubtotal[not(
        (cac:TaxCategory/cbc:ID = 'S' and (number(cac:TaxCategory/cbc:Percent) = 23 or number(cac:TaxCategory/cbc:Percent) = 19 or number(cac:TaxCategory/cbc:Percent) = 5))
        or ((cac:TaxCategory/cbc:ID = 'O' or cac:TaxCategory/cbc:ID = 'E' or cac:TaxCategory/cbc:ID = 'Z') and not(number(cbc:TaxAmount) != 0)))]"/>

    <xsl:choose>
      <xsl:when test="$moje-ico = ''">
        <xsl:message terminate="yes">Chýba parameter moje-ico (IČO vašej firmy).</xsl:message>
      </xsl:when>
      <xsl:when test="$mena != 'EUR'">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: mena <xsl:value-of select="$mena"/> (podporované len EUR).</xsl:message>
      </xsl:when>
      <xsl:when test="$ine-dph">
        <xsl:message>PRESKOČENÉ <xsl:value-of select="cbc:ID"/>: kategória DPH <xsl:value-of select="$ine-dph[1]/cac:TaxCategory/cbc:ID"/> <xsl:value-of select="$ine-dph[1]/cac:TaxCategory/cbc:Percent"/> % (podporované S 23/19/5 % a bez DPH O/E/Z).</xsl:message>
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
          <xsl:with-param name="partner" select="$sup[not($vydana)] | $cus[$vydana]"/>
        </xsl:call-template>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <!-- ===== DOKLAD ===== -->
  <xsl:template name="doklad">
    <xsl:param name="druh"/>
    <xsl:param name="partner"/>

    <xsl:variable name="vydany" select="$druh = 'OF' or $druh = 'OD'"/>
    <xsl:variable name="znam">
      <xsl:choose><xsl:when test="$druh = 'DD'">-1</xsl:when><xsl:otherwise>1</xsl:otherwise></xsl:choose>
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

    <xsl:variable name="st" select="cac:TaxTotal[cac:TaxSubtotal][1]/cac:TaxSubtotal"/>
    <xsl:variable name="z23" select="sum($st[number(cac:TaxCategory/cbc:Percent) = 23]/cbc:TaxableAmount)"/>
    <xsl:variable name="d23" select="sum($st[number(cac:TaxCategory/cbc:Percent) = 23]/cbc:TaxAmount)"/>
    <xsl:variable name="z19" select="sum($st[number(cac:TaxCategory/cbc:Percent) = 19]/cbc:TaxableAmount)"/>
    <xsl:variable name="d19" select="sum($st[number(cac:TaxCategory/cbc:Percent) = 19]/cbc:TaxAmount)"/>
    <xsl:variable name="z5"  select="sum($st[number(cac:TaxCategory/cbc:Percent) = 5]/cbc:TaxableAmount)"/>
    <xsl:variable name="d5"  select="sum($st[number(cac:TaxCategory/cbc:Percent) = 5]/cbc:TaxAmount)"/>
    <!-- bez DPH: O = nepodlieha (neplatiteľ), E = oslobodené, Z = 0 % -> typ sumy V (mimo DPH), stĺpec R01 25 -->
    <xsl:variable name="z0"  select="sum($st[cac:TaxCategory/cbc:ID = 'O' or cac:TaxCategory/cbc:ID = 'E' or cac:TaxCategory/cbc:ID = 'Z']/cbc:TaxableAmount)"/>
    <xsl:variable name="spolu" select="number(cac:LegalMonetaryTotal/cbc:TaxInclusiveAmount)"/>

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
        <xsl:otherwise><xsl:value-of select="$partner/cac:PostalAddress/cac:Country/cbc:IdentificationCode"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <!-- KV DPH: vydaná -> A1 (odberateľ s IČ DPH) / D2; prijatá -> B2; dobropis prijatý -> C2 -->
    <xsl:variable name="kv">
      <xsl:choose>
        <xsl:when test="$druh = 'DD'">C2</xsl:when>
        <xsl:when test="$druh = 'OD'">C1</xsl:when>
        <xsl:when test="$vydany and $p-icdph != ''">A1</xsl:when>
        <xsl:when test="$vydany">D2</xsl:when>
        <xsl:otherwise>B2</xsl:otherwise>
      </xsl:choose>
    </xsl:variable>

    <xsl:variable name="vs">
      <xsl:choose>
        <xsl:when test="cac:PaymentMeans/cbc:PaymentID"><xsl:value-of select="translate(normalize-space(cac:PaymentMeans/cbc:PaymentID[1]), ' ', '')"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$cislo"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="iban" select="translate(normalize-space(cac:PaymentMeans/cac:PayeeFinancialAccount/cbc:ID[1]), ' ', '')"/>
    <xsl:variable name="povodna" select="normalize-space(cac:BillingReference/cac:InvoiceDocumentReference/cbc:ID)"/>
    <xsl:variable name="text">
      <xsl:choose>
        <xsl:when test="cbc:Note"><xsl:value-of select="substring(normalize-space(cbc:Note[1]), 1, 100)"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="substring(normalize-space((cac:InvoiceLine | cac:CreditNoteLine)[1]/cac:Item/cbc:Name), 1, 100)"/></xsl:otherwise>
      </xsl:choose>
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
    <xsl:value-of select="concat('0.0000', $T)"/>                                                                               <!-- 24 oslobodené (dodanie do EÚ) -->
    <xsl:call-template name="suma4"><xsl:with-param name="v" select="$z0"/></xsl:call-template><xsl:value-of select="$T"/>      <!-- 25 mimo DPH -->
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
    <!-- saldokonto (typ sumy S) -->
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

    <!-- základ a DPH po sadzbách: vzor OMEGA
         výstup: 23 % 03/04, 19 % 01/02, 5 % 01a/02a  (DAL výnos, DAL 343.2xx)
         vstup:  23 % bA/19bA, 19 % A/18A, 5 % aA/18aA  (MD náklad, MD 343.0xx)
         prijatý dobropis: bAo/28bAo so zápornými sumami (vzor), 19/5 % Ao/28Ao, aAo/28aAo (odvodené, riadok 28 DP DPH)
         vydaný dobropis (vzor OMEGA): S na DAL 311 kladne; základ 2403/2401/2401a, DPH 2504/2502/2502a, DAL záporne, KV C1 -->
    <xsl:call-template name="sadzba">
      <xsl:with-param name="druh" select="$druh"/><xsl:with-param name="z" select="$z23"/><xsl:with-param name="d" select="$d23"/>
      <xsl:with-param name="txt" select="$text"/><xsl:with-param name="pct" select="'23'"/><xsl:with-param name="kv" select="$kv"/>
      <xsl:with-param name="tz-out" select="'03'"/><xsl:with-param name="td-out" select="'04'"/>
      <xsl:with-param name="tz-in" select="'bA'"/><xsl:with-param name="td-in" select="'19bA'"/>
      <xsl:with-param name="tz-cn" select="'bAo'"/><xsl:with-param name="td-cn" select="'28bAo'"/>
      <xsl:with-param name="tz-od" select="'2403'"/><xsl:with-param name="td-od" select="'2504'"/>
      <xsl:with-param name="an-out" select="$an-dph-out-23"/><xsl:with-param name="an-in" select="$an-dph-in-23"/>
    </xsl:call-template>
    <xsl:call-template name="sadzba">
      <xsl:with-param name="druh" select="$druh"/><xsl:with-param name="z" select="$z19"/><xsl:with-param name="d" select="$d19"/>
      <xsl:with-param name="txt" select="$text"/><xsl:with-param name="pct" select="'19'"/><xsl:with-param name="kv" select="$kv"/>
      <xsl:with-param name="tz-out" select="'01'"/><xsl:with-param name="td-out" select="'02'"/>
      <xsl:with-param name="tz-in" select="'A'"/><xsl:with-param name="td-in" select="'18A'"/>
      <xsl:with-param name="tz-cn" select="'Ao'"/><xsl:with-param name="td-cn" select="'28Ao'"/>
      <xsl:with-param name="tz-od" select="'2401'"/><xsl:with-param name="td-od" select="'2502'"/>
      <xsl:with-param name="an-out" select="$an-dph-out-19"/><xsl:with-param name="an-in" select="$an-dph-in-19"/>
    </xsl:call-template>
    <xsl:call-template name="sadzba">
      <xsl:with-param name="druh" select="$druh"/><xsl:with-param name="z" select="$z5"/><xsl:with-param name="d" select="$d5"/>
      <xsl:with-param name="txt" select="$text"/><xsl:with-param name="pct" select="'5'"/><xsl:with-param name="kv" select="$kv"/>
      <xsl:with-param name="tz-out" select="'01a'"/><xsl:with-param name="td-out" select="'02a'"/>
      <xsl:with-param name="tz-in" select="'aA'"/><xsl:with-param name="td-in" select="'18aA'"/>
      <xsl:with-param name="tz-cn" select="'aAo'"/><xsl:with-param name="td-cn" select="'28aAo'"/>
      <xsl:with-param name="tz-od" select="'2401a'"/><xsl:with-param name="td-od" select="'2502a'"/>
      <xsl:with-param name="an-out" select="$an-dph-out-5"/><xsl:with-param name="an-in" select="$an-dph-in-5"/>
    </xsl:call-template>
    <!-- suma bez DPH (O/E/Z): náklad/výnos s typom sumy V, bez KV DPH (vzor OMEGA: P1, zDF) -->
    <xsl:if test="$z0 != 0">
      <xsl:choose>
        <xsl:when test="$druh = 'OD'">
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-vynos"/><xsl:with-param name="dala" select="$an-vynos"/>
            <xsl:with-param name="suma" select="-$z0"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
        </xsl:when>
        <xsl:when test="$druh = 'OF'">
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-vynos"/><xsl:with-param name="dala" select="$an-vynos"/>
            <xsl:with-param name="suma" select="$z0"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
        </xsl:when>
        <xsl:when test="$druh = 'DD'">
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-naklad"/><xsl:with-param name="mda" select="$an-naklad"/>
            <xsl:with-param name="suma" select="-$z0"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-naklad"/><xsl:with-param name="mda" select="$an-naklad"/>
            <xsl:with-param name="suma" select="$z0"/><xsl:with-param name="text" select="$text"/><xsl:with-param name="typ" select="'V'"/><xsl:with-param name="kv" select="'X'"/></xsl:call-template>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:if>
  </xsl:template>

  <xsl:template name="sadzba">
    <xsl:param name="druh"/><xsl:param name="z"/><xsl:param name="d"/><xsl:param name="txt"/><xsl:param name="pct"/><xsl:param name="kv"/>
    <xsl:param name="tz-out"/><xsl:param name="td-out"/><xsl:param name="tz-in"/><xsl:param name="td-in"/><xsl:param name="tz-cn"/><xsl:param name="td-cn"/><xsl:param name="tz-od"/><xsl:param name="td-od"/>
    <xsl:param name="an-out"/><xsl:param name="an-in"/>
    <xsl:if test="$z != 0 or $d != 0">
      <xsl:variable name="dtxt" select="concat('DPH ', $pct, ' %')"/>
      <xsl:choose>
        <xsl:when test="$druh = 'OD'">
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-vynos"/><xsl:with-param name="dala" select="$an-vynos"/>
            <xsl:with-param name="suma" select="-$z"/><xsl:with-param name="text" select="$txt"/><xsl:with-param name="typ" select="$tz-od"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-dph"/><xsl:with-param name="dala" select="$an-out"/>
            <xsl:with-param name="suma" select="-$d"/><xsl:with-param name="text" select="$dtxt"/><xsl:with-param name="typ" select="$td-od"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
        </xsl:when>
        <xsl:when test="$druh = 'OF'">
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-vynos"/><xsl:with-param name="dala" select="$an-vynos"/>
            <xsl:with-param name="suma" select="$z"/><xsl:with-param name="text" select="$txt"/><xsl:with-param name="typ" select="$tz-out"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          <xsl:call-template name="r02"><xsl:with-param name="dal" select="$ucet-dph"/><xsl:with-param name="dala" select="$an-out"/>
            <xsl:with-param name="suma" select="$d"/><xsl:with-param name="text" select="$dtxt"/><xsl:with-param name="typ" select="$td-out"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
        </xsl:when>
        <xsl:when test="$druh = 'DD'">
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-naklad"/><xsl:with-param name="mda" select="$an-naklad"/>
            <xsl:with-param name="suma" select="-$z"/><xsl:with-param name="text" select="$txt"/><xsl:with-param name="typ" select="$tz-cn"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-dph"/><xsl:with-param name="mda" select="$an-in"/>
            <xsl:with-param name="suma" select="-$d"/><xsl:with-param name="text" select="$dtxt"/><xsl:with-param name="typ" select="$td-cn"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-naklad"/><xsl:with-param name="mda" select="$an-naklad"/>
            <xsl:with-param name="suma" select="$z"/><xsl:with-param name="text" select="$txt"/><xsl:with-param name="typ" select="$tz-in"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
          <xsl:call-template name="r02"><xsl:with-param name="md" select="$ucet-dph"/><xsl:with-param name="mda" select="$an-in"/>
            <xsl:with-param name="suma" select="$d"/><xsl:with-param name="text" select="$dtxt"/><xsl:with-param name="typ" select="$td-in"/><xsl:with-param name="kv" select="$kv"/></xsl:call-template>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:if>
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
