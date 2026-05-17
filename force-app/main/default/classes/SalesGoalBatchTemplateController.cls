public class SalesGoalBatchTemplateController {
    
    public Goal__c goal { get; set; }
    
    public SalesGoalBatchTemplateController(ApexPages.StandardController sc) {
        String year = String.valueOf(System.Today().Year());
        goal = new Goal__c();
        List<Goal__c> goals = [SELECT Id, Owner.Email, Owner.FirstName, Owner.LastName, Owner.Profile.Name, Q1_Goal__c, 
                               Q2_Goal__c, Q3_Goal__c, Q4_Goal__c, Factory_Sales__c, Go_Big__c, Go_Really_Big__c, New__c
                               FROM Goal__c 
                               WHERE OwnerId =: sc.getId() AND Financial_Year__c = :year];
        if (!goals.isEmpty()) {
            goal = goals[0];
        }
    }
}