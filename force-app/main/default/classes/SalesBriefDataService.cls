/**
 * Gathers all metrics needed for the Weekly Executive Brief that renders
 * at the top of the Sales Management Dashboard.
 *
 * Differences from WeeklyDigestDataService (which powers the email):
 *   - Week boundaries are strict Mon–Fri (matches the manual brief format)
 *   - Pipeline WoW is FLOW-based (new quotes entering Formal Quote stage)
 *   - Averages are ALL-TIME (total count / weeks since first record)
 *   - Includes top-5 open Formal Quote opportunities for "Priority Items"
 */
public class SalesBriefDataService {

    private static final String WON_STAGE     = 'Closed/ Won (Deposit Received)';
    private static final String FORMAL_STAGE  = 'Formal Quote';

    // ── Data wrapper ──────────────────────────────────────────────────────

    public class SalesBriefData {
        public Date weekStartMon;
        public Date weekEndFri;
        public Date prevWeekStartMon;
        public Date prevWeekEndFri;

        // Pipeline snapshot (Formal Quote stage)
        public Decimal pipelineFormalQuoteValue    = 0;
        public Integer pipelineFormalQuoteCount    = 0;

        // Flow-based Pipeline WoW — quotes that entered Formal Quote stage this/last week
        public Integer quotesEnteringFormalThisWeek = 0;
        public Integer quotesEnteringFormalLastWeek = 0;
        public Decimal pipelineFlowChangePercent    = 0;

        // Revenue
        public Decimal revenueMTD  = 0;
        public Decimal revenueYTD  = 0;

        // Activity this week (Mon–Fri)
        public Integer salesThisWeek        = 0;
        public Integer quotesCreatedThisWeek = 0;
        public Integer newLeadsThisWeek     = 0;

        // All-time averages (per week, computed over full history)
        public Decimal salesAllTimeAvg       = 0;
        public Decimal quotesAllTimeAvg      = 0;
        public Decimal leadsAllTimeAvg       = 0;

        // Top performers this week
        public List<RepLine> topPerformers   = new List<RepLine>();

        // Top 5 open Formal Quote opportunities (for Priority Items section)
        public List<PriorityOpp> topFormalQuoteOpps = new List<PriorityOpp>();

        // AI-generated "what's at stake" prose (may be null on Claude failure)
        public String aiPrioritySummary;
    }

    public class RepLine {
        public String repName;
        public Decimal revenue;
        public RepLine(String n, Decimal r) { this.repName = n; this.revenue = r; }
    }

    public class PriorityOpp {
        public String oppName;
        public String account;
        public Decimal amount;
        public String repName;
        public PriorityOpp(String n, String a, Decimal amt, String rep) {
            this.oppName = n; this.account = a; this.amount = amt; this.repName = rep;
        }
    }

    // ── Main entry point ──────────────────────────────────────────────────

    public static SalesBriefData gather() {
        SalesBriefData d = new SalesBriefData();

        // Week boundaries: Mon–Fri of current week
        computeWeekBoundaries(d);

        // Pipeline snapshot + flow
        gatherPipeline(d);

        // Revenue MTD + YTD
        gatherRevenue(d);

        // This-week activity
        gatherWeekActivity(d);

        // All-time averages
        gatherAllTimeAverages(d);

        // Top performers
        gatherTopPerformers(d);

        // Top 5 Formal Quote opps for priority items
        gatherTopFormalQuoteOpps(d);

        return d;
    }

    // ── Week boundary computation ────────────────────────────────────────

    private static void computeWeekBoundaries(SalesBriefData d) {
        Date today = Date.today();
        // Salesforce: Sunday=1, Monday=2... but Date.toStartOfWeek depends on org setting.
        // We compute explicitly. DateTime.dayOfWeek via format: 'EEEE'.
        DateTime dt = DateTime.newInstance(today, Time.newInstance(0,0,0,0));
        String day = dt.format('EEEE');

        Integer offsetFromMonday;
        if (day == 'Monday')         offsetFromMonday = 0;
        else if (day == 'Tuesday')   offsetFromMonday = 1;
        else if (day == 'Wednesday') offsetFromMonday = 2;
        else if (day == 'Thursday')  offsetFromMonday = 3;
        else if (day == 'Friday')    offsetFromMonday = 4;
        else if (day == 'Saturday')  offsetFromMonday = 5;
        else                         offsetFromMonday = 6; // Sunday

        d.weekStartMon = today.addDays(-offsetFromMonday);
        d.weekEndFri   = d.weekStartMon.addDays(4);
        d.prevWeekStartMon = d.weekStartMon.addDays(-7);
        d.prevWeekEndFri   = d.weekEndFri.addDays(-7);
    }

