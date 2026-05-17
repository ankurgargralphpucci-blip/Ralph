/**
 * Weekly Factory Order Digest — Saturday at 9:00 AM ET
 *
 * Sends a branded HTML email with three tiers of factory data:
 *   1. This Week — new orders, throughput (completed/shipped)
 *   2. Year to Date — cumulative factory revenue, orders, pieces
 *   3. Production Pipeline — stage-by-stage breakdown of all active orders
 *
 * Includes product images, safety-net alerts for missing orders,
 * rush order flags, and payment collection status.
 *
 * Recipients configured in Config__c.Factory_Digest_Recipients__c
 * Kill switch: Config__c.Disable_Factory_Digest__c
 *
 * Schedule via Anonymous Apex:
 *   System.schedule(
 *       'Ralph Pucci Factory Order Digest',
 *       '0 0 9 ? * 7',
 *       new FactoryOrderDigest()
 *   );
 */
public class FactoryOrderDigest implements Schedulable {

    // ── Brand constants (matches executive digest aesthetic) ────────
    private static final String FONT = '\'Helvetica Neue\', Helvetica, Arial, sans-serif';
    private static final String BLACK = '#1a1a1a';
    private static final String GRAY = '#666666';
    private static final String LIGHT = '#999999';
    private static final String DIVIDER = '#e0e0e0';
    private static final String GREEN = '#2d7a3a';
    private static final String RED = '#c0392b';
    private static final String AMBER = '#d4a017';

    private static final String WON_STAGE = 'Closed/ Won (Deposit Received)';

    // UL Listing line items represent regulatory certification of external-artist pieces
    // (Hervé, Naggar, Sebastien Leon, etc.) brought to the Pucci factory for UL labeling.
    // Pucci-made pieces have UL bundled into the piece price — no separate line.
    // So UL Listing rows are factory *work* but not factory *production*: tracked separately
    // from headline pieces/sales/backlog tiles.
    private static final String UL_PATTERN = '%UL Listing%';

    // Stage colors matching the Google Sheet production floor
    private static final Map<String, String> STAGE_COLORS = new Map<String, String>{
        'Factory Acknowledges Order'            => '#E8EAF6',
        'Factory Confirms All Parts For Order'  => '#E3F2FD',
        'In Casting Stage'                      => '#FFF9C4',
        'In Sanding And Finishing Stage'         => '#FFE0B2',
        'In Coloring/ Waxing/ Clear Coat Stage' => '#F3E5F5',
        'Wiring And Lighting Stage'             => '#E0F7FA',
        'Product Complete'                      => '#C8E6C9',
        'Quality Control'                       => '#FFF176',
        'Awaiting Pick Up'                      => '#A5D6A7'
    };

    // Ordered stage list for consistent display
    private static final List<String> STAGE_ORDER = new List<String>{
        'Factory Acknowledges Order',
        'Factory Confirms All Parts For Order',
        'In Casting Stage',
        'In Sanding And Finishing Stage',
        'In Coloring/ Waxing/ Clear Coat Stage',
        'Wiring And Lighting Stage',
        'Product Complete',
        'Quality Control',
        'Awaiting Pick Up'
    };

    // ── Data wrapper ───────────────────────────────────────────────

    @TestVisible
    private class DigestData {
        // Week
        public Date weekStart;
        public Date weekEnd;
        public List<Quote> weeklyOrders = new List<Quote>();
        public List<Quote> missingFromSheet = new List<Quote>();
        public Integer completedThisWeek = 0;
        public Integer shippedThisWeek = 0;
        public Integer weeklyULPieces = 0;

        // YTD
        public Decimal ytdRevenue = 0;
        public Integer ytdOrders = 0;
        public Integer ytdPieces = 0;
        public Integer ytdULPieces = 0;

        // Backlog (Work In Progress)
        public Decimal backlogValue = 0;
        public Integer backlogOrders = 0;
        public Integer backlogPieces = 0;
        public Decimal backlogReceivables = 0;
        public Integer backlogULPieces = 0;

        // Awaiting casting (Quote-level with line items for product details)
        public List<Quote> awaitingCastingQuotes = new List<Quote>();

        // Pipeline
        public Map<String, Integer> stageDistribution = new Map<String, Integer>();
        public Integer totalInProduction = 0;
        public Integer rushInProduction = 0;
        public Integer pendingPaymentCount = 0;
        public Decimal pendingPaymentAmount = 0;
    }

    // ── Schedulable entry point ────────────────────────────────────

    public void execute(SchedulableContext ctx) {
        Config__c config = Config__c.getInstance('Default');
        if (config != null && config.Disable_Factory_Digest__c == true) {
            System.debug('FactoryOrderDigest: Disabled — skipping');
            return;
        }

        sendDigest();
    }

    // ── Main logic ─────────────────────────────────────────────────

    @TestVisible
    private void sendDigest() {
        Config__c config = Config__c.getInstance('Default');
        if (config == null || String.isBlank(config.Factory_Digest_Recipients__c)) {
            System.debug('FactoryOrderDigest: No recipients configured');
            return;
        }

        DigestData data = gatherData();

        // Build and send email
        String htmlBody = renderEmail(data);
        String plainText = renderPlainText(data);
        String subject = buildSubject(data);

        List<String> recipients = new List<String>();
        for (String email : config.Factory_Digest_Recipients__c.split(';')) {
            String trimmed = email.trim();
            if (String.isNotBlank(trimmed)) {
                recipients.add(trimmed);
            }
        }

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(recipients);
        email.setSubject(subject);
        email.setHtmlBody(htmlBody);
        email.setPlainTextBody(plainText);
        email.setSaveAsActivity(false);

        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        System.debug('FactoryOrderDigest: Sent to ' + recipients.size() + ' recipients, '
            + data.weeklyOrders.size() + ' orders.');
    }

    // ── Data gathering ─────────────────────────────────────────────

