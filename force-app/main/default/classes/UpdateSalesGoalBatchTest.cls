@isTest
public class UpdateSalesGoalBatchTest {
    
    private static testMethod void updateGoals() {
        
        Config__c config = new Config__c();
        config.Name = 'Default';
        config.Disable_OpportunityAccesstrigger__c = false;
        insert config;
        
        String year = String.valueOf(System.Today().Year());
        
        Account objAccount = new Account();
        objAccount.Name = 'Test Acc';
        insert objAccount;
        
        Opportunity objOpportunity = new Opportunity();
        objOpportunity.Name = 'Test Opp';
        objOpportunity.Accountid = objAccount.id;
        objOpportunity.StageName = 'Closed/ Won (Deposit Received)';
        objOpportunity.CloseDate = system.Today();
        objOpportunity.ForecastCategoryName = 'Omitted';
        objOpportunity.Amount = 1000;
        insert objOpportunity;
        
        Goal__c goal = new Goal__c();
        goal.Financial_Year__c = year;
        goal.Q1_Achieved__c = null;
        insert goal;
        
        UpdateSalesGoalBatch batch = new UpdateSalesGoalBatch();
        Database.executeBatch(batch);
    }
}