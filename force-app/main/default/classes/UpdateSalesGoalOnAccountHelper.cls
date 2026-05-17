public class UpdateSalesGoalOnAccountHelper {
    
    public void updateSalesGoal(Set<Id> accountIds, Set<Id> userIds) {
        Date startDate = Date.newInstance(System.today().year(), 1, 1);
        Integer numberOfDays = Date.daysInMonth(System.today().year(), 12);
        Date endDate = Date.newInstance(System.today().year(), 12, numberOfDays);
        
        List<Account> accountsToUpdate = updateAccountResults(accountIds, startDate, endDate);
        if (!accountsToUpdate.isEmpty()) {
            update accountsToUpdate;
        }
        
        List<Goal__c> goals = updateGoalsResults(userIds, startDate, endDate);
        if (!goals.isEmpty()) {
            update goals;
        }
    }
    
    public List<Goal__c> updateGoalsResults(Set<Id> userIds, Date startDate, Date endDate) {
        String year = String.valueOf(System.Today().Year());
        List<Goal__c> goals = [SELECT Id, OwnerId, Q1_Goal__c, Q2_Goal__c, Q3_Goal__c, Q4_Goal__c, Goal_Total__c,
                               Q1_Achieved__c, Q2_Achieved__c, Q3_Achieved__c, Q4_Achieved__c
                               FROM Goal__c
                               WHERE OwnerId IN : userIds AND Financial_Year__c = :year];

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
        }
        return goals;
    }
    
    public List<Account> updateAccountResults(Set<Id> accountIds, Date startDate, Date endDate) {
        List<Account> accounts = [SELECT Total_Sales_Amount__c, Start_Date__c, End_Date__c, Sales_Person__c,
                                  (SELECT Amount
                                   FROM Opportunities
                                   WHERE CloseDate >= :startDate AND CloseDate <= :endDate AND StageName = 'Closed/ Won (Deposit Received)')
                                  FROM Account
                                  WHERE Id IN : accountIds];
        
        for (Account acc : accounts) {
            Decimal salesAmount = 0;
            for (Opportunity opp : acc.Opportunities) {
                salesAmount += opp.Amount;
            }
            
            acc.Total_Sales_Amount__c = salesAmount;
            acc.Start_Date__c = startDate;
            acc.End_Date__c = endDate;
        }
        return accounts;
    }
}