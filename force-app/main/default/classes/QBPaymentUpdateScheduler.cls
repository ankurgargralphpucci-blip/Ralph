public class QBPaymentUpdateScheduler implements Schedulable {
    public void execute(SchedulableContext SC) {
        BatchQBPaymentUpdate qbu = new BatchQBPaymentUpdate();
        Database.executeBatch(qbu, 01);
    }
}