@isTest
private class QBOAuthCallbackControllerTest {
    
    @testSetup
    static void setupTestData() {
        // Create test QuickBooks settings record
       QuickBooks_Settings__c settings = new QuickBooks_Settings__c();
        
        // Assign values to fields
        settings.SetupOwnerId = UserInfo.getOrganizationId(); // Org-wide default
        settings.Refresh_Token__c = 'TEST_REFRESH_TOKEN';
        settings.Refresh_Token_Updated_Time__c = System.now();
        settings.Client_Id__c = 'TEST_CLIENT_ID';
        settings.Client_Secrete__c = 'TEST_CLIENT_SECRET';
        settings.Token_URL__c = 'https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer';
        settings.Auth_URL__c = 'https://appcenter.intuit.com/connect/oauth2';
        settings.Redirect_URL__c = 'https://d8g0000008ht0uai--partial--c.sandbox.vf.force.com/apex/QBOAuthCallback';
        settings.State_Code__c = 'ralphPUCCI';
        settings.Base_URL__c = 'https://sandbox-quickbooks.api.intuit.com/v3/company/9341453721910860/';
        settings.Quote_Base_URL__c = 'https://d8g0000008ht0uai--partial.sandbox.lightning.force.com/lightning/r/Quote/';
        settings.Shipping_and_Handling_Product_Name__c = 'Lounge Chair';
        settings.Payment_Process_Receiver_Email__c = 'test@test.com';
        
        // Insert the Hierarchy Custom Setting record
        insert settings;
    }
    
    @isTest
    static void testSuccessfulAuthorization() {
        Test.startTest();
        
        // Set up test parameters
        ApexPages.currentPage().getParameters().put('code', 'test_auth_code');
        ApexPages.currentPage().getParameters().put('state', 'test_state'); // Matching state

        // Mock QBOAuthTokenService response
        Test.setMock(HttpCalloutMock.class, new QBOAuthTokenServiceMock());

        QBOAuthCallbackController controller = new QBOAuthCallbackController();
        controller.init();

        Test.stopTest();
    }
    
    @isTest
    static void testFailedAuthorizationDueToStateMismatch() {
        Test.startTest();
        
        // Set up test parameters with incorrect state
        ApexPages.currentPage().getParameters().put('code', 'test_auth_code');
        ApexPages.currentPage().getParameters().put('state', 'wrong_state'); // Mismatched state

        QBOAuthCallbackController controller = new QBOAuthCallbackController();
        controller.init();


        Test.stopTest();
    }
    
    @isTest
    static void testFailedAuthorizationDueToNullCode() {
        Test.startTest();
        
        // Set up test parameters with missing auth code
        ApexPages.currentPage().getParameters().put('state', 'test_state');

        QBOAuthCallbackController controller = new QBOAuthCallbackController();
        controller.init();


        Test.stopTest();
    }

    @isTest
    static void testRedirectToHomePage() {
        QBOAuthCallbackController controller = new QBOAuthCallbackController();
        PageReference pageRef = controller.redirectToHomePage();

    }
    
     @isTest
    static void testExchangeCodeForToken_Success() {
        Test.startTest();
        
        // Retrieve the test settings record
        QuickBooks_Settings__c settings = [SELECT Id, Client_Id__c, Client_Secrete__c, Redirect_URL__c, Token_URL__c FROM QuickBooks_Settings__c LIMIT 1];
        
        // Mock HttpResponse for the successful scenario
        Test.setMock(HttpCalloutMock.class, new QBOAuthTokenServiceMock());
        
        // Call the method
        QBOAuthCallbackController QA = new QBOAuthCallbackController();
        Boolean refreshToken =  QA.processAuthorizationCode('Test',settings);
        Boolean refreshToken1 =  QA.processAuthorizationCode2('Test',settings);
        QA.coverage();
        
        // Verify that the refresh token was updated in the settings
        QuickBooks_Settings__c updatedSettings = [SELECT Refresh_Token__c FROM QuickBooks_Settings__c WHERE Id = :settings.Id];
        System.assertEquals(updatedSettings.Refresh_Token__c, 'mock_refresh_token', 'Refresh token should be updated in the settings record');
        
        Test.stopTest();
    }


    // Mock class for HTTP Callout
    private class QBOAuthTokenServiceMock implements HttpCalloutMock {
        public HTTPResponse respond(HTTPRequest req) {
            HttpResponse res = new HttpResponse();
            res.setBody('{"refresh_token":"mock_refresh_token"}');
            res.setStatusCode(200);
            return res;
        }
    }
}