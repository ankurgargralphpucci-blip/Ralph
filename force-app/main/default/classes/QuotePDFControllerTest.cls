@isTest
private class QuotePDFControllerTest {

    @testSetup
    static void setupData() {
        Config__c cs = new Config__c(
            Name = 'Default',
            Disable_UpdateSalesGoalOnAccount__c = true,
            Disable_AutoSyncQuotesToQB__c = true,
            Disable_CreateOpportunityLineItem__c = true,
            Disable_Custom_Product_Validation__c = true,
            Disable_OpportunityAccesstrigger__c = true,
            Disable_ProductTrigger__c = true,
            Disable_UpdateDesignerAndDescTrigger__c = true,
            Disable_UpdateFinishesOnQLI__c = true,
            Disable_UpdateProductEntriesTrigger__c = true
        );
        insert cs;

        Account acct = new Account(Name = 'Jagr');
        insert acct;

        Contact con = new Contact(
            FirstName = 'Maddy',
            LastName = 'DiFrancesco',
            Email = 'med@jagrprojects.com',
            AccountId = acct.Id
        );
        insert con;

        Opportunity opp = new Opportunity(
            Name = 'Jagr Test Opp',
            AccountId = acct.Id,
            StageName = 'Closed Won',
            CloseDate = Date.today()
        );
        insert opp;

        Quote q = new Quote(
            Name = 'Test Quote',
            OpportunityId = opp.Id,
            ContactId = con.Id,
            Pricebook2Id = Test.getStandardPricebookId(),
            Payment_Terms__c = '50% Deposit',
            Sidemark__c = 'Test Sidemark',
            Description = '14-16 week lead time',
            Gallery__c = 'New York',
            BillingStreet = '8220 Millman Street',
            BillingCity = 'Philadelphia',
            BillingState = 'Pennsylvania',
            BillingPostalCode = '19103',
            BillingCountry = 'United States',
            ShippingStreet = '1989 South 4130 West\nSte D',
            ShippingCity = 'Salt Lake City',
            ShippingState = 'Utah',
            ShippingPostalCode = '84104',
            ShippingCountry = 'United States',
            ShippingName = 'Designer Moving and Storage, Inc.'
        );
        insert q;

        Product2 prod = new Product2(
            Name = 'Big Chair - Fabric',
            Designer__c = 'Ralph Pucci Collection',
            IsActive = true,
            Product_Image_URL__c = 'https://ralphpucci.com/test-image.jpg'
        );
        insert prod;

        Id stdPBId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = stdPBId,
            Product2Id = prod.Id,
            UnitPrice = 8900,
            IsActive = true
        );
        insert pbe;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = q.Id,
            PricebookEntryId = pbe.Id,
            Product2Id = prod.Id,
            Quantity = 1,
            UnitPrice = 8900,
            Designer__c = 'Ralph Pucci Collection'
        );
        insert qli;
    }

    /** Sales Order PDF renders with all data */
    @isTest
    static void testSalesOrderPDF() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        Test.startTest();
        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        pageRef.getParameters().put('type', 'salesorder');
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();
        Test.stopTest();

        System.assertNotEquals(null, controller.quote, 'Quote should be loaded');
        System.assertEquals('Sales Order', controller.documentTitle);
        System.assertEquals(1, controller.lineItems.size(), 'Should have 1 line item');
        System.assertNotEquals(null, controller.galleryInfo, 'Gallery info should be loaded');
        System.assertEquals('RALPH PUCCI International', controller.galleryInfo.payeeName);
    }

    /** Proforma Invoice variant */
    @isTest
    static void testProformaInvoicePDF() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        Test.startTest();
        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        pageRef.getParameters().put('type', 'proforma');
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();
        Test.stopTest();

        System.assertEquals('Proforma Invoice', controller.documentTitle);
        System.assertEquals('proforma', controller.documentType);
    }

    /** Default type is Sales Order when no type param */
    @isTest
    static void testDefaultType() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();

        System.assertEquals('Sales Order', controller.documentTitle);
    }

    /** Display values are formatted correctly */
    @isTest
    static void testDisplayValues() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();

        System.assert(controller.contactDisplay.contains('DiFrancesco'),
            'Contact display should include last name');
        System.assert(controller.contactDisplay.contains('med@jagrprojects.com'),
            'Contact display should include email');
        System.assert(controller.billToDisplay.contains('Philadelphia'),
            'Bill To should include city');
        System.assert(controller.shipToDisplay.contains('Salt Lake City'),
            'Ship To should include city');
        System.assert(String.isNotBlank(controller.getQuoteDateFormatted()),
            'Quote date should be formatted');
    }

    /** Each gallery returns correct banking info via Owner email mapping */
    @isTest
    static void testGalleryBankingInfo() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        // Running user is not in mapping → defaults to NY
        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();
        System.assert(controller.galleryInfo.address.contains('18th Street'),
            'Default gallery should show NY 18th Street address');
        System.assertEquals('RALPH PUCCI International', controller.galleryInfo.payeeName,
            'Default gallery should show NY payee');
    }

    /** Currency formatting */
    @isTest
    static void testCurrencyFormatting() {
        System.assertEquals('$8,900.00', QuotePDFController.formatCurrency(8900));
        System.assertEquals('$12,800.00', QuotePDFController.formatCurrency(12800));
        System.assertEquals('', QuotePDFController.formatCurrency(null));
        System.assertEquals('$0.00', QuotePDFController.formatCurrency(0));
    }

    /** No Quote ID gracefully handles null */
    @isTest
    static void testNoQuoteId() {
        PageReference pageRef = Page.QuotePDF;
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();

        System.assertEquals(null, controller.quote, 'Quote should be null when no ID provided');
    }

    /** init() downloads external images and saves as ContentVersion */
    @isTest
    static void testInitDownloadsExternalImages() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();

        // Product has Product_Image_URL__c but no ContentDocumentLink,
        // so productImageUrls should still be empty
        Product2 prod = [SELECT Id FROM Product2 LIMIT 1];
        System.assertEquals('', controller.productImageUrls.get(prod.Id),
            'Before init, image URL should be empty (no SF Files attached)');

        // Mock the HTTP callout
        Test.setMock(HttpCalloutMock.class, new ProductImageMock());

        Test.startTest();
        PageReference result = controller.init();
        Test.stopTest();

        System.assertEquals(null, result, 'init() should return null');
        // After init, the product should have a SF download URL
        String imageUrl = controller.productImageUrls.get(prod.Id);
        System.assert(imageUrl.startsWith('/sfc/servlet.shepherd/version/download/'),
            'Image should be a Salesforce download URL after HTTP fetch. Got: ' + imageUrl);

        // Verify ContentVersion was created and linked to the product
        List<ContentDocumentLink> cdls = [
            SELECT Id FROM ContentDocumentLink WHERE LinkedEntityId = :prod.Id
        ];
        System.assertEquals(1, cdls.size(), 'ContentDocumentLink should be created');
    }

    /** init() handles HTTP errors gracefully */
    @isTest
    static void testInitHandlesHttpError() {
        Quote q = [SELECT Id FROM Quote LIMIT 1];

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);

        QuotePDFController controller = new QuotePDFController();

        Test.setMock(HttpCalloutMock.class, new ProductImageErrorMock());

        Test.startTest();
        controller.init();
        Test.stopTest();

        Product2 prod = [SELECT Id FROM Product2 LIMIT 1];
        System.assertEquals('', controller.productImageUrls.get(prod.Id),
            'Image should remain empty when HTTP fails');
    }

    /** Products with Salesforce Files get SF download URLs */
    @isTest
    static void testSalesforceFilesLoadAsDownloadUrls() {
        Product2 prod = [SELECT Id FROM Product2 LIMIT 1];

        // Attach a Salesforce File to the product
        ContentVersion cv = new ContentVersion(
            Title = 'Test Product Image',
            PathOnClient = 'test-image.jpg',
            VersionData = Blob.valueOf('fake-image-bytes'),
            FirstPublishLocationId = prod.Id
        );
        insert cv;

        Quote q = [SELECT Id FROM Quote LIMIT 1];

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);

        Test.startTest();
        QuotePDFController controller = new QuotePDFController();
        Test.stopTest();

        String imageUrl = controller.productImageUrls.get(prod.Id);
        System.assert(imageUrl.startsWith('/sfc/servlet.shepherd/version/download/'),
            'Product with SF File should use download URL. Got: ' + imageUrl);
    }

    /** init() stamps Quote + inserts a Quote_PDF_Log__c row with field snapshot */
    @isTest
    static void testInitCreatesPdfLog() {
        Quote q = [SELECT Id, GrandTotal, ShippingHandling, Payment_Terms__c, Is_Rush_Order__c
                   FROM Quote LIMIT 1];

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        pageRef.getParameters().put('type', 'salesorder');
        Test.setCurrentPage(pageRef);

        Test.setMock(HttpCalloutMock.class, new ProductImageMock());

        Test.startTest();
        QuotePDFController controller = new QuotePDFController();
        controller.init();
        Test.stopTest();

        // Quote should be stamped
        Quote stamped = [SELECT Last_PDF_Generated_Date__c, Last_PDF_Generated_By__c
                         FROM Quote WHERE Id = :q.Id];
        System.assertNotEquals(null, stamped.Last_PDF_Generated_Date__c,
            'Last_PDF_Generated_Date__c should be stamped');
        System.assertEquals(UserInfo.getUserId(), stamped.Last_PDF_Generated_By__c,
            'Last_PDF_Generated_By__c should be current user');

        // Log row should exist with snapshot values
        List<Quote_PDF_Log__c> logs = [
            SELECT Id, Quote__c, Document_Type__c, Generated_Date__c, Generated_By__c,
                   Quote_Total__c, Payment_Terms__c, Is_Rush_Order__c, Shipping_Handling__c
            FROM Quote_PDF_Log__c WHERE Quote__c = :q.Id
        ];
        System.assertEquals(1, logs.size(), 'Exactly one log row should be created');
        Quote_PDF_Log__c log = logs[0];
        System.assertEquals('Sales Order', log.Document_Type__c);
        System.assertEquals(UserInfo.getUserId(), log.Generated_By__c);
        System.assertNotEquals(null, log.Generated_Date__c);
        System.assertEquals(q.Payment_Terms__c, log.Payment_Terms__c,
            'Snapshot should match Quote.Payment_Terms__c at generation time');
        System.assertEquals(q.Is_Rush_Order__c, log.Is_Rush_Order__c,
            'Snapshot should match Quote.Is_Rush_Order__c');
    }

    /** paymentTermsDisplay returns client-facing prose for each picklist value */
    @isTest
    static void testPaymentTermsDisplay() {
        Quote q = [SELECT Id, Payment_Terms__c, Is_Rush_Order__c FROM Quote LIMIT 1];

        // Case 1: 50% Deposit → enriched with "Balance Due on Completion"
        q.Payment_Terms__c = '50% Deposit';
        q.Is_Rush_Order__c = false;
        update q;

        PageReference pageRef = Page.QuotePDF;
        pageRef.getParameters().put('id', q.Id);
        Test.setCurrentPage(pageRef);
        QuotePDFController c1 = new QuotePDFController();
        System.assertEquals('50% Deposit, Balance Due on Completion',
            c1.getPaymentTermsDisplay(),
            '50% Deposit should render with Balance Due on Completion suffix');

        // Case 2: On Consignment → unchanged
        q.Payment_Terms__c = 'On Consignment';
        update q;
        QuotePDFController c2 = new QuotePDFController();
        System.assertEquals('On Consignment', c2.getPaymentTermsDisplay());

        // Case 3: Payment In Full without Rush → unchanged
        q.Payment_Terms__c = 'Payment In Full';
        q.Is_Rush_Order__c = false;
        update q;
        QuotePDFController c3 = new QuotePDFController();
        System.assertEquals('Payment In Full', c3.getPaymentTermsDisplay());

        // Case 4: Payment In Full WITH Rush → Expedited Commission suffix
        q.Is_Rush_Order__c = true;
        update q;
        QuotePDFController c4 = new QuotePDFController();
        System.assertEquals('Payment In Full — Expedited Commission',
            c4.getPaymentTermsDisplay(),
            'Rush + Payment In Full should render Expedited Commission');
    }

    /** Mock that returns a small JPEG blob */
    private class ProductImageMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            res.setHeader('Content-Type', 'image/jpeg');
            res.setBodyAsBlob(Blob.valueOf('fake-image-data'));
            return res;
        }
    }

    /** Mock that returns a 404 error */
    private class ProductImageErrorMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(404);
            res.setBody('Not Found');
            return res;
        }
    }
}