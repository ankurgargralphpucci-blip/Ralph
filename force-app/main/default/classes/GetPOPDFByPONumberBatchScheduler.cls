public class GetPOPDFByPONumberBatchScheduler implements Schedulable{
    public void execute(SchedulableContext sc) {
        GetPOPDFByPONumberBatch batch = new GetPOPDFByPONumberBatch();
        Database.executeBatch(batch, 1);
    }
}