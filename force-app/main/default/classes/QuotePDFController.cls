/**
 * Controller for the QuotePDF Visualforce page.
 * Generates Sales Order and Proforma Invoice PDFs for Ralph Pucci quotes.
 *
 * URL parameters:
 *   id    — the Quote record Id
 *   type  — 'salesorder' (default) or 'proforma'
 */
public class QuotePDFController {

    public Quote quote { get; private set; }
    public List<QuoteLineItem> lineItems { get; private set; }
    public String documentType { get; private set; }
    public String documentTitle { get; private set; }
    public GalleryInfo galleryInfo { get; private set; }

    // Maps Product2 ID → Salesforce internal download URL for product image
    public Map<Id, String> productImageUrls { get; private set; }

    // Computed display values
    public String salesRepDisplay { get; private set; }
    public String contactDisplay { get; private set; }
    public String billToDisplay { get; private set; }
    public String shipToDisplay { get; private set; }

    public QuotePDFController() {
        String quoteId = ApexPages.currentPage().getParameters().get('id');
        String docType = ApexPages.currentPage().getParameters().get('type');

        this.documentType = (docType != null && docType.equalsIgnoreCase('proforma'))
            ? 'proforma' : 'salesorder';
        this.documentTitle = (this.documentType == 'proforma')
            ? 'Proforma Invoice' : 'Sales Order';

        this.productImageUrls = new Map<Id, String>();

        if (String.isNotBlank(quoteId)) {
            loadQuote(quoteId);
            loadLineItems(quoteId);
            loadProductImages();
            buildDisplayValues();
            loadGalleryInfo();
        }
    }

    /**
     * Action method called from the VF page. Downloads external product images
     * for products that don't have Salesforce Files, saves them as ContentVersions,
     * and stores the Salesforce download URL. Callouts aren't allowed in constructors.
     */
    public PageReference init() {
        downloadAndSaveExternalImages();

        // Audit: stamp Quote + insert a snapshot log row. Wrapped so any
        // audit failure (FLS, sharing, etc.) never breaks PDF rendering.
        if (quote != null) {
            logPdfGeneration();
        }

        // Set default Save-As filename: "QUO-0438 - Ralph Pucci Sales Order.pdf"
        if (quote != null && String.isNotBlank(quote.Name)) {
            String filename = quote.Name + ' - Ralph Pucci ' + documentTitle + '.pdf';
            ApexPages.currentPage().getHeaders().put(
                'content-disposition',
                'inline; filename="' + filename + '"'
            );
        }

        return null;
    }

