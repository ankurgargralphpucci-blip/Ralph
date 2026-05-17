public class UpdateSalesGoalBatch implements Database.Batchable<sObject> {
    
    public Database.QueryLocator start(Database.BatchableContext BC) {
        Sales_Goal_Setup__mdt cm = [SELECT Sales_Users__c FROM Sales_Goal_Setup__mdt LIMIT 1];
        List<Id> userIds = cm.Sales_Users__c.split(',');
        String query = 'SELECT Id FROM User WHERE Id IN: userIds';
        return Database.getQueryLocator(query);
    }
    
    public void execute(Database.BatchableContext BC, List<User> users) {
        String year = String.valueOf(System.Today().Year());
        Date startDate = Date.newInstance(System.today().year(), 1, 1);
        Integer numberOfDays = Date.daysInMonth(System.today().year(), 12);
        Date endDate = Date.newInstance(System.today().year(), 12, numberOfDays);
        Set<Id> userIds = new Set<Id>();
        
        List<Goal__c> goals = [SELECT Id, OwnerId, Q1_Goal__c, Q2_Goal__c, Q3_Goal__c, Q4_Goal__c, Goal_Total__c,
                               Q1_Achieved__c, Q2_Achieved__c, Q3_Achieved__c, Q4_Achieved__c
                               FROM Goal__c
                               WHERE OwnerId IN :users AND Financial_Year__c = :year AND (Q1_Achieved__c = null OR Q1_Achieved__c = 0)];

        if (!goals.isEmpty()) {
            for (Goal__c goal : goals) {
                userIds.add(goal.ownerId);
            }
            List<Opportunity> opportunities = [SELECT OwnerId, Amount, Quarter_Closed__c
                                               FROM Opportunity
                                               WHERE CloseDate >= :startDate AND CloseDate <= :endDate AND 
                                               StageName = 'Closed/ Won (Deposit Received)' AND
                                               OwnerId IN : userIds];
            
            if (!opportunities.isEmpty()) {
                
                Map<Id, List<Opportunity>> usrsWithOpportunities = new Map<Id, List<Opportunity>>();
                for (Opportunity opp : opportunities) {
                    List<Opportunity> opportunityTemp = new List<Opportunity>();
                    if (usrsWithOpportunities.get(opp.OwnerId) != null) {
                        opportunityTemp = usrsWithOpportunities.get(opp.OwnerId);
                    }
                    opportunityTemp.add(opp);
                    usrsWithOpportunities.put(opp.OwnerId, opportunityTemp);
                }
                
                for (Goal__c goal : goals) {
                    if (usrsWithOpportunities.get(goal.OwnerId) != null) {
                        Decimal q1Achieved = 0; 
                        Decimal q2Achieved = 0; 
                        Decimal q3Achieved = 0; 
                        Decimal q4Achieved = 0; 
                        List<Opportunity> opprtunities = usrsWithOpportunities.get(goal.OwnerId);
                        for (Opportunity opp : opprtunities) {
                            if (opp.Quarter_Closed__c == 1) {
                                q1Achieved += opp.Amount;
                            }
                            if (opp.Quarter_Closed__c == 2) {
                                q2Achieved += opp.Amount;
                            }
                            if (opp.Quarter_Closed__c == 3) {
                                q3Achieved += opp.Amount;
                            }
                            if (opp.Quarter_Closed__c == 4) {
                                q4Achieved += opp.Amount;
                            }
                        }
                        goal.Q1_Achieved__c = q1Achieved;
                        goal.Q2_Achieved__c = q2Achieved;
                        goal.Q3_Achieved__c = q3Achieved;
                        goal.Q4_Achieved__c = q4Achieved;
                    }
                }
                update goals;
            }
        }
    }
    
    public void finish(Database.BatchableContext BC) { }
    
}