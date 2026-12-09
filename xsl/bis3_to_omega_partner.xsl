<?xml version="1.0" encoding="UTF-8"?>
<!--
  bis3_to_omega_partner.xsl (XSLT 1.0)
  Peppol BIS 3.0 (Invoice / CreditNote) -> OMEGA "Import z XML" (číselník partnerov).
  Použitie v OMEGE: Firma - Import - Import z XML, zdrojový súbor = BIS 3 XML,
  zaškrtnúť "Pred importom aplikuj na zdrojový súbor transformačnú šablónu" a vybrať tento súbor.
  Vytvorí partnera = protistranu faktúry (dodávateľa; ak je dodávateľ vaša firma, tak odberateľa).
  !!! Nastavte IČO vašej firmy v premennej moje-ico nižšie (OMEGA šablóne parametre neodovzdá).
  Štruktúra podľa exportu OMEGA 29.70 (Omega_20261209.xml).
-->
<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:inv="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
    xmlns:cn="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2"
    xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
    xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"
    exclude-result-prefixes="inv cn cac cbc">
  <xsl:output method="xml" encoding="UTF-8" indent="yes"/>

  <xsl:param name="moje-ico" select="'87654321'"/>

  <xsl:variable name="mala" select="'abcdefghijklmnopqrstuvwxyzáäčďéíĺľňóôŕšťúýž'"/>
  <xsl:variable name="velka" select="'ABCDEFGHIJKLMNOPQRSTUVWXYZÁÄČĎÉÍĹĽŇÓÔŔŠŤÚÝŽ'"/>

  <xsl:template match="/">
    <OmegaDataRoot>
      <entPartneri>
        <xsl:apply-templates select="inv:Invoice | cn:CreditNote"/>
      </entPartneri>
    </OmegaDataRoot>
  </xsl:template>

  <xsl:template name="ico">
    <xsl:param name="x"/>
    <xsl:choose>
      <xsl:when test="$x/cac:PartyIdentification/cbc:ID[@schemeID = '0158']"><xsl:value-of select="normalize-space($x/cac:PartyIdentification/cbc:ID[@schemeID = '0158'])"/></xsl:when>
      <xsl:when test="$x/cac:PartyLegalEntity/cbc:CompanyID"><xsl:value-of select="normalize-space($x/cac:PartyLegalEntity/cbc:CompanyID)"/></xsl:when>
      <xsl:otherwise><xsl:value-of select="normalize-space($x/cac:PartyIdentification/cbc:ID)"/></xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <xsl:template match="inv:Invoice | cn:CreditNote">
    <xsl:variable name="sup" select="cac:AccountingSupplierParty/cac:Party"/>
    <xsl:variable name="cus" select="cac:AccountingCustomerParty/cac:Party"/>
    <xsl:variable name="sup-ico"><xsl:call-template name="ico"><xsl:with-param name="x" select="$sup"/></xsl:call-template></xsl:variable>
    <xsl:variable name="vydana" select="normalize-space($sup-ico) = normalize-space($moje-ico)"/>
    <xsl:call-template name="partner">
      <xsl:with-param name="p" select="$sup[not($vydana)] | $cus[$vydana]"/>
      <xsl:with-param name="iban" select="translate(normalize-space(cac:PaymentMeans/cac:PayeeFinancialAccount/cbc:ID[$vydana = false()][1]), ' ', '')"/>
    </xsl:call-template>
  </xsl:template>

  <xsl:template name="partner">
    <xsl:param name="p"/>
    <xsl:param name="iban"/>
    <xsl:variable name="nazov">
      <xsl:choose>
        <xsl:when test="$p/cac:PartyLegalEntity/cbc:RegistrationName"><xsl:value-of select="normalize-space($p/cac:PartyLegalEntity/cbc:RegistrationName)"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="normalize-space($p/cac:PartyName/cbc:Name)"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="ico"><xsl:call-template name="ico"><xsl:with-param name="x" select="$p"/></xsl:call-template></xsl:variable>
    <xsl:variable name="icdph" select="normalize-space($p/cac:PartyTaxScheme[cac:TaxScheme/cbc:ID = 'VAT']/cbc:CompanyID)"/>
    <xsl:variable name="krajina" select="normalize-space($p/cac:PostalAddress/cac:Country/cbc:IdentificationCode)"/>
    <xsl:variable name="icdph-krajina"><xsl:if test="string-length($icdph) &gt; 2"><xsl:value-of select="substring($icdph,1,2)"/></xsl:if></xsl:variable>
    <xsl:variable name="icdph-cislo"><xsl:if test="string-length($icdph) &gt; 2"><xsl:value-of select="substring($icdph,3)"/></xsl:if></xsl:variable>
    <xsl:variable name="dic">
      <xsl:choose>
        <xsl:when test="$p/cbc:EndpointID[@schemeID = '0245']"><xsl:value-of select="normalize-space($p/cbc:EndpointID)"/></xsl:when>
        <xsl:otherwise><xsl:value-of select="$icdph-cislo"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="platitel"><xsl:choose><xsl:when test="$icdph != ''">-1</xsl:when><xsl:otherwise>0</xsl:otherwise></xsl:choose></xsl:variable>
    <xsl:variable name="stat">
      <xsl:choose>
        <xsl:when test="$krajina = 'SK'">SLOVENSKÁ REPUBLIKA</xsl:when>
        <xsl:when test="$krajina = 'CZ'">ČESKÁ REPUBLIKA</xsl:when>
        <xsl:otherwise><xsl:value-of select="$krajina"/></xsl:otherwise>
      </xsl:choose>
    </xsl:variable>
    <xsl:variable name="hladaj" select="concat(' ', translate(translate($nazov, $mala, $velka), ',.-', '   '))"/>

    <Partner Nazov="0">
      <C000_ID>0</C000_ID>
      <C002_Oznaceny>0</C002_Oznaceny>
      <C003_Zamknuty>0</C003_Zamknuty>
      <C021_Kod></C021_Kod>
      <C039_PartnerInterneCislo></C039_PartnerInterneCislo>
      <C041_PartnerMenoSkratka><xsl:value-of select="substring($nazov,1,30)"/></C041_PartnerMenoSkratka>
      <C045_PartnerFirmaStredisko></C045_PartnerFirmaStredisko>
      <C046_PartnerFirmaPrevadzka></C046_PartnerFirmaPrevadzka>
      <C047_PartnerUlica><xsl:value-of select="normalize-space($p/cac:PostalAddress/cbc:StreetName)"/></C047_PartnerUlica>
      <C048_PartnerPSC><xsl:variable name="psc" select="translate(normalize-space($p/cac:PostalAddress/cbc:PostalZone), ' ', '')"/><xsl:choose><xsl:when test="string-length($psc) = 5 and ($krajina = 'SK' or $krajina = 'CZ')"><xsl:value-of select="concat(substring($psc,1,3), ' ', substring($psc,4,2))"/></xsl:when><xsl:otherwise><xsl:value-of select="$psc"/></xsl:otherwise></xsl:choose></C048_PartnerPSC>
      <C050_PartnerStat><xsl:value-of select="$stat"/></C050_PartnerStat>
      <C051_PartnerICO><xsl:value-of select="$ico"/></C051_PartnerICO>
      <C053_PartnerDIC><xsl:value-of select="$dic"/></C053_PartnerDIC>
      <C054_PartnerDICX></C054_PartnerDICX>
      <C097_KontaktneOsoby></C097_KontaktneOsoby>
      <C098_Poznamka></C098_Poznamka>
      <C099_PrivatAdresa></C099_PrivatAdresa>
      <C100_FyzickaOsoba>0</C100_FyzickaOsoba>
      <C102_PlatitelDPH><xsl:value-of select="$platitel"/></C102_PlatitelDPH>
      <C103_PrevodnySuma>0,0000</C103_PrevodnySuma>
      <C104_PrevodnyVariabilny></C104_PrevodnyVariabilny>
      <C105_PrevodnyKonstantny></C105_PrevodnyKonstantny>
      <C106_PrevodnySpecificky></C106_PrevodnySpecificky>
      <C107_EMail><xsl:value-of select="normalize-space($p/cac:Contact/cbc:ElectronicMail)"/></C107_EMail>
      <C108_Http></C108_Http>
      <C109_ZlavaZKonecnejSumy>0</C109_ZlavaZKonecnejSumy>
      <C111_FakturaKonstantny></C111_FakturaKonstantny>
      <C116_SplatnostFaktur>0</C116_SplatnostFaktur>
      <C117_FakturovatVMene></C117_FakturovatVMene>
      <C118_KodPredajnaCena></C118_KodPredajnaCena>
      <C119_KodPredajnaCenaSluzba></C119_KodPredajnaCenaSluzba>
      <C130_KonecnyPrijemca></C130_KonecnyPrijemca>
      <C131_MiestoUrcenia></C131_MiestoUrcenia>
      <C132_PrevodnyMena></C132_PrevodnyMena>
      <C133_PrevodnyUdajPreVnutornuPotrebu></C133_PrevodnyUdajPreVnutornuPotrebu>
      <C134_SplatnostFakturDoslych>0</C134_SplatnostFakturDoslych>
      <C199_IDDealer>0</C199_IDDealer>
      <C001_Vymazany>0</C001_Vymazany>
      <C056_PartnerDICPreCR>0</C056_PartnerDICPreCR>
      <C057_PartnerEAN></C057_PartnerEAN>
      <C013_IDCiselnyRad>0</C013_IDCiselnyRad>
      <C023_KodCiselnaRada></C023_KodCiselnaRada>
      <C135_TypCiastkaTyp>0</C135_TypCiastkaTyp>
      <C136_EANPrijemcaDokladu></C136_EANPrijemcaDokladu>
      <C024_KodStatuDPH><xsl:value-of select="$icdph-krajina"/></C024_KodStatuDPH>
      <C025_PartnerIDpreDPH><xsl:value-of select="$icdph-cislo"/></C025_PartnerIDpreDPH>
      <C140_SumaNehlasNeplatica>1000</C140_SumaNehlasNeplatica>
      <C141_CRMPriorita>0</C141_CRMPriorita>
      <C142_CRMPotencial>0</C142_CRMPotencial>
      <C143_CRMOblast>0</C143_CRMOblast>
      <C144_CRMPoznamka></C144_CRMPoznamka>
      <C090_Neaktivny>0</C090_Neaktivny>
      <C026_PartnerIDpreDPH2><xsl:value-of select="$icdph-cislo"/></C026_PartnerIDpreDPH2>
      <C040_CisloCUNaEvidenciuAlkoholu></C040_CisloCUNaEvidenciuAlkoholu>
      <C014_IDUcetFirmy>0</C014_IDUcetFirmy>
      <C058_PartnerEANpreECR></C058_PartnerEANpreECR>
      <C145_DalsieNastavenia></C145_DalsieNastavenia>
      <C015_IDStredisko>0</C015_IDStredisko>
      <C016_IDZakazka>0</C016_IDZakazka>
      <C017_IDCinnost>0</C017_IDCinnost>
      <C018_IDPracovnik>0</C018_IDPracovnik>
      <C146_MenoNaDoklad>0</C146_MenoNaDoklad>
      <C147_SumaNeplaticBezOhladu>0</C147_SumaNeplaticBezOhladu>
      <C005_IDCislo></C005_IDCislo>
      <C007_PCPrechodu>0</C007_PCPrechodu>
      <C151_MaMailZpK>0</C151_MaMailZpK>
      <C148_ZakazatAkNeplatic>0</C148_ZakazatAkNeplatic>
      <C149_DoplnanyKontakt>0</C149_DoplnanyKontakt>
      <C211_UvodnyText></C211_UvodnyText>
      <C212_ZaverecnyText></C212_ZaverecnyText>
      <C213_DodaciePodmienky></C213_DodaciePodmienky>
      <C214_PredmetFaktPohl></C214_PredmetFaktPohl>
      <C215_PredmetFaktZav></C215_PredmetFaktZav>
      <C216_FormaUhrady></C216_FormaUhrady>
      <C217_SposobDopravy></C217_SposobDopravy>
      <C201_AnalytickyPohl></C201_AnalytickyPohl>
      <C202_SyntetickyPohl></C202_SyntetickyPohl>
      <C203_AnalytickyZav></C203_AnalytickyZav>
      <C204_SyntetickyZav></C204_SyntetickyZav>
      <C110_ZlavaNazov></C110_ZlavaNazov>
      <C012_IDDanovyUrad>0</C012_IDDanovyUrad>
      <C112_Obcan>0</C112_Obcan>
      <C251_PartnerICOHladaj><xsl:value-of select="$ico"/></C251_PartnerICOHladaj>
      <C127_SadzbaDPH>-1</C127_SadzbaDPH>
      <C052_PartnerICOPoradoveCislo>0</C052_PartnerICOPoradoveCislo>
      <C044_PartnerFirmaMeno><xsl:value-of select="$nazov"/></C044_PartnerFirmaMeno>
      <C049_PartnerMesto><xsl:value-of select="normalize-space($p/cac:PostalAddress/cbc:CityName)"/></C049_PartnerMesto>
      <C244_PartnerFirmaMenoHladaj><xsl:value-of select="$hladaj"/></C244_PartnerFirmaMenoHladaj>
      <xsl:if test="$iban != ''">
        <BankoveUcty>
          <Ucet>
            <C000_ID>0</C000_ID>
            <C002_Oznaceny>0</C002_Oznaceny>
            <C003_Zamknuty>0</C003_Zamknuty>
            <C010_IDPartner>0</C010_IDPartner>
            <C020_PoradoveCislo>1</C020_PoradoveCislo>
            <C097_Poznamka></C097_Poznamka>
            <C101_KodBanky><xsl:if test="starts-with($iban, 'SK') or starts-with($iban, 'CZ')"><xsl:value-of select="substring($iban, 5, 4)"/></xsl:if></C101_KodBanky>
            <C102_NazovUctu></C102_NazovUctu>
            <C158_SWIFT><xsl:value-of select="normalize-space(cac:PaymentMeans/cac:PayeeFinancialAccount/cac:FinancialInstitutionBranch/cbc:ID)"/></C158_SWIFT>
            <C159_IBAN><xsl:value-of select="$iban"/></C159_IBAN>
            <C160_BankaNazov></C160_BankaNazov>
            <C161_BankaUlica></C161_BankaUlica>
            <C163_BankaStat></C163_BankaStat>
            <C164_ZahrBanka></C164_ZahrBanka>
            <C100_CisloUctu><xsl:if test="starts-with($iban, 'SK') or starts-with($iban, 'CZ')"><xsl:if test="number(substring($iban, 9, 6)) &gt; 0"><xsl:value-of select="concat(format-number(number(substring($iban, 9, 6)), '0'), '-')"/></xsl:if><xsl:value-of select="format-number(number(substring($iban, 15, 10)), '0')"/></xsl:if></C100_CisloUctu>
            <C165_KodKrajiny></C165_KodKrajiny>
            <C162_BankaMesto></C162_BankaMesto>
          </Ucet>
        </BankoveUcty>
      </xsl:if>
    </Partner>
  </xsl:template>
</xsl:stylesheet>