    private void logPdfGeneration() {
        try {
            DateTime stampTime = DateTime.now();

            Quote stamp = new Quote(
                Id = quote.Id,
                Last_PDF_Generated_Date__c = stampTime,
                Last_PDF_Generated_By__c = UserInfo.getUserId()
            );
            update stamp;

            String docTypeLabel = (documentType == 'proforma')
                ? 'Proforma Invoice' : 'Sales Order';

            Quote_PDF_Log__c logRow = new Quote_PDF_Log__c(
                Quote__c             = quote.Id,
                Document_Type__c     = docTypeLabel,
                Generated_Date__c    = stampTime,
                Generated_By__c      = UserInfo.getUserId(),
                Quote_Total__c       = quote.GrandTotal,
                Payment_Terms__c     = quote.Payment_Terms__c,
                Is_Rush_Order__c     = quote.Is_Rush_Order__c,
                Shipping_Handling__c = quote.ShippingHandling
            );
            insert logRow;
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN,
                'Quote PDF audit log failed (render continues): ' + e.getMessage());
        }
    }

    private void loadQuote(String quoteId) {
        this.quote = [
            SELECT Id, QuoteNumber, Name, CreatedDate, Status,
                   Payment_Terms__c, Is_Rush_Order__c, Sidemark__c, Description,
                   Subtotal, ShippingHandling, Tax, GrandTotal, Discount,
                   BillingStreet, BillingCity, BillingState, BillingPostalCode, BillingCountry,
                   ShippingStreet, ShippingCity, ShippingState, ShippingPostalCode, ShippingCountry,
                   ShippingName,
                   Account.Name,
                   ContactId, Contact.Name, Contact.Email,
                   Opportunity.Owner.Name, Opportunity.Owner.Email
            FROM Quote
            WHERE Id = :quoteId
            LIMIT 1
        ];
    }

    private void loadLineItems(String quoteId) {
        this.lineItems = [
            SELECT Id, Quantity, UnitPrice, TotalPrice,
                   Designer__c,
                   Description_Title_Formula__c,
                   Description_Data_Formula__c,
                   Description_Dimension_Formula__c,
                   Finishes_Text__c, Notes__c, COM__c, Overall_Drop__c,
                   UL_For_Product__c, UL_For_Product__r.Name,
                   Product2.Name, Product2.Designer__c,
                   Product2.Product_Image_URL__c
            FROM QuoteLineItem
            WHERE QuoteId = :quoteId
            ORDER BY SortOrder ASC, Id ASC
        ];
    }

    private void loadProductImages() {
        Set<Id> productIds = new Set<Id>();
        for (QuoteLineItem qli : this.lineItems) {
            if (qli.Product2Id != null) {
                productIds.add(qli.Product2Id);
            }
        }

        if (productIds.isEmpty()) return;

        // Pre-populate with empty strings so VF map access never fails
        for (Id prodId : productIds) {
            productImageUrls.put(prodId, '');
        }

        // Query Salesforce Files attached to Products → store SF download URLs
        Map<Id, Id> productToVersionId = new Map<Id, Id>();
        for (ContentDocumentLink cdl : [
            SELECT LinkedEntityId,
                   ContentDocument.LatestPublishedVersionId
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :productIds
            ORDER BY ContentDocument.CreatedDate DESC
        ]) {
            Id prodId = cdl.LinkedEntityId;
            if (!productToVersionId.containsKey(prodId)) {
                productToVersionId.put(prodId, cdl.ContentDocument.LatestPublishedVersionId);
            }
        }

        for (Id prodId : productToVersionId.keySet()) {
            productImageUrls.put(prodId,
                '/sfc/servlet.shepherd/version/download/' + productToVersionId.get(prodId));
        }
    }

    /**
     * For products without Salesforce Files, downloads external images via HTTP,
     * saves them as ContentVersions linked to the Product2 record, and stores
     * the Salesforce download URL. This caches the image so subsequent renders
     * find it via ContentDocumentLink and skip the callout.
     */
    private void downloadAndSaveExternalImages() {
        List<ContentVersion> newVersions = new List<ContentVersion>();
        List<Id> productIdsForNewVersions = new List<Id>();

        for (QuoteLineItem qli : this.lineItems) {
            Id prodId = qli.Product2Id;
            if (prodId == null) continue;
            if (String.isNotBlank(productImageUrls.get(prodId))) continue;
            if (String.isBlank(qli.Product2.Product_Image_URL__c)) continue;

            try {
                HttpRequest req = new HttpRequest();
                req.setEndpoint(qli.Product2.Product_Image_URL__c);
                req.setMethod('GET');
                req.setTimeout(10000);

                HttpResponse res = new Http().send(req);
                if (res.getStatusCode() == 200) {
                    String contentType = res.getHeader('Content-Type');
                    String ext = '.jpg';
                    if (contentType != null && contentType.containsIgnoreCase('png')) {
                        ext = '.png';
                    } else if (contentType != null && contentType.containsIgnoreCase('gif')) {
                        ext = '.gif';
                    }

                    ContentVersion cv = new ContentVersion();
                    cv.Title = qli.Product2.Name;
                    cv.PathOnClient = qli.Product2.Name.replaceAll('[^a-zA-Z0-9\\-_ ]', '') + ext;
                    cv.VersionData = res.getBodyAsBlob();
                    cv.FirstPublishLocationId = prodId;
                    newVersions.add(cv);
                    productIdsForNewVersions.add(prodId);
                }
            } catch (Exception e) {
                // Silently skip — product renders without image
            }
        }

        if (!newVersions.isEmpty()) {
            insert newVersions;
            for (Integer i = 0; i < newVersions.size(); i++) {
                productImageUrls.put(productIdsForNewVersions[i],
                    '/sfc/servlet.shepherd/version/download/' + newVersions[i].Id);
            }
        }
    }

    private void buildDisplayValues() {
        if (quote == null) return;

        // Sales Rep: "Liza Morell | liza@ralphpucci.com"
        String repName = quote.Opportunity?.Owner?.Name;
        String repEmail = quote.Opportunity?.Owner?.Email;
        if (String.isNotBlank(repName)) {
            salesRepDisplay = repName;
            if (String.isNotBlank(repEmail)) {
                salesRepDisplay += ' | ' + repEmail;
            }
        } else {
            salesRepDisplay = '';
        }

        // Contact: "Maddy DiFrancesco | med@jagrprojects.com"
        String conName = quote.Contact?.Name;
        String conEmail = quote.Contact?.Email;
        if (String.isNotBlank(conName)) {
            contactDisplay = conName;
            if (String.isNotBlank(conEmail)) {
                contactDisplay += ' | ' + conEmail;
            }
        } else {
            contactDisplay = '';
        }

        // Bill To address block
        billToDisplay = buildAddressBlock(
            quote.Account?.Name,
            quote.BillingStreet,
            quote.BillingCity, quote.BillingState,
            quote.BillingPostalCode, quote.BillingCountry
        );

        // Ship To address block
        shipToDisplay = buildAddressBlock(
            quote.ShippingName,
            quote.ShippingStreet,
            quote.ShippingCity, quote.ShippingState,
            quote.ShippingPostalCode, quote.ShippingCountry
        );
    }

    private String buildAddressBlock(String name, String street, String city,
                                     String state, String zip, String country) {
        List<String> lines = new List<String>();
        if (String.isNotBlank(name))    lines.add(name);
        if (String.isNotBlank(street))  lines.add(street);

        // Format: City, State Zip, Country
        List<String> cityParts = new List<String>();
        String cityState = '';
        if (String.isNotBlank(city)) cityState += city;
        if (String.isNotBlank(state)) {
            cityState += (String.isNotBlank(cityState) ? ', ' : '') + state;
        }
        if (String.isNotBlank(zip)) {
            cityState += ' ' + zip;
        }
        if (String.isNotBlank(cityState)) cityParts.add(cityState.trim());
        if (String.isNotBlank(country)) cityParts.add(country);
        String cityLine = String.join(cityParts, ', ');
        if (String.isNotBlank(cityLine)) lines.add(cityLine);

        return String.join(lines, '\n');
    }

    // ── Gallery banking info ────────────────────────────────────────────

    public class GalleryInfo {
        public String payeeName { get; set; }
        public String address { get; set; }
    }

    private void loadGalleryInfo() {
        String gallery = 'New York';

        // Determine gallery from Opportunity Owner email via Config mapping
        if (quote != null) {
            String ownerEmail = quote.Opportunity?.Owner?.Email;
            if (String.isNotBlank(ownerEmail)) {
                Config__c config = Config__c.getInstance('Default');
                if (config != null && String.isNotBlank(config.Gallery_Rep_Mapping__c)) {
                    for (String entry : config.Gallery_Rep_Mapping__c.split(',')) {
                        String trimmed = entry.trim();
                        Integer colonIdx = trimmed.indexOf(':');
                        if (colonIdx > 0) {
                            String email = trimmed.substring(0, colonIdx).trim().toLowerCase();
                            String gal = trimmed.substring(colonIdx + 1).trim();
                            if (email.equalsIgnoreCase(ownerEmail)) {
                                gallery = gal;
                                break;
                            }
                        }
                    }
                }
            }
        }

        galleryInfo = GALLERY_BANKING.containsKey(gallery)
            ? GALLERY_BANKING.get(gallery)
            : GALLERY_BANKING.get('New York');
    }

    // Banking details per gallery — extracted from Conga templates
    private static final Map<String, GalleryInfo> GALLERY_BANKING;
    static {
        GALLERY_BANKING = new Map<String, GalleryInfo>();

        GalleryInfo ny = new GalleryInfo();
        ny.payeeName = 'RALPH PUCCI International';
        ny.address = '44 West 18th Street\nNew York, New York, 10011';
        GALLERY_BANKING.put('New York', ny);

        GalleryInfo la = new GalleryInfo();
        la.payeeName = 'RALPH PUCCI West Coast, Inc.';
        la.address = '1025 N. McCadden Place\nLos Angeles, CA, 90038';
        GALLERY_BANKING.put('Los Angeles', la);

        GalleryInfo miami = new GalleryInfo();
        miami.payeeName = 'RALPH PUCCI Wynwood, Inc.';
        miami.address = '550 NW 28th Street\nMiami, FL, 33127';
        GALLERY_BANKING.put('Miami', miami);

        GalleryInfo london = new GalleryInfo();
        london.payeeName = 'BANK INFORMATION: Bank of America, 100 West 33rd Street, New York, NY';
        london.address = 'SWIFT CODE: BOFAUS3N\n'
            + 'BANK CODE for Wire: 026-009-593\n'
            + 'BANK CODE for ACH: 021-000-322\n'
            + 'ACCT. NAME: Pucci International, Ltd.\n'
            + 'ACCT. #: 4830 4359 6936';
        GALLERY_BANKING.put('London', london);
    }

    // ── Formatting helpers ──────────────────────────────────────────────

    public String getQuoteDateFormatted() {
        return Date.today().format();
    }

    public String getFormattedSubtotal() {
        return formatCurrency(quote?.Subtotal);
    }

    public String getFormattedShipping() {
        return formatCurrency(quote?.ShippingHandling);
    }

    public String getFormattedTax() {
        return formatCurrency(quote?.Tax);
    }

    public String getFormattedGrandTotal() {
        return formatCurrency(quote?.GrandTotal);
    }

    /**
     * Client-facing Payment Terms string. Decouples the picklist API value
     * (stored on Quote) from the prose shown on the PDF, and layers in the
     * "Expedited Commission" suffix when Is_Rush_Order__c is true.
     */
    public String getPaymentTermsDisplay() {
        if (quote == null || String.isBlank(quote.Payment_Terms__c)) return '';

        Boolean isRush = quote.Is_Rush_Order__c == true;
        String terms = quote.Payment_Terms__c;

        if (terms == '50% Deposit') {
            return '50% Deposit, Balance Due on Completion';
        } else if (terms == 'Payment In Full') {
            return isRush
                ? 'Payment In Full — Expedited Commission'
                : 'Payment In Full';
        } else if (terms == 'On Consignment') {
            return 'On Consignment';
        }
        return terms;
    }

    public static String formatCurrency(Decimal value) {
        if (value == null) return '';
        String formatted = value.setScale(2).format();
        if (!formatted.contains('.')) {
            formatted += '.00';
        } else {
            Integer decimals = formatted.substringAfter('.').length();
            if (decimals == 1) formatted += '0';
        }
        return '$' + formatted;
    }

    public static String formatUnitPrice(Decimal value) {
        if (value == null) return '';
        return '$' + value.setScale(2).format();
    }

    public static String formatQuantity(Decimal value) {
        if (value == null) return '';
        return String.valueOf(value.intValue());
    }
}