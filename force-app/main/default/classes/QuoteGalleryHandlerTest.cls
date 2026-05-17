@isTest
private class QuoteGalleryHandlerTest {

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
            Disable_UpdateProductEntriesTrigger__c = true,
            Gallery_Rep_Mapping__c = 'arianne@ralphpucci.com:Los Angeles,chris@ralphpucci.com:Los Angeles,marissa@ralphpucci.com:Miami,zoe@ralphpucci.com:London'
        );
        insert cs;

        Account acct = new Account(Name = 'Test Account');
        insert acct;

        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            AccountId = acct.Id,
            StageName = 'Closed Won',
            CloseDate = Date.today()
        );
        insert opp;
    }

    /** New quote with no Gallery set defaults to New York (running user not in mapping) */
    @isTest
    static void testDefaultsToNewYork() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        Test.startTest();
        Quote q = new Quote(
            Name = 'Test Quote NY',
            OpportunityId = opp.Id,
            Payment_Terms__c = '50% Deposit'
        );
        insert q;
        Test.stopTest();

        q = [SELECT Gallery__c FROM Quote WHERE Id = :q.Id];
        System.assertEquals('New York', q.Gallery__c,
            'Should default to New York when rep is not in mapping');
    }

    /** Explicitly set Gallery is not overridden by trigger */
    @isTest
    static void testExplicitGalleryNotOverridden() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        Test.startTest();
        Quote q = new Quote(
            Name = 'Test Quote LA Override',
            OpportunityId = opp.Id,
            Payment_Terms__c = '50% Deposit',
            Gallery__c = 'Los Angeles'
        );
        insert q;
        Test.stopTest();

        q = [SELECT Gallery__c FROM Quote WHERE Id = :q.Id];
        System.assertEquals('Los Angeles', q.Gallery__c,
            'Should not override explicitly set gallery');
    }

    /** buildMapping correctly parses Config__c value */
    @isTest
    static void testBuildMapping() {
        Map<String, String> mapping = QuoteGalleryHandler.buildMapping();
        System.assertEquals('Los Angeles', mapping.get('arianne@ralphpucci.com'));
        System.assertEquals('Los Angeles', mapping.get('chris@ralphpucci.com'));
        System.assertEquals('Miami', mapping.get('marissa@ralphpucci.com'));
        System.assertEquals('London', mapping.get('zoe@ralphpucci.com'));
        System.assertEquals(null, mapping.get('michael@ralphpucci.com'),
            'Unlisted reps should not be in mapping');
    }

    /** setGallery uses mapping when email is found */
    @isTest
    static void testSetGalleryWithMapping() {
        Opportunity opp = [SELECT Id, Owner.Email FROM Opportunity LIMIT 1];
        String ownerEmail = opp.Owner.Email.toLowerCase();

        // Set the override so the running user maps to Miami
        QuoteGalleryHandler.testMappingOverride = new Map<String, String>{
            ownerEmail => 'Miami'
        };

        Quote q = new Quote(
            Name = 'Test Quote Direct',
            OpportunityId = opp.Id,
            Payment_Terms__c = '50% Deposit'
        );

        Test.startTest();
        QuoteGalleryHandler.setGallery(new List<Quote>{ q });
        Test.stopTest();

        System.assertEquals('Miami', q.Gallery__c,
            'setGallery should set Miami when email matches mapping');
    }

    /** setGallery skips quotes that already have Gallery set */
    @isTest
    static void testSetGallerySkipsExisting() {
        Opportunity opp = [SELECT Id FROM Opportunity LIMIT 1];

        Quote q = new Quote(
            Name = 'Test Quote Skip',
            OpportunityId = opp.Id,
            Payment_Terms__c = '50% Deposit',
            Gallery__c = 'London'
        );

        QuoteGalleryHandler.testMappingOverride = new Map<String, String>{
            'anyone@test.com' => 'Miami'
        };

        Test.startTest();
        QuoteGalleryHandler.setGallery(new List<Quote>{ q });
        Test.stopTest();

        System.assertEquals('London', q.Gallery__c,
            'setGallery should not overwrite existing Gallery__c');
    }

    /** setGallery handles empty list gracefully */
    @isTest
    static void testSetGalleryEmptyList() {
        Test.startTest();
        QuoteGalleryHandler.setGallery(new List<Quote>());
        Test.stopTest();
        // No exception = pass
    }
}