    // ── Queries ───────────────────────────────────────────────────────────

    private static void gatherPipeline(SalesBriefData d) {
        // Current total in Formal Quote stage (snapshot)
        AggregateResult[] pipelineAgg = [
            SELECT SUM(Amount) total, COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :FORMAL_STAGE
              AND IsClosed = false
        ];
        if (!pipelineAgg.isEmpty()) {
            Decimal t = (Decimal) pipelineAgg[0].get('total');
            Integer c = (Integer) pipelineAgg[0].get('cnt');
            d.pipelineFormalQuoteValue = (t != null) ? t : 0;
            d.pipelineFormalQuoteCount = (c != null) ? c : 0;
        }

        // Flow — quotes that entered Formal Quote stage this week vs last week.
        // OpportunityHistory tracks every stage change automatically (standard object).
        d.quotesEnteringFormalThisWeek = countEnteringStage(
            d.weekStartMon, d.weekEndFri.addDays(1));  // exclusive end
        d.quotesEnteringFormalLastWeek = countEnteringStage(
            d.prevWeekStartMon, d.prevWeekEndFri.addDays(1));

        if (d.quotesEnteringFormalLastWeek > 0) {
            Decimal change = ((Decimal)(d.quotesEnteringFormalThisWeek - d.quotesEnteringFormalLastWeek)
                / d.quotesEnteringFormalLastWeek) * 100;
            d.pipelineFlowChangePercent = change.setScale(0);
        } else if (d.quotesEnteringFormalThisWeek > 0) {
            d.pipelineFlowChangePercent = 100;
        }
    }

    private static Integer countEnteringStage(Date startIncl, Date endExcl) {
        DateTime startDt = DateTime.newInstance(startIncl, Time.newInstance(0,0,0,0));
        DateTime endDt   = DateTime.newInstance(endExcl,   Time.newInstance(0,0,0,0));
        AggregateResult[] arr = [
            SELECT COUNT(Id) cnt
            FROM OpportunityHistory
            WHERE StageName = :FORMAL_STAGE
              AND CreatedDate >= :startDt
              AND CreatedDate <  :endDt
        ];
        Integer c = (Integer) arr[0].get('cnt');
        return (c != null) ? c : 0;
    }

    private static void gatherRevenue(SalesBriefData d) {
        Date monthStart = Date.newInstance(Date.today().year(), Date.today().month(), 1);
        Date yearStart  = Date.newInstance(Date.today().year(), 1, 1);

        AggregateResult[] mtd = [
            SELECT SUM(Amount) total
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :monthStart
        ];
        if (!mtd.isEmpty()) {
            Decimal t = (Decimal) mtd[0].get('total');
            d.revenueMTD = (t != null) ? t : 0;
        }

        AggregateResult[] ytd = [
            SELECT SUM(Amount) total
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :yearStart
        ];
        if (!ytd.isEmpty()) {
            Decimal t = (Decimal) ytd[0].get('total');
            d.revenueYTD = (t != null) ? t : 0;
        }
    }

    private static void gatherWeekActivity(SalesBriefData d) {
        // Sales (Closed/Won) count this week
        AggregateResult[] sales = [
            SELECT COUNT(Id) cnt
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :d.weekStartMon
              AND CloseDate <= :d.weekEndFri
        ];
        d.salesThisWeek = asInt(sales, 'cnt');

        // Quotes created this week
        DateTime weekStartDt = DateTime.newInstance(d.weekStartMon, Time.newInstance(0,0,0,0));
        DateTime weekEndDt   = DateTime.newInstance(d.weekEndFri.addDays(1), Time.newInstance(0,0,0,0));
        AggregateResult[] quotes = [
            SELECT COUNT(Id) cnt
            FROM Quote
            WHERE CreatedDate >= :weekStartDt
              AND CreatedDate <  :weekEndDt
        ];
        d.quotesCreatedThisWeek = asInt(quotes, 'cnt');

        // Leads created this week
        AggregateResult[] leads = [
            SELECT COUNT(Id) cnt
            FROM Lead
            WHERE CreatedDate >= :weekStartDt
              AND CreatedDate <  :weekEndDt
        ];
        d.newLeadsThisWeek = asInt(leads, 'cnt');
    }

