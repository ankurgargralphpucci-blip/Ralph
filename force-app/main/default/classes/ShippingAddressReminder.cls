/**
 * Shipping Address Reminder — Daily at 8:00 AM ET (weekdays)
 *
 * Sends branded HTML reminder emails for Closed/Won opportunities
 * where the synced Quote is missing a shipping address:
 *   - 30 days after CloseDate: first reminder
 *   - 80 days after CloseDate: urgent second reminder
 *
 * Skips opportunities that are already Shipped or Delivered
 * (Fulfillment_Status__c), or where the reminder has already been sent.
 *
 * Recipients: Opportunity Owner + Config__c.Shipping_Reminder_Recipients__c
 * Kill switch: Config__c.Disable_Shipping_Reminders__c
 *
 * Schedule via Anonymous Apex:
 *   System.schedule(
 *       'Shipping Address Reminder',
 *       '0 0 13 ? * MON-FRI',
 *       new ShippingAddressReminder()
 *   );
 */
public class ShippingAddressReminder implements Schedulable {

    // ── Brand constants (matches FactoryOrderDigest aesthetic) ─────
    private static final String FONT = '\'Helvetica Neue\', Helvetica, Arial, sans-serif';
    private static final String BLACK = '#1a1a1a';
    private static final String GRAY = '#666666';
    private static final String LIGHT = '#999999';
    private static final String DIVIDER = '#e0e0e0';
    private static final String AMBER = '#d4a017';
    private static final String RED = '#c0392b';

    private static final String WON_STAGE = 'Closed/ Won (Deposit Received)';
    private static final Set<String> FULFILLED_STATUSES = new Set<String>{ 'Shipped', 'Delivered' };

    // ── Schedulable entry point ───────────────────────────────────

    public void execute(SchedulableContext ctx) {
        Config__c config = Config__c.getInstance('Default');
        if (config != null && config.Disable_Shipping_Reminders__c == true) {
            System.debug('ShippingAddressReminder: Disabled — skipping');
            return;
        }

        sendReminders();
    }

    // ── Main logic ────────────────────────────────────────────────

