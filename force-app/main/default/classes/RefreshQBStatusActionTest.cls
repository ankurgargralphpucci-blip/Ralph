@isTest
private class RefreshQBStatusActionTest {

    @testSetup
    static void setupTestData() {
        Config__c cusSet = new Config__c();
        cusSet.Name = 'Default';
        cusSet.Disable_ProductTrigger__c = true;
        cusSet.Disable_UpdateProductEntriesTrigger__c = true;
        cusSet.Disable_UpdateFinishesOnQLI__c = true;
        cusSet.Disable_CreateOpportunityLineItem__c = true;
        cusSet.Disable_UpdateDesignerAndDescTrigger__c = true;
        cusSet.Disable_OpportunityAccesstrigger__c = true;
        insert cusSet;

        QuickBooks_Settings__c settings = new QuickBooks_Settings__c();
        settings.SetupOwnerId = UserInfo.getOrganizationId();
        settings.Refresh_Token__c = 'TEST_REFRESH_TOKEN';
        settings.Refresh_Token_Updated_Time__c = System.now();
        settings.Client_Id__c = 'TEST_CLIENT_ID';
        settings.Client_Secrete__c = 'TEST_CLIENT_SECRET';
        settings.Token_URL__c = 'https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer';
        settings.Auth_URL__c = 'https://appcenter.intuit.com/connect/oauth2';
        settings.Redirect_URL__c = 'https://example.com/QBOAuthCallback';
        settings.State_Code__c = 'ralphPUCCI';
        settings.Base_URL__c = 'https://sandbox-quickbooks.api.intuit.com/v3/company/test/';
        settings.Quote_Base_URL__c = 'https://example.com/lightning/r/Quote/';
        settings.Shipping_and_Handling_Product_Name__c = 'Lounge Chair';
        settings.Payment_Process_Receiver_Email__c = 'test@test.com';
        settings.QB_Users_List__c = UserInfo.getUserId();
        insert settings;

        Pricebook2 pb = new Pricebook2(Name = 'Standard Price Book', IsActive = true);
        insert pb;

        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Product2 product = new Product2(
            Name = 'Lounge Chair',
            Family = 'Lounge Chairs',
            IsActive = true,
            Is_Custom__c = false
        );
        insert product;

        Id standardPbId = Test.getStandardPriceBookId();
        PricebookEntry stdEntry = new PricebookEntry(
            Pricebook2Id = standardPbId,
            Product2Id = product.Id,
            UnitPrice = 4650.00,
            IsActive = true
        );
        insert stdEntry;

        PricebookEntry pbEntry = new PricebookEntry(
            Pricebook2Id = pb.Id,
            Product2Id = product.Id,
            UnitPrice = 4650.00,
            IsActive = true
        );
        insert pbEntry;

        Opportunity opp = new Opportunity(
            Name = 'Test Opp Refresh QB',
            AccountId = acc.Id,
            StageName = 'Intrested Client',
            Amount = 4650.00,
            Type = 'Existing Business',
            CloseDate = System.today() + 3,
            Lead_Time_In_Weeks__c = 16,
            Primary_Interested_Designer__c = 'India Mahdavi',
            Interested_Product__c = 'Side & Coffee Tables',
            Pricebook2Id = pb.Id
        );
        insert opp;

        Quote quote = new Quote(
            Name = 'Test Quote Refresh QB',
            Status = 'Accepted',
            Payment_Terms__c = '50% Deposit',
            Tax = 0.00,
            ShippingHandling = 985.00,
            OpportunityId = opp.Id,
            Quick_Books_Id__c = '5',
            QB_Due_Amount__c = 100
        );
        insert quote;
    }

    @isTest
    static void testRefreshWithSyncedQuote() {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Opp Refresh QB' LIMIT 1];
        Quote quote = [SELECT Id FROM Quote WHERE Name = 'Test Quote Refresh QB' LIMIT 1];

        opp.SyncedQuoteId = quote.Id;
        update opp;

        Test.setMock(HttpCalloutMock.class, new QBTestClassMock());

        RefreshQBStatusAction.Request req = new RefreshQBStatusAction.Request();
        req.opportunityId = opp.Id;

        Test.startTest();
        List<RefreshQBStatusAction.Result> results = RefreshQBStatusAction.refresh(
            new List<RefreshQBStatusAction.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Expected one result back');
        System.assertNotEquals(null, results[0].message, 'Expected a result message');
    }

    @isTest
    static void testRefreshWithoutSyncedQuote() {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Opp Refresh QB' LIMIT 1];

        RefreshQBStatusAction.Request req = new RefreshQBStatusAction.Request();
        req.opportunityId = opp.Id;

        Test.startTest();
        List<RefreshQBStatusAction.Result> results = RefreshQBStatusAction.refresh(
            new List<RefreshQBStatusAction.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Expected one result');
        System.assertEquals(false, results[0].success, 'Should fail with no synced quote');
        System.assert(results[0].message.contains('No synced quote'), 'Expected no-synced-quote message');
    }

    @isTest
    static void testRefreshWithNullOpportunityId() {
        RefreshQBStatusAction.Request req = new RefreshQBStatusAction.Request();
        req.opportunityId = null;

        Test.startTest();
        List<RefreshQBStatusAction.Result> results = RefreshQBStatusAction.refresh(
            new List<RefreshQBStatusAction.Request>{ req }
        );
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Expected one result');
        System.assertEquals(false, results[0].success, 'Should fail with null Opp Id');
    }
}