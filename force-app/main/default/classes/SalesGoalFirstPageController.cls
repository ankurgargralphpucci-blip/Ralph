public class SalesGoalFirstPageController {
    public List<user> users { get; set; }
    
    public void init() {
        Sales_Goal_Setup__mdt cm = [SELECT Sales_Users__c FROM Sales_Goal_Setup__mdt LIMIT 1];
        if (cm.Sales_Users__c !=  null) {
            
            List<Id> userIds = cm.Sales_Users__c.split(',');
            
            users = [SELECT Id, Email, FirstName, LastName, Profile.Name 
                     FROM User 
                     WHERE Id IN : userIds];
        }
    }
}