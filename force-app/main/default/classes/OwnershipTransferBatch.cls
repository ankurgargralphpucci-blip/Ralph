/*
* Author: Ankur
* Date: 09/17/2021
* Description: Batch class to update Onwership
*/
global class OwnershipTransferBatch implements Database.Batchable<sObject> {
   
    Id fromUserId;
    Id toUserId;
    String objectName;
   
    global OwnershipTransferBatch(Id fromUserId, Id toUserId, String objectName) {
        this.fromUserId = fromUserId;
        this.toUserId = toUserId;
        this.objectName = objectName;
    }
   
    global Database.QueryLocator start(Database.BatchableContext BC) {
        String query = 'SELECT Id, OwnerId FROM '+ objectName +' WHERE OwnerId = :fromUserId';
        return Database.getQueryLocator(query);
    }
   
    global void execute(Database.BatchableContext BC, List<sObject> sObjectRecords) {
        for(sObject record : sObjectRecords) {
            record.put('OwnerId', toUserId);
        }
        update sObjectRecords;
    }
   
    global void finish(Database.BatchableContext Bc) {}
   
}