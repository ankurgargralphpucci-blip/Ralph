/**
 * Scheduled Apex for the Weekly Executive Brief on the Sales Management Dashboard.
 *
 * Runs every Friday at 4:00 PM America/New_York.
 * Enqueues SalesBriefQueueable (which makes the Claude + Salesforce callouts).
 *
 * Schedule via Anonymous Apex:
 *   System.schedule(
 *       'Sales Brief — Weekly Executive Dashboard Refresh',
 *       '0 0 16 ? * 6',
 *       new SalesBriefScheduler()
 *   );
 */
public class SalesBriefScheduler implements Schedulable {

    public void execute(SchedulableContext ctx) {
        System.enqueueJob(new SalesBriefQueueable());
    }
}