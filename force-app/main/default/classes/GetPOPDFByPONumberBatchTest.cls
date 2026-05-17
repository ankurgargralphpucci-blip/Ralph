@isTest
public class GetPOPDFByPONumberBatchTest {
    public static testMethod void getAccountRequest() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        
        Config__c  cusSet = new Config__c ();
        cusSet.Name = 'Default';
        cusSet.Disable_ProductTrigger__c = true;
        cusSet.Disable_UpdateProductEntriesTrigger__c = true;
        cusSet.Disable_UpdateFinishesOnQLI__c = true;
        cusSet.Disable_CreateOpportunityLineItem__c = true;
        cusSet.Disable_UpdateDesignerAndDescTrigger__c =true;
        cusSet.Disable_OpportunityAccesstrigger__c = true;
        insert cusSet;
        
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
        
        Pricebook2 sobj = new Pricebook2(
            Name = 'Standard Price Book',// Price Book Name
            IsActive = true,               // Active
            Description = 'Test'
        );
        insert sobj;
        
        Account acc = new Account(
            Name = 'Cool Cars',
            Quick_Books_Id__c = null,
            Quick_Books_Sync_Status__c = null,
            QB_Sync_Token__c = null
        );
        insert acc;
        
        Product2 product = new Product2(
            Name = 'Lounge Chair',                                                                                                                                // Product Name
            Family = 'Lounge Chairs',                                                                                                                               // Product Family
            IsActive = true,                                                                                                                                        // Active
            QuantityUnitOfMeasure = 'Each',                                                                                                                         // Quantity Unit Of Measure
            Description = 'New Moon Side TableEdition of 99Description: French Oak Whitewash / Natural / StainedDimensions: 25" W x 15" D x 17" H Weight: 35 lbs',  // Product Description
            Description_Title__c = 'Lounge Chair',                                                                                                                  // Description Title
            Description_Data__c = 'New Moon Side TableEdition of 99Description: French Oak Whitewash / Natural / Stained',                                          // Description Data
            Description_Dimensions__c = 'Dimensions: 25" W x 15" D x 17" H Weight: 35 lbs',                                                                         // Description Dimensions
            Is_Custom__c = false,
            QB_Vendor__c = 'Cal Telephone');
        insert product;
        
        Id  standardPbId = Test.getStandardPriceBookId();
        
        PricebookEntry standardPricebookEntry = new PricebookEntry(
            Pricebook2Id = standardPbId,  // Standard Price Book
            Product2Id = product.Id,
            UnitPrice = 4650.00,
            IsActive = true
        );
        insert standardPricebookEntry;
        
        PricebookEntry pricebookEntry = new PricebookEntry(
            Pricebook2Id = sobj.Id,
            Product2Id = product.Id,
            UnitPrice = 4650.00,
            IsActive = true
        );
        insert pricebookEntry;
        
        Opportunity opportunuty = new Opportunity(
            Name = 'ZS21-3: IM Chair',                       // Opportunity Name
            AccountId = acc.Id,                // Account Name
            StageName = 'Intrested Client',      // Stage
            Amount = 4650.00,                                  // Amount
            //       Probability = 100,                                 // Probability (%)
            Type = 'Existing Business',                        // Type
            CloseDate = system.Today()+3,
            Lead_Time_In_Weeks__c = 16,                      // Lead Time (In Weeks)
            Primary_Interested_Designer__c = 'India Mahdavi',  // Primary Interested Designer
            Interested_Product__c = 'Side & Coffee Tables',    // Interested Product
            //     fid14__c = 'Webform',                              // Lead Source
            //     Fulfillment_Status__c = 'PO Sent',                 // Fulfillment Status
            //     Payment__c = '100% Deposit',
            Pricebook2Id = sobj.Id
        );
        insert opportunuty;
        
        Quote quote = new Quote(
            Name = 'ZS21-3',                                                    // Quote Name
            Status = 'Accepted',                                                  // Status
            Description = '14-16 Week Production Time',                           // Description
            Sidemark__c = 'Yao',                                                  // Sidemark
            Payment_Terms__c = '50% Deposit',                                     // Payment Terms
            Tax = 0.00,                                                           // Tax
            ShippingHandling = 985.00,                                            // Shipping and Handling
            BillingName = 'Harry Yao',                                            // Bill To Name
            ShippingName = 'Harry Yao',                                           // Ship To Name
            OpportunityId = opportunuty.Id,
            Quick_Books_Id__c = '5',
            QB_Due_Amount__c = 100
        );
        insert quote;
        
        QuoteLineItem quoteLineItem = new QuoteLineItem(
            Designer__c = 'India Mahdavi',                                                                                                          // Designer
            Product2Id = product.Id,                                                                                                           // Product
            Description = 'Gelato Low Chair. Description: Tinted Ash and Green Forret Bold Velvet. Dimensions: 20" W x 27.5" D x 28.5" H, SH: 15".',  // Line Item Description
            Quantity = 1.00,                                                                                                                        // Quantity
            UnitPrice = 4650.00,
            PricebookEntryId = pricebookEntry.Id,  
            QuoteId = quote.Id,  // Sales Price
            QB_PO_Id__c = '120',
            PO_PDF_Created__c = false
        );
        insert quoteLineItem;

        GetPOPDFByPONumberBatch ge = new GetPOPDFByPONumberBatch();
        Database.executebatch(ge,01);
        
        String cronExp = '0 0 0 1 1 ? 2050'; // Future date
        GetPOPDFByPONumberBatchScheduler schedJob = new GetPOPDFByPONumberBatchScheduler();
        System.schedule('Test QB Vendor Job', cronExp, schedJob);

        test.stopTest();
    }

    @isTest
    static void testFailureAlertCoverage() {
        GetPOPDFByPONumberBatch b = new GetPOPDFByPONumberBatch();
        b.failureMessages.add('Test PO 99999: simulated 500 from QB');

        Test.startTest();
        b.sendFailureAlert();
        Test.stopTest();

        System.assertEquals(1, b.failureMessages.size(), 'Failure accumulator should still hold the test message');
    }
}