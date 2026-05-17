public class VendorAsItemBatchScheduler implements Schedulable {
    public void execute(SchedulableContext sc) {
        VendorAsItemBatch batch = new VendorAsItemBatch();
        Database.executeBatch(batch, 1);
    }
}