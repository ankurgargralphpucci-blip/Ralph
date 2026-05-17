@isTest
private class UpdateDesignerAndDescHelperTest
{
    static testMethod void unitTest() {
        Id  standardPbId = Test.getStandardPriceBookId();
        
        Config__c objConfig = new Config__c();
        objConfig.Name = 'Default';
        objConfig.Disable_UpdateProductEntriesTrigger__c = true;
        objConfig.Disable_CreateOpportunityLineItem__c = true;
        objConfig.Disable_AutoSyncQuotesToQB__c = true;
        insert objConfig;
        
        Account objAccount = new Account();
        objAccount.Name = 'test';
        insert objAccount;
        
        Contact objContact = new Contact();
        objContact.FirstName = 'test';
        objContact.LastName = 'test';
        objContact.Email = 'test@test.com';
        objContact.MobilePhone = '1234567890';
        objContact.AccountId = objAccount.Id;
        insert objContact;
        
        Opportunity objOpp = new Opportunity();
        objOpp.PriceBook2Id = standardPbId;
        objOpp.Name = 'Test Opp';
        objOpp.AccountId = objAccount.Id;
        objOpp.StageName = 'Informal Quote';
        objOpp.Amount = 20;
        objOpp.CloseDate = Date.today().addDays(2);
        objOpp.Lead_Time_In_Weeks__c = 2;
        objOpp.Primary_Interested_Designer__c = 'Barbara Lajoie';
        insert objOpp;
        
        Quote objQuote = new Quote();
        objQuote.Name = 'Test Quote';
        objQuote.OpportunityId = objOpp.Id;
        objQuote.Pricebook2ID=standardPbId;
        objQuote.Payment_Terms__c = '50% Deposit';
        insert objQuote;
        
        Product2 objProduct = new Product2(Name='test2', Family='Accessories', IsActive=true, Description = 'test');
        insert objProduct;
    
        PricebookEntry objPriceBookEntry = new PricebookEntry (Product2Id=objProduct.id,Pricebook2ID=standardPbId,UnitPrice=50, isActive=true);
        insert objPriceBookEntry;
        
        QuoteLineItem objLineItem = new QuoteLineItem();
        objLineItem.QuoteId = objQuote.Id;
        objLineItem.Quantity = 1;
        objLineItem.Product2Id = objProduct.Id;
        objLineItem.PriceBookEntryId = objPriceBookEntry.Id;
        objLineItem.UnitPrice = 50;
        objLineItem.Description = '#1 Pale Salmon Pink column Description: Stoneware clay Dimensions: 17.3" D x 84.6" H';
        objLineItem.Designer__c = 'Barbara Lajoie';
        insert objLineItem;
        
        update objLineItem;
    }
}