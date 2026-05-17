@IsTest
public with sharing class GoogleSheetIntegrationTest {
    
    @IsTest
    private static void testGoogleSheetIntegrationScheduler() {
        Config__c config = new Config__c();
        config.Name = 'Default';
        config.Disable_UpdateProductEntriesTrigger__c = true;
        config.Google_Integration_Email_Notification__c = 'test@gmail.com';
        insert config;
        
        Pricebook2 pb = new Pricebook2();
        pb.Name = 'Standard Price Book';
        pb.Description = 'This is a test pricebook.';
        pb.IsActive = true;
        insert pb;
        
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new CallGoogleAPI());
        GoogleSheetIntegration scheduler = new GoogleSheetIntegration();
        scheduler.execute(null);
        
        GoogleSheetIntegration.isStringChanged('Test', 'Test1');
        GoogleSheetIntegration.isDecimalChanged(1, 2);
        Test.stopTest();
    }
    
    @IsTest
    private static void testGoogleSheetIntegrationSchedulerNew() {
        Config__c config = new Config__c();
        config.Name = 'Default';
        config.Disable_UpdateProductEntriesTrigger__c = true;
        config.Google_Integration_Email_Notification__c = 'test@gmail.com';
        insert config;
        
        Pricebook2 pb = new Pricebook2();
        pb.Name = 'Standard Price Book';
        pb.Description = 'This is a test pricebook.';
        pb.IsActive = true;
        insert pb;
        
        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new CallGoogleAPINew());
        GoogleSheetIntegration scheduler = new GoogleSheetIntegration();
        scheduler.execute(null);
        Test.stopTest();
    }
    
    private with sharing class CallGoogleAPI implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setBody('[{ "ProductID": "", "Designer": "Abigail Simpson", "Collection": "Ceramics", "ProductName": "Test", "ProductDescription": "Test", "NetPrice": 100, "Link": "", "Notes": "", "Code": "", "Finishes": "Walnut", "PucciFactoryMade": "Yes", "PucciMade": "Yes"}]');
            res.setStatusCode(200);
            res.setHeader('Location', 'https://www.example.com');
            return res;
        }
    }
    
    private with sharing class CallGoogleAPINew implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setBody('[{ "ProductID": "", "Designer": "Abigail Simpson", "Collection": "Ceramics", "ProductName": "Test", "ProductDescription": "Test", "NetPrice": 33000, "Link": "", "Notes": "", "Code": "", "Finishes": "Walnut", "PucciFactoryMade": "Yes", "PucciMade": "Yes" }]');
            res.setStatusCode(302);
            res.setHeader('Location', 'https://www.example.com');
            return res;
        }
    }
}