@isTest
public class SalesGoalBatchTemplateTest {

    private static testmethod void startTest() {
        User usr = [SELECT Id 
                     FROM User 
                     WHERE Profile.Name = 'System Administrator' LIMIT 1];
        
        ApexPages.StandardController sc = new ApexPages.StandardController(usr);
        SalesGoalBatchTemplateController uwee = new SalesGoalBatchTemplateController(sc);
    }
}