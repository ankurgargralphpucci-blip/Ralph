trigger UpdateProductEntriesTrigger on Product2 (after insert, after update) {
    
    Config__c cs = Config__c.getInstance('Default');
    if (cs.Disable_UpdateProductEntriesTrigger__c)  {
        return;
    }
    
    UpdateProductEntriesHelper helper = new UpdateProductEntriesHelper();
    if (trigger.isInsert) {
        helper.createEntries(trigger.new);
    }
    
    if (trigger.isUpdate) {
        List<Product2> productsToUpdate = new List<Product2>();
        for (Product2 product : trigger.new) {
            Product2 oldProduct = trigger.oldMap.get(product.Id);
            if (product.Designer__c != oldProduct.Designer__c 
                || product.Price__c != oldProduct.Price__c
                || product.Finishes__c != oldProduct.Finishes__c) {
                    productsToUpdate.add(product);
                }
        }
        if (!productsToUpdate.isEmpty()) {
            helper.updateEntries(productsToUpdate);
        }
    }
}