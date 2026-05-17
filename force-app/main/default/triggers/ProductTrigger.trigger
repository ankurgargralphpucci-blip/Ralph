trigger ProductTrigger on Product2 (before insert, before update) {
    
    Config__c config = Config__c.getInstance('Default');
    if (config.Disable_ProductTrigger__c) {
        return;
    }
    
    if(trigger.isBefore && trigger.isInsert)
        ProductHandler.onBeforeInsert(trigger.new);
    else if(trigger.isBefore && trigger.isUpdate)
        ProductHandler.onBeforeUpdate(trigger.new);
}