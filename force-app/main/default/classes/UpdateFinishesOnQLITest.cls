@isTest
private class UpdateFinishesOnQLITest {
    
    @isTest
    static void testUpdateFinishesOnQLI() {
        Config__c  cusSet = new Config__c ();
        cusSet.Name = 'Default';
        cusSet.Disable_ProductTrigger__c = true;
        cusSet.Disable_UpdateProductEntriesTrigger__c = true;
        cusSet.Disable_CreateOpportunityLineItem__c = true;
        cusSet.Disable_UpdateDesignerAndDescTrigger__c =true;
        cusSet.Disable_OpportunityAccesstrigger__c = true;
                cusSet.Disable_AutoSyncQuotesToQB__c = true;
        insert cusSet;
        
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
        
        quoteLineItem.Finishes__c = 'Test';
        update quoteLineItem;
    }
}