/**
 * Queueable job that orchestrates the weekly executive digest:
 *   1. Queries Salesforce data (WeeklyDigestDataService)
 *   2. Calls Claude API for AI narrative (ClaudeApiService)
 *   3. Renders branded HTML email (WeeklyDigestHtmlRenderer)
 *   4. Sends to configured recipients
 *
 * Implements Database.AllowsCallouts so the Claude API HTTP callout
 * is permitted. Enqueued by WeeklyDigestScheduler.
 */
public class WeeklyDigestQueueable implements Queueable, Database.AllowsCallouts {

    public void execute(QueueableContext ctx) {

        // 1. Gather data from Salesforce
        WeeklyDigestDataService.WeeklyDigestData data =
            WeeklyDigestDataService.gatherWeeklyData();

        // 2. Call Claude API for AI narrative (gracefully returns null on failure)
        String dataJson = WeeklyDigestDataService.toJsonSummary(data);
        ClaudeApiService.AINarrative narrative =
            ClaudeApiService.generateNarrative(dataJson);

        // 3. Render HTML + plain text
        String htmlBody = WeeklyDigestHtmlRenderer.render(data, narrative);
        String plainTextBody = WeeklyDigestHtmlRenderer.renderPlainText(data, narrative);
        String subject = WeeklyDigestHtmlRenderer.buildSubject(data);

        // 4. Get recipients
        List<String> recipients = getRecipients();
        if (recipients.isEmpty()) {
            System.debug(LoggingLevel.WARN,
                'WeeklyDigest: No recipients configured — skipping email send');
            return;
        }

        // 5. Send email
        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(recipients);
        email.setSubject(subject);
        email.setHtmlBody(htmlBody);
        email.setPlainTextBody(plainTextBody);
        email.setSaveAsActivity(false);

        try {
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
            System.debug('WeeklyDigest: Email sent to ' + recipients.size() + ' recipients');
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'WeeklyDigest: Failed to send email — ' + ex.getMessage());
        }
    }

    private List<String> getRecipients() {
        List<String> recipients = new List<String>();
        Config__c config = Config__c.getInstance('Default');
        if (config != null
            && String.isNotBlank(config.Weekly_Digest_Recipients__c)) {
            for (String addr : config.Weekly_Digest_Recipients__c.split(';')) {
                String trimmed = addr.trim();
                if (String.isNotBlank(trimmed)) {
                    recipients.add(trimmed);
                }
            }
        }
        return recipients;
    }
}