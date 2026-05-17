/**
 * Gathers all Salesforce data needed for the weekly executive digest email.
 * Returns a structured WeeklyDigestData wrapper with KPIs, lists, and aggregates.
 *
 * ~22 SOQL queries, well under the 100-query governor limit.
 */
public class WeeklyDigestDataService {

    private static final String WON_STAGE = 'Closed/ Won (Deposit Received)';
    private static final String FORMAL_QUOTE_STAGE = 'Formal Quote';

    // ── Data wrapper ──────────────────────────────────────────────────────

    public class WeeklyDigestData {
        // KPIs
        public Decimal revenueThisWeek = 0;
        public Decimal revenueLastWeek = 0;
        public Decimal revenueChangePercent = 0;
        public Decimal openPipelineValue = 0;
        public Decimal formalQuotePipeline = 0;
        public Integer newLeadsThisWeek = 0;
        public Integer newLeadsLastWeek = 0;
        public Decimal leadsChangePercent = 0;
        public Integer salesThisWeek = 0;
        public Decimal salesWeeklyAvg = 0;
        public Integer quotesCreatedThisWeek = 0;
        public Decimal quotesWeeklyAvg = 0;
        public Integer ordersInProduction = 0;
        public Integer ordersShippedThisWeek = 0;
        public Integer ordersCompletedThisWeek = 0;

        // Lists
        public List<Opportunity> topDealsThisWeek = new List<Opportunity>();
        public List<Opportunity> topOpenDeals = new List<Opportunity>();
        public List<Lead> newLeads = new List<Lead>();
        public List<Opportunity> completedOrders = new List<Opportunity>();
        public List<Opportunity> shippedOrders = new List<Opportunity>();
        public List<Opportunity> rushOrders = new List<Opportunity>();
        public List<Opportunity> pendingPayment = new List<Opportunity>();

        // Aggregates
        public Map<String, Integer> productionStages = new Map<String, Integer>();
        public List<RepPerformance> repLeaderboard = new List<RepPerformance>();
        public List<DesignerPerformance> designerPerformance = new List<DesignerPerformance>();

        // NEW: MTD + YTD
        public Decimal revenueMTD = 0;
        public Decimal revenueYTD = 0;

        // NEW: Pipeline by stage (stage name → dollar amount)
        public Map<String, Decimal> pipelineByStage = new Map<String, Decimal>();

        // NEW: Monthly rep trend (3-month rolling)
        public List<MonthlyRepTrend> monthlyRepTrend = new List<MonthlyRepTrend>();

        // NEW: Average deal size
        public Decimal avgDealSizeThisWeek = 0;
        public Decimal avgDealSizeHistorical = 0;

        // NEW: Days to close
        public Decimal avgDaysToCloseThisWeek = 0;
        public Decimal avgDaysToCloseHistorical = 0;

        // NEW: Gallery breakdown
        public Map<String, GalleryMetrics> galleryBreakdown = new Map<String, GalleryMetrics>();

        // Gallery visits (foot traffic)
        public Integer galleryVisitsThisWeek = 0;
        public List<GalleryVisitRep> galleryVisitsByRep = new List<GalleryVisitRep>();

        // Week dates for display
        public Date weekStart;
        public Date weekEnd;
    }

    public class RepPerformance {
        public String repName;
        public Decimal revenue;
        public Integer dealCount;
        public RepPerformance(String name, Decimal rev, Integer deals) {
            this.repName = name;
            this.revenue = rev;
            this.dealCount = deals;
        }
    }

    public class DesignerPerformance {
        public String designerName;
        public Decimal revenue;
        public Integer dealCount;
        public DesignerPerformance(String name, Decimal rev, Integer deals) {
            this.designerName = name;
            this.revenue = rev;
            this.dealCount = deals;
        }
    }

    public class MonthlyRepTrend {
        public String repName;
        public String monthLabel; // e.g. 'Jan 2026'
        public Decimal revenue;
        public Integer dealCount;
        public MonthlyRepTrend(String name, String month, Decimal rev, Integer deals) {
            this.repName = name;
            this.monthLabel = month;
            this.revenue = rev;
            this.dealCount = deals;
        }
    }

    public class GalleryMetrics {
        public Decimal revenue = 0;
        public Integer dealCount = 0;
        public Integer leadCount = 0;
    }

