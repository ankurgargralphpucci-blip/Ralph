@isTest
public class SalesGoalBatchTest {
    
    private static TestMethod void test() {
        Test.startTest();
        SalesGoalBatchScheduler batch = new SalesGoalBatchScheduler();
        String sch = '0 0 23 * * ?'; 
        system.schedule('Test', sch, batch);
        Test.stopTest(); 
    }
}