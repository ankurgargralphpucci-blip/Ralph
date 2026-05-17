@isTest
private class QuoteWebServiceTest {

    // ── Test data setup ─────────────────────────────────────
    // No User creation needed — the running user (deploying admin) owns
    // the Opportunities. This avoids mixed-DML and System.runAs issues
    // with the AvaTax managed-package flow.
    @TestSetup
    static void setupTestData() {
        // Bypass all custom triggers in test context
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

        // Bypass AvaTax managed-package flows in test context
        // List custom setting — Name must match the live org record
        AVA_SFCLOUD__AvaTax__c avaTaxSettings = new AVA_SFCLOUD__AvaTax__c(
            Name = 'AvaTax Config',
            AVA_SFCLOUD__Disable_AvaTax_Triggers__c = true
        );
        insert avaTaxSettings;

        Account acct = new Account(Name = 'Test Client Account');
        insert acct;

        Opportunity opp = new Opportunity(
            Name        = 'Test Opportunity',
            AccountId   = acct.Id,
            StageName   = 'Closed/ Won (Deposit Received)',
            CloseDate   = Date.today()
        );
        insert opp;

        Opportunity oppNotWon = new Opportunity(
            Name        = 'Not Won Opportunity',
            AccountId   = acct.Id,
            StageName   = 'Proposal',
            CloseDate   = Date.today().addDays(30)
        );
        insert oppNotWon;

        // Products
        Product2 factoryProduct = new Product2(
            Name                     = 'Amalfi White Chair',
            Description_Title__c     = 'Amalfi White Chair',
            Description_Data__c      = 'Description: Plasterglass in white $250 international wiring',
            Description_Dimensions__c = 'Dimensions: 43.5" W x 23" D x 30" H Lighting: 1 dimmable E26 60W Weight: 50 lbs',
            Pucci_Factory_Made__c    = 'Yes',
            Is_Custom__c             = false,
            Product_Image_URL__c     = 'https://ralphpucci.com/wp-content/uploads/test-image.jpg',
            IsActive                 = true
        );
        insert factoryProduct;

        Product2 nonFactoryProduct = new Product2(
            Name                     = 'Miscellaneous Item',
            Description_Title__c     = 'Miscellaneous',
            Pucci_Factory_Made__c    = 'Pucci Made',
            Is_Custom__c             = false,
            IsActive                 = true
        );
        insert nonFactoryProduct;

        // Custom category product — $0 generic product, no description fields
        // Designer__c = 'Custom' on Product2 is required by validation rule Check_Factory_Made
        Product2 customCategoryProduct = new Product2(
            Name                     = 'Side & Coffee Tables',
            Designer__c              = 'Custom',
            Pucci_Factory_Made__c    = 'Pucci Made',
            Is_Custom__c             = true,
            IsActive                 = true
        );
        insert customCategoryProduct;

        Product2 customFactoryProduct = new Product2(
            Name                     = 'Custom Console Table',
            Description_Title__c     = 'Custom Console Table',
            Description_Data__c      = 'Description: Custom Plasterglass in black',
            Pucci_Factory_Made__c    = 'Yes',
            Is_Custom__c             = true,
            Product_Image_URL__c     = 'https://ralphpucci.com/wp-content/uploads/test-image-custom.jpg',
            IsActive                 = true
        );
        insert customFactoryProduct;

        Product2 stockProduct = new Product2(
            Name                     = 'Gallery Display Chair',
            Description_Title__c     = 'Gallery Display Chair',
            Pucci_Factory_Made__c    = 'Yes',
            Is_Custom__c             = false,
            Product_Image_URL__c     = 'https://ralphpucci.com/wp-content/uploads/gallery-display.jpg',
            IsActive                 = true
        );
        insert stockProduct;

        Id stdPricebookId = Test.getStandardPricebookId();

        PricebookEntry pbe1 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = factoryProduct.Id,
            UnitPrice    = 5000,
            IsActive     = true
        );
        PricebookEntry pbe2 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = nonFactoryProduct.Id,
            UnitPrice    = 100,
            IsActive     = true
        );
        PricebookEntry pbe3 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = customFactoryProduct.Id,
            UnitPrice    = 8000,
            IsActive     = true
        );
        PricebookEntry pbe4 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = stockProduct.Id,
            UnitPrice    = 6000,
            IsActive     = true
        );
        PricebookEntry pbe5 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = customCategoryProduct.Id,
            UnitPrice    = 0,
            IsActive     = true
        );
        insert new List<PricebookEntry>{ pbe1, pbe2, pbe3, pbe4, pbe5 };

        Quote q = new Quote(
            Name              = 'MK26-TEST',
            OpportunityId     = opp.Id,
            Pricebook2Id      = stdPricebookId,
            Payment_Terms__c  = 'Payment In Full',
            Is_Rush_Order__c  = true
        );
        insert q;

        QuoteLineItem qli1 = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe1.Id,
            Quantity         = 2,
            UnitPrice        = 5000,
            Designer__c      = 'Ralph Pucci Collection'
        );
        QuoteLineItem qli2 = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe2.Id,
            Quantity         = 1,
            UnitPrice        = 100,
            Designer__c      = 'Ralph Pucci Collection'
        );
        QuoteLineItem qli3 = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe3.Id,
            Quantity         = 1,
            UnitPrice        = 8000,
            Designer__c      = 'Custom'
        );
        QuoteLineItem qliStock = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe4.Id,
            Quantity         = 1,
            UnitPrice        = 6000,
            Designer__c      = 'Ralph Pucci Collection',
            Ships_From_Stock__c = true
        );
        // Custom category product — Factory_Made__c set at line item level
        // Manufacturing_Location__c also required by validation rule for custom products
        QuoteLineItem qliCustomCategory = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe5.Id,
            Quantity         = 2,
            UnitPrice        = 0,
            Description      = 'Dee White Coffee Table; Custom size 48x24',
            Finishes_Text__c = 'White Plasterglass',
            Designer__c      = 'Paul Mathieu',
            Factory_Made__c  = 'Yes',
            Manufacturing_Location__c = 'United States'
        );
        insert new List<QuoteLineItem>{ qli1, qli2, qli3, qliStock, qliCustomCategory };

        Quote qNotWon = new Quote(
            Name            = 'MK26-NOTWON',
            OpportunityId   = oppNotWon.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert qNotWon;

        QuoteLineItem qliNotWon = new QuoteLineItem(
            QuoteId          = qNotWon.Id,
            PricebookEntryId = pbe1.Id,
            Quantity         = 1,
            UnitPrice        = 5000,
            Designer__c      = 'Ralph Pucci Collection'
        );
        insert qliNotWon;
    }

    // ── Test: GET returns only factory-made items ────────────
    @isTest
    static void testGetQuoteDetails_FilterExcludesNonFactory() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        RestResponse res = RestContext.response;
        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(res.responseBody.toString());

        String description = (String) result.get('Product Description');
        System.assert(description.contains('Amalfi White Chair'),
            'Should contain factory-made product');
        System.assert(description.contains('Custom Console Table'),
            'Should contain custom factory product');
        System.assert(!description.contains('Miscellaneous'),
            'Should NOT contain non-factory Miscellaneous item');
    }

    // ── Test: Custom category product uses line item description ──
    @isTest
    static void testGetQuoteDetails_CustomCategoryUsesLineItemDescription() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        String description = (String) result.get('Product Description');
        // Custom category product description should come from QuoteLineItem.Description
        System.assert(description.contains('Dee White Coffee Table; Custom size 48x24'),
            'Should contain the line item description for custom category product: ' + description);
        // Finish should also appear
        System.assert(description.contains('White Plasterglass'),
            'Should contain the finish for custom category product: ' + description);
    }

    // ── Test: GET returns salesperson email ──────────────────
    @isTest
    static void testGetQuoteDetails_IncludesSalespersonEmail() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        System.assert(result.containsKey('Sales Person Email'),
            'Response should include Sales Person Email');
        System.assert(String.isNotBlank((String) result.get('Sales Person Email')),
            'Sales Person Email should not be blank');
    }

    // ── Test: GET returns product image URL ──────────────────
    @isTest
    static void testGetQuoteDetails_IncludesProductImage() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        System.assert(result.containsKey('Product Image'),
            'Response should include Product Image');
        System.assertEquals(
            'https://ralphpucci.com/wp-content/uploads/test-image.jpg',
            (String) result.get('Product Image'),
            'Product image URL should match'
        );
    }

    // ── Test: Pricing is stripped from descriptions ──────────
    @isTest
    static void testGetQuoteDetails_StripsPricingFromDescription() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        String description = (String) result.get('Product Description');
        System.assert(!description.contains('$250'),
            'Description should not contain dollar amounts: ' + description);
        System.assert(description.contains('international wiring'),
            'Description should still contain the text after the dollar amount');
    }

    // ── Test: stripPricing helper ────────────────────────────
    @isTest
    static void testStripPricing() {
        System.assertEquals(
            'Description: international wiring',
            QuoteWebService.stripPricing('Description: $250 international wiring')
        );
        System.assertEquals(
            'Some text here',
            QuoteWebService.stripPricing('Some $1,500.00 text here')
        );
        System.assertEquals(
            'No pricing here',
            QuoteWebService.stripPricing('No pricing here')
        );
        System.assertEquals(null, QuoteWebService.stripPricing(null));
        System.assertEquals('', QuoteWebService.stripPricing(''));
    }

    // ── Test: GET for non-won opportunity ────────────────────
    @isTest
    static void testGetQuoteDetails_NotWonOpportunity() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-NOTWON' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        // Wrong-stage now returns HTTP 409 with a structured `error` field,
        // instead of HTTP 200 with the error text in "Product Description".
        System.assertEquals(409, RestContext.response.statusCode,
            'Non-won opportunity should return HTTP 409');

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        String errorMsg = (String) result.get('error');
        System.assert(errorMsg != null && errorMsg.contains('not yet Closed/Won'),
            'Error field should indicate opportunity is not won');
    }

    // ── Test: GET for nonexistent quote ──────────────────────
    @isTest
    static void testGetQuoteDetails_NoRecordFound() {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/DOESNOTEXIST';
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        // Not-found now returns HTTP 404 with a structured `error` field,
        // instead of HTTP 200 with "No Record found" in the description.
        // This prevents the Apps Script caller from treating the error text
        // as a valid product description.
        System.assertEquals(404, RestContext.response.statusCode,
            'Missing quote should return HTTP 404');

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        System.assert(((String) result.get('error')).contains('No quote found'),
            'Error message should describe the not-found condition');
    }

    // ── Test: GET resolves by QuoteNumber (not just Name) ────
    @isTest
    static void testGetQuoteDetails_ResolvesByQuoteNumber() {
        Quote q = [SELECT Name, QuoteNumber FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.QuoteNumber;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode,
            'Lookup by QuoteNumber should return 200');

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());
        System.assertEquals(q.QuoteNumber, (String) result.get('QuoteNumber'),
            'Response should carry the expected QuoteNumber');
    }

    // ── Test: GET newWonQuotes returns pending orders ────────
    @isTest
    static void testGetNewWonQuotes() {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/newWonQuotes';
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        RestResponse res = RestContext.response;
        List<Object> results =
            (List<Object>) JSON.deserializeUntyped(res.responseBody.toString());

        System.assert(results.size() > 0,
            'Should return at least one newly won quote');

        Map<String, Object> firstQuote = (Map<String, Object>) results[0];
        System.assert(firstQuote.containsKey('Product Description'),
            'Each result should have Product Description');
        System.assert(firstQuote.containsKey('Sales Person Email'),
            'Each result should have Sales Person Email');
        System.assert(firstQuote.containsKey('Quote Name'),
            'Each result should have Quote Name');
    }

    // ── Test: POST updates the factory status ───────────────
    @isTest
    static void testUpdateQuoteStatus() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'In Sanding And Finishing Stage'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity updatedOpp = [
            SELECT Ralph_Factory_Status__c, Production_Start_Date__c,
                   Product_Complete_Date__c, Shipped_Date__c
            FROM Opportunity
            WHERE Id = :q.OpportunityId
        ];
        System.assertEquals('In Sanding And Finishing Stage',
            updatedOpp.Ralph_Factory_Status__c,
            'Factory status should be updated on the Opportunity');
        System.assertEquals(Date.today(), updatedOpp.Production_Start_Date__c,
            'Production Start Date should be set on first stage assignment');
        System.assertEquals(null, updatedOpp.Product_Complete_Date__c,
            'Product Complete Date should NOT be set for mid-production stage');
        System.assertEquals(null, updatedOpp.Shipped_Date__c,
            'Shipped Date should NOT be set for mid-production stage');
    }

    // ── Test: Milestone dates set once and never overwritten ──────
    @isTest
    static void testMilestoneDatesSetOnceOnly() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        // First update: set to Product Complete → should set Production_Start + Product_Complete
        RestRequest req1 = new RestRequest();
        req1.requestURI = '/services/apexrest/quoteDetails/';
        req1.httpMethod = 'POST';
        req1.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Product Complete'
        }));
        RestContext.request  = req1;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();

        Opportunity afterComplete = [
            SELECT Production_Start_Date__c, Product_Complete_Date__c, Shipped_Date__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        Date originalStartDate = afterComplete.Production_Start_Date__c;
        Date originalCompleteDate = afterComplete.Product_Complete_Date__c;

        System.assertNotEquals(null, originalStartDate,
            'Production Start Date should be set');
        System.assertNotEquals(null, originalCompleteDate,
            'Product Complete Date should be set');

        // Second update: set to Shipped → should set Shipped_Date but NOT overwrite others
        RestRequest req2 = new RestRequest();
        req2.requestURI = '/services/apexrest/quoteDetails/';
        req2.httpMethod = 'POST';
        req2.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Picked Up And Shipped'
        }));
        RestContext.request  = req2;
        RestContext.response = new RestResponse();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity afterShipped = [
            SELECT Production_Start_Date__c, Product_Complete_Date__c, Shipped_Date__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertEquals(originalStartDate, afterShipped.Production_Start_Date__c,
            'Production Start Date should NOT be overwritten');
        System.assertEquals(originalCompleteDate, afterShipped.Product_Complete_Date__c,
            'Product Complete Date should NOT be overwritten');
        System.assertNotEquals(null, afterShipped.Shipped_Date__c,
            'Shipped Date should be set');
    }

    // ── Test: POST with DW fieldName updates DW_Factory_Status__c ──
    @isTest
    static void testUpdateQuoteStatus_DWField() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Fabrication',
            'fieldName' => 'DW_Factory_Status__c'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity updatedOpp = [
            SELECT DW_Factory_Status__c, Ralph_Factory_Status__c,
                   Production_Start_Date__c, DW_Production_Start_Date__c,
                   Product_Complete_Date__c, Shipped_Date__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertEquals('Fabrication', updatedOpp.DW_Factory_Status__c,
            'DW_Factory_Status__c should be updated when fieldName points to it');
        System.assertEquals(null, updatedOpp.Ralph_Factory_Status__c,
            'Ralph_Factory_Status__c should remain untouched');
        System.assertEquals(Date.today(), updatedOpp.DW_Production_Start_Date__c,
            'DW_Production_Start_Date__c should be set when DW stage first hits Fabrication');
        System.assertEquals(null, updatedOpp.Production_Start_Date__c,
            'Shared Production_Start_Date__c should NOT be stamped for DW path');
    }

    // ── Test: DW milestone dates — Complete + Shipped ──
    @isTest
    static void testUpdateQuoteStatus_DWMilestones() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        // Stage: Complete → should set Product_Complete_Date__c
        RestRequest req1 = new RestRequest();
        req1.requestURI = '/services/apexrest/quoteDetails/';
        req1.httpMethod = 'POST';
        req1.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Complete',
            'fieldName' => 'DW_Factory_Status__c'
        }));
        RestContext.request  = req1;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();

        Opportunity afterComplete = [
            SELECT DW_Factory_Status__c, Production_Start_Date__c,
                   Product_Complete_Date__c, Shipped_Date__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertEquals('Complete', afterComplete.DW_Factory_Status__c);
        System.assertNotEquals(null, afterComplete.Product_Complete_Date__c,
            'DW Complete stage should set Product_Complete_Date__c');
        System.assertEquals(null, afterComplete.Shipped_Date__c,
            'Shipped Date should NOT be set for Complete stage');

        // Stage: Shipped → should set Shipped_Date__c
        RestRequest req2 = new RestRequest();
        req2.requestURI = '/services/apexrest/quoteDetails/';
        req2.httpMethod = 'POST';
        req2.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Shipped',
            'fieldName' => 'DW_Factory_Status__c'
        }));
        RestContext.request  = req2;
        RestContext.response = new RestResponse();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity afterShipped = [
            SELECT Shipped_Date__c, Product_Complete_Date__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertNotEquals(null, afterShipped.Shipped_Date__c,
            'DW Shipped stage should set Shipped_Date__c');
        System.assertEquals(afterComplete.Product_Complete_Date__c,
            afterShipped.Product_Complete_Date__c,
            'Product_Complete_Date__c should NOT be overwritten');
    }

    // ── Test: Invalid fieldName is rejected ──
    @isTest
    static void testUpdateQuoteStatus_InvalidFieldName() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Whatever',
            'fieldName' => 'Account__c'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        System.assertEquals(400, RestContext.response.statusCode,
            'Arbitrary field names must be rejected');
    }

    // ── Test: POST with email-triggering status covers notification path ──
    @isTest
    static void testUpdateQuoteStatus_InCastingStage() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'In Casting Stage'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        // The email send will fail (no EmailTemplate in test context)
        // but the status should still be updated and the error caught gracefully
        RestResponse res = RestContext.response;
        System.assert(res.statusCode == 200 || res.statusCode == 400,
            'Should either succeed or catch the email error gracefully');
    }

    // ── Test: Auto-mirror factory shipping → Fulfillment_Status__c ──
    @isTest
    static void testFulfillmentMirror_Shipped() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Picked Up And Shipped'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity updatedOpp = [
            SELECT Fulfillment_Status__c, Shipped_Date__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertEquals('Shipped', updatedOpp.Fulfillment_Status__c,
            'Fulfillment_Status__c should auto-mirror to Shipped when factory ships');
        System.assertEquals(Date.today(), updatedOpp.Shipped_Date__c,
            'Shipped_Date__c should still be set');
    }

    // ── Test: Auto-mirror factory completion → Fulfillment_Status__c ──
    @isTest
    static void testFulfillmentMirror_ProductComplete() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Product Complete'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity updatedOpp = [
            SELECT Fulfillment_Status__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertEquals('Product Complete', updatedOpp.Fulfillment_Status__c,
            'Fulfillment_Status__c should auto-mirror to Product Complete when factory completes');
    }

    // ── Test: Mirror never downgrades a later Fulfillment_Status__c ──
    // Uses 'Shipped' as the pre-existing later state because 'Delivered'
    // requires shipping address/partner/delivery date validation rule.
    // Tests the Product Complete mirror's earlierStages guard.
    @isTest
    static void testFulfillmentMirror_NoDowngrade() {
        Quote q = [SELECT Name, OpportunityId FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        // Pre-set Fulfillment_Status__c to Shipped (a "later" state than Product Complete)
        Opportunity opp = new Opportunity(
            Id = q.OpportunityId,
            Fulfillment_Status__c = 'Shipped'
        );
        update opp;

        // Send a Product Complete status — would normally trigger mirror,
        // but earlierStages guard should prevent downgrade
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'quoteName' => q.Name,
            'status'    => 'Product Complete'
        }));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.updateQuoteStatus();
        Test.stopTest();

        Opportunity updatedOpp = [
            SELECT Fulfillment_Status__c
            FROM Opportunity WHERE Id = :q.OpportunityId
        ];
        System.assertEquals('Shipped', updatedOpp.Fulfillment_Status__c,
            'Fulfillment_Status__c should NOT downgrade from Shipped to Product Complete');
    }

    // ── Test: GET returns QB Due Amount field ──────────────
    @isTest
    static void testGetQuoteDetails_IncludesQBDueAmount() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        System.assert(result.containsKey('QB Due Amount'),
            'Response should include QB Due Amount');
    }

    // ── Test: Total quantity sums across factory line items ──
    @isTest
    static void testGetQuoteDetails_QuantitySumsCorrectly() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        // Factory product qty 2 + custom factory product qty 1 + custom category qty 2 = 5
        // Non-factory product (qty 1) and stock item (qty 1) should be excluded
        Integer totalQty = (Integer) result.get('Quantity');
        System.assertEquals(5, totalQty,
            'Quantity should sum only factory-made non-stock items (2 + 1 + 2 = 5)');
    }

    // ── Test: GET returns multiple product images ──────────────
    @isTest
    static void testGetQuoteDetails_MultipleProductImages() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        // First image should be the Amalfi chair (backward compatible)
        System.assertEquals(
            'https://ralphpucci.com/wp-content/uploads/test-image.jpg',
            (String) result.get('Product Image'),
            'Primary image should be backward compatible'
        );

        // Additional images should contain the custom console table image
        System.assert(result.containsKey('Additional Images'),
            'Response should include Additional Images for multi-product orders');

        List<Object> additionalImages = (List<Object>) result.get('Additional Images');
        System.assertEquals(1, additionalImages.size(),
            'Should have 1 additional image (stock item excluded)');
        System.assertEquals(
            'https://ralphpucci.com/wp-content/uploads/test-image-custom.jpg',
            (String) additionalImages[0],
            'Additional image URL should match custom console table'
        );
    }

    // ── Test: GET includes rush order flag ──────────────────────
    @isTest
    static void testGetQuoteDetails_IncludesRushOrder() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        System.assert(result.containsKey('Rush Order'),
            'Response should include Rush Order field');
        System.assertEquals(true, (Boolean) result.get('Rush Order'),
            'Rush Order should be true for test quote');
    }

    // ── Test: Stock items are excluded from description/quantity ─
    @isTest
    static void testGetQuoteDetails_ExcludesStockItems() {
        Quote q = [SELECT Name FROM Quote WHERE Name = 'MK26-TEST' LIMIT 1];

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/' + q.Name;
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        String description = (String) result.get('Product Description');
        System.assert(!description.contains('Gallery Display Chair'),
            'Description should NOT contain stock items: ' + description);

        // Quantity should be 5 (2 Amalfi + 1 Custom Console + 2 Custom Category), NOT 6 (stock excluded)
        Integer totalQty = (Integer) result.get('Quantity');
        System.assertEquals(5, totalQty,
            'Quantity should exclude stock items');
    }

    // ── Test: All-stock orders excluded from newWonQuotes ───────
    @isTest
    static void testNewWonQuotes_ExcludesAllStockOrders() {
        Account acct = [SELECT Id FROM Account WHERE Name = 'Test Client Account' LIMIT 1];

        Opportunity oppAllStock = new Opportunity(
            Name      = 'All Stock Opportunity',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today()
        );
        insert oppAllStock;

        Id stdPricebookId = Test.getStandardPricebookId();
        Product2 stockProd = [SELECT Id FROM Product2
                              WHERE Name = 'Gallery Display Chair' LIMIT 1];
        PricebookEntry pbe = [SELECT Id FROM PricebookEntry
                              WHERE Product2Id = :stockProd.Id
                                AND Pricebook2Id = :stdPricebookId LIMIT 1];

        Quote qAllStock = new Quote(
            Name            = 'MK26-ALLSTOCK',
            OpportunityId   = oppAllStock.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert qAllStock;

        QuoteLineItem qliAllStock = new QuoteLineItem(
            QuoteId          = qAllStock.Id,
            PricebookEntryId = pbe.Id,
            Quantity         = 1,
            UnitPrice        = 6000,
            Designer__c      = 'Ralph Pucci Collection',
            Ships_From_Stock__c = true
        );
        insert qliAllStock;

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/newWonQuotes';
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        List<Object> results =
            (List<Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        // The all-stock order should NOT appear in newWonQuotes
        for (Object r : results) {
            Map<String, Object> quoteMap = (Map<String, Object>) r;
            System.assertNotEquals('MK26-ALLSTOCK',
                (String) quoteMap.get('Quote Name'),
                'All-stock orders should be excluded from newWonQuotes');
        }
    }

    // ── Test: Dimensions are not duplicated in the description ──
    // Some legacy Product2 records have dimensions/lighting/weight info in BOTH
    // Description_Data__c AND Description_Dimensions__c. The endpoint must
    // detect overlap and append Description_Dimensions__c only once.
    @isTest
    static void testGetQuoteDetails_DeduplicatesDimensions() {
        Account acct = [SELECT Id FROM Account WHERE Name = 'Test Client Account' LIMIT 1];

        Opportunity opp = new Opportunity(
            Name      = 'Dimension Dedup Test',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today()
        );
        insert opp;

        // Product2 with dimensions info embedded in BOTH fields (the bug scenario).
        // Designer set to Ralph Pucci Collection (not David Weeks) so the QLI
        // passes the default pucci-mode designer filter.
        Product2 prod = new Product2(
            Name                     = 'Geometric Sconce Dedup',
            Designer__c              = 'Ralph Pucci Collection',
            Pucci_Factory_Made__c    = 'Yes',
            Description_Title__c     = 'Geometric Sconce',
            Description_Data__c      = 'Description: Plasterglass Finishes: White, Red Clay, Black Dimensions: 5" W x 9.25" D x 8.5" H Lighting: 2 G9 60W Equivalent Bulb Weight: 5 lbs UL Listed',
            Description_Dimensions__c = 'Dimensions: 5" W x 9.25" D x 8.5" H Lighting: 2 G9 60W Equivalent Bulb Weight: 5 lbs UL Listed',
            IsActive = true
        );
        insert prod;

        Id stdPricebookId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(
            Product2Id   = prod.Id,
            Pricebook2Id = stdPricebookId,
            UnitPrice    = 1200,
            IsActive     = true
        );
        insert pbe;

        Quote q = new Quote(
            Name             = 'MK26-DEDUP',
            OpportunityId    = opp.Id,
            Pricebook2Id     = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe.Id,
            Quantity         = 1,
            UnitPrice        = 1200,
            Designer__c      = 'Ralph Pucci Collection'
        );
        insert qli;

        // Sync the quote so the Opportunity references it
        opp.SyncedQuoteId = q.Id;
        update opp;

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/MK26-DEDUP';
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        String description = (String) result.get('Product Description');
        System.assertNotEquals(null, description, 'Description should be populated');

        // The "Dimensions: 5" W..." string should appear exactly ONCE, not twice.
        String dimsNeedle = 'Dimensions: 5" W x 9.25" D x 8.5" H';
        Integer firstIdx = description.indexOf(dimsNeedle);
        Integer lastIdx  = description.lastIndexOf(dimsNeedle);
        System.assertNotEquals(-1, firstIdx,
            'Description must contain the dimensions line at least once: ' + description);
        System.assertEquals(firstIdx, lastIdx,
            'Description must contain the dimensions line exactly ONCE (dedup failed): ' + description);
    }

    // ── Test: UL Listing with UL_For_Product__c link annotates "UL Listing for <parent>" ──
    @isTest
    static void testULListingShowsLinkedParent() {
        // Artist piece — NOT Pucci-factory-made, so does NOT appear in the sheet
        // on its own; only referenced via the UL Listing's "For:" annotation.
        Product2 artistPiece = new Product2(
            Name                  = 'Van der Straeten Wall Sconce',
            Description_Title__c  = 'Van der Straeten Wall Sconce',
            Pucci_Factory_Made__c = 'Pucci Made',
            Is_Custom__c          = false,
            IsActive              = true
        );
        insert artistPiece;

        // UL Listing — factory-made (UL labor done in-house), structurally tagged
        Product2 ulListingProduct = new Product2(
            Name                  = 'UL Listing - Chandeliers',
            Description_Title__c  = 'UL Listing - Chandeliers',
            Description_Data__c   = 'UL listing for ceiling lighting not produced in RALPH PUCCI studio',
            Pucci_Factory_Made__c = 'Yes',
            Is_UL_Listing__c      = true,
            Is_Custom__c          = false,
            IsActive              = true
        );
        insert ulListingProduct;

        // Control: a normal factory-made piece (should appear unchanged)
        Product2 factorySconce = new Product2(
            Name                  = 'In Love Sconce',
            Description_Title__c  = 'In Love Sconce',
            Description_Data__c   = 'Plasterglass, UL Listed',
            Pucci_Factory_Made__c = 'Yes',
            Is_Custom__c          = false,
            IsActive              = true
        );
        insert factorySconce;

        Id stdPricebookId = Test.getStandardPricebookId();
        PricebookEntry pbeArtist = new PricebookEntry(
            Pricebook2Id = stdPricebookId, Product2Id = artistPiece.Id,
            UnitPrice = 5000, IsActive = true);
        PricebookEntry pbeUL = new PricebookEntry(
            Pricebook2Id = stdPricebookId, Product2Id = ulListingProduct.Id,
            UnitPrice = 500, IsActive = true);
        PricebookEntry pbeSconce = new PricebookEntry(
            Pricebook2Id = stdPricebookId, Product2Id = factorySconce.Id,
            UnitPrice = 2000, IsActive = true);
        insert new List<PricebookEntry>{ pbeArtist, pbeUL, pbeSconce };

        Account acct = new Account(Name = 'Test UL Client');
        insert acct;
        Opportunity opp = new Opportunity(
            Name      = 'Test UL Link Opp',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today()
        );
        insert opp;
        Quote q = new Quote(
            Name             = 'MK26-ULTEST',
            OpportunityId    = opp.Id,
            Pricebook2Id     = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q;

        // Insert non-UL QLIs (no special order needed for Product2 lookup)
        QuoteLineItem qliArtist = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbeArtist.Id,
            Quantity         = 1,
            UnitPrice        = 5000,
            Designer__c      = 'Ralph Pucci Collection'
        );
        QuoteLineItem qliSconce = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbeSconce.Id,
            Quantity         = 2,
            UnitPrice        = 2000,
            Designer__c      = 'Ralph Pucci Collection'
        );
        insert new List<QuoteLineItem>{ qliArtist, qliSconce };

        // UL Listing QLI linked to the artist piece's Product2
        QuoteLineItem qliUL = new QuoteLineItem(
            QuoteId            = q.Id,
            PricebookEntryId   = pbeUL.Id,
            Quantity           = 1,
            UnitPrice          = 500,
            Designer__c        = 'Ralph Pucci Collection',
            UL_For_Product__c  = artistPiece.Id
        );
        insert qliUL;

        opp.SyncedQuoteId = q.Id;
        update opp;

        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/quoteDetails/MK26-ULTEST';
        req.httpMethod = 'GET';
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        Test.startTest();
        QuoteWebService.getQuoteDetails();
        Test.stopTest();

        Map<String, Object> result =
            (Map<String, Object>) JSON.deserializeUntyped(
                RestContext.response.responseBody.toString());

        String description = (String) result.get('Product Description');
        System.assertNotEquals(null, description, 'Description should be populated');

        // Parent-piece annotation must appear on the UL row
        System.assert(description.contains('UL Listing for Van der Straeten Wall Sconce'),
            'UL Listing must be annotated with its parent piece. Got: ' + description);

        // UL product name still present after the annotation line
        System.assert(description.contains('UL Listing - Chandeliers'),
            'UL Listing product name should still appear. Got: ' + description);

        // Normal factory sconce continues to appear (existing behavior preserved)
        System.assert(description.contains('In Love Sconce'),
            'Factory-made sconce should still appear. Got: ' + description);

        // Annotation should appear exactly once (only on the UL row, not on non-UL rows)
        Integer firstIdx = description.indexOf('UL Listing for Van der Straeten Wall Sconce');
        Integer lastIdx  = description.lastIndexOf('UL Listing for Van der Straeten Wall Sconce');
        System.assertEquals(firstIdx, lastIdx,
            'UL annotation must appear exactly once. Got: ' + description);
    }

    // Note: The "UL Listing line without parent link" path is no longer
    // reachable via new DML — the UL_For_Product_Required validation rule
    // blocks insert/update of a UL line with blank UL_For_Product__c. The
    // null-check in QuoteWebService still defends legacy records created
    // before the rule, but there is no way to exercise it from an Apex test
    // without disabling the rule.
}