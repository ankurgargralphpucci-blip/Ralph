trigger UpdateSalesGoalOnAccount on Opportunity (after insert, after update) {
    
    Config__c cs = Config__c.getInstance('Default');
    if (cs.Disable_UpdateSalesGoalOnAccount__c)  {
        return;
    }
    
    Set<Id> accoountIds = new Set<Id>();
    Set<Id> userIds = new Set<Id>();
    if (trigger.isInsert) {
        for (Opportunity opp : trigger.new) {
            if (opp.StageName == 'Closed/ Won (Deposit Received)') {
                accoountIds.add(opp.AccountId);
                userIds.add(opp.OwnerId);
            }
        }
    }
    if (trigger.isUpdate) {
        for (Opportunity opp : trigger.new) {
            if (opp.StageName != trigger.oldMap.get(opp.Id).StageName) {
                accoountIds.add(opp.AccountId); userIds.add(opp.OwnerId);
            }
        }
    }
    
    if (!accoountIds.isEmpty()) {
        UpdateSalesGoalOnAccountHelper helper = new UpdateSalesGoalOnAccountHelper();
        helper.updateSalesGoal(accoountIds, userIds);
    }
}