    @TestVisible
    private DigestData gatherData() {
        DigestData data = new DigestData();
        Date today = Date.today();
        // Calculate Monday of the current work week
        // toStartOfWeek() returns Sunday (US locale)
        // On Sunday, we want the PREVIOUS Monday (6 days back)
        // On Mon-Sat, we want this Monday
        Date weekSunday = today.toStartOfWeek();
        data.weekStart = weekSunday.addDays(1); // Monday
        // If today is Sunday, weekStart would be tomorrow — use previous week instead
        if (data.weekStart > today) {
            data.weekStart = data.weekStart.addDays(-7);
        }
        data.weekEnd = today;
        Date yearStart = Date.newInstance(today.year(), 1, 1);

        // 1. Weekly factory orders
        data.weeklyOrders = [
            SELECT Id, Name, QuoteNumber,
                   Is_Rush_Order__c,
                   Opportunity.Name, Opportunity.Amount,
                   Opportunity.Owner.Name,
                   Opportunity.CloseDate,
                   Opportunity.Ralph_Factory_Status__c,
                   (SELECT Id, Description, Quantity, TotalPrice,
                           Finishes_Text__c,
                           Product2.Name, Product2.Designer__c,
                           Product2.Description_Title__c,
                           Product2.Product_Image_URL__c,
                           Product2.Is_Custom__c
                    FROM QuoteLineItems
                    WHERE (Factory_Made__c = 'Yes'
                           OR Product2.Pucci_Factory_Made__c = 'Yes')
                      AND Ships_From_Stock__c != true)
            FROM Quote
            WHERE Opportunity.StageName = :WON_STAGE
              AND Opportunity.CloseDate >= :data.weekStart
              AND Opportunity.CloseDate <= :data.weekEnd
              AND Id IN (
                  SELECT QuoteId FROM QuoteLineItem
                  WHERE (Factory_Made__c = 'Yes'
                         OR Product2.Pucci_Factory_Made__c = 'Yes')
                    AND Ships_From_Stock__c != true
                    AND (NOT Product2.Name LIKE :UL_PATTERN)
              )
            ORDER BY Opportunity.CloseDate DESC
        ];

        // Weekly UL Listings — external pieces certified at the factory this week
        AggregateResult[] weeklyULResult = [
            SELECT SUM(Quantity) total
            FROM QuoteLineItem
            WHERE Product2.Name LIKE :UL_PATTERN
              AND Ships_From_Stock__c != true
              AND Quote.Opportunity.StageName = :WON_STAGE
              AND Quote.Opportunity.CloseDate >= :data.weekStart
              AND Quote.Opportunity.CloseDate <= :data.weekEnd
        ];
        if (weeklyULResult[0].get('total') != null) {
            data.weeklyULPieces = Integer.valueOf((Decimal) weeklyULResult[0].get('total'));
        }

        // Safety net: orders likely not on production sheet
        // Only flag if closed more than 2 days ago and still no factory status
        // (gives auto-check time to add + factory team time to change stage)
        Date twoDaysAgo = today.addDays(-2);
        for (Quote q : data.weeklyOrders) {
            if (q.Opportunity.Ralph_Factory_Status__c == null
                && q.Opportunity.CloseDate <= twoDaysAgo) {
                data.missingFromSheet.add(q);
            }
        }

        // 2. Completed & shipped this week (throughput)
        // Uses milestone date fields (set once, never overwritten) for accuracy
        // Falls back to LastModifiedDate for orders without milestone dates (pre-existing)
        AggregateResult[] completedResult = [
            SELECT COUNT(Id) cnt FROM Opportunity
            WHERE Product_Complete_Date__c >= :data.weekStart
              AND Product_Complete_Date__c <= :data.weekEnd
        ];
        data.completedThisWeek = (Integer) completedResult[0].get('cnt');

        // Also count orders that completed this week but don't have milestone dates yet
        AggregateResult[] completedFallback = [
            SELECT COUNT(Id) cnt FROM Opportunity
            WHERE Product_Complete_Date__c = null
              AND Ralph_Factory_Status__c IN (
                  'Product Complete', 'Quality Control',
                  'Awaiting Pick Up', 'Picked Up And Shipped'
              )
              AND LastModifiedDate = THIS_WEEK
        ];
        data.completedThisWeek += (Integer) completedFallback[0].get('cnt');

        AggregateResult[] shippedResult = [
            SELECT COUNT(Id) cnt FROM Opportunity
            WHERE Shipped_Date__c >= :data.weekStart
              AND Shipped_Date__c <= :data.weekEnd
        ];
        data.shippedThisWeek = (Integer) shippedResult[0].get('cnt');

        // Fallback for orders without milestone dates
        AggregateResult[] shippedFallback = [
            SELECT COUNT(Id) cnt FROM Opportunity
            WHERE Shipped_Date__c = null
              AND Ralph_Factory_Status__c = 'Picked Up And Shipped'
              AND LastModifiedDate = THIS_WEEK
        ];
        data.shippedThisWeek += (Integer) shippedFallback[0].get('cnt');

        // 3. YTD factory revenue — only factory-made line items, not full opportunity
        // UL Listings excluded: certification work, not pieces produced (tracked separately)
        AggregateResult[] ytdResult = [
            SELECT SUM(TotalPrice) total, COUNT(Id) cnt, COUNT_DISTINCT(QuoteId) orderCnt
            FROM QuoteLineItem
            WHERE (Factory_Made__c = 'Yes'
                   OR Product2.Pucci_Factory_Made__c = 'Yes')
              AND Ships_From_Stock__c != true
              AND (NOT Product2.Name LIKE :UL_PATTERN)
              AND Quote.Opportunity.StageName = :WON_STAGE
              AND Quote.Opportunity.CloseDate >= :yearStart
              AND Quote.Opportunity.CloseDate <= TODAY
        ];
        if (ytdResult[0].get('total') != null) {
            data.ytdRevenue = (Decimal) ytdResult[0].get('total');
        }
        data.ytdOrders = (Integer) ytdResult[0].get('orderCnt');

        // YTD pieces
        AggregateResult[] ytdPiecesResult = [
            SELECT SUM(Quantity) total
            FROM QuoteLineItem
            WHERE (Factory_Made__c = 'Yes'
                   OR Product2.Pucci_Factory_Made__c = 'Yes')
              AND Ships_From_Stock__c != true
              AND (NOT Product2.Name LIKE :UL_PATTERN)
              AND Quote.Opportunity.StageName = :WON_STAGE
              AND Quote.Opportunity.CloseDate >= :yearStart
              AND Quote.Opportunity.CloseDate <= TODAY
        ];
        if (ytdPiecesResult[0].get('total') != null) {
            data.ytdPieces = Integer.valueOf((Decimal) ytdPiecesResult[0].get('total'));
        }

        // YTD UL Listings — external pieces certified at the factory this year
        AggregateResult[] ytdULResult = [
            SELECT SUM(Quantity) total
            FROM QuoteLineItem
            WHERE Product2.Name LIKE :UL_PATTERN
              AND Ships_From_Stock__c != true
              AND Quote.Opportunity.StageName = :WON_STAGE
              AND Quote.Opportunity.CloseDate >= :yearStart
              AND Quote.Opportunity.CloseDate <= TODAY
        ];
        if (ytdULResult[0].get('total') != null) {
            data.ytdULPieces = Integer.valueOf((Decimal) ytdULResult[0].get('total'));
        }

        // 4. Backlog — only factory-made line items currently in production
        // UL Listings excluded: certification work, not pieces produced (tracked separately)
        AggregateResult[] backlogResult = [
            SELECT SUM(TotalPrice) total, COUNT_DISTINCT(QuoteId) orderCnt
            FROM QuoteLineItem
            WHERE (Factory_Made__c = 'Yes'
                   OR Product2.Pucci_Factory_Made__c = 'Yes')
              AND Ships_From_Stock__c != true
              AND (NOT Product2.Name LIKE :UL_PATTERN)
              AND Quote.Opportunity.Ralph_Factory_Status__c != null
              AND Quote.Opportunity.Ralph_Factory_Status__c != 'Picked Up And Shipped'
        ];
        if (backlogResult[0].get('total') != null) {
            data.backlogValue = (Decimal) backlogResult[0].get('total');
        }
        data.backlogOrders = (Integer) backlogResult[0].get('orderCnt');

        // Backlog pieces
        AggregateResult[] backlogPiecesResult = [
            SELECT SUM(Quantity) total
            FROM QuoteLineItem
            WHERE (Factory_Made__c = 'Yes'
                   OR Product2.Pucci_Factory_Made__c = 'Yes')
              AND Ships_From_Stock__c != true
              AND (NOT Product2.Name LIKE :UL_PATTERN)
              AND Quote.Opportunity.Ralph_Factory_Status__c != null
              AND Quote.Opportunity.Ralph_Factory_Status__c != 'Picked Up And Shipped'
        ];
        if (backlogPiecesResult[0].get('total') != null) {
            data.backlogPieces = Integer.valueOf((Decimal) backlogPiecesResult[0].get('total'));
        }

        // Backlog UL Listings — external pieces awaiting certification at the factory
        AggregateResult[] backlogULResult = [
            SELECT SUM(Quantity) total
            FROM QuoteLineItem
            WHERE Product2.Name LIKE :UL_PATTERN
              AND Ships_From_Stock__c != true
              AND Quote.Opportunity.Ralph_Factory_Status__c != null
              AND Quote.Opportunity.Ralph_Factory_Status__c != 'Picked Up And Shipped'
        ];
        if (backlogULResult[0].get('total') != null) {
            data.backlogULPieces = Integer.valueOf((Decimal) backlogULResult[0].get('total'));
        }

        // Backlog receivables (actual QB balance due)
        AggregateResult[] receivablesResult = [
            SELECT SUM(QB_Due_Amount__c) total
            FROM Quote
            WHERE Opportunity.Ralph_Factory_Status__c != null
              AND Opportunity.Ralph_Factory_Status__c != 'Picked Up And Shipped'
              AND QB_Due_Amount__c > 0
        ];
        if (receivablesResult[0].get('total') != null) {
            data.backlogReceivables = (Decimal) receivablesResult[0].get('total');
        }

        // 5. Awaiting casting — orders not yet in casting stage (with product details)
        List<Quote> allAwaitingCasting = [
            SELECT Id, Name, Is_Rush_Order__c,
                   Opportunity.Name, Opportunity.Ralph_Factory_Status__c,
                   Opportunity.CloseDate, Opportunity.Owner.Name,
                   (SELECT Id, Description, Quantity, TotalPrice, Finishes_Text__c,
                           Product2.Name, Product2.Description_Title__c
                    FROM QuoteLineItems
                    WHERE (Factory_Made__c = 'Yes'
                           OR Product2.Pucci_Factory_Made__c = 'Yes')
                      AND Ships_From_Stock__c != true)
            FROM Quote
            WHERE Opportunity.Ralph_Factory_Status__c IN (
                'Factory Acknowledges Order',
                'Factory Confirms All Parts For Order'
            )
              AND Id IN (
                  SELECT QuoteId FROM QuoteLineItem
                  WHERE (Factory_Made__c = 'Yes'
                         OR Product2.Pucci_Factory_Made__c = 'Yes')
                    AND Ships_From_Stock__c != true
              )
            ORDER BY Opportunity.CloseDate ASC
        ];

        // Also include this week's new orders that haven't had factory status set yet
        // (Google Sheet sets stage but doesn't push to Salesforce until dropdown changes)
        Set<Id> alreadyIncluded = new Set<Id>();
        for (Quote q : allAwaitingCasting) {
            alreadyIncluded.add(q.Id);
        }
        for (Quote q : data.weeklyOrders) {
            if (!alreadyIncluded.contains(q.Id)
                && (q.Opportunity.Ralph_Factory_Status__c == null
                    || q.Opportunity.Ralph_Factory_Status__c == 'Factory Acknowledges Order'
                    || q.Opportunity.Ralph_Factory_Status__c == 'Factory Confirms All Parts For Order')) {
                allAwaitingCasting.add(q);
            }
        }

        // Filter out UL-only orders (all line items are UL Listing products)
        for (Quote q : allAwaitingCasting) {
            Boolean hasNonULItem = false;
            for (QuoteLineItem qli : q.QuoteLineItems) {
                if (!qli.Product2.Name.containsIgnoreCase('UL Listing')) {
                    hasNonULItem = true;
                    break;
                }
            }
            if (hasNonULItem) {
                data.awaitingCastingQuotes.add(q);
            }
        }

        // 6. Production pipeline — stage distribution
        // Scope to opps that have at least one real (non-UL) factory line item.
        // SOQL doesn't allow double-nested semi-joins, so precompute the Opp Id set in Apex.
        Set<Id> realFactoryOppIds = new Set<Id>();
        for (QuoteLineItem qli : [
            SELECT Quote.OpportunityId
            FROM QuoteLineItem
            WHERE (Factory_Made__c = 'Yes' OR Product2.Pucci_Factory_Made__c = 'Yes')
              AND Ships_From_Stock__c != true
              AND (NOT Product2.Name LIKE :UL_PATTERN)
              AND Quote.Opportunity.Ralph_Factory_Status__c != null
              AND Quote.Opportunity.Ralph_Factory_Status__c != 'Picked Up And Shipped'
        ]) {
            if (qli.Quote != null && qli.Quote.OpportunityId != null) {
                realFactoryOppIds.add(qli.Quote.OpportunityId);
            }
        }

        if (!realFactoryOppIds.isEmpty()) {
            AggregateResult[] stageResults = [
                SELECT Ralph_Factory_Status__c stage, COUNT(Id) cnt
                FROM Opportunity
                WHERE Id IN :realFactoryOppIds
                  AND Ralph_Factory_Status__c != null
                  AND Ralph_Factory_Status__c != 'Picked Up And Shipped'
                GROUP BY Ralph_Factory_Status__c
            ];
            for (AggregateResult ar : stageResults) {
                String stage = (String) ar.get('stage');
                Integer cnt = (Integer) ar.get('cnt');
                data.stageDistribution.put(stage, cnt);
                data.totalInProduction += cnt;
            }

            // Rush orders in production
            AggregateResult[] rushResult = [
                SELECT COUNT(Id) cnt FROM Opportunity
                WHERE Id IN :realFactoryOppIds
                  AND Id IN (SELECT OpportunityId FROM Quote WHERE Is_Rush_Order__c = true)
                  AND Ralph_Factory_Status__c != null
                  AND Ralph_Factory_Status__c != 'Picked Up And Shipped'
            ];
            data.rushInProduction = (Integer) rushResult[0].get('cnt');

            // Pending payment (QB_Due_Amount__c is on Quote, not Opportunity)
            AggregateResult[] paymentResult = [
                SELECT COUNT(Id) cnt, SUM(QB_Due_Amount__c) total
                FROM Quote
                WHERE OpportunityId IN :realFactoryOppIds
                  AND Opportunity.Ralph_Factory_Status__c IN ('Product Complete', 'Quality Control', 'Awaiting Pick Up')
                  AND QB_Due_Amount__c > 0
            ];
            data.pendingPaymentCount = (Integer) paymentResult[0].get('cnt');
            if (paymentResult[0].get('total') != null) {
                data.pendingPaymentAmount = (Decimal) paymentResult[0].get('total');
            }
        }

        return data;
    }

