@isTest
private class ProductHandlerTest
{
    static testMethod void unitTest() {
        
        Config__c config = new Config__c();
        config.Name = 'Default';
        config.Disable_ProductTrigger__c = false;
        config.Disable_UpdateProductEntriesTrigger__c = true;
        insert config;
        
        Product2 objProduct = new Product2();
        objProduct.Name = 'test'; 
        objProduct.isActive = true;
        objProduct.Description = '#1 Pale Salmon Pink column Description: Stoneware clay Dimensions: 17.3" D x 84.6" H';
        insert objProduct;
        
        Product2 objProductNew = new Product2();
        objProductNew.Name = 'test'; 
        objProductNew.isActive = true;
        objProductNew.Description = '#1 Pale Salmon Pink column Stoneware clay Dimensions: 17.3" D x 84.6" H';
        insert objProductNew;
        
        update objProduct;
    }
}