    public class GalleryVisitRep {
        public String repName;
        public Integer visitCount;
        public GalleryVisitRep(String name, Integer count) {
            this.repName = name;
            this.visitCount = count;
        }
    }

    // ── Gallery mapping (derived from Opportunity Owner) ──────────────────

    @TestVisible
    private static final Map<String, String> REP_TO_GALLERY = new Map<String, String>{
        'Chris Kapov'    => 'Los Angeles',
        'Arianne Nardo'  => 'Los Angeles',
        'Marissa Kohly'  => 'Miami',
        'Zoe Schriebl'   => 'London'
        // Everyone else defaults to 'New York'
    };

    @TestVisible
    private static String galleryForRep(String repName) {
        if (String.isBlank(repName)) return 'New York';
        return REP_TO_GALLERY.containsKey(repName)
            ? REP_TO_GALLERY.get(repName) : 'New York';
    }

    // ── Main entry point ──────────────────────────────────────────────────

    public static WeeklyDigestData gatherWeeklyData() {
        WeeklyDigestData data = new WeeklyDigestData();

        // Week boundaries
        data.weekStart = Date.today().toStartOfWeek();
        data.weekEnd = data.weekStart.addDays(4); // Friday

        // 1. Won revenue this week
        AggregateResult[] revThisWeek = [
            SELECT SUM(Amount) total, COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate = THIS_WEEK
        ];
        if (revThisWeek[0].get('total') != null) {
            data.revenueThisWeek = (Decimal) revThisWeek[0].get('total');
            data.salesThisWeek = (Integer) revThisWeek[0].get('cnt');
        }

        // 2. Won revenue last week
        AggregateResult[] revLastWeek = [
            SELECT SUM(Amount) total
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate = LAST_WEEK
        ];
        if (revLastWeek[0].get('total') != null) {
            data.revenueLastWeek = (Decimal) revLastWeek[0].get('total');
        }

        // Calculate revenue % change
        data.revenueChangePercent = calcPercentChange(
            data.revenueLastWeek, data.revenueThisWeek
        );

        // 3. Open pipeline (total + by stage)
        AggregateResult[] pipeline = [
            SELECT StageName stage, SUM(Amount) total
            FROM Opportunity
            WHERE IsClosed = false
            GROUP BY StageName
        ];
        for (AggregateResult ar : pipeline) {
            Decimal stageTotal = ar.get('total') != null
                ? (Decimal) ar.get('total') : 0;
            data.openPipelineValue += stageTotal;
            if ((String) ar.get('stage') == FORMAL_QUOTE_STAGE) {
                data.formalQuotePipeline = stageTotal;
            }
        }

        // 4. New leads this week + last week
        data.newLeadsThisWeek = [
            SELECT COUNT() FROM Lead WHERE CreatedDate = THIS_WEEK
        ];
        data.newLeadsLastWeek = [
            SELECT COUNT() FROM Lead WHERE CreatedDate = LAST_WEEK
        ];
        data.leadsChangePercent = calcPercentChange(
            data.newLeadsLastWeek, data.newLeadsThisWeek
        );

        // 5. Quotes created this week
        data.quotesCreatedThisWeek = [
            SELECT COUNT() FROM Quote WHERE CreatedDate = THIS_WEEK
        ];

        // 6. Weekly averages (last 8 weeks for smoothing)
        Date eightWeeksAgo = Date.today().addDays(-56);
        AggregateResult[] weeklyAvgs = [
            SELECT COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :eightWeeksAgo
        ];
        Integer totalSales8w = (Integer) weeklyAvgs[0].get('cnt');
        data.salesWeeklyAvg = totalSales8w > 0
            ? (Decimal) totalSales8w / 8.0 : 0;

        AggregateResult[] quoteAvgs = [
            SELECT COUNT(Id) cnt
            FROM Quote
            WHERE CreatedDate >= :eightWeeksAgo
        ];
        Integer totalQuotes8w = (Integer) quoteAvgs[0].get('cnt');
        data.quotesWeeklyAvg = totalQuotes8w > 0
            ? (Decimal) totalQuotes8w / 8.0 : 0;

        // 7. Top deals closed this week
        data.topDealsThisWeek = [
            SELECT Id, Name, Amount, Account.Name, Owner.Name,
                   Primary_Interested_Designer__c
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate = THIS_WEEK
            ORDER BY Amount DESC NULLS LAST
            LIMIT 5
        ];

        // 8. Top open pipeline deals
        data.topOpenDeals = [
            SELECT Id, Name, Amount, Account.Name, Owner.Name,
                   StageName, CloseDate
            FROM Opportunity
            WHERE IsClosed = false
            ORDER BY Amount DESC NULLS LAST
            LIMIT 5
        ];

        // 9. Newest leads this week
        data.newLeads = [
            SELECT Id, FirstName, LastName, Company, LeadSource,
                   Primary_Interested_Designer__c, Product_Name__c,
                   CreatedDate
            FROM Lead
            WHERE CreatedDate = THIS_WEEK
            ORDER BY CreatedDate DESC
            LIMIT 10
        ];

        // 10. Production stage breakdown
        AggregateResult[] prodStages = [
            SELECT Ralph_Factory_Status__c stage, COUNT(Id) cnt
            FROM Opportunity
            WHERE Ralph_Factory_Status__c != null
              AND Ralph_Factory_Status__c != 'Picked Up And Shipped'
            GROUP BY Ralph_Factory_Status__c
        ];
        for (AggregateResult ar : prodStages) {
            String stage = (String) ar.get('stage');
            Integer cnt = (Integer) ar.get('cnt');
            data.productionStages.put(stage, cnt);
            data.ordersInProduction += cnt;
        }

        // 11. Orders completed + shipped this week
        data.completedOrders = [
            SELECT Id, Name, Account.Name, Ralph_Factory_Status__c, Owner.Name
            FROM Opportunity
            WHERE Ralph_Factory_Status__c = 'Product Complete'
              AND LastModifiedDate = THIS_WEEK
            LIMIT 10
        ];
        data.ordersCompletedThisWeek = data.completedOrders.size();

        data.shippedOrders = [
            SELECT Id, Name, Account.Name, Owner.Name
            FROM Opportunity
            WHERE Ralph_Factory_Status__c = 'Picked Up And Shipped'
              AND LastModifiedDate = THIS_WEEK
            LIMIT 10
        ];
        data.ordersShippedThisWeek = data.shippedOrders.size();

        // 12. Rep leaderboard (won $ by rep this week)
        AggregateResult[] repResults = [
            SELECT Owner.Name rep, SUM(Amount) total, COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate = THIS_WEEK
            GROUP BY Owner.Name
            ORDER BY SUM(Amount) DESC NULLS LAST
        ];
        for (AggregateResult ar : repResults) {
            data.repLeaderboard.add(new RepPerformance(
                (String) ar.get('rep'),
                ar.get('total') != null ? (Decimal) ar.get('total') : 0,
                (Integer) ar.get('cnt')
            ));
        }

        // 13. Rush orders in production
        data.rushOrders = [
            SELECT Id, Name, Account.Name, Ralph_Factory_Status__c, Owner.Name
            FROM Opportunity
            WHERE Id IN (
                SELECT OpportunityId FROM Quote WHERE Is_Rush_Order__c = true
            )
            AND Ralph_Factory_Status__c != null
            AND Ralph_Factory_Status__c != 'Picked Up And Shipped'
            LIMIT 10
        ];

        // 14. Pending payment on completed orders
        // QB_Due_Amount__c lives on Quote (synced to the Opportunity), not on
        // Opportunity directly. Cross-reference via SyncedQuote.
        data.pendingPayment = [
            SELECT Id, Name, Account.Name, SyncedQuote.QB_Due_Amount__c,
                   Ralph_Factory_Status__c, Owner.Name
            FROM Opportunity
            WHERE Ralph_Factory_Status__c IN (
                'Product Complete', 'Quality Control', 'Awaiting Pick Up'
            )
            AND SyncedQuote.QB_Due_Amount__c > 0
            ORDER BY SyncedQuote.QB_Due_Amount__c DESC NULLS LAST
            LIMIT 5
        ];

        // 15. Designer performance this week
        AggregateResult[] designerResults = [
            SELECT Primary_Interested_Designer__c designer,
                   SUM(Amount) total, COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate = THIS_WEEK
              AND Primary_Interested_Designer__c != null
            GROUP BY Primary_Interested_Designer__c
            ORDER BY SUM(Amount) DESC NULLS LAST
            LIMIT 5
        ];
        for (AggregateResult ar : designerResults) {
            data.designerPerformance.add(new DesignerPerformance(
                (String) ar.get('designer'),
                ar.get('total') != null ? (Decimal) ar.get('total') : 0,
                (Integer) ar.get('cnt')
            ));
        }

        // 16. MTD revenue
        Date monthStart = Date.today().toStartOfMonth();
        AggregateResult[] mtdResults = [
            SELECT SUM(Amount) total
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :monthStart
              AND CloseDate <= TODAY
        ];
        if (mtdResults[0].get('total') != null) {
            data.revenueMTD = (Decimal) mtdResults[0].get('total');
        }

        // 17. YTD revenue
        Date yearStart = Date.newInstance(Date.today().year(), 1, 1);
        AggregateResult[] ytdResults = [
            SELECT SUM(Amount) total
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :yearStart
              AND CloseDate <= TODAY
        ];
        if (ytdResults[0].get('total') != null) {
            data.revenueYTD = (Decimal) ytdResults[0].get('total');
        }

        // 18. Pipeline by stage with dollar values
        for (AggregateResult ar : pipeline) {
            String stageName = (String) ar.get('stage');
            Decimal stageTotal = ar.get('total') != null
                ? (Decimal) ar.get('total') : 0;
            data.pipelineByStage.put(stageName, stageTotal);
        }

        // 19. Monthly rep trend (last 3 calendar months)
        Date threeMonthsAgo = Date.today().toStartOfMonth().addMonths(-2);
        String[] monthNames = new String[]{
            'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
            'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        };
        AggregateResult[] monthlyRep = [
            SELECT Owner.Name rep,
                   CALENDAR_MONTH(CloseDate) mon,
                   CALENDAR_YEAR(CloseDate) yr,
                   SUM(Amount) total,
                   COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :threeMonthsAgo
              AND CloseDate <= TODAY
            GROUP BY Owner.Name, CALENDAR_MONTH(CloseDate), CALENDAR_YEAR(CloseDate)
            ORDER BY CALENDAR_YEAR(CloseDate) ASC, CALENDAR_MONTH(CloseDate) ASC
        ];
        for (AggregateResult ar : monthlyRep) {
            Integer mon = (Integer) ar.get('mon');
            Integer yr = (Integer) ar.get('yr');
            String monthLabel = monthNames[mon - 1] + ' ' + yr;
            data.monthlyRepTrend.add(new MonthlyRepTrend(
                (String) ar.get('rep'),
                monthLabel,
                ar.get('total') != null ? (Decimal) ar.get('total') : 0,
                (Integer) ar.get('cnt')
            ));
        }

        // 20. Average deal size (this week vs historical)
        if (data.salesThisWeek > 0) {
            data.avgDealSizeThisWeek = data.revenueThisWeek / data.salesThisWeek;
        }
        AggregateResult[] avgDealHist = [
            SELECT AVG(Amount) avgAmt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :eightWeeksAgo
              AND Amount > 0
        ];
        if (avgDealHist[0].get('avgAmt') != null) {
            data.avgDealSizeHistorical = (Decimal) avgDealHist[0].get('avgAmt');
        }

        // 21. Days to close (this week vs historical)
        List<Opportunity> wonThisWeekForDays = [
            SELECT CreatedDate, CloseDate
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate = THIS_WEEK
        ];
        if (!wonThisWeekForDays.isEmpty()) {
            Decimal totalDays = 0;
            for (Opportunity opp : wonThisWeekForDays) {
                totalDays += opp.CreatedDate.date().daysBetween(opp.CloseDate);
            }
            data.avgDaysToCloseThisWeek = (totalDays / wonThisWeekForDays.size()).setScale(1);
        }

        List<Opportunity> wonHistoricalForDays = [
            SELECT CreatedDate, CloseDate
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :eightWeeksAgo
              AND CloseDate < THIS_WEEK
        ];
        if (!wonHistoricalForDays.isEmpty()) {
            Decimal totalDays = 0;
            for (Opportunity opp : wonHistoricalForDays) {
                totalDays += opp.CreatedDate.date().daysBetween(opp.CloseDate);
            }
            data.avgDaysToCloseHistorical = (totalDays / wonHistoricalForDays.size()).setScale(1);
        }

        // 22. Gallery breakdown - revenue and deals (derived from Owner → gallery map)
        AggregateResult[] galleryRevenue = [
            SELECT Owner.Name rep, SUM(Amount) total, COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :yearStart
              AND CloseDate <= TODAY
            GROUP BY Owner.Name
        ];
        for (AggregateResult ar : galleryRevenue) {
            String gallery = galleryForRep((String) ar.get('rep'));
            GalleryMetrics gm = data.galleryBreakdown.get(gallery);
            if (gm == null) {
                gm = new GalleryMetrics();
                data.galleryBreakdown.put(gallery, gm);
            }
            gm.revenue += ar.get('total') != null ? (Decimal) ar.get('total') : 0;
            gm.dealCount += (Integer) ar.get('cnt');
        }

        // Gallery breakdown - leads (derived from Lead Owner → gallery map)
        AggregateResult[] galleryLeads = [
            SELECT Owner.Name rep, COUNT(Id) cnt
            FROM Lead
            WHERE CreatedDate = THIS_WEEK
            GROUP BY Owner.Name
        ];
        for (AggregateResult ar : galleryLeads) {
            String gallery = galleryForRep((String) ar.get('rep'));
            GalleryMetrics gm = data.galleryBreakdown.get(gallery);
            if (gm == null) {
                gm = new GalleryMetrics();
                data.galleryBreakdown.put(gallery, gm);
            }
            gm.leadCount += (Integer) ar.get('cnt');
        }

        // 23. Gallery visits (foot traffic) this week — from Contact
        // Disabled: Contact.Last_Gallery_Visit_Date__c field does not exist
        // in production. If foot-traffic tracking is ever added, re-enable
        // this query. galleryVisitsThisWeek stays at 0 and galleryVisitsByRep
        // stays empty; consuming renderers already guard against empty list.

        return data;
    }

    // ── Helpers ───────────────────────────────────────────────────────────

    @TestVisible
    private static Decimal calcPercentChange(Decimal previous, Decimal current) {
        if (previous == null || previous == 0) {
            return current != null && current > 0 ? 100 : 0;
        }
        return ((current - previous) / previous * 100).setScale(1);
    }

    /**
     * Serializes the digest data into a JSON string for the Claude API prompt.
     */
    public static String toJsonSummary(WeeklyDigestData data) {
        Map<String, Object> summary = new Map<String, Object>();

        // KPIs
        summary.put('revenueWonThisWeek', data.revenueThisWeek);
        summary.put('revenueWonLastWeek', data.revenueLastWeek);
        summary.put('revenueChangePercent', data.revenueChangePercent);
        summary.put('openPipelineTotal', data.openPipelineValue);
        summary.put('formalQuotePipeline', data.formalQuotePipeline);
        summary.put('newLeadsThisWeek', data.newLeadsThisWeek);
        summary.put('newLeadsLastWeek', data.newLeadsLastWeek);
        summary.put('leadsChangePercent', data.leadsChangePercent);
        summary.put('salesThisWeek', data.salesThisWeek);
        summary.put('salesWeeklyAvg', data.salesWeeklyAvg);
        summary.put('quotesCreatedThisWeek', data.quotesCreatedThisWeek);
        summary.put('quotesWeeklyAvg', data.quotesWeeklyAvg);
        summary.put('ordersInProduction', data.ordersInProduction);
        summary.put('ordersShippedThisWeek', data.ordersShippedThisWeek);
        summary.put('ordersCompletedThisWeek', data.ordersCompletedThisWeek);

        // Top deals
        List<Map<String, Object>> deals = new List<Map<String, Object>>();
        for (Opportunity opp : data.topDealsThisWeek) {
            deals.add(new Map<String, Object>{
                'name' => opp.Name,
                'amount' => opp.Amount,
                'account' => opp.Account?.Name,
                'rep' => opp.Owner?.Name,
                'designer' => opp.Primary_Interested_Designer__c
            });
        }
        summary.put('topDealsClosedThisWeek', deals);

        // Top open deals
        List<Map<String, Object>> openDeals = new List<Map<String, Object>>();
        for (Opportunity opp : data.topOpenDeals) {
            openDeals.add(new Map<String, Object>{
                'name' => opp.Name,
                'amount' => opp.Amount,
                'account' => opp.Account?.Name,
                'rep' => opp.Owner?.Name,
                'stage' => opp.StageName,
                'closeDate' => String.valueOf(opp.CloseDate)
            });
        }
        summary.put('topOpenDeals', openDeals);

        // Rep leaderboard
        List<Map<String, Object>> reps = new List<Map<String, Object>>();
        for (RepPerformance rp : data.repLeaderboard) {
            reps.add(new Map<String, Object>{
                'name' => rp.repName,
                'revenue' => rp.revenue,
                'deals' => rp.dealCount
            });
        }
        summary.put('repLeaderboard', reps);

        // Designer performance
        List<Map<String, Object>> designers = new List<Map<String, Object>>();
        for (DesignerPerformance dp : data.designerPerformance) {
            designers.add(new Map<String, Object>{
                'name' => dp.designerName,
                'revenue' => dp.revenue,
                'deals' => dp.dealCount
            });
        }
        summary.put('designerPerformance', designers);

        // Production
        summary.put('productionStages', data.productionStages);

        // Rush orders
        List<Map<String, Object>> rush = new List<Map<String, Object>>();
        for (Opportunity opp : data.rushOrders) {
            rush.add(new Map<String, Object>{
                'name' => opp.Name,
                'account' => opp.Account?.Name,
                'stage' => opp.Ralph_Factory_Status__c,
                'rep' => opp.Owner?.Name
            });
        }
        summary.put('rushOrders', rush);

        // Pending payment (amount lives on synced Quote, not the Opp)
        List<Map<String, Object>> pending = new List<Map<String, Object>>();
        for (Opportunity opp : data.pendingPayment) {
            pending.add(new Map<String, Object>{
                'name' => opp.Name,
                'account' => opp.Account?.Name,
                'amountDue' => opp.SyncedQuote?.QB_Due_Amount__c,
                'stage' => opp.Ralph_Factory_Status__c
            });
        }
        summary.put('pendingPayment', pending);

        // New leads
        List<Map<String, Object>> leads = new List<Map<String, Object>>();
        for (Lead ld : data.newLeads) {
            String leadName = '';
            if (String.isNotBlank(ld.FirstName)) leadName += ld.FirstName + ' ';
            if (String.isNotBlank(ld.LastName)) leadName += ld.LastName;
            leads.add(new Map<String, Object>{
                'name' => leadName.trim(),
                'company' => ld.Company,
                'source' => ld.LeadSource,
                'designer' => ld.Primary_Interested_Designer__c,
                'product' => ld.Product_Name__c
            });
        }
        summary.put('newLeads', leads);

        // NEW: MTD + YTD
        summary.put('revenueMTD', data.revenueMTD);
        summary.put('revenueYTD', data.revenueYTD);

        // NEW: Pipeline by stage
        summary.put('pipelineByStage', data.pipelineByStage);

        // NEW: Monthly rep trend
        List<Map<String, Object>> monthlyTrend = new List<Map<String, Object>>();
        for (MonthlyRepTrend mrt : data.monthlyRepTrend) {
            monthlyTrend.add(new Map<String, Object>{
                'repName' => mrt.repName,
                'month' => mrt.monthLabel,
                'revenue' => mrt.revenue,
                'deals' => mrt.dealCount
            });
        }
        summary.put('monthlyRepTrend', monthlyTrend);

        // NEW: Deal metrics
        summary.put('avgDealSizeThisWeek', data.avgDealSizeThisWeek);
        summary.put('avgDealSizeHistorical', data.avgDealSizeHistorical);
        summary.put('avgDaysToCloseThisWeek', data.avgDaysToCloseThisWeek);
        summary.put('avgDaysToCloseHistorical', data.avgDaysToCloseHistorical);

        // NEW: Gallery breakdown
        Map<String, Object> galleries = new Map<String, Object>();
        for (String gallery : data.galleryBreakdown.keySet()) {
            GalleryMetrics gm = data.galleryBreakdown.get(gallery);
            galleries.put(gallery, new Map<String, Object>{
                'revenue' => gm.revenue,
                'deals' => gm.dealCount,
                'leads' => gm.leadCount
            });
        }
        summary.put('galleryBreakdown', galleries);

        // Gallery visits (foot traffic)
        summary.put('galleryVisitsThisWeek', data.galleryVisitsThisWeek);
        List<Map<String, Object>> visitsByRep = new List<Map<String, Object>>();
        for (GalleryVisitRep gvr : data.galleryVisitsByRep) {
            visitsByRep.add(new Map<String, Object>{
                'repName' => gvr.repName,
                'visitCount' => gvr.visitCount
            });
        }
        summary.put('galleryVisitsByRep', visitsByRep);

        return JSON.serialize(summary);
    }
}