    // ── Subject line ───────────────────────────────────────────────

    @TestVisible
    private String buildSubject(DigestData data) {
        return 'Ralph Pucci Factory | ' + data.weeklyOrders.size() + ' New Order'
            + (data.weeklyOrders.size() != 1 ? 's' : '')
            + ' | ' + data.totalInProduction + ' In Production'
            + ' | Week of ' + formatDateRange(data.weekStart, data.weekEnd);
    }

    // ── HTML email ─────────────────────────────────────────────────

    @TestVisible
    private String renderEmail(DigestData data) {
        String body = '';
        body += renderHeader(data.weekStart, data.weekEnd);

        // Safety net alert — disabled until Fulfillment→Factory Status sync is built
        // Currently gives false positives because initial stage set by Google Sheet
        // doesn't push back to Ralph_Factory_Status__c in Salesforce
        // if (!data.missingFromSheet.isEmpty()) {
        //     body += renderAlert(data.missingFromSheet);
        // }

        // Section 1: This week at a glance (includes rush callout)
        body += renderWeeklySummary(data);

        // Section 2: Awaiting casting (Paco's queue)
        if (!data.awaitingCastingQuotes.isEmpty()) {
            body += renderAwaitingCasting(data);
        }

        // Section 3: Year to date
        body += renderYTD(data);

        // Section 3: Production pipeline
        body += renderPipeline(data);

        // Section 4: Individual orders received this week
        if (!data.weeklyOrders.isEmpty()) {
            body += renderOrdersSection(data.weeklyOrders);
        } else {
            body += divider()
                + '<tr><td style="padding: 20px 40px; text-align: center;">'
                + '<div style="font-family: ' + FONT + '; font-size: 15px; '
                + 'color: ' + GRAY + '; font-weight: 300;">'
                + 'No factory orders were received this week.'
                + '</div></td></tr>';
        }

        body += renderFooter();
        return wrapEmail(body);
    }

