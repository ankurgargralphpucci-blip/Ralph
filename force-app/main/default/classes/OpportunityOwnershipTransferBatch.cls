/*
* Author: Ankur
* Date: 09/24/2021
* Description: Batch class to update Onwership of Opportunities
*/

global class OpportunityOwnershipTransferBatch implements Database.Batchable<sObject> {
    
    Id fromUserId;
    Id toUserId;
    
    global OpportunityOwnershipTransferBatch(Id fromUserId, Id toUserId) {
        this.fromUserId = fromUserId;
        this.toUserId = toUserId;
    }
    
    global Database.QueryLocator start(Database.BatchableContext BC) {
        String query = 'SELECT Id, OwnerId FROM Opportunity WHERE StageName != \'Closed/ Won (Deposit Received)\' AND OwnerId = :fromUserId';
        return Database.getQueryLocator(query);
    }
    
    global void execute(Database.BatchableContext BC, List<Opportunity> Opportunities) {
        for(Opportunity opp : Opportunities) {
            opp.OwnerId = toUserId;
        }
        update Opportunities;
    }
    
    global void finish(Database.BatchableContext Bc) {}
    
}