    private static void gatherAllTimeAverages(SalesBriefData d) {
        // All-time averages: (total count since first record) / (weeks elapsed).
        // A "week" is 7 days; use the earliest matching record as the baseline.

        // Sales
        Opportunity[] firstSale = [
            SELECT CloseDate FROM Opportunity
            WHERE StageName = :WON_STAGE
            ORDER BY CloseDate ASC
            LIMIT 1
        ];
        if (!firstSale.isEmpty() && firstSale[0].CloseDate != null) {
            AggregateResult[] arr = [
                SELECT COUNT(Id) cnt FROM Opportunity WHERE StageName = :WON_STAGE
            ];
            Integer totalSales = asInt(arr, 'cnt');
            Integer weeksElapsed = weeksBetween(firstSale[0].CloseDate, Date.today());
            d.salesAllTimeAvg = weeklyAvg(totalSales, weeksElapsed);
        }

        // Quotes
        Quote[] firstQuote = [SELECT CreatedDate FROM Quote ORDER BY CreatedDate ASC LIMIT 1];
        if (!firstQuote.isEmpty()) {
            AggregateResult[] arr = [SELECT COUNT(Id) cnt FROM Quote];
            Integer totalQuotes = asInt(arr, 'cnt');
            Integer weeksElapsed = weeksBetween(firstQuote[0].CreatedDate.date(), Date.today());
            d.quotesAllTimeAvg = weeklyAvg(totalQuotes, weeksElapsed);
        }

        // Leads
        Lead[] firstLead = [SELECT CreatedDate FROM Lead ORDER BY CreatedDate ASC LIMIT 1];
        if (!firstLead.isEmpty()) {
            AggregateResult[] arr = [SELECT COUNT(Id) cnt FROM Lead];
            Integer totalLeads = asInt(arr, 'cnt');
            Integer weeksElapsed = weeksBetween(firstLead[0].CreatedDate.date(), Date.today());
            d.leadsAllTimeAvg = weeklyAvg(totalLeads, weeksElapsed);
        }
    }

    private static void gatherTopPerformers(SalesBriefData d) {
        AggregateResult[] arr = [
            SELECT Owner.Name rep, SUM(Amount) total
            FROM Opportunity
            WHERE StageName = :WON_STAGE
              AND CloseDate >= :d.weekStartMon
              AND CloseDate <= :d.weekEndFri
            GROUP BY Owner.Name
            ORDER BY SUM(Amount) DESC
            LIMIT 3
        ];
        for (AggregateResult ar : arr) {
            String name = (String) ar.get('rep');
            Decimal rev = (Decimal) ar.get('total');
            if (name != null) {
                // Use first name only (matches manual format: "Chris", "Leigh", "Jeannie")
                String firstName = firstNameOnly(name);
                d.topPerformers.add(new RepLine(firstName, rev != null ? rev : 0));
            }
        }
    }

