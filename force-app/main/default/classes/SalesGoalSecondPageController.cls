public class SalesGoalSecondPageController {
    public User usr { get; set; }
    public Goal__c goalRecord { get; set; }
    public boolean hidePanel { get; set; }
    
    public void init() {
        hidePanel = false;
        Id userId = apexPages.currentPage().getParameters().get('userId'); 
        goalRecord = new Goal__c();
        String year = String.valueOf(System.Today().Year());
        usr = [SELECT Id, Email, FirstName, LastName, Profile.Name, Q1_Goal__c, Q2_Goal__c, Q3_Goal__c, Q4_Goal__c
               FROM User 
               WHERE Id =: userId];
        
        List<Goal__c> goal = [SELECT Id, Q1_Goal__c, Q2_Goal__c, Q3_Goal__c, Q4_Goal__c, Goal_Total__c, Factory_Sales__c, Go_Big__c, 
                              Go_Really_Big__c, New__c, Q1_Achieved__c, Q2_Achieved__c, Q3_Achieved__c, Q4_Achieved__c, Total_Achieved__c
                              FROM Goal__c 
                              WHERE OwnerId =: userId AND Financial_Year__c = :year];
        if (!goal.isEmpty()) {
            goalRecord = goal[0];
        } else {
            goalRecord.OwnerId = userId;
            goalRecord.Financial_Year__c = year;
        }
    }
    
    public void updateGoal() {
        try {
            usr.Q1_Goal__c = goalRecord.Q1_Goal__c;
            usr.Q2_Goal__c = goalRecord.Q2_Goal__c;
            usr.Q3_Goal__c = goalRecord.Q3_Goal__c;
            usr.Q4_Goal__c = goalRecord.Q4_Goal__c;
            update usr;
            
            upsert goalRecord;
            hidePanel = true;
            Apexpages.addMessage(new ApexPages.message(ApexPages.Severity.CONFIRM,'Record has been updated successfully'));
        } catch (DMLException ex) {
            Apexpages.addMessage(new ApexPages.message(ApexPages.Severity.ERROR,String.valueOf(ex.getCause())));
        }
    }
}