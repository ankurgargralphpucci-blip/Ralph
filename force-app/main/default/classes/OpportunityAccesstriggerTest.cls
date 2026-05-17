/*
* Author: Ankur
* Date: 09/22/2021
* Description: OpportunityAccesstrigger Test class
*/
@isTest
public class OpportunityAccesstriggerTest {
    
    public static testMethod void  accessTest() {
        
        Config__c config = new Config__c();
        config.Name = 'Default';
        config.Disable_OpportunityAccesstrigger__c = false;
        insert config;
        
        Account acc = new Account();
        acc.Name = 'Test Acc';
        insert acc;
        try {
            Opportunity opp = new Opportunity();
            opp.Name = 'Test Opp';
            opp.Accountid = acc.id;
            opp.StageName = 'Prospecting';
            opp.CloseDate = system.Today()+3;
            insert opp;
            
            update opp;
        }
        catch (System.Exception ex) {
            
        }
    }
}