    private String renderHeader(Date weekStart, Date weekEnd) {
        return
            '<tr><td style="padding: 40px 40px 20px 40px; text-align: center;">'
            + '<div style="font-family: ' + FONT + '; font-size: 28px; font-weight: 300; '
            + 'letter-spacing: 8px; color: ' + BLACK + '; text-transform: uppercase;">'
            + 'RALPH<span style="font-weight: 700;">PUCCI</span></div>'
            + '<div style="height: 1px; background: ' + BLACK + '; margin: 16px auto; '
            + 'max-width: 60px;"></div>'
            + sectionLabel('FACTORY ORDERS — WEEKLY SUMMARY')
            + '<div style="font-family: ' + FONT + '; font-size: 13px; color: ' + LIGHT + '; '
            + 'font-weight: 300; margin-top: 4px;">'
            + 'Week of ' + formatDateRange(weekStart, weekEnd)
            + '</div>'
            + '</td></tr>';
    }

    private String renderAlert(List<Quote> missingFromSheet) {
        String html = divider()
            + '<tr><td style="padding: 0 40px;">'
            + '<div style="background: #fff3cd; border-left: 4px solid ' + AMBER + '; '
            + 'padding: 16px 20px; margin-top: 8px;">'
            + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 500; '
            + 'color: ' + BLACK + '; letter-spacing: 1px; text-transform: uppercase;">'
            + 'ATTENTION — ORDERS NOT YET ON PRODUCTION SHEET</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
            + 'color: ' + GRAY + '; margin-top: 6px;">'
            + 'The following orders have not been picked up by the factory production sheet. '
            + 'Please verify they appear on the sheet or enter them manually.</div>'
            + '<ul style="font-family: ' + FONT + '; font-size: 13px; font-weight: 400; '
            + 'color: ' + BLACK + '; margin-top: 8px; padding-left: 20px;">';

        for (Quote q : missingFromSheet) {
            html += '<li style="margin-bottom: 4px;">'
                + escapeHtml(q.Name) + ' — ' + escapeHtml(q.Opportunity.Owner.Name)
                + '</li>';
        }

        html += '</ul></div></td></tr>';
        return html;
    }

