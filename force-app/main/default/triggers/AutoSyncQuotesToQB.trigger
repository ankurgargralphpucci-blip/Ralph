trigger AutoSyncQuotesToQB on Opportunity (after update) {
    
    Config__c cs = Config__c.getInstance('Default');
    if (cs.Disable_AutoSyncQuotesToQB__c)  {
        return;
    }
    
    
    QuickBooks_Settings__c settings = QuickBooks_Settings__c.getInstance();
    List<Id> allowedShowroomLocations = settings.QB_Users_List__c.split(';');
    
    Set<Id> opportunityIds = new Set<Id>();
    Set<Id> ownerIds = new Set<Id>();
    
    for (Opportunity opportunity : Trigger.new) {
        if (opportunity.StageName == 'Closed/ Won (Deposit Received)'  &&
            Trigger.oldMap.get(opportunity.Id).StageName != 'Closed/ Won (Deposit Received)' &&
            allowedShowroomLocations.contains(opportunity.OwnerId)) {
                system.debug('OpportunityId@@'+opportunity.Id);
                opportunityIds.add(opportunity.Id);
            }
    }
    
    if (!opportunityIds.isEmpty()) {
        QBSyncHelper.processOpportunities(opportunityIds);
        QBSyncPoHelper.processOpportunities(opportunityIds);
    }
}