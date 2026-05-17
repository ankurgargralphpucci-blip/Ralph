/*
* Author: Ankur
* Date: 09/24/2021
* Description: OwnershipTransferBatch test class
*/

@isTest
public class OwnershipTransferBatchTest {
    
    public static testMethod void ownerMethod() {
        
        Account acc = new Account();
        acc.Name = 'Test Acc';
        insert acc;

        Opportunity opp = new Opportunity();
        opp.Name = 'Test Opp';
        opp.Accountid = acc.id;
        opp.StageName = 'Prospecting';
        opp.CloseDate = system.Today()+3;
        insert opp;
        
        OpportunityOwnershipTransferBatch opportunityBatch = new OpportunityOwnershipTransferBatch(UserInfo.getUserId() , UserInfo.getUserId());
        Database.executeBatch(opportunityBatch);
        
        OwnershipTransferBatch accountBatch = new OwnershipTransferBatch(UserInfo.getUserId() , UserInfo.getUserId(), 'Account');
        Database.executeBatch(accountBatch);
    }
}