    private static void gatherTopFormalQuoteOpps(SalesBriefData d) {
        List<Opportunity> opps = [
            SELECT Id, Name, Amount, Account.Name, Owner.Name
            FROM Opportunity
            WHERE StageName = :FORMAL_STAGE
              AND IsClosed = false
              AND Amount != null
            ORDER BY Amount DESC NULLS LAST
            LIMIT 5
        ];
        for (Opportunity o : opps) {
            d.topFormalQuoteOpps.add(new PriorityOpp(
                o.Name,
                o.Account != null ? o.Account.Name : '',
                o.Amount != null ? o.Amount : 0,
                o.Owner != null ? firstNameOnly(o.Owner.Name) : ''
            ));
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────

    private static Integer asInt(AggregateResult[] arr, String field) {
        if (arr == null || arr.isEmpty()) return 0;
        Integer v = (Integer) arr[0].get(field);
        return (v != null) ? v : 0;
    }

    private static Integer weeksBetween(Date start, Date finish) {
        Integer days = start.daysBetween(finish);
        if (days < 7) return 1; // avoid divide-by-zero on very new orgs
        return days / 7;
    }

    private static Decimal weeklyAvg(Integer total, Integer weeks) {
        if (weeks == null || weeks == 0) return 0;
        return ((Decimal) total / weeks).setScale(1);
    }

    private static String firstNameOnly(String fullName) {
        if (String.isBlank(fullName)) return '';
        List<String> parts = fullName.split(' ');
        return parts.isEmpty() ? fullName : parts[0];
    }

    /**
     * Deterministic "what's at stake this week" sentence built from real
     * numbers in the data payload. Replaces the Claude-generated prose that
     * was hallucinating designer names (see 2026-04-18 incident notes).
     *
     * Every noun in the output is a real value from topFormalQuoteOpps —
     * no LLM, no hallucination surface. Kept to one short line so the
     * sophisticated tone of the brief is preserved.
     */
    public static String buildPrioritySummary(SalesBriefData d) {
        if (d == null || d.topFormalQuoteOpps == null || d.topFormalQuoteOpps.isEmpty()) {
            return '';
        }

        PriorityOpp top = d.topFormalQuoteOpps[0];
        String topAmount = SalesBriefRichTextBuilder.formatCurrencyCompact(top.amount);
        String repClause = String.isNotBlank(top.repName) ? ' (' + top.repName + ')' : '';
        String sentence = 'This week, ' + top.oppName + ' at ' + topAmount + repClause
            + ' anchors the pipeline.';

        Integer remaining = d.topFormalQuoteOpps.size() - 1;
        if (remaining > 0) {
            Decimal remainingSum = 0;
            for (Integer i = 1; i < d.topFormalQuoteOpps.size(); i++) {
                if (d.topFormalQuoteOpps[i].amount != null) {
                    remainingSum += d.topFormalQuoteOpps[i].amount;
                }
            }
            sentence += ' ' + remaining + ' additional Formal Quote deal'
                + (remaining == 1 ? '' : 's')
                + ' total ' + SalesBriefRichTextBuilder.formatCurrencyCompact(remainingSum) + '.';
        }

        return sentence;
    }

    /**
     * Builds a compact JSON prompt payload for Claude to generate
     * the "what's at stake this week" priority summary.
     *
     * NOTE (2026-04-18): no longer used by SalesBriefQueueable — replaced
     * by buildPrioritySummary() above after Claude hallucinated designer
     * names in two consecutive preview runs. Kept for possible future use
     * with a stricter validation loop.
     */
    public static String toClaudePromptPayload(SalesBriefData d) {
        Map<String, Object> p = new Map<String, Object>();
        p.put('weekStart', String.valueOf(d.weekStartMon));
        p.put('weekEnd',   String.valueOf(d.weekEndFri));
        p.put('pipelineFormalQuoteValue', d.pipelineFormalQuoteValue);
        p.put('pipelineFormalQuoteCount', d.pipelineFormalQuoteCount);
        p.put('pipelineFlowChangePercent', d.pipelineFlowChangePercent);
        p.put('revenueMTD', d.revenueMTD);
        p.put('revenueYTD', d.revenueYTD);
        p.put('salesThisWeek',  d.salesThisWeek);
        p.put('salesAllTimeAvg', d.salesAllTimeAvg);
        p.put('quotesThisWeek', d.quotesCreatedThisWeek);
        p.put('quotesAllTimeAvg', d.quotesAllTimeAvg);
        p.put('leadsThisWeek',  d.newLeadsThisWeek);
        p.put('leadsAllTimeAvg', d.leadsAllTimeAvg);

        List<Map<String, Object>> topOpps = new List<Map<String, Object>>();
        for (PriorityOpp po : d.topFormalQuoteOpps) {
            topOpps.add(new Map<String, Object>{
                'name' => po.oppName,
                'account' => po.account,
                'amount' => po.amount,
                'rep' => po.repName
            });
        }
        p.put('topFormalQuoteOpps', topOpps);

        return JSON.serialize(p);
    }
}