    private String renderWeeklySummary(DigestData data) {
        Integer totalOrders = data.weeklyOrders.size();
        Integer totalPieces = 0;
        Integer customCount = 0;
        Integer rushCount = 0;
        Decimal totalValue = 0;
        List<Quote> rushOrders = new List<Quote>();

        for (Quote q : data.weeklyOrders) {
            if (q.Is_Rush_Order__c == true) {
                rushCount++;
                rushOrders.add(q);
            }
            for (QuoteLineItem qli : q.QuoteLineItems) {
                // Skip UL Listings — certification work, surfaced in separate footnote
                if (qli.Product2 != null
                    && qli.Product2.Name != null
                    && qli.Product2.Name.containsIgnoreCase('UL Listing')) {
                    continue;
                }
                if (qli.TotalPrice != null) totalValue += qli.TotalPrice;
                if (qli.Quantity != null) totalPieces += Integer.valueOf(qli.Quantity);
                if (qli.Product2.Is_Custom__c || qli.Product2.Designer__c == 'Custom') {
                    customCount++;
                }
            }
        }

        String html = divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('THIS WEEK AT A GLANCE')
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 12px;">'
            + '<tr>'
            + metricCell(String.valueOf(totalOrders), 'Orders In')
            + metricCell(String.valueOf(data.completedThisWeek), 'Completed')
            + metricCell(String.valueOf(data.shippedThisWeek), 'Shipped')
            + '</tr>'
            + '<tr>'
            + metricCell(String.valueOf(totalPieces), 'Pieces')
            + metricCell(formatCurrency(totalValue), 'Factory Value')
            + metricCell(String.valueOf(customCount), 'Custom Pieces')
            + '</tr>'
            + '</table>';

        if (data.weeklyULPieces > 0) {
            html += ulFootnote('External pieces UL-listed this week: '
                + data.weeklyULPieces);
        }

        html += '</td></tr>';

        // Rush order callout — prominent red section
        if (rushCount > 0) {
            html += '<tr><td style="padding: 12px 40px 0 40px;">'
                + '<div style="background: #fce4e4; border-left: 4px solid ' + RED + '; '
                + 'padding: 12px 20px;">'
                + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 700; '
                + 'color: ' + RED + '; letter-spacing: 1px; text-transform: uppercase;">'
                + 'RUSH ORDERS — ' + rushCount + ' THIS WEEK</div>';

            for (Quote q : rushOrders) {
                html += '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 400; '
                    + 'color: ' + BLACK + '; margin-top: 6px;">'
                    + escapeHtml(q.Name) + ' — ' + escapeHtml(q.Opportunity.Owner.Name);
                for (QuoteLineItem qli : q.QuoteLineItems) {
                    if (qli.Product2 != null
                        && qli.Product2.Name != null
                        && qli.Product2.Name.containsIgnoreCase('UL Listing')) {
                        continue;
                    }
                    String prodName = String.isNotBlank(qli.Description)
                        ? qli.Description
                        : (String.isNotBlank(qli.Product2.Description_Title__c)
                            ? qli.Product2.Description_Title__c : qli.Product2.Name);
                    html += '<div style="font-size: 12px; font-weight: 300; color: ' + GRAY + '; '
                        + 'margin-top: 2px; margin-left: 12px;">'
                        + escapeHtml(prodName);
                    if (qli.Quantity != null) html += ' (Qty: ' + Integer.valueOf(qli.Quantity) + ')';
                    html += '</div>';
                }
                html += '</div>';
            }

            html += '</div></td></tr>';
        }

        // Rush orders currently in production (from backlog)
        if (data.rushInProduction > 0) {
            html += '<tr><td style="padding: 6px 40px 0 40px;">'
                + '<div style="font-family: ' + FONT + '; font-size: 12px; font-weight: 400; '
                + 'color: ' + RED + ';">'
                + data.rushInProduction + ' rush order'
                + (data.rushInProduction != 1 ? 's' : '')
                + ' currently in production'
                + '</div></td></tr>';
        }

        return html;
    }

    private String renderAwaitingCasting(DigestData data) {
        String html = divider()
            + '<tr><td style="padding: 0 40px;">'
            + '<div style="background: #E8EAF6; border-left: 4px solid #5C6BC0; '
            + 'padding: 16px 20px;">'
            + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 700; '
            + 'color: ' + BLACK + '; letter-spacing: 1px; text-transform: uppercase;">'
            + 'AWAITING CASTING — ' + data.awaitingCastingQuotes.size() + ' ORDER'
            + (data.awaitingCastingQuotes.size() != 1 ? 'S' : '') + '</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 12px; font-weight: 300; '
            + 'color: ' + GRAY + '; margin-top: 2px;">'
            + 'Orders not yet in casting stage — ready for production scheduling</div>';

        for (Quote q : data.awaitingCastingQuotes) {
            // Render each product as a work order entry
            for (QuoteLineItem qli : q.QuoteLineItems) {
                // Skip UL listing line items (show only castable products)
                if (qli.Product2.Name.containsIgnoreCase('UL Listing')) continue;

                // Product name — use Description_Title__c (the actual piece name)
                // For custom pieces, use Product2.Name (the category like "Side & Coffee Tables")
                String productName = '';
                if (String.isNotBlank(qli.Product2.Description_Title__c)) {
                    productName = qli.Product2.Description_Title__c;
                } else {
                    productName = qli.Product2.Name;
                }

                html += '<div style="margin-top: 10px; padding-top: 8px; '
                    + 'border-top: 1px solid #C5CAE9;">';

                // Product name
                html += '<div style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                    + 'color: ' + BLACK + ';">'
                    + escapeHtml(productName);

                if (q.Is_Rush_Order__c == true) {
                    html += ' <span style="font-size: 10px; font-weight: 700; color: ' + RED + '; '
                        + 'background: #fce4e4; padding: 1px 5px; border-radius: 2px;">RUSH</span>';
                }

                html += '</div>';

                // Finish + Quantity on same line
                String detailLine = '';
                if (String.isNotBlank(qli.Finishes_Text__c)) {
                    detailLine += escapeHtml(qli.Finishes_Text__c);
                }
                if (qli.Quantity != null) {
                    if (String.isNotBlank(detailLine)) detailLine += ' &middot; ';
                    detailLine += 'Qty: ' + Integer.valueOf(qli.Quantity);
                }
                if (String.isNotBlank(detailLine)) {
                    html += '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 400; '
                        + 'color: ' + BLACK + '; margin-top: 2px;">'
                        + detailLine + '</div>';
                }

                // Order name + salesperson + date
                html += '<div style="font-family: ' + FONT + '; font-size: 12px; font-weight: 300; '
                    + 'color: ' + LIGHT + '; margin-top: 2px;">'
                    + escapeHtml(q.Name) + ' &middot; '
                    + escapeHtml(q.Opportunity.Owner.Name)
                    + ' &middot; Closed ' + formatDate(q.Opportunity.CloseDate)
                    + '</div>';

                html += '</div>';
            }
        }

        html += '</div></td></tr>';
        return html;
    }

