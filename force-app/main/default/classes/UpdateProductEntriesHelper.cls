public class UpdateProductEntriesHelper {
    
    public void createEntries(List<Product2> products) {
        List<PriceBookEntry> priceBookEntries = new List<PriceBookEntry>();
        Pricebook2 priceBook = [SELECT Id, Name 
                                FROM Pricebook2 
                                WHERE Name = 'Standard Price Book' LIMIT 1];
        for (Product2 product : products) {
            PriceBookEntry priceBookEntryRecord = new PriceBookEntry();
            priceBookEntryRecord.Product2Id = product.Id;
            priceBookEntryRecord.Designer__c = product.Designer__c;
            priceBookEntryRecord.IsActive = true;
            priceBookEntryRecord.Pricebook2Id = priceBook.Id;
            priceBookEntryRecord.UnitPrice = product.Price__c;
            priceBookEntryRecord.Finishes__c = product.Finishes__c;
            priceBookEntries.add(priceBookEntryRecord);
        }
        
        insert priceBookEntries;
    }
    
    public void updateEntries(List<Product2> products) {
        List<PriceBookEntry> priceBookEntryRecords = new List<PriceBookEntry>();
        List<Product2> productRecords = [SELECT Id, Designer__c, Price__c, 
                                         (SELECT Id, Designer__c, UnitPrice FROM PricebookEntries)
                                         FROM Product2
                                         WHERE Id IN :products];
        
        for (Product2 product : productRecords) {
            if (!product.PricebookEntries.isEmpty()) {
                PriceBookEntry entry = product.PricebookEntries[0];
                entry.Designer__c = product.Designer__c;
                entry.UnitPrice = product.Price__c;
                priceBookEntryRecords.add(entry);
            }
        }
        
        if (!priceBookEntryRecords.isEmpty()) {
            update priceBookEntryRecords;
        }
    }
}