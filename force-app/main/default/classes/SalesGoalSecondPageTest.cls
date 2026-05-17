@isTest
public class SalesGoalSecondPageTest {
    
    private static testMethod void startTest() {
        
        Id userId = [SELECT Id 
                     FROM User 
                     WHERE Profile.Name = 'System Administrator' AND isActive = true LIMIT 1][0].Id;
        
        Goal__c goal = new Goal__c();
        goal.OwnerId = userId;
        goal.Financial_Year__c = '2022';
        insert goal;
        
        apexPages.currentPage().getParameters().put('userId', userId); 
        
        SalesGoalSecondPageController sgs = new SalesGoalSecondPageController();
        sgs.init();
        sgs.updateGoal();
    }
}