/**
 * Builds the Quill Delta JSON for the Sales Management Dashboard's
 * "Weekly Executive Brief" Rich Text component.
 *
 * Output matches the exact format of the existing manual brief:
 *   📊 WEEKLY EXECUTIVE BRIEF - Week of {start}-{end}
 *   🎯 KEY METRICS
 *     Pipeline, Sales, Quotes, New Leads (colored vs. all-time avg)
 *   ⚠️ PRIORITY ITEMS
 *     Top 5 Formal Quote opportunities + AI-generated "what's at stake" note
 *   👏 TOP PERFORMERS THIS WEEK
 *     Top 3 reps by revenue this week
 */
public class SalesBriefRichTextBuilder {

    // Quill colors used by the manual brief (red below avg, green above)
    private static final String RED_HEX   = '#e74340';
    private static final String GREEN_HEX = '#006714';
    private static final String GRAY_HEX  = '#999999';

    // Tile type keys — referenced by SalesBriefQueueable.TILES list
    public static final String TILE_FULL_BRIEF    = 'FULL_BRIEF';
    public static final String TILE_PIPELINE_FLOW = 'PIPELINE_FLOW';
    public static final String TILE_TOP_PERFORMERS = 'TOP_PERFORMERS';
    public static final String TILE_NEW_LEADS     = 'NEW_LEADS';

    /**
     * Dispatch: render any tile type to Quill JSON. Returns null for unknown
     * types (caller should skip + log).
     */
    public static String renderTile(String tileType, SalesBriefDataService.SalesBriefData d) {
        if (tileType == TILE_FULL_BRIEF)     return build(d);
        if (tileType == TILE_PIPELINE_FLOW)  return buildPipelineFlowTile(d);
        if (tileType == TILE_TOP_PERFORMERS) return buildTopPerformersTile(d);
        if (tileType == TILE_NEW_LEADS)      return buildNewLeadsTile(d);
        return null;
    }

    /**
     * Returns the Quill Delta JSON string ready to PATCH into the
     * dashboard's RichText component's `richTextContent` field.
     */
    public static String build(SalesBriefDataService.SalesBriefData d) {
        List<Map<String, Object>> ops = new List<Map<String, Object>>();

        // Header
        String weekLabel = formatWeekLabel(d.weekStartMon, d.weekEndFri);
        addInsert(ops, '📊 WEEKLY EXECUTIVE BRIEF - Week of ' + weekLabel);
        addLineBreak(ops, 2);

        // Section 1: Key Metrics
        addInsert(ops, '🎯 KEY METRICS');
        addLineBreak(ops, 1);

        // Pipeline line
        String pipelineValue = formatCurrencyCompact(d.pipelineFormalQuoteValue);
        String arrow = d.pipelineFlowChangePercent >= 0 ? '↑' : '↓';
        String pctAbs = String.valueOf(Math.abs(d.pipelineFlowChangePercent.intValue()));
        String pipelineLine = 'Pipeline: ' + pipelineValue + ' in Formal Quote ('
            + arrow + ' ' + pctAbs + '% vs last week)'
            + ' | MTD Revenue: ' + formatCurrencyCompact(d.revenueMTD)
            + ' | YTD Revenue: ' + formatCurrencyCompact(d.revenueYTD);
        addInsert(ops, pipelineLine);
        addLineBreak(ops, 1);

        // Sales this week (colored vs. all-time avg)
        addInsert(ops, 'Sales This Week: ');
        addColoredInsert(ops, String.valueOf(d.salesThisWeek),
            colorForValue(d.salesThisWeek, d.salesAllTimeAvg));
        addInsert(ops, ' (Weekly Avg: ' + formatDecimal(d.salesAllTimeAvg) + ')');
        addLineBreak(ops, 1);

        // Quotes created this week
        addInsert(ops, 'Quotes Created This Week: ');
        addColoredInsert(ops, String.valueOf(d.quotesCreatedThisWeek),
            colorForValue(d.quotesCreatedThisWeek, d.quotesAllTimeAvg));
        addInsert(ops, ' (Weekly Avg: ' + formatDecimal(d.quotesAllTimeAvg) + ')');
        addLineBreak(ops, 1);

        // New leads this week
        addInsert(ops, 'New Leads: ');
        addColoredInsert(ops, String.valueOf(d.newLeadsThisWeek),
            colorForValue(d.newLeadsThisWeek, d.leadsAllTimeAvg));
        addInsert(ops, ' (Weekly Avg: ' + formatDecimal(d.leadsAllTimeAvg) + ')');
        addLineBreak(ops, 2);

        // Section 2: Priority Items
        addInsert(ops, '⚠️ PRIORITY ITEMS');
        addLineBreak(ops, 1);

        // Top 5 Formal Quote opportunities (auto-populated)
        for (SalesBriefDataService.PriorityOpp po : d.topFormalQuoteOpps) {
            String line = '• ' + po.oppName + ' — ' + formatCurrencyCompact(po.amount);
            if (String.isNotBlank(po.repName)) {
                line += ' (' + po.repName + ')';
            }
            addInsert(ops, line);
            addLineBreak(ops, 1);
        }

        // AI-generated "what's at stake" note
        if (String.isNotBlank(d.aiPrioritySummary)) {
            addLineBreak(ops, 0); // already a newline from last item
            addInsert(ops, d.aiPrioritySummary);
            addLineBreak(ops, 1);
        }

        addLineBreak(ops, 1); // spacing before Top Performers

        // Section 3: Top Performers
        addInsert(ops, '👏 TOP PERFORMERS THIS WEEK');
        addLineBreak(ops, 1);

        if (d.topPerformers.isEmpty()) {
            addInsert(ops, 'No closed/won deals this week yet.');
            addLineBreak(ops, 1);
        } else {
            Integer rank = 1;
            for (SalesBriefDataService.RepLine rp : d.topPerformers) {
                addInsert(ops, rank + '. ' + rp.repName + ' - ' + formatCurrencyCompact(rp.revenue));
                addLineBreak(ops, 1);
                rank++;
            }
        }
        addLineBreak(ops, 1);

        return JSON.serialize(ops);
    }

