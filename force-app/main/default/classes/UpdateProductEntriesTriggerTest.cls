@isTest(seeAllData=true)
private class UpdateProductEntriesTriggerTest
{
    static testMethod void unitTest() {
        
        Product2 objProduct = [SELECT Id, Name, Price__c 
                               FROM Product2 
                               WHERE Price__c != null LIMIT 1];
        
        product2 objProductNew = objProduct.clone();
        insert objProductNew;
        
        objProduct.Price__c = 200;
        update objProduct;
    }
}