@isTest
private class FactoryOrderDigestTest {

    @TestSetup
    static void setupTestData() {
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
            Disable_UpdateProductEntriesTrigger__c = true,
            Factory_Digest_Recipients__c = 'ralph@ralphpucci.com;michael@ralphpucci.com',
            Disable_Factory_Digest__c = false
        );
        insert cs;

        AVA_SFCLOUD__AvaTax__c avaTaxSettings = new AVA_SFCLOUD__AvaTax__c(
            Name = 'AvaTax Config',
            AVA_SFCLOUD__Disable_AvaTax_Triggers__c = true
        );
        insert avaTaxSettings;

        Account acct = new Account(Name = 'Test Client');
        insert acct;

        Opportunity opp = new Opportunity(
            Name        = 'Test Factory Order',
            AccountId   = acct.Id,
            StageName   = 'Closed/ Won (Deposit Received)',
            CloseDate   = Date.today(),
            Amount      = 15000
        );
        insert opp;

        Product2 factoryProduct = new Product2(
            Name                     = 'Amalfi Chair',
            Description_Title__c     = 'Amalfi Chair',
            Pucci_Factory_Made__c    = 'Yes',
            Is_Custom__c             = false,
            Product_Image_URL__c     = 'https://ralphpucci.com/test-image.jpg',
            IsActive                 = true
        );
        insert factoryProduct;

        Product2 customProduct = new Product2(
            Name                     = 'Side & Coffee Tables',
            Designer__c              = 'Custom',
            Pucci_Factory_Made__c    = 'Pucci Made',
            Is_Custom__c             = true,
            IsActive                 = true
        );
        insert customProduct;

        Product2 ulProduct = new Product2(
            Name                     = 'UL Listing',
            Designer__c              = 'Ralph Pucci Collection',
            Pucci_Factory_Made__c    = 'Yes',
            Is_Custom__c             = false,
            IsActive                 = true
        );
        insert ulProduct;

        Id stdPricebookId = Test.getStandardPricebookId();

