@isTest
public class VendorAsItemBatchTest {
    public static testMethod void getAccountRequest() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        QuickBooks_Settings__c settings = new QuickBooks_Settings__c();
        
        // Assign values to fields
        settings.SetupOwnerId = UserInfo.getOrganizationId(); // Org-wide default
        settings.Refresh_Token__c = 'AB117506830022dyas2mo1dHqBeTwX6SbqCGkWqKRKKH3GKmcV';
        settings.Refresh_Token_Updated_Time__c = System.now();
        settings.Client_Id__c = 'ABbXDSLghgPi614WGFi68ik9C2hKX2aP3ovSJHPEMq1pAftGx1';
        settings.Client_Secrete__c = 'BB8GGeK62dG77IW67k4mxatd0pdZrEoK1aLkRnAA';
        settings.Token_URL__c = 'https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer';
        settings.Auth_URL__c = 'https://appcenter.intuit.com/connect/oauth2';
        settings.Redirect_URL__c = 'https://d8g0000008ht0uai--partial--c.sandbox.vf.force.com/apex/QBOAuthCallback';
        settings.State_Code__c = 'ralphPUCCI';
        settings.Base_URL__c = 'https://sandbox-quickbooks.api.intuit.com/v3/company/9341453721910860/';
        settings.Quote_Base_URL__c = 'https://d8g0000008ht0uai--partial.sandbox.lightning.force.com/lightning/r/Quote/';
        settings.Shipping_and_Handling_Product_Name__c = 'Lounge Chair';
        settings.Payment_Process_Receiver_Email__c = 'test@test.com';
        settings.QB_Users_List__c = UserInfo.getUserId();
        
        // Insert the Hierarchy Custom Setting record
        insert settings;
        
        String cronExp = '0 0 0 1 1 ? 2050'; // Future date
        VendorAsItemBatchScheduler schedJob = new VendorAsItemBatchScheduler();
        System.schedule('Test QB Vendor Job', cronExp, schedJob);
        
        VendorAsItemBatch vi = new VendorAsItemBatch();
        Database.executebatch(vi,200);
        
        Test.stopTest();
        
    }
    
 /*    public static testMethod void getAccountRequestItem() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        QuickBooks_Settings__c settings = new QuickBooks_Settings__c();
        
        // Assign values to fields
        settings.SetupOwnerId = UserInfo.getOrganizationId(); // Org-wide default
        settings.Refresh_Token__c = 'AB117506830022dyas2mo1dHqBeTwX6SbqCGkWqKRKKH3GKmcV';
        settings.Refresh_Token_Updated_Time__c = System.now();
        settings.Client_Id__c = 'ABbXDSLghgPi614WGFi68ik9C2hKX2aP3ovSJHPEMq1pAftGx1';
        settings.Client_Secrete__c = 'BB8GGeK62dG77IW67k4mxatd0pdZrEoK1aLkRnAA';
        settings.Token_URL__c = 'https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer';
        settings.Auth_URL__c = 'https://appcenter.intuit.com/connect/oauth2';
        settings.Redirect_URL__c = 'https://d8g0000008ht0uai--partial--c.sandbox.vf.force.com/apex/QBOAuthCallback';
        settings.State_Code__c = 'ralphPUCCI';
        settings.Base_URL__c = 'https://sandbox-quickbooks.api.intuit.com/v3/company/9341453721910860/';
        settings.Quote_Base_URL__c = 'https://d8g0000008ht0uai--partial.sandbox.lightning.force.com/lightning/r/Quote/';
        settings.Shipping_and_Handling_Product_Name__c = 'Lounge Chair';
        settings.Payment_Process_Receiver_Email__c = 'test@test.com';
        settings.QB_Users_List__c = UserInfo.getUserId();
        
        // Insert the Hierarchy Custom Setting record
        insert settings;
        
        String cronExp = '0 0 0 1 1 ? 2050'; // Future date
        DesignerAsItemBatchScheduler schedJob = new DesignerAsItemBatchScheduler();
        System.schedule('Test QB Vendor Job', cronExp, schedJob);
        
        DesignerAsItemBatch batch = new DesignerAsItemBatch();
        Database.executeBatch(batch, 1);
        
        Test.stopTest();
        
    } */
}