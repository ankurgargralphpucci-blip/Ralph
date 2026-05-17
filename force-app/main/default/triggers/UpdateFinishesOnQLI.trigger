trigger UpdateFinishesOnQLI on QuoteLineItem (before insert, before update) {

    Config__c config = Config__c.getInstance('Default');
    
    if (!config.Disable_UpdateFinishesOnQLI__c) {
        for (QuoteLineItem lineItem : trigger.new) {
            if (lineItem.Finishes__c != null) {
                lineItem.Finishes_Text__c = 'Finish Selected: '+lineItem.Finishes__c;
            } else {
                lineItem.Finishes_Text__c = null;
            }
        }
    }
    
    if (trigger.isInsert && trigger.isBefore && !config.Disable_Custom_Product_Validation__c) {
        HandleQuoteLineItemValidation helper = new HandleQuoteLineItemValidation();
        helper.handleValidation(trigger.new);
    }
}