    private String renderYTD(DigestData data) {
        Decimal avgOrderValue = data.ytdOrders > 0
            ? (data.ytdRevenue / data.ytdOrders) : 0;

        String html = divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel(Date.today().year() + ' YEAR TO DATE')
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 12px;">'
            + '<tr>'
            + metricCell(formatCurrency(data.ytdRevenue), 'Factory Sales')
            + metricCell(String.valueOf(data.ytdOrders), 'Orders Sold')
            + metricCell(String.valueOf(data.ytdPieces), 'Pieces Sold')
            + '</tr>'
            + '<tr>'
            + metricCell(formatCurrency(avgOrderValue), 'Avg Order Value')
            + '<td></td><td></td>'
            + '</tr>'
            + '</table>';

        if (data.ytdULPieces > 0) {
            html += ulFootnote('External pieces UL-listed at Pucci: '
                + data.ytdULPieces + ' YTD');
        }

        html += '</td></tr>';

        // Work In Progress section
        html += divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('WORK IN PROGRESS')
            + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
            + 'color: ' + GRAY + '; margin-top: 4px;">'
            + 'Orders currently in production — not yet shipped'
            + '</div>'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 12px;">'
            + '<tr>'
            + metricCell(formatCurrency(data.backlogValue), 'Backlog Value')
            + metricCell(String.valueOf(data.backlogOrders), 'Orders In House')
            + metricCell(String.valueOf(data.backlogPieces), 'Pieces')
            + '</tr>'
            + '<tr>'
            + metricCell(formatCurrency(data.backlogReceivables), 'Receivables Due')
            + '<td></td><td></td>'
            + '</tr>'
            + '</table>';

        if (data.backlogULPieces > 0) {
            html += ulFootnote('Plus ' + data.backlogULPieces
                + ' external piece' + (data.backlogULPieces != 1 ? 's' : '')
                + ' awaiting UL certification');
        }

        html += '</td></tr>';

        return html;
    }

    private String ulFootnote(String text) {
        return '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
            + 'color: ' + LIGHT + '; margin-top: 10px; font-style: italic;">'
            + escapeHtml(text) + '</div>';
    }

    private String renderPipeline(DigestData data) {
        String html = divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('PRODUCTION PIPELINE')
            + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
            + 'color: ' + GRAY + '; margin-top: 4px;">'
            + data.totalInProduction + ' orders in production';

        if (data.rushInProduction > 0) {
            html += ' &middot; <span style="color: ' + RED + '; font-weight: 500;">'
                + data.rushInProduction + ' rush</span>';
        }
        if (data.pendingPaymentCount > 0) {
            html += ' &middot; ' + data.pendingPaymentCount + ' pending payment ('
                + formatCurrency(data.pendingPaymentAmount) + ')';
        }

        html += '</div>';

        // Stage bars
        Integer maxCount = 0;
        for (String stage : STAGE_ORDER) {
            Integer cnt = data.stageDistribution.containsKey(stage)
                ? data.stageDistribution.get(stage) : 0;
            if (cnt > maxCount) maxCount = cnt;
        }

        html += '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 12px;">';

        for (String stage : STAGE_ORDER) {
            Integer cnt = data.stageDistribution.containsKey(stage)
                ? data.stageDistribution.get(stage) : 0;
            String color = STAGE_COLORS.get(stage);
            Integer barWidth = maxCount > 0 ? Math.max(2, (cnt * 100) / maxCount) : 0;

            // Short stage name for email readability
            String shortName = stage;
            if (stage == 'Factory Confirms All Parts For Order') shortName = 'Confirms All Parts';
            if (stage == 'In Coloring/ Waxing/ Clear Coat Stage') shortName = 'Coloring / Clear Coat';
            if (stage == 'In Sanding And Finishing Stage') shortName = 'Sanding & Finishing';
            if (stage == 'Wiring And Lighting Stage') shortName = 'Wiring & Lighting';

            html += '<tr>'
                + '<td style="padding: 3px 8px 3px 0; width: 140px; vertical-align: middle;">'
                + '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
                + 'color: ' + (cnt > 0 ? BLACK : LIGHT) + '; white-space: nowrap;">'
                + escapeHtml(shortName) + '</div></td>'
                + '<td style="padding: 3px 8px 3px 0; vertical-align: middle;">'
                + '<div style="background: ' + (cnt > 0 ? color : '#f0f0f0') + '; '
                + 'height: 18px; width: ' + barWidth + '%; min-width: '
                + (cnt > 0 ? '4' : '0') + 'px; border-radius: 2px;"></div></td>'
                + '<td style="padding: 3px 0; width: 30px; vertical-align: middle; text-align: right;">'
                + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: '
                + (cnt > 0 ? '500' : '300') + '; color: ' + (cnt > 0 ? BLACK : LIGHT) + ';">'
                + cnt + '</div></td>'
                + '</tr>';
        }

        html += '</table></td></tr>';
        return html;
    }

    private String renderOrdersSection(List<Quote> orders) {
        String html = divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('ORDERS RECEIVED')
            + '</td></tr>';

        for (Quote q : orders) {
            html += renderOrderCard(q);
        }

        return html;
    }

    private String renderOrderCard(Quote q) {
        Boolean isRush = q.Is_Rush_Order__c == true;
        String borderColor = isRush ? RED : DIVIDER;

        String html = '<tr><td style="padding: 12px 40px;">'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; border: 1px solid ' + borderColor + '; '
            + (isRush ? 'border-left: 4px solid ' + RED + '; ' : '')
            + '">';

        // Order header row
        html += '<tr><td colspan="2" style="padding: 16px 20px 8px 20px; '
            + 'border-bottom: 1px solid ' + DIVIDER + ';">'
            + '<table cellpadding="0" cellspacing="0" border="0" style="width: 100%;">'
            + '<tr><td style="vertical-align: top;">'
            + '<div style="font-family: ' + FONT + '; font-size: 16px; font-weight: 500; '
            + 'color: ' + BLACK + ';">'
            + escapeHtml(q.Name);

        if (isRush) {
            html += ' <span style="font-size: 11px; font-weight: 700; color: ' + RED + '; '
                + 'letter-spacing: 1px; background: #fce4e4; padding: 2px 6px; '
                + 'border-radius: 2px;">RUSH</span>';
        }

        html += '</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
            + 'color: ' + GRAY + '; margin-top: 2px;">'
            + escapeHtml(q.Opportunity.Owner.Name)
            + ' &middot; ' + formatDate(q.Opportunity.CloseDate)
            + (q.Opportunity.Amount != null ? ' &middot; ' + formatCurrencyFull(q.Opportunity.Amount) : '')
            + '</div></td></tr></table></td></tr>';

        // Line items with images
        for (QuoteLineItem qli : q.QuoteLineItems) {
            html += renderLineItem(qli);
        }

        html += '</table></td></tr>';
        return html;
    }

