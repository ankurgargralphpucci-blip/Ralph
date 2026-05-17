/*
* Author: Ankur
* Date: 09/22/2021
* Description: Trigger to restrict Jeannie Kwon to update opportunities
*/

trigger OpportunityAccesstrigger on Opportunity (before update) {
    
    Config__c cs = Config__c.getInstance('Default');
    if (cs.Disable_OpportunityAccesstrigger__c)  {
        return;
    }
    
    OpportunityAccesstriggerHandler helper = new OpportunityAccesstriggerHandler();
    helper.provideAccess(trigger.newMap, trigger.oldMap);
}