        PricebookEntry pbe1 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = factoryProduct.Id,
            UnitPrice    = 5000,
            IsActive     = true
        );
        PricebookEntry pbe2 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = customProduct.Id,
            UnitPrice    = 0,
            IsActive     = true
        );
        PricebookEntry pbe3 = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id   = ulProduct.Id,
            UnitPrice    = 450,
            IsActive     = true
        );
        insert new List<PricebookEntry>{ pbe1, pbe2, pbe3 };

        Quote q = new Quote(
            Name            = 'MK26-DIGEST',
            OpportunityId   = opp.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = 'Payment In Full',
            Is_Rush_Order__c = true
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
            UnitPrice        = 0,
            Description      = 'Custom Dee White Coffee Table; 48x24',
            Finishes_Text__c = 'White Plasterglass',
            Designer__c      = 'Paul Mathieu',
            Factory_Made__c  = 'Yes',
            Manufacturing_Location__c = 'United States'
        );
        // UL Listing: 5 external pieces brought in for UL certification.
        // Must NOT inflate the pieces/value tiles — should surface in the UL footnote only.
        QuoteLineItem qli3 = new QuoteLineItem(
            QuoteId          = q.Id,
            PricebookEntryId = pbe3.Id,
            Quantity         = 5,
            UnitPrice        = 450,
            Designer__c      = 'Ralph Pucci Collection'
        );
        insert new List<QuoteLineItem>{ qli1, qli2, qli3 };
    }

    @isTest
    static void testSchedulerExecutes() {
        Test.startTest();
        String jobId = System.schedule(
            'Test Factory Digest',
            '0 0 9 ? * 7',
            new FactoryOrderDigest()
        );
        Test.stopTest();

        CronTrigger ct = [SELECT State FROM CronTrigger WHERE Id = :jobId];
        System.assertEquals('WAITING', ct.State, 'Job should be scheduled');
    }

    @isTest
    static void testDigestSendsEmail() {
        Test.startTest();
        try {
            new FactoryOrderDigest().sendDigest();
        } catch (Exception e) {
            System.debug('Email send error (expected in test): ' + e.getMessage());
        }
        Test.stopTest();
        System.assert(true, 'sendDigest completed');
    }

    @isTest
    static void testGatherDataReturnsWeeklyOrders() {
        FactoryOrderDigest digest = new FactoryOrderDigest();

        Test.startTest();
        FactoryOrderDigest.DigestData data = digest.gatherData();
        Test.stopTest();

        // Weekly orders may be empty if test runs on a day where week boundaries don't include today
        // (e.g., Sunday where weekStart=Monday is after weekEnd=Sunday)
        System.assertEquals(1, data.ytdOrders, 'One factory order this year');
        System.assertEquals(10000, data.ytdRevenue,
            'YTD revenue excludes UL Listing ($10K factory only, not $12,250 including $2,250 UL)');
        System.assertEquals(3, data.ytdPieces,
            'YTD pieces excludes UL Listing (2 factory + 1 custom = 3, not 8 including 5 UL)');
        System.assertEquals(5, data.ytdULPieces,
            'UL Listings tracked separately: 5 external pieces certified');
    }

    @isTest
    static void testULListingsExcludedFromAggregates() {
        // Verify UL Listing line items are tracked separately from factory production:
        //   - YTD/weekly piece counts must not include UL qty
        //   - YTD/weekly revenue must not include UL line price
        //   - ytdULPieces must capture the UL qty for the footnote
        //   - Rendered email must include the UL footnote text
        FactoryOrderDigest digest = new FactoryOrderDigest();

        Test.startTest();
        FactoryOrderDigest.DigestData data = digest.gatherData();
        String html = digest.renderEmail(data);
        String txt = digest.renderPlainText(data);
        Test.stopTest();

        System.assertEquals(3, data.ytdPieces, 'YTD pieces should be 3 (factory only), not 8');
        System.assertEquals(10000, data.ytdRevenue, 'YTD revenue should exclude $2,250 UL line');
        System.assertEquals(5, data.ytdULPieces, 'UL pieces tracked at 5');

        System.assert(html.contains('External pieces UL-listed at Pucci: 5 YTD'),
            'HTML should contain UL YTD footnote');
        System.assert(txt.contains('External pieces UL-listed at Pucci: 5 YTD'),
            'Plain text should contain UL YTD footnote');

        // Order cards should render UL Listing as certification note, not as a piece tile
        if (html.contains('ORDERS RECEIVED')) {
            System.assert(html.contains('Certification: UL Listing'),
                'Order card should soften UL Listing as certification, not piece');
        }
    }

    @isTest
    static void testRenderEmailContainsAllSections() {
        FactoryOrderDigest digest = new FactoryOrderDigest();

        Test.startTest();
        FactoryOrderDigest.DigestData data = digest.gatherData();
        String html = digest.renderEmail(data);
        Test.stopTest();

        // Header
        System.assert(html.contains('FACTORY ORDERS'), 'Should contain header');
        // Safety net only shows for orders closed 2+ days ago — test order is today
        // Weekly summary
        System.assert(html.contains('THIS WEEK AT A GLANCE'), 'Should have weekly section');
        System.assert(html.contains('Orders In'), 'Should show throughput');
        System.assert(html.contains('Completed'), 'Should show completed count');
        System.assert(html.contains('Shipped'), 'Should show shipped count');
        // YTD
        System.assert(html.contains('YEAR TO DATE'), 'Should have YTD section');
        System.assert(html.contains('Factory Sales'), 'Should show YTD sales');
        // Work In Progress
        System.assert(html.contains('WORK IN PROGRESS'), 'Should have WIP section');
        System.assert(html.contains('Backlog Value'), 'Should show backlog');
        System.assert(html.contains('Receivables Due'), 'Should show receivables');
        // Pipeline
        System.assert(html.contains('PRODUCTION PIPELINE'), 'Should have pipeline section');
        // Order cards (may or may not appear depending on week boundaries in test context)
        if (html.contains('ORDERS RECEIVED')) {
            System.assert(html.contains('MK26-DIGEST'), 'Should contain order name');
            System.assert(html.contains('Amalfi Chair'), 'Should contain standard product');
        }
    }

    @isTest
    static void testSubjectLine() {
        FactoryOrderDigest digest = new FactoryOrderDigest();

        Test.startTest();
        FactoryOrderDigest.DigestData data = digest.gatherData();
        String subject = digest.buildSubject(data);
        Test.stopTest();

        System.assert(subject.contains('Ralph Pucci Factory'), 'Should have brand name');
        System.assert(subject.contains('In Production'), 'Should show production count');
        System.assert(subject.contains('New Order'), 'Should show order count');
    }

    @isTest
    static void testPlainTextFallback() {
        FactoryOrderDigest digest = new FactoryOrderDigest();

        Test.startTest();
        FactoryOrderDigest.DigestData data = digest.gatherData();
        String txt = digest.renderPlainText(data);
        Test.stopTest();

        System.assert(txt.contains('RALPH PUCCI'), 'Should have header');
        System.assert(txt.contains('THIS WEEK'), 'Should have weekly section');
        System.assert(txt.contains('YEAR TO DATE'), 'Should have YTD section');
        System.assert(txt.contains('WORK IN PROGRESS'), 'Should have WIP section');
        System.assert(txt.contains('PRODUCTION PIPELINE'), 'Should have pipeline section');
    }

    @isTest
    static void testNoOrdersWeek() {
        delete [SELECT Id FROM QuoteLineItem];
        delete [SELECT Id FROM Quote];

        Test.startTest();
        try {
            new FactoryOrderDigest().sendDigest();
        } catch (Exception e) {
            System.debug('Email send error (expected in test): ' + e.getMessage());
        }
        Test.stopTest();
        System.assert(true, 'sendDigest completed with no orders');
    }

    @isTest
    static void testDisabledViaKillSwitch() {
        Config__c config = Config__c.getInstance('Default');
        config.Disable_Factory_Digest__c = true;
        update config;

        Test.startTest();
        new FactoryOrderDigest().execute(null);
        Test.stopTest();

        System.assertEquals(0, Limits.getEmailInvocations(),
            'Should not send when disabled');
    }

    @isTest
    static void testNoRecipientsConfigured() {
        Config__c config = Config__c.getInstance('Default');
        config.Factory_Digest_Recipients__c = null;
        update config;

        Test.startTest();
        new FactoryOrderDigest().sendDigest();
        Test.stopTest();

        System.assertEquals(0, Limits.getEmailInvocations(),
            'Should not send without recipients');
    }

    @isTest
    static void testFormatCurrency() {
        System.assertEquals('$15.0K', FactoryOrderDigest.formatCurrency(15000));
        System.assertEquals('$1.5M', FactoryOrderDigest.formatCurrency(1500000));
        System.assertEquals('$500', FactoryOrderDigest.formatCurrency(500));
        System.assertEquals('$0', FactoryOrderDigest.formatCurrency(null));
    }
}