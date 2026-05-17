/**
 * Scheduled Apex job for the weekly executive digest email.
 *
 * Runs every Friday at 4:00 PM ET. Enqueues a WeeklyDigestQueueable
 * (which makes the Claude API callout — not allowed directly from
 * scheduled context).
 *
 * Schedule via Anonymous Apex:
 *   System.schedule(
 *       'Ralph Pucci Weekly Digest',
 *       '0 0 16 ? * 6',
 *       new WeeklyDigestScheduler()
 *   );
 *
 * Kill switch: Config__c.Disable_Weekly_Digest__c
 */
public class WeeklyDigestScheduler implements Schedulable {

    public void execute(SchedulableContext ctx) {
        // Check kill switch
        Config__c config = Config__c.getInstance('Default');
        if (config != null && config.Disable_Weekly_Digest__c == true) {
            System.debug('WeeklyDigest: Disabled via Config__c — skipping');
            return;
        }

        // Enqueue the queueable job (handles callouts)
        System.enqueueJob(new WeeklyDigestQueueable());
    }
}