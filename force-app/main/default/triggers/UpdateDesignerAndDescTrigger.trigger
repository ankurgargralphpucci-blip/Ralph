trigger UpdateDesignerAndDescTrigger on QuoteLineItem (before insert, before update) {

    Config__c config = Config__c.getInstance('Default');
    if (config.Disable_UpdateDesignerAndDescTrigger__c) {
        return;
    }
    
    UpdateDesignerAndDescHelper helper = new UpdateDesignerAndDescHelper();
    
    if(trigger.isBefore && trigger.isInsert) {
        helper.onBeforeInsert(trigger.new);
    }
    
    if(trigger.isBefore && trigger.isUpdate) {
        helper.onBeforeUpdate(trigger.new, trigger.oldMap);
    }
}