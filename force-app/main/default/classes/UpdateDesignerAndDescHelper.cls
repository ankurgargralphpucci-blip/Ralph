public class UpdateDesignerAndDescHelper {

    //This method is called on before insert event of trigger.
    public void onBeforeInsert(List<QuoteLineItem> lstLineItem) {
        updateDescription(lstLineItem);
        parseDescriptionData(lstLineItem);
    }
    
    //This method is called on before update event of trigger.
    public void onBeforeUpdate(List<QuoteLineItem> lstLineItem, Map<Id, QuoteLineItem> mapIdToOldItem) {
        parseDescriptionData(lstLineItem);
    }
    
    
    private void parseDescriptionData(List<QuoteLineItem> lstLineItem) {
        String prodDesc;
        Set<Id> productIds = new Set<Id>();
        
        for (QuoteLineItem quote : lstLineItem) {
            if (quote.Product2Id != null) {
                productIds.add(quote.Product2Id);
            }
        }
        Map<Id, Product2> products = new Map<Id, Product2>([SELECT Id, Name, Description, Designer__c 
                                                            FROM Product2
                                                            WHERE Id IN :productIds]);
        for(QuoteLineItem objLineItem : lstLineItem) {
            Product2 product = products.get(objLineItem.Product2Id);
            if(String.isNotBlank(objLineItem.Description) && product.Designer__c != null) {
                prodDesc = objLineItem.Description;
                objLineItem.Line_Description_Data__c = (prodDesc.length() > 255 ? prodDesc.left(255) : prodDesc);
                if(prodDesc.contains('Description:')) {
                    objLineItem.Line_Title_Data__c = prodDesc.substringBefore('Description:');
                    prodDesc = prodDesc.substringAfter('Description:');
                    if(String.isNotBlank(prodDesc)) {
                        objLineItem.Line_Description_Data__c = 'Description:' + prodDesc.substringBefore('Dimensions:');
                        objLineItem.Line_Dimension_Data__c = 'Dimensions:' + prodDesc.substringAfter('Dimensions:');
                    }
                } else {
                    objLineItem.Line_Title_Data__c = product.Name;
                }
            } else {
                objLineItem.Line_Description_Data__c = objLineItem.Description;
                objLineItem.Line_Title_Data__c = product.Name;
            }
        }
    }
    
    
    private void updateDescription(List<QuoteLineItem> quotes) {
        Set<Id> productIds = new Set<Id>();
        
        for (QuoteLineItem quote : quotes) {
            if (quote.Product2Id != null) {
                productIds.add(quote.Product2Id);
            }
        }
        
        if (!productIds.isEmpty()) {
            Map<Id, Product2> products = new Map<Id, Product2>([SELECT Id, Description, Designer__c 
                                                                FROM Product2
                                                                WHERE Id IN :productIds]);
            for (QuoteLineItem quote : quotes) {
                if (quote.Product2Id != null) {
                    Product2 product = products.get(quote.Product2Id);
                    
                    if(String.isNotBlank(product.Description) && product.Designer__c != 'Custom' && quote.Designer__c != 'Custom') {
                        if(product.Description.length() > 255) {
                            quote.Description = product.Description.left(255);
                        } else {
                            quote.Description = product.Description;
                        }
                    }
                    if(String.isNotBlank(product.Designer__c) && String.isBlank(quote.Designer__c)) {
                        quote.Designer__c = product.Designer__c;
                    }
                }
            }
        }
    }
}