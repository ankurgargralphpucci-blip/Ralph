trigger CreateOpportunityLineItem on QuoteLineItem (after update) {
    
    Config__c cs = Config__c.getInstance('Default');
    if (cs.Disable_CreateOpportunityLineItem__c)  {
        return;
    }
    
    List<OpportunityLineItem> opportunityLineItems = new List<OpportunityLineItem>();
    
    if (trigger.isUpdate) {
        for (QuoteLineItem quoteLineItem : trigger.new) {
            if (quoteLineItem.Designer__c != trigger.oldMap.get(quoteLineItem.Id).Designer__c && quoteLineItem.OpportunityLineItemId != null) {
                OpportunityLineItem item = new OpportunityLineItem();
                item.Id = quoteLineItem.OpportunityLineItemId;
                item.Designer__c = quoteLineItem.Designer__c;
                opportunityLineItems.add(item);
            }
        }
    }
    
    if (!opportunityLineItems.isEmpty()) {
        update opportunityLineItems;
    }
}