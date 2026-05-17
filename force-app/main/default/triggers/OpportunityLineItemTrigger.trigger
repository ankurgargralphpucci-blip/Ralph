trigger OpportunityLineItemTrigger on OpportunityLineItem (after insert) {
    OpportunityLineItemHandler objHandler = new OpportunityLineItemHandler();
    if(trigger.isAfter && trigger.isInsert)
        objHandler.onAfterInsert(trigger.new);
}