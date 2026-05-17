global class SalesGoalBatchScheduler implements Schedulable{
    
    global void execute(SchedulableContext sc) {
        Integer month = System.today().Month();
        if (month == 3 || month == 6 || month == 9 || month == 12 || Test.isRunningTest()) {
            SalesGoalBatch batch = new SalesGoalBatch(); 
            database.executebatch(batch);
        }
    }
}