    // ── Quill Delta operation builders ───────────────────────────────────

    private static void addInsert(List<Map<String, Object>> ops, String text) {
        ops.add(new Map<String, Object>{ 'insert' => text });
    }

    private static void addColoredInsert(List<Map<String, Object>> ops, String text, String colorHex) {
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'color' => colorHex },
            'insert' => text
        });
    }

    private static void addLineBreak(List<Map<String, Object>> ops, Integer count) {
        if (count <= 0) return;
        String breaks = '';
        for (Integer i = 0; i < count; i++) breaks += '\n';
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'align' => 'left' },
            'insert' => breaks
        });
    }

    // ── Formatting helpers ───────────────────────────────────────────────

    /**
     * "2/2-2/6" — short month/day format. If the week spans months,
     * uses "2/27-3/3" style.
     */
    public static String formatWeekLabel(Date start, Date finish) {
        return start.month() + '/' + start.day() + '-' + finish.month() + '/' + finish.day();
    }

    /**
     * Compact currency format:
     *   > 1,000,000 → "$3.8M"
     *   > 1,000     → "$786K"
     *   else         → "$462"
     * Handles null → "$0".
     */
    public static String formatCurrencyCompact(Decimal value) {
        if (value == null) return '$0';
        Decimal abs = value.abs();
        String sign = value < 0 ? '-' : '';

        if (abs >= 1000000) {
            Decimal m = (value / 1000000).setScale(1);
            String str = m.toPlainString();
            // Trim trailing ".0"
            if (str.endsWith('.0')) str = str.substring(0, str.length() - 2);
            return '$' + str + 'M';
        }
        if (abs >= 1000) {
            Decimal k = (value / 1000).setScale(1);
            String str = k.toPlainString();
            if (str.endsWith('.0')) str = str.substring(0, str.length() - 2);
            return '$' + str + 'K';
        }
        return '$' + value.setScale(0).toPlainString();
    }

    /**
     * "12.6" — one decimal, trailing ".0" trimmed.
     */
    public static String formatDecimal(Decimal value) {
        if (value == null) return '0';
        Decimal rounded = value.setScale(1);
        String str = rounded.toPlainString();
        if (str.endsWith('.0')) str = str.substring(0, str.length() - 2);
        return str;
    }

    /**
     * Red if below avg, green if at or above. Null avg → no color emphasis (returns default gray).
     */
    private static String colorForValue(Integer actual, Decimal avg) {
        if (avg == null || avg == 0) return GREEN_HEX;
        return (actual >= avg) ? GREEN_HEX : RED_HEX;
    }

    // ── Individual metric tiles ──────────────────────────────────────────
    // Each returns a standalone Quill Delta JSON suitable for a dedicated
    // Rich Text dashboard component. Designed to render as a scannable card
    // (header label, big number, colored context line).

    /**
     * PIPELINE IN FORMAL QUOTE
     *   $2.1M
     *   ↑ 15% vs last week
     */
    public static String buildPipelineFlowTile(SalesBriefDataService.SalesBriefData d) {
        String big   = formatCurrencyCompact(d.pipelineFormalQuoteValue);
        Integer pct  = d.pipelineFlowChangePercent != null
            ? d.pipelineFlowChangePercent.intValue() : 0;
        String arrow = pct >= 0 ? '↑' : '↓';
        String color = pct >= 0 ? GREEN_HEX : RED_HEX;
        String ctx   = arrow + ' ' + Math.abs(pct) + '% flow vs last week';
        return buildMetricTile('PIPELINE IN FORMAL QUOTE', big, ctx, color);
    }

    /**
     * TOP PERFORMERS THIS WEEK
     *   1. Arianne — $180K
     *   2. Chris — $75K
     *   3. Jeannie — $42K
     */
    public static String buildTopPerformersTile(SalesBriefDataService.SalesBriefData d) {
        List<Map<String, Object>> ops = new List<Map<String, Object>>();
        addTileHeader(ops, 'TOP PERFORMERS THIS WEEK');

        if (d.topPerformers == null || d.topPerformers.isEmpty()) {
            addTileBody(ops, 'No closed/won deals yet.', GRAY_HEX);
        } else {
            Integer rank = 1;
            for (SalesBriefDataService.RepLine rp : d.topPerformers) {
                String line = rank + '. ' + rp.repName + ' — ' + formatCurrencyCompact(rp.revenue);
                // First place gets the big treatment, subsequent ranks smaller
                if (rank == 1) {
                    addTileBigValue(ops, line);
                } else {
                    addTileBody(ops, line, null);
                }
                rank++;
            }
        }
        return JSON.serialize(ops);
    }

    /**
     * NEW LEADS THIS WEEK
     *   12
     *   ↑ vs 8.4 weekly avg
     */
    public static String buildNewLeadsTile(SalesBriefDataService.SalesBriefData d) {
        String big   = String.valueOf(d.newLeadsThisWeek);
        String color = colorForValue(d.newLeadsThisWeek, d.leadsAllTimeAvg);
        Boolean above = d.leadsAllTimeAvg != null
            && d.newLeadsThisWeek >= d.leadsAllTimeAvg;
        String arrow = above ? '↑' : '↓';
        String ctx   = arrow + ' vs ' + formatDecimal(d.leadsAllTimeAvg) + ' weekly avg';
        return buildMetricTile('NEW LEADS THIS WEEK', big, ctx, color);
    }

    // ── Tile rendering helpers ───────────────────────────────────────────

    /**
     * Generic "big number" metric card:
     *   HEADER (small gray caps)
     *   BIG VALUE (huge, bold)
     *   context (colored, italic delta)
     */
    private static String buildMetricTile(String header, String bigValue,
            String ctx, String ctxColor) {
        List<Map<String, Object>> ops = new List<Map<String, Object>>();
        addTileHeader(ops, header);
        addTileBigValue(ops, bigValue);
        if (String.isNotBlank(ctx)) {
            addTileBody(ops, ctx, ctxColor);
        }
        return JSON.serialize(ops);
    }

    private static void addTileHeader(List<Map<String, Object>> ops, String text) {
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{
                'bold' => true,
                'color' => GRAY_HEX,
                'size' => 'small'
            },
            'insert' => text
        });
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'align' => 'left' },
            'insert' => '\n'
        });
    }

    private static void addTileBigValue(List<Map<String, Object>> ops, String text) {
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{
                'bold' => true,
                'size' => 'huge'
            },
            'insert' => text
        });
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'align' => 'left' },
            'insert' => '\n'
        });
    }

    private static void addTileBody(List<Map<String, Object>> ops, String text, String colorHex) {
        Map<String, Object> attrs = new Map<String, Object>();
        if (String.isNotBlank(colorHex)) attrs.put('color', colorHex);
        Map<String, Object> op = new Map<String, Object>{ 'insert' => text };
        if (!attrs.isEmpty()) op.put('attributes', attrs);
        ops.add(op);
        ops.add(new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'align' => 'left' },
            'insert' => '\n'
        });
    }
}