    @TestVisible
    private void sendReminders() {
        Config__c config = Config__c.getInstance('Default');

        // Parse additional recipients
        List<String> additionalRecipients = new List<String>();
        if (config != null && String.isNotBlank(config.Shipping_Reminder_Recipients__c)) {
            for (String email : config.Shipping_Reminder_Recipients__c.split(';')) {
                String trimmed = email.trim();
                if (String.isNotBlank(trimmed)) {
                    additionalRecipients.add(trimmed);
                }
            }
        }

        Date thirtyDaysAgo = Date.today().addDays(-30);
        Date eightyDaysAgo = Date.today().addDays(-80);
        Date sixtyDaysOut = Date.today().addDays(60);

        // Query opportunities needing 30-day reminder
        // Skip opps where the salesperson has stamped a Client Need-By Date
        // farther than 60 days out — client said it's not needed yet.
        List<Opportunity> thirtyDayOpps = [
            SELECT Id, Name, CloseDate, Owner.Name, Owner.Email, Owner.FirstName,
                   Fulfillment_Status__c, Shipping_Reminder_30_Sent__c,
                   SyncedQuoteId, SyncedQuote.Name, SyncedQuote.QuoteNumber,
                   SyncedQuote.ShippingStreet, SyncedQuote.ShippingCity,
                   SyncedQuote.ShippingState, SyncedQuote.ShippingPostalCode,
                   SyncedQuote.ShippingCountry
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate <= :thirtyDaysAgo
              AND Fulfillment_Status__c NOT IN :FULFILLED_STATUSES
              AND Shipping_Reminder_30_Sent__c = null
              AND (SyncedQuoteId = null OR SyncedQuote.ShippingStreet = null)
              AND (Client_Need_By_Date__c = null OR Client_Need_By_Date__c <= :sixtyDaysOut)
        ];

        // Query opportunities needing 80-day reminder
        List<Opportunity> eightyDayOpps = [
            SELECT Id, Name, CloseDate, Owner.Name, Owner.Email, Owner.FirstName,
                   Fulfillment_Status__c, Shipping_Reminder_30_Sent__c, Shipping_Reminder_80_Sent__c,
                   SyncedQuoteId, SyncedQuote.Name, SyncedQuote.QuoteNumber,
                   SyncedQuote.ShippingStreet, SyncedQuote.ShippingCity,
                   SyncedQuote.ShippingState, SyncedQuote.ShippingPostalCode,
                   SyncedQuote.ShippingCountry
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate <= :eightyDaysAgo
              AND Fulfillment_Status__c NOT IN :FULFILLED_STATUSES
              AND Shipping_Reminder_80_Sent__c = null
              AND (SyncedQuoteId = null OR SyncedQuote.ShippingStreet = null)
              AND (Client_Need_By_Date__c = null OR Client_Need_By_Date__c <= :sixtyDaysOut)
        ];

        // Remove 80-day Opps from the 30-day list so each Opp only gets one email
        // (the urgent 80-day reminder takes priority over the 30-day one)
        Set<Id> eightyDayOppIds = new Set<Id>();
        for (Opportunity opp : eightyDayOpps) {
            eightyDayOppIds.add(opp.Id);
        }
        List<Opportunity> filteredThirtyDayOpps = new List<Opportunity>();
        for (Opportunity opp : thirtyDayOpps) {
            if (!eightyDayOppIds.contains(opp.Id)) {
                filteredThirtyDayOpps.add(opp);
            }
        }
        thirtyDayOpps = filteredThirtyDayOpps;

        if (thirtyDayOpps.isEmpty() && eightyDayOpps.isEmpty()) {
            System.debug('ShippingAddressReminder: No opportunities need reminders');
            return;
        }

        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        List<Opportunity> oppsToUpdate = new List<Opportunity>();
        String baseUrl = URL.getOrgDomainURL().toExternalForm();

        // Build 30-day reminder emails
        for (Opportunity opp : thirtyDayOpps) {
            Integer daysSinceClose = opp.CloseDate.daysBetween(Date.today());
            Messaging.SingleEmailMessage email = buildEmail(opp, daysSinceClose, false, additionalRecipients, baseUrl);
            emails.add(email);
            opp.Shipping_Reminder_30_Sent__c = Date.today();
            oppsToUpdate.add(opp);
        }

        // Build 80-day reminder emails
        for (Opportunity opp : eightyDayOpps) {
            Integer daysSinceClose = opp.CloseDate.daysBetween(Date.today());
            Messaging.SingleEmailMessage email = buildEmail(opp, daysSinceClose, true, additionalRecipients, baseUrl);
            emails.add(email);
            opp.Shipping_Reminder_80_Sent__c = Date.today();
            // Also stamp the 30-day field so this opp never gets a milder reminder
            if (opp.Shipping_Reminder_30_Sent__c == null) {
                opp.Shipping_Reminder_30_Sent__c = Date.today();
            }
            oppsToUpdate.add(opp);
        }

        // Stamp the reminder dates FIRST, then send emails. This ordering
        // guarantees an opportunity can never receive the same reminder twice:
        //   - If the DML update fails (validation rule, permission issue), no
        //     emails go out at all that day. Tomorrow's run tries again.
        //   - If the DML update succeeds but email send fails (bad address,
        //     rate limit), the stamp is still set, so the next run won't
        //     re-query this opp. A missed day is dramatically better than
        //     the same person getting the same "URGENT" reminder every morning
        //     until somebody notices.
        if (!oppsToUpdate.isEmpty()) {
            update oppsToUpdate;
            System.debug('ShippingAddressReminder: Stamped ' + oppsToUpdate.size() + ' opportunity(ies)');
        }

        // allOrNone=false: one bad recipient address (deactivated owner,
        // typo, bounced address) won't kill the whole batch. Every valid
        // email still delivers. Failures are logged, not re-queued.
        if (!emails.isEmpty()) {
            Messaging.SendEmailResult[] results = Messaging.sendEmail(emails, false);
            Integer successes = 0;
            Integer failures  = 0;
            for (Messaging.SendEmailResult r : results) {
                if (r.isSuccess()) {
                    successes++;
                } else {
                    failures++;
                    System.debug('ShippingAddressReminder: email send failed — ' + r.getErrors());
                }
            }
            System.debug('ShippingAddressReminder: '
                + successes + ' email(s) sent, ' + failures + ' failed.');
        }
    }