    private String renderLineItem(QuoteLineItem qli) {
        // UL Listing line items render as a small certification note, not a piece card
        if (qli.Product2 != null
            && qli.Product2.Name != null
            && qli.Product2.Name.containsIgnoreCase('UL Listing')) {
            String qtyStr = qli.Quantity != null
                ? ' (Qty: ' + Integer.valueOf(qli.Quantity) + ')'
                : '';
            return '<tr><td colspan="2" style="padding: 4px 20px 8px 20px;">'
                + '<div style="font-family: ' + FONT + '; font-size: 12px; '
                + 'font-weight: 300; color: ' + LIGHT + '; font-style: italic;">'
                + 'Certification: UL Listing' + qtyStr
                + '</div></td></tr>';
        }

        Boolean isCustom = qli.Product2.Is_Custom__c || qli.Product2.Designer__c == 'Custom';
        Boolean hasImage = String.isNotBlank(qli.Product2.Product_Image_URL__c);

        String html = '<tr>';

        // Image column
        if (hasImage) {
            html += '<td style="width: 120px; padding: 12px 0 12px 20px; vertical-align: top;">'
                + '<img src="' + escapeHtml(qli.Product2.Product_Image_URL__c) + '" '
                + 'width="100" height="100" '
                + 'style="display: block; object-fit: cover; border: 1px solid ' + DIVIDER + ';" '
                + 'alt="Product Image" />'
                + '</td>';
        }

        // Details column
        html += '<td style="padding: 12px 20px; vertical-align: top;">';

        // Product name / description
        String title = '';
        if (String.isNotBlank(qli.Description)) {
            title = qli.Product2.Name;
            html += '<div style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                + 'color: ' + BLACK + ';">' + escapeHtml(title) + '</div>';
            html += '<div style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
                + 'color: ' + GRAY + '; margin-top: 2px; line-height: 1.4;">'
                + escapeHtml(qli.Description) + '</div>';
        } else if (String.isNotBlank(qli.Product2.Description_Title__c)) {
            html += '<div style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                + 'color: ' + BLACK + ';">' + escapeHtml(qli.Product2.Description_Title__c) + '</div>';
        } else {
            html += '<div style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                + 'color: ' + BLACK + ';">' + escapeHtml(qli.Product2.Name) + '</div>';
        }

        // Finish
        if (String.isNotBlank(qli.Finishes_Text__c)) {
            html += '<div style="font-family: ' + FONT + '; font-size: 12px; font-weight: 300; '
                + 'color: ' + GRAY + '; margin-top: 4px;">'
                + 'Finish: ' + escapeHtml(qli.Finishes_Text__c) + '</div>';
        }

        // Qty + Custom badge
        html += '<div style="margin-top: 6px;">';
        if (qli.Quantity != null) {
            html += '<span style="font-family: ' + FONT + '; font-size: 12px; font-weight: 400; '
                + 'color: ' + BLACK + '; background: #f0f0f0; padding: 2px 8px; '
                + 'border-radius: 2px;">Qty: ' + Integer.valueOf(qli.Quantity) + '</span> ';
        }
        if (isCustom) {
            html += '<span style="font-family: ' + FONT + '; font-size: 11px; font-weight: 500; '
                + 'color: ' + AMBER + '; background: #fef9e7; padding: 2px 8px; '
                + 'border-radius: 2px; letter-spacing: 0.5px;">CUSTOM</span>';
        }
        html += '</div>';

        html += '</td></tr>';
        return html;
    }

    private String renderFooter() {
        return divider()
            + '<tr><td style="padding: 20px 40px 40px 40px; text-align: center;">'
            + '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
            + 'color: ' + LIGHT + '; letter-spacing: 1px;">'
            + 'RALPH PUCCI INTERNATIONAL</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
            + 'color: ' + LIGHT + '; margin-top: 4px;">'
            + 'New York &middot; Miami &middot; Los Angeles</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 10px; font-weight: 300; '
            + 'color: ' + LIGHT + '; margin-top: 8px;">'
            + 'This is an automated weekly summary of factory production orders.</div>'
            + '</td></tr>';
    }

    // ── Plain text fallback ────────────────────────────────────────

