@isTest
public class UpdateSalesGoalOnAccountTest {
    
    private static testMethod void updateGoals() {
        
        Config__c config = new Config__c();
        config.Name = 'Default';
        config.Disable_OpportunityAccesstrigger__c = false;
        insert config;
        
        Goal__c goal = new Goal__c();
        goal.Financial_Year__c = '2022';
        insert goal;
        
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
    }
}