    // ── Email builder ─────────────────────────────────────────────

    private Messaging.SingleEmailMessage buildEmail(
        Opportunity opp, Integer daysSinceClose, Boolean isUrgent,
        List<String> additionalRecipients, String baseUrl
    ) {
        // Collect all recipients: owner + additional
        List<String> toAddresses = new List<String>();
        if (String.isNotBlank(opp.Owner.Email)) {
            toAddresses.add(opp.Owner.Email);
        }
        toAddresses.addAll(additionalRecipients);

        String quoteName = opp.SyncedQuoteId != null ? opp.SyncedQuote.Name : 'No Synced Quote';
        String quoteNumber = opp.SyncedQuoteId != null ? opp.SyncedQuote.QuoteNumber : '—';
        String subject = buildSubject(opp.Name, quoteName, isUrgent);
        String htmlBody = renderHtml(opp, quoteName, quoteNumber, daysSinceClose, isUrgent, baseUrl);
        String plainBody = renderPlainText(opp, quoteName, quoteNumber, daysSinceClose, isUrgent, baseUrl);

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(toAddresses);
        email.setSubject(subject);
        email.setHtmlBody(htmlBody);
        email.setPlainTextBody(plainBody);
        email.setSaveAsActivity(false);

        return email;
    }

    // ── Subject line ──────────────────────────────────────────────

    public String buildSubject(String oppName, String quoteName, Boolean isUrgent) {
        if (isUrgent) {
            return 'URGENT: Shipping Address Still Missing \u2014 ' + quoteName + ' (' + oppName + ')';
        }
        return 'Shipping Address Needed \u2014 ' + quoteName + ' (' + oppName + ')';
    }

    // ── HTML email body ───────────────────────────────────────────

