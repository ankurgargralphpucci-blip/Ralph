public class HandleQuoteLineItemValidation {
    
    public void handleValidation(List<QuoteLineItem> lineItems) {
        Set<Id> productIds = new Set<Id>();
        for (QuoteLineItem qli : lineItems) {
            if (qli.Product2Id != null) {
                productIds.add(qli.Product2Id);
            }
        }
        
        Map<Id, Product2> productMap = new Map<Id, Product2>(
            [SELECT Id, Description 
             FROM Product2 
             WHERE Id IN :productIds]
        );
        
        for (QuoteLineItem qli : lineItems) {
            if (qli.Product2Id != null && productMap.containsKey(qli.Product2Id)) {
                String qliDesc = qli.Description != null ? qli.Description.toLowerCase() : '';
                String productDesc = productMap.get(qli.Product2Id).Description != null
                    ? productMap.get(qli.Product2Id).Description.toLowerCase()
                    : '';
                
                if (String.isBlank(qli.QB_Vendor__c) && qli.QB_Vendor__c != 'Ralph Pucci Factory' && (qliDesc.contains('custom') || productDesc.contains('custom'))) {
                    qli.addError('QB Vendor is required for custom products. Please provide it to continue.');
                }
            }
        }
    }
}