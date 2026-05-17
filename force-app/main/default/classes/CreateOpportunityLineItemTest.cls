@isTest(seeAllData=true)
public class CreateOpportunityLineItemTest {
    
    @isTest
    static void testInsertTrigger() {
        // Create a Config__c record
        Config__c config = [SELECT Disable_UpdateProductEntriesTrigger__c 
                            FROM Config__c];
        config.Disable_UpdateProductEntriesTrigger__c = true;
        update config;
        
        Id  standardPbId = Test.getStandardPriceBookId();
        
        Account objAccount = new Account();
        objAccount.Name = 'This is Test';
        insert objAccount;
        
        Contact objContact = new Contact();
        objContact.FirstName = 'test';
        objContact.LastName = 'test';
        objContact.Email = 'thisisTest@gmail.com';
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
        
        Product2 objProduct = new Product2(Name='test2', Family='Accessories', IsActive=true);
        insert objProduct;
        
        PricebookEntry objPriceBookEntry = new PricebookEntry (Product2Id=objProduct.id,Pricebook2ID=standardPbId,UnitPrice=50, isActive=true);
        insert objPriceBookEntry;
        
        QuoteLineItem objLineItem = new QuoteLineItem();
        objLineItem.QuoteId = objQuote.Id;
        objLineItem.Quantity = 1;
        objLineItem.Product2Id = objProduct.Id;
        objLineItem.PriceBookEntryId = objPriceBookEntry.Id;
        objLineItem.UnitPrice = 50;
        objLineItem.Description = 'Barbara Lajoie trtte';
        objLineItem.Designer__c = 'Barbara Lajoie';
        
        try {
            insert objLineItem;
        } catch(Exception ex) {
            System.debug(ex);
        }
        
        try {
            QuoteLineItem lineItem = [SELECT Id, Designer__c FROM QuoteLineItem LIMIT 1];
            lineItem.Designer__c = 'Chris Lehrecke & Gabriella Kiss';
            update lineItem;
        } catch(Exception ex) {
            System.debug(ex);
        }
    }
}