    @TestVisible
    private String renderPlainText(DigestData data) {
        String txt = 'RALPH PUCCI — FACTORY ORDERS WEEKLY SUMMARY\n';
        txt += 'Week of ' + formatDateRange(data.weekStart, data.weekEnd) + '\n';
        txt += '================================================\n\n';

        if (!data.missingFromSheet.isEmpty()) {
            txt += '*** ATTENTION: ORDERS NOT YET ON PRODUCTION SHEET ***\n';
            for (Quote q : data.missingFromSheet) {
                txt += '  - ' + q.Name + ' (' + q.Opportunity.Owner.Name + ')\n';
            }
            txt += '\n';
        }

        txt += 'THIS WEEK\n';
        txt += '  Orders In: ' + data.weeklyOrders.size()
            + ' | Completed: ' + data.completedThisWeek
            + ' | Shipped: ' + data.shippedThisWeek + '\n';
        if (data.weeklyULPieces > 0) {
            txt += '  External pieces UL-listed this week: ' + data.weeklyULPieces + '\n';
        }
        txt += '\n';

        if (!data.awaitingCastingQuotes.isEmpty()) {
            txt += 'AWAITING CASTING (' + data.awaitingCastingQuotes.size() + ' orders)\n';
            for (Quote q : data.awaitingCastingQuotes) {
                for (QuoteLineItem qli : q.QuoteLineItems) {
                    if (qli.Product2.Name.containsIgnoreCase('UL Listing')) continue;
                    String prodName = String.isNotBlank(qli.Description)
                        ? qli.Description
                        : (String.isNotBlank(qli.Product2.Description_Title__c)
                            ? qli.Product2.Description_Title__c : qli.Product2.Name);
                    txt += '  - ' + prodName;
                    if (qli.Quantity != null) txt += ' (Qty: ' + Integer.valueOf(qli.Quantity) + ')';
                    if (String.isNotBlank(qli.Finishes_Text__c)) txt += ' — ' + qli.Finishes_Text__c;
                    txt += '\n    ' + q.Opportunity.Owner.Name + ' · ' + q.Opportunity.Ralph_Factory_Status__c + '\n';
                }
            }
            txt += '\n';
        }

        txt += Date.today().year() + ' YEAR TO DATE\n';
        txt += '  Factory Sales: ' + formatCurrency(data.ytdRevenue)
            + ' | Orders Sold: ' + data.ytdOrders
            + ' | Pieces Sold: ' + data.ytdPieces + '\n';
        if (data.ytdULPieces > 0) {
            txt += '  External pieces UL-listed at Pucci: ' + data.ytdULPieces + ' YTD\n';
        }
        txt += '\n';

        txt += 'WORK IN PROGRESS (not yet shipped)\n';
        txt += '  Backlog Value: ' + formatCurrency(data.backlogValue)
            + ' | Orders In House: ' + data.backlogOrders
            + ' | Pieces: ' + data.backlogPieces + '\n';
        txt += '  Receivables Due: ' + formatCurrency(data.backlogReceivables) + '\n';
        if (data.backlogULPieces > 0) {
            txt += '  Plus ' + data.backlogULPieces
                + ' external piece' + (data.backlogULPieces != 1 ? 's' : '')
                + ' awaiting UL certification\n';
        }
        txt += '\n';

        txt += 'PRODUCTION PIPELINE (' + data.totalInProduction + ' orders)\n';
        for (String stage : STAGE_ORDER) {
            Integer cnt = data.stageDistribution.containsKey(stage)
                ? data.stageDistribution.get(stage) : 0;
            if (cnt > 0) {
                txt += '  ' + stage + ': ' + cnt + '\n';
            }
        }
        if (data.rushInProduction > 0) {
            txt += '  Rush Orders: ' + data.rushInProduction + '\n';
        }
        if (data.pendingPaymentCount > 0) {
            txt += '  Pending Payment: ' + data.pendingPaymentCount
                + ' (' + formatCurrency(data.pendingPaymentAmount) + ')\n';
        }
        txt += '\n';

        txt += 'ORDERS RECEIVED THIS WEEK\n';
        for (Quote q : data.weeklyOrders) {
            txt += q.Name + ' — ' + q.Opportunity.Owner.Name + '\n';
            txt += '  Date: ' + String.valueOf(q.Opportunity.CloseDate) + '\n';
            if (q.Opportunity.Amount != null) {
                txt += '  Value: ' + formatCurrencyFull(q.Opportunity.Amount) + '\n';
            }
            if (q.Is_Rush_Order__c == true) {
                txt += '  *** RUSH ORDER ***\n';
            }
            for (QuoteLineItem qli : q.QuoteLineItems) {
                if (qli.Product2 != null
                    && qli.Product2.Name != null
                    && qli.Product2.Name.containsIgnoreCase('UL Listing')) {
                    String qtyStr = qli.Quantity != null
                        ? ' (Qty: ' + Integer.valueOf(qli.Quantity) + ')' : '';
                    txt += '  - Certification: UL Listing' + qtyStr + '\n';
                    continue;
                }
                String name = String.isNotBlank(qli.Description)
                    ? qli.Description
                    : (String.isNotBlank(qli.Product2.Description_Title__c)
                        ? qli.Product2.Description_Title__c : qli.Product2.Name);
                txt += '  - ' + name;
                if (qli.Quantity != null) txt += ' (Qty: ' + Integer.valueOf(qli.Quantity) + ')';
                txt += '\n';
                if (String.isNotBlank(qli.Finishes_Text__c)) {
                    txt += '    Finish: ' + qli.Finishes_Text__c + '\n';
                }
            }
            txt += '\n';
        }

        txt += 'Ralph Pucci International\n';
        txt += 'New York | Miami | Los Angeles\n';
        return txt;
    }

    // ── HTML helpers ───────────────────────────────────────────────

    private String wrapEmail(String body) {
        return '<!DOCTYPE html><html><head><meta charset="utf-8">'
            + '<meta name="viewport" content="width=device-width, initial-scale=1.0">'
            + '</head><body style="margin: 0; padding: 0; background: #f4f4f4;">'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; background: #f4f4f4;">'
            + '<tr><td align="center" style="padding: 20px 0;">'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="max-width: 640px; width: 100%; background: #ffffff;">'
            + body
            + '</table></td></tr></table></body></html>';
    }

    private String sectionLabel(String label) {
        return '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 400; '
            + 'letter-spacing: 3px; text-transform: uppercase; color: ' + LIGHT + ';">'
            + label + '</div>';
    }

    private String divider() {
        return '<tr><td style="padding: 20px 40px;">'
            + '<div style="border-top: 1px solid ' + DIVIDER + ';"></div>'
            + '</td></tr>';
    }

    private String metricCell(String value, String label) {
        return '<td style="padding: 8px 8px 8px 0; width: 33%; vertical-align: top;">'
            + '<div style="font-family: ' + FONT + '; font-size: 24px; font-weight: 300; '
            + 'color: ' + BLACK + '; letter-spacing: -0.5px;">'
            + value + '</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
            + 'color: ' + LIGHT + '; letter-spacing: 1px; text-transform: uppercase; '
            + 'margin-top: 2px;">' + label + '</div>'
            + '</td>';
    }

    @TestVisible
    private static String formatCurrency(Decimal amount) {
        if (amount == null) return '$0';
        if (amount >= 1000000) return '$' + (amount / 1000000).setScale(1) + 'M';
        if (amount >= 1000) return '$' + (amount / 1000).setScale(1) + 'K';
        return '$' + amount.setScale(0).format();
    }

    private static String formatCurrencyFull(Decimal amount) {
        if (amount == null) return '$0';
        return '$' + amount.setScale(2).format();
    }

    private static String formatDateRange(Date startDate, Date endDate) {
        if (startDate == null || endDate == null) return '';
        String[] months = new String[]{
            'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
            'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        };
        return months[startDate.month() - 1] + ' ' + startDate.day()
            + ' - ' + months[endDate.month() - 1] + ' ' + endDate.day()
            + ', ' + startDate.year();
    }

    private static String formatDate(Date d) {
        if (d == null) return '';
        String[] months = new String[]{
            'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
            'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        };
        return months[d.month() - 1] + ' ' + d.day() + ', ' + d.year();
    }

    private static String escapeHtml(String text) {
        if (String.isBlank(text)) return '';
        return text.escapeHtml4();
    }
}