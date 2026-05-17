@isTest
public class QBSyncHelperTest {
    @testSetup
    static void setupTestData() {
        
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
            Is_Custom__c = false        );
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
            QuoteId = quote.Id  // Sales Price
        );
        insert quoteLineItem;
    }
    
    public static testMethod void getAccessToken() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        
        string resp_token = QBSyncHelper.getAccessToken(); 
        
        Test.stopTest();
    }
    public static testMethod void getAccountRequest() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        QBSyncHelper qc = new QBSyncHelper();
        qc.init();
        Account acc = [SELECT Id, Name, BillingStreet, BillingCity, BillingState, BillingPostalCode, BillingCountry,
                       BillingStateCode, BillingCountryCode, Phone, Website, Quick_Books_Id__c, QB_Sync_Token__c
                       FROM Account where Name = 'Cool Cars'];
        
        Product2 products = [
            SELECT Id, Name, OnHand__c, QuickBooks_Item_Type__c, Quick_Books_Id__c, Designer__c
            FROM Product2 where Name = 'Lounge Chair' ];
        
        Quote quoteRecord = [
            SELECT Id, Account.Quick_Books_Id__c,QB_Due_Amount__c,AccountId,Quick_Books_Id__c,Quick_Books_Sync_Status__c,QB_Sync_Token__c
            FROM Quote 
            WHERE Name = 'ZS21-3'
        ];
        
        Opportunity opportunityRec = [
            SELECT Id
            FROM Opportunity 
            WHERE Name = 'ZS21-3: IM Chair'
        ];
        QBSyncHelper.getAccountRequest(acc); 
        QBSyncHelper.updateAccountRequest(acc);
        QBSyncHelper.createAccountRequest(acc);
        //QBSyncHelper.getItem(products);
        //QBSyncHelper.CreateItem(products);
        QBSyncHelper.getQuote(quoteRecord);
        QBSyncHelper.quoteSync(quoteRecord);
        
        QBSyncHelper.sendQuote(quoteRecord.Id);
        QBSyncHelper.processOpportunities(new Set<Id>{opportunityRec.Id});
        QBSyncHelper.CreateAccountJSON(acc);
        
        Test.stopTest();
    }
    @isTest
    static void testQBAccountParser() {
        // Create test data
        QBAccountParser parser = new QBAccountParser();
        parser.QueryResponse = new QBAccountParser.QueryResponse();
        parser.QueryResponse.Customer = new List<QBAccountParser.Customer>();
        parser.QueryResponse.startPosition = 1;
        parser.QueryResponse.maxResults = 10;
        
        QBAccountParser.Customer customer = new QBAccountParser.Customer();
        customer.Id = '12345';
        customer.SyncToken = '1';
        
        parser.QueryResponse.Customer.add(customer);
        parser.Customer = customer;
    }
     
    @isTest
    static void testQBAccountResponseJSON() {
        Test.startTest();
        
        // Create QBAccountResponseJSON instance
        QBAccountResponseJSON parser = new QBAccountResponseJSON();
        parser.QueryResponse = new QBAccountResponseJSON.QueryResponse();
        parser.QueryResponse.Customer = new List<QBAccountResponseJSON.Customer>();
        parser.QueryResponse.startPosition = 1;
        parser.QueryResponse.maxResults = 10;
        
        // Create Customer instance
        QBAccountResponseJSON.Customer customer = new QBAccountResponseJSON.Customer();
        customer.Id = '12345';
        customer.SyncToken = '1';
        customer.sparse = false;
        customer.domain = 'Test Domain';
        customer.Title = 'Mr.';
        customer.PreferredDeliveryMethod = 'Email';
        customer.FullyQualifiedName = 'Test Customer';
        customer.BalanceWithJobs = '1000.00';
        customer.CompanyName = 'Test Company';
        customer.Balance = '1000.00';
        customer.DisplayName = 'Test Display Name';
        customer.BillWithParent = false;
        customer.PrintOnCheckName = 'Test Check Name';
        customer.Job = false;
        customer.Active = true;
        customer.Notes = 'Test Notes';
        customer.Taxable = true;
        
        // Create PrimaryPhone instance
        QBAccountResponseJSON.PrimaryPhone phone = new QBAccountResponseJSON.PrimaryPhone();
        phone.FreeFormNumber = '123-456-7890';
        customer.PrimaryPhone = phone;
        
        // Create BillAddr instance
        QBAccountResponseJSON.BillAddr billAddr = new QBAccountResponseJSON.BillAddr();
        billAddr.Country = 'USA';
        billAddr.City = 'New York';
        billAddr.Line1 = '123 Main St';
        billAddr.CountrySubDivisionCode = 'NY';
        billAddr.Id = '6789';
        customer.BillAddr = billAddr;
        
        // Create WebAddr instance
        QBAccountResponseJSON.WebAddr webAddr = new QBAccountResponseJSON.WebAddr();
        webAddr.URI = 'https://example.com';
        customer.WebAddr = webAddr;
        
        // Create MetaData instance
        QBAccountResponseJSON.MetaData metaData = new QBAccountResponseJSON.MetaData();
        metaData.CreateTime = '2024-03-15T12:00:00Z';
        metaData.LastUpdatedTime = '2024-03-15T12:30:00Z';
        customer.MetaData = metaData;
        
        // Add customer to the response
        parser.QueryResponse.Customer.add(customer);
        
        Test.stopTest();
    }
    
    @isTest
    static void testEstimateQBResponseUpdate() {
        EstimateQBResponseUpdate.codeCoverage();
        EstimateQBResponse.codeCoverage();
        QBCustomerParser.codeCoverage();
        QBEstimateJSON.codeCoverage();
        QBItemResponseJSON.codeCoverage();
        QBProductParser.codeCoverage();
        InvoiceQBResponse.codeCoverage();
    }
    
    public static testMethod void QBPaymentUpdate() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        QBSyncHelper qc = new QBSyncHelper();
        qc.init();
        
        Quote quoteRecord = [
            SELECT Id, Account.Quick_Books_Id__c,QB_Due_Amount__c,AccountId,Quick_Books_Id__c,Quick_Books_Sync_Status__c,QB_Sync_Token__c
            FROM Quote 
            WHERE Name = 'ZS21-3'
        ];
        
        Opportunity opportunityRec = [
            SELECT Id
            FROM Opportunity 
            WHERE Name = 'ZS21-3: IM Chair'
        ];

        QBPaymentUpdate qc2 = new QBPaymentUpdate();
        string resp_token = qc2.getAccessToken(); 
        qc2.getEstimate(quoteRecord);
        qc2.getSyncToken('{"QueryResponse":{"Estimate":[{"Id":"171","SyncToken":"0","TxnStatus":"Completed","LinkedTxn":[{"TxnId":"1001","TxnType":"Invoice"},{"TxnId":"1002","TxnType":"Payment"}]},{"Id":"172","SyncToken":"1","TxnStatus":"Converted","LinkedTxn":[]}]}}',quoteRecord);
        qc2.getInvoiceDetails('{"QueryResponse":{"Invoice":[{"Balance":150.75,"TotalAmt":500,"LinkedTxn":[{"TxnId":"2001","TxnType":"Payment"},{"TxnId":"2002","TxnType":"CreditMemo"}]},{"Balance":0,"TotalAmt":300,"LinkedTxn":[]}]}}',quoteRecord);
        Test.stopTest();
    }
    
     public static testMethod void QBPaymentUpdate2() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 
        Test.startTest();
        QBSyncHelper qc = new QBSyncHelper();
        qc.init();
        
        Quote quoteRecord = [
            SELECT Id, Account.Quick_Books_Id__c,QB_Due_Amount__c,AccountId,Quick_Books_Id__c,Quick_Books_Sync_Status__c,QB_Sync_Token__c
            FROM Quote 
            WHERE Name = 'ZS21-3'
        ];
        
        Opportunity opportunityRec = [
            SELECT Id
            FROM Opportunity 
            WHERE Name = 'ZS21-3: IM Chair'
        ];

        QBPaymentUpdate qc2 = new QBPaymentUpdate();
         qc2.init();
         qc2.getSyncToken('{"QueryResponse":{"Estimate":[{"Id":"171","SyncToken":"0","TxnStatus":"Completed","LinkedTxn":[{"TxnId":"1001","TxnType":"Invoice"},{"TxnId":"1002","TxnType":"Payment"}]},{"Id":"172","SyncToken":"1","TxnStatus":"Converted","LinkedTxn":[]}]}}',quoteRecord);
         qc2.getInvoice(quoteRecord);
         
         try {

             ApexPages.StandardController sc = new ApexPages.StandardController(quoteRecord);
             
             QBQuoteSyncVF helper = new QBQuoteSyncVF(sc);
             helper.createPO();
             
         } catch (Exception ex) {
             System.debug('Error while creating PO: ' + ex.getMessage());
         }

         Test.stopTest();
    }
    
    @isTest static void batchPayment() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 

        Test.startTest();
         Quote quoteRecord = [
            SELECT Id, Account.Quick_Books_Id__c,QB_Due_Amount__c,AccountId,Quick_Books_Id__c,Quick_Books_Sync_Status__c,QB_Sync_Token__c
            FROM Quote 
            WHERE Name = 'ZS21-3'
        ];
        String cronExpression = '0 0 0 1 1 ? 2050'; // Runs on Jan 1, 2050 at 12:00 AM
        
        String jobId = System.schedule('Test Scheduler Job', cronExpression, new QBPaymentUpdateScheduler());
        
        Test.stopTest();

    }
    @isTest
    static void testGetAuthorizationUrl() {
        Test.startTest();
        String authUrl = QBOAuthService.getAuthorizationUrl();
        Test.stopTest();
        

    }
    
    @isTest
    static void testRedirectToAuthorizationUrl() {
        Test.startTest();
        PageReference pageRef = new QBOAuthService().redirectToAuthorizationUrl();
        Test.stopTest();

    }
    
    @isTest
    static void testConstructor() {
        Test.startTest();
        Quote testQuote = [SELECT Id FROM Quote LIMIT 1];
        ApexPages.StandardController controller = new ApexPages.StandardController(testQuote);
        QBQuoteSyncVF controllerClass = new QBQuoteSyncVF(controller);
        Test.stopTest();

    }

    @isTest
    static void testInit() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock()); 

        Test.startTest();
        Quote testQuote = [SELECT Id FROM Quote LIMIT 1];
        ApexPages.StandardController controller = new ApexPages.StandardController(testQuote);
        QBQuoteSyncVF controllerClass = new QBQuoteSyncVF(controller);
        controllerClass.init();
        Test.stopTest();

    }

    @isTest
    static void testGetPaymentWithNoSync() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock());
        
        Test.startTest();
        Quote testQuote = [SELECT Id FROM Quote LIMIT 1];
        ApexPages.StandardController controller = new ApexPages.StandardController(testQuote);
        QBQuoteSyncVF controllerClass = new QBQuoteSyncVF(controller);
        controllerClass.getPayment();
        Test.stopTest();

    }

    @isTest
    static void testGetPaymentWithSync() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock());
        // Update Quote with QuickBooks ID
        Quote testQuote = [SELECT Id FROM Quote LIMIT 1];
        testQuote.Quick_Books_Id__c = 'QB-12345';
        update testQuote;

        Test.startTest();
        ApexPages.StandardController controller = new ApexPages.StandardController(testQuote);
        QBQuoteSyncVF controllerClass = new QBQuoteSyncVF(controller);
        controllerClass.getPayment();
        Test.stopTest();

    }

    @isTest
    static void testGoBack() {
        Test.setMock(HttpCalloutMock.Class, new QBTestClassMock());
        Test.startTest();
        Quote testQuote = [SELECT Id FROM Quote LIMIT 1];
        ApexPages.StandardController controller = new ApexPages.StandardController(testQuote);
        QBQuoteSyncVF controllerClass = new QBQuoteSyncVF(controller);
        PageReference result = controllerClass.goBack();
        Test.stopTest();
    }
    
    @isTest
    static void opportunity() {
                Test.setMock(HttpCalloutMock.Class, new QBTestClassMock());

        Opportunity opp = [Select Id,StageName from Opportunity where Name = 'ZS21-3: IM Chair' limit 1];
        opp.StageName = 'Closed/ Won (Deposit Received)';
        opp.Fulfillment_Status__c = 'Product Complete';
        
        update opp;
    }
}