    public String renderHtml(
        Opportunity opp, String quoteName, String quoteNumber,
        Integer daysSinceClose, Boolean isUrgent, String baseUrl
    ) {
        String accentColor = isUrgent ? RED : AMBER;
        String ownerFirstName = String.isNotBlank(opp.Owner.FirstName) ? opp.Owner.FirstName : opp.Owner.Name;
        String oppLink = baseUrl + '/' + opp.Id;
        String closeDateStr = opp.CloseDate.format();

        String html = '';

        // Outer wrapper
        html += '<!DOCTYPE html><html><head><meta charset="utf-8"></head>';
        html += '<body style="margin:0;padding:0;background:#f5f5f5;font-family:' + FONT + ';">';
        html += '<table width="100%" cellpadding="0" cellspacing="0" style="background:#f5f5f5;padding:20px 0;">';
        html += '<tr><td align="center">';
        html += '<table width="600" cellpadding="0" cellspacing="0" style="background:#ffffff;">';

        // Header bar with brand logo (Pucci White background, centered wordmark)
        html += '<tr><td align="center" style="background:#ffffff;padding:32px 32px 24px 32px;">';
        html += '<img src="https://d1n000002tbjpuae.my.salesforce.com/servlet/servlet.ImageServer?id=015Uf00000BJsnx&oid=00D1N000002tBjp" '
            + 'alt="Ralph Pucci" width="280" height="112" style="display:block;border:0;outline:none;text-decoration:none;">';
        html += '</td></tr>';

        // Accent banner
        html += '<tr><td style="background:' + accentColor + ';padding:16px 32px;">';
        if (isUrgent) {
            html += '<span style="color:#ffffff;font-size:14px;font-weight:bold;font-family:' + FONT + ';">';
            html += 'URGENT: SHIPPING ADDRESS REQUIRED</span>';
        } else {
            html += '<span style="color:#ffffff;font-size:14px;font-weight:bold;font-family:' + FONT + ';">';
            html += 'SHIPPING ADDRESS NEEDED</span>';
        }
        html += '</td></tr>';

        // Body content
        html += '<tr><td style="padding:32px;">';

        // Greeting
        html += '<p style="color:' + BLACK + ';font-size:15px;line-height:1.6;margin:0 0 16px 0;font-family:' + FONT + ';">';
        html += 'Hi ' + ownerFirstName + ',</p>';

        // Main message
        html += '<p style="color:' + BLACK + ';font-size:15px;line-height:1.6;margin:0 0 16px 0;font-family:' + FONT + ';">';
        if (isUrgent) {
            html += 'It has been <strong>' + daysSinceClose + ' days</strong> since <strong>' + quoteName
                + '</strong> was closed and the shipping address is still missing from the quote. '
                + 'This is significantly delaying invoicing and payment collection.</p>';
            html += '<p style="color:' + RED + ';font-size:15px;line-height:1.6;margin:0 0 16px 0;font-weight:bold;font-family:' + FONT + ';">';
            html += 'Please provide the shipping address immediately so we can obtain the shipping quote, '
                + 'schedule delivery, and invoice this order without further delay.</p>';
        } else {
            html += 'It has been <strong>' + daysSinceClose + ' days</strong> since <strong>' + quoteName
                + '</strong> was closed, and the shipping address has not yet been added to the quote.</p>';
            html += '<p style="color:' + BLACK + ';font-size:15px;line-height:1.6;margin:0 0 16px 0;font-family:' + FONT + ';">';
            html += 'We need the shipping address so the logistics team can obtain an accurate shipping quote '
                + 'and we can invoice this order in a timely manner. Delays in getting the shipping address '
                + 'directly impact our ability to collect payment and close out the order.</p>';
            html += '<p style="color:' + BLACK + ';font-size:15px;line-height:1.6;margin:0 0 24px 0;font-weight:bold;font-family:' + FONT + ';">';
            html += 'Please update the shipping address on the quote as soon as possible.</p>';
        }

        // Order details card
        html += '<table width="100%" cellpadding="0" cellspacing="0" style="background:#f9f9f9;border:1px solid ' + DIVIDER + ';border-radius:4px;margin:0 0 24px 0;">';
        html += '<tr><td style="padding:20px;">';
        html += '<table width="100%" cellpadding="0" cellspacing="0">';

        // Order name
        html += '<tr><td style="padding:4px 0;color:' + LIGHT + ';font-size:11px;letter-spacing:1px;font-family:' + FONT + ';">ORDER</td>';
        html += '<td style="padding:4px 0;color:' + BLACK + ';font-size:14px;font-family:' + FONT + ';">' + opp.Name + '</td></tr>';

        // Quote
        html += '<tr><td style="padding:4px 0;color:' + LIGHT + ';font-size:11px;letter-spacing:1px;font-family:' + FONT + ';">QUOTE</td>';
        html += '<td style="padding:4px 0;color:' + BLACK + ';font-size:14px;font-family:' + FONT + ';">' + quoteName + ' (' + quoteNumber + ')</td></tr>';

        // Close date
        html += '<tr><td style="padding:4px 0;color:' + LIGHT + ';font-size:11px;letter-spacing:1px;font-family:' + FONT + ';">CLOSE DATE</td>';
        html += '<td style="padding:4px 0;color:' + BLACK + ';font-size:14px;font-family:' + FONT + ';">' + closeDateStr + '</td></tr>';

        // Days since close
        html += '<tr><td style="padding:4px 0;color:' + LIGHT + ';font-size:11px;letter-spacing:1px;font-family:' + FONT + ';">DAYS SINCE CLOSE</td>';
        html += '<td style="padding:4px 0;color:' + accentColor + ';font-size:14px;font-weight:bold;font-family:' + FONT + ';">' + daysSinceClose + ' days</td></tr>';

        // Salesperson
        html += '<tr><td style="padding:4px 0;color:' + LIGHT + ';font-size:11px;letter-spacing:1px;font-family:' + FONT + ';">SALESPERSON</td>';
        html += '<td style="padding:4px 0;color:' + BLACK + ';font-size:14px;font-family:' + FONT + ';">' + opp.Owner.Name + '</td></tr>';

        html += '</table>';
        html += '</td></tr></table>';

        // CTA button
        html += '<table width="100%" cellpadding="0" cellspacing="0">';
        html += '<tr><td align="center" style="padding:0 0 8px 0;">';
        html += '<a href="' + oppLink + '" style="display:inline-block;background:' + BLACK + ';color:#ffffff;'
            + 'text-decoration:none;padding:12px 32px;font-size:13px;letter-spacing:1px;font-family:' + FONT + ';">';
        html += 'VIEW IN SALESFORCE</a>';
        html += '</td></tr></table>';

        html += '</td></tr>';

        // Footer
        html += '<tr><td style="padding:20px 32px;border-top:1px solid ' + DIVIDER + ';">';
        html += '<p style="color:' + LIGHT + ';font-size:11px;margin:0;font-family:' + FONT + ';">';
        html += 'This is an automated reminder from Salesforce. The shipping address on this quote needs to be updated.</p>';
        html += '</td></tr>';

        html += '</table>';
        html += '</td></tr></table>';
        html += '</body></html>';

        return html;
    }

    // ── Plain text fallback ───────────────────────────────────────

    private String renderPlainText(
        Opportunity opp, String quoteName, String quoteNumber,
        Integer daysSinceClose, Boolean isUrgent, String baseUrl
    ) {
        String ownerFirstName = String.isNotBlank(opp.Owner.FirstName) ? opp.Owner.FirstName : opp.Owner.Name;
        String oppLink = baseUrl + '/' + opp.Id;

        String txt = '';
        txt += 'RALPH PUCCI\n';
        txt += '================================\n\n';

        if (isUrgent) {
            txt += 'URGENT: SHIPPING ADDRESS REQUIRED\n\n';
            txt += 'Hi ' + ownerFirstName + ',\n\n';
            txt += 'It has been ' + daysSinceClose + ' days since ' + quoteName
                + ' was closed and the shipping address is still missing. '
                + 'This is significantly delaying invoicing and payment collection.\n\n';
            txt += 'Please provide the shipping address immediately.\n\n';
        } else {
            txt += 'SHIPPING ADDRESS NEEDED\n\n';
            txt += 'Hi ' + ownerFirstName + ',\n\n';
            txt += 'It has been ' + daysSinceClose + ' days since ' + quoteName
                + ' was closed, and the shipping address has not yet been added to the quote.\n\n';
            txt += 'We need the shipping address so the logistics team can obtain an accurate '
                + 'shipping quote and we can invoice this order in a timely manner.\n\n';
            txt += 'Please update the shipping address on the quote as soon as possible.\n\n';
        }

        txt += '--------------------------------\n';
        txt += 'Order: ' + opp.Name + '\n';
        txt += 'Quote: ' + quoteName + ' (' + quoteNumber + ')\n';
        txt += 'Close Date: ' + opp.CloseDate.format() + '\n';
        txt += 'Days Since Close: ' + daysSinceClose + '\n';
        txt += 'Salesperson: ' + opp.Owner.Name + '\n';
        txt += '--------------------------------\n\n';
        txt += 'View in Salesforce: ' + oppLink + '\n';

        return txt;
    }
}