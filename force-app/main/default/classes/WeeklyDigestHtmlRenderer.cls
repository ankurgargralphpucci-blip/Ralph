/**
 * Renders the weekly executive digest as a branded HTML email.
 *
 * Design: Ralph Pucci gallery aesthetic — Gallery White background,
 * Gallery Black text, Helvetica Neue Light, spaced uppercase section
 * headers, CSS bar charts, thin-line dividers.
 *
 * All styles are inline for email client compatibility (Gmail, Outlook,
 * Apple Mail). No external images or hosted assets.
 */
public class WeeklyDigestHtmlRenderer {

    // ── Brand constants ───────────────────────────────────────────────────

    private static final String FONT = '\'Helvetica Neue\', Helvetica, Arial, sans-serif';
    private static final String BLACK = '#1a1a1a';
    private static final String GRAY = '#666666';
    private static final String LIGHT = '#999999';
    private static final String DIVIDER = '#e0e0e0';
    private static final String GREEN = '#2d7a3a';
    private static final String RED = '#c0392b';
    private static final String BG_SUBTLE = '#f8f8f8';

    // ── Main render ───────────────────────────────────────────────────────

    public static String render(
        WeeklyDigestDataService.WeeklyDigestData data,
        ClaudeApiService.AINarrative narrative
    ) {
        String body = '';
        body += renderHeader(data);
        if (narrative != null && String.isNotBlank(narrative.executiveSummary)) {
            body += renderAISummary(narrative);
        }
        if (narrative != null && !narrative.priorityItems.isEmpty()) {
            body += renderPriorityItems(narrative);
        }
        body += renderKeyMetrics(data);
        body += renderRepLeaderboard(data);
        body += renderGalleryVisits(data);
        body += renderDesignerSpotlight(data, narrative);
        if (!data.topDealsThisWeek.isEmpty()) {
            body += renderDealsWon(data);
        }
        body += renderFactoryFloor(data);
        if (narrative != null && !narrative.insights.isEmpty()) {
            body += renderInsights(narrative);
        }
        if (narrative != null && !narrative.actionItems.isEmpty()) {
            body += renderActionItems(narrative);
        }
        if (!data.newLeads.isEmpty()) {
            body += renderNewLeads(data);
        }
        if (!data.topOpenDeals.isEmpty()) {
            body += renderTopPipeline(data);
        }
        body += renderFooter();
        return wrapEmail(body);
    }

    public static String renderPlainText(
        WeeklyDigestDataService.WeeklyDigestData data,
        ClaudeApiService.AINarrative narrative
    ) {
        String txt = '';
        txt += 'RALPH PUCCI — WEEKLY EXECUTIVE BRIEF\n';
        txt += 'Week of ' + formatDateRange(data.weekStart, data.weekEnd) + '\n';
        txt += String.valueOf('').leftPad(50, '=') + '\n\n';

        if (narrative != null && String.isNotBlank(narrative.executiveSummary)) {
            txt += 'EXECUTIVE SUMMARY\n';
            txt += narrative.executiveSummary + '\n\n';
        }

        txt += 'KEY METRICS\n';
        txt += '  Revenue Won: ' + formatCurrency(data.revenueThisWeek)
            + ' (' + formatChange(data.revenueChangePercent) + ' vs last week)\n';
        txt += '  Formal Quote Pipeline: ' + formatCurrency(data.formalQuotePipeline) + '\n';
        txt += '  Total Pipeline: ' + formatCurrency(data.openPipelineValue) + '\n';
        txt += '  Sales: ' + data.salesThisWeek
            + ' (Weekly Avg: ' + data.salesWeeklyAvg.setScale(1) + ')\n';
        txt += '  Quotes Created: ' + data.quotesCreatedThisWeek
            + ' (Weekly Avg: ' + data.quotesWeeklyAvg.setScale(1) + ')\n';
        txt += '  New Leads: ' + data.newLeadsThisWeek
            + ' (' + formatChange(data.leadsChangePercent) + ' vs last week)\n\n';

        if (!data.repLeaderboard.isEmpty()) {
            txt += 'TOP PERFORMERS\n';
            Integer rank = 1;
            for (WeeklyDigestDataService.RepPerformance rp : data.repLeaderboard) {
                txt += '  ' + rank + '. ' + rp.repName + ' — '
                    + formatCurrency(rp.revenue) + ' (' + rp.dealCount + ' deals)\n';
                rank++;
            }
            txt += '\n';
        }

        if (!data.topDealsThisWeek.isEmpty()) {
            txt += 'DEALS WON THIS WEEK\n';
            for (Opportunity opp : data.topDealsThisWeek) {
                txt += '  ' + formatCurrency(opp.Amount) + ' — '
                    + opp.Name + ' (' + opp.Owner?.Name + ')\n';
            }
            txt += '\n';
        }

        if (!data.galleryVisitsByRep.isEmpty()) {
            txt += 'GALLERY VISITS (' + data.galleryVisitsThisWeek + ' this week)\n';
            Integer visitRank = 1;
            for (WeeklyDigestDataService.GalleryVisitRep gvr : data.galleryVisitsByRep) {
                txt += '  ' + visitRank + '. ' + gvr.repName
                    + ' — ' + gvr.visitCount + ' visit'
                    + (gvr.visitCount != 1 ? 's' : '') + '\n';
                visitRank++;
            }
            txt += '\n';
        }

        txt += 'FACTORY FLOOR\n';
        txt += '  Orders in Production: ' + data.ordersInProduction + '\n';
        txt += '  Shipped This Week: ' + data.ordersShippedThisWeek + '\n';
        for (String stage : data.productionStages.keySet()) {
            txt += '  ' + stage + ': ' + data.productionStages.get(stage) + '\n';
        }
        txt += '\n';

        txt += 'Ralph Pucci International\n';
        txt += 'New York | Miami | Los Angeles\n';

        return txt;
    }

    // ── Section renderers ─────────────────────────────────────────────────

    private static String renderHeader(WeeklyDigestDataService.WeeklyDigestData data) {
        return
            '<tr><td style="padding: 40px 40px 20px 40px; text-align: center;">'
            // Logo text — matches the dashboard banner style
            + '<div style="font-family: ' + FONT + '; font-size: 28px; font-weight: 300; '
            + 'letter-spacing: 8px; color: ' + BLACK + '; text-transform: uppercase;">'
            + 'RALPH<span style="font-weight: 700;">PUCCI</span></div>'
            + '<div style="height: 1px; background: ' + BLACK + '; margin: 16px auto; '
            + 'max-width: 60px;"></div>'
            + sectionLabel('WEEKLY EXECUTIVE BRIEF')
            + '<div style="font-family: ' + FONT + '; font-size: 13px; color: ' + LIGHT + '; '
            + 'font-weight: 300; margin-top: 4px;">'
            + 'Week of ' + formatDateRange(data.weekStart, data.weekEnd)
            + '</div>'
            + '</td></tr>';
    }

    private static String renderAISummary(ClaudeApiService.AINarrative narrative) {
        return
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('EXECUTIVE SUMMARY')
            + '<div style="font-family: ' + FONT + '; font-size: 15px; color: ' + BLACK + '; '
            + 'font-weight: 300; line-height: 1.6; font-style: italic; '
            + 'border-left: 3px solid ' + BLACK + '; padding-left: 16px; margin-top: 8px;">'
            + escapeHtml(narrative.executiveSummary)
            + '</div>'
            + '</td></tr>';
    }

    private static String renderPriorityItems(ClaudeApiService.AINarrative narrative) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('PRIORITY ITEMS');

        for (ClaudeApiService.PriorityItem item : narrative.priorityItems) {
            String urgencyColor = item.urgency == 'high' ? RED
                : (item.urgency == 'medium' ? '#d4a017' : GRAY);
            String urgencyDot = '<span style="display: inline-block; width: 8px; height: 8px; '
                + 'border-radius: 50%; background: ' + urgencyColor + '; '
                + 'margin-right: 8px; vertical-align: middle;"></span>';

            html += '<div style="font-family: ' + FONT + '; margin-top: 10px;">'
                + urgencyDot
                + '<span style="font-size: 14px; font-weight: 500; color: ' + BLACK + ';">'
                + escapeHtml(item.title) + '</span>'
                + '<div style="font-size: 13px; font-weight: 300; color: ' + GRAY + '; '
                + 'margin-left: 16px; margin-top: 2px;">'
                + escapeHtml(item.detail) + '</div>'
                + '</div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderKeyMetrics(WeeklyDigestDataService.WeeklyDigestData data) {
        return
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('KEY METRICS')
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 8px;">'

            // Row 1: Revenue Won + Formal Quote Pipeline
            + '<tr>'
            + metricCell(formatCurrency(data.revenueThisWeek), 'Revenue Won',
                data.revenueChangePercent, true)
            + metricCell(formatCurrency(data.formalQuotePipeline),
                'Formal Quote Pipeline', null, false)
            + '</tr>'

            // Row 2: Total Pipeline + New Leads
            + '<tr>'
            + metricCell(formatCurrency(data.openPipelineValue),
                'Total Pipeline', null, false)
            + metricCell(String.valueOf(data.newLeadsThisWeek), 'New Leads',
                data.leadsChangePercent, true)
            + '</tr>'

            // Row 3: Sales + Quotes
            + '<tr>'
            + metricCell(String.valueOf(data.salesThisWeek),
                'Sales (Avg: ' + data.salesWeeklyAvg.setScale(1) + ')', null, false)
            + metricCell(String.valueOf(data.quotesCreatedThisWeek),
                'Quotes (Avg: ' + data.quotesWeeklyAvg.setScale(1) + ')', null, false)
            + '</tr>'

            + '</table>'
            + '</td></tr>';
    }

    private static String renderRepLeaderboard(
        WeeklyDigestDataService.WeeklyDigestData data
    ) {
        if (data.repLeaderboard.isEmpty()) return '';

        Decimal maxRevenue = data.repLeaderboard[0].revenue;
        if (maxRevenue == null || maxRevenue == 0) maxRevenue = 1;

        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('TOP PERFORMERS')
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 8px;">';

        Integer rank = 1;
        for (WeeklyDigestDataService.RepPerformance rp : data.repLeaderboard) {
            Integer barWidth = maxRevenue > 0
                ? (Integer) Math.round((rp.revenue / maxRevenue) * 100)
                : 0;

            html += '<tr>'
                + '<td style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
                + 'color: ' + LIGHT + '; padding: 6px 8px 6px 0; width: 20px; '
                + 'vertical-align: middle;">' + rank + '.</td>'
                + '<td style="font-family: ' + FONT + '; font-size: 14px; font-weight: 400; '
                + 'color: ' + BLACK + '; padding: 6px 12px 6px 0; white-space: nowrap; '
                + 'vertical-align: middle;">' + escapeHtml(rp.repName) + '</td>'
                + '<td style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                + 'color: ' + BLACK + '; padding: 6px 12px 6px 0; white-space: nowrap; '
                + 'text-align: right; vertical-align: middle;">'
                + formatCurrency(rp.revenue) + '</td>'
                + '<td style="padding: 6px 0; width: 40%; vertical-align: middle;">'
                + '<div style="background: ' + DIVIDER + '; height: 8px; border-radius: 4px;">'
                + '<div style="background: ' + BLACK + '; width: ' + barWidth + '%; '
                + 'height: 8px; border-radius: 4px;"></div>'
                + '</div></td>'
                + '</tr>';
            rank++;
        }

        html += '</table></td></tr>';
        return html;
    }

    private static String renderGalleryVisits(
        WeeklyDigestDataService.WeeklyDigestData data
    ) {
        if (data.galleryVisitsByRep.isEmpty()) return '';

        Integer maxVisits = data.galleryVisitsByRep[0].visitCount;
        if (maxVisits == null || maxVisits == 0) maxVisits = 1;

        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('GALLERY VISITS')
            + '<div style="font-family: ' + FONT + '; font-size: 24px; font-weight: 300; '
            + 'color: ' + BLACK + '; letter-spacing: -0.5px; margin-top: 4px;">'
            + data.galleryVisitsThisWeek + ' visit'
            + (data.galleryVisitsThisWeek != 1 ? 's' : '') + ' this week</div>'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 12px;">';

        Integer rank = 1;
        for (WeeklyDigestDataService.GalleryVisitRep gvr : data.galleryVisitsByRep) {
            Integer barWidth = maxVisits > 0
                ? (Integer) Math.round(((Decimal) gvr.visitCount / maxVisits) * 100)
                : 0;

            html += '<tr>'
                + '<td style="font-family: ' + FONT + '; font-size: 13px; font-weight: 300; '
                + 'color: ' + LIGHT + '; padding: 6px 8px 6px 0; width: 20px; '
                + 'vertical-align: middle;">' + rank + '.</td>'
                + '<td style="font-family: ' + FONT + '; font-size: 14px; font-weight: 400; '
                + 'color: ' + BLACK + '; padding: 6px 12px 6px 0; white-space: nowrap; '
                + 'vertical-align: middle;">' + escapeHtml(gvr.repName) + '</td>'
                + '<td style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                + 'color: ' + BLACK + '; padding: 6px 12px 6px 0; white-space: nowrap; '
                + 'text-align: right; vertical-align: middle;">'
                + gvr.visitCount + '</td>'
                + '<td style="padding: 6px 0; width: 40%; vertical-align: middle;">'
                + '<div style="background: ' + DIVIDER + '; height: 8px; border-radius: 4px;">'
                + '<div style="background: ' + BLACK + '; width: ' + barWidth + '%; '
                + 'height: 8px; border-radius: 4px;"></div>'
                + '</div></td>'
                + '</tr>';
            rank++;
        }

        html += '</table></td></tr>';
        return html;
    }

    private static String renderDesignerSpotlight(
        WeeklyDigestDataService.WeeklyDigestData data,
        ClaudeApiService.AINarrative narrative
    ) {
        if (data.designerPerformance.isEmpty()) return '';

        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('DESIGNER SPOTLIGHT')
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; margin-top: 8px;">';

        for (WeeklyDigestDataService.DesignerPerformance dp : data.designerPerformance) {
            String pieces = dp.dealCount == 1 ? '1 piece' : dp.dealCount + ' pieces';
            html += '<tr>'
                + '<td style="font-family: ' + FONT + '; font-size: 14px; font-weight: 400; '
                + 'color: ' + BLACK + '; padding: 5px 12px 5px 0;">'
                + escapeHtml(dp.designerName) + '</td>'
                + '<td style="font-family: ' + FONT + '; font-size: 14px; font-weight: 500; '
                + 'color: ' + BLACK + '; padding: 5px 12px 5px 0; text-align: right;">'
                + formatCurrency(dp.revenue) + '</td>'
                + '<td style="font-family: ' + FONT + '; font-size: 12px; font-weight: 300; '
                + 'color: ' + LIGHT + '; padding: 5px 0;">(' + pieces + ')</td>'
                + '</tr>';
        }

        html += '</table>';

        if (narrative != null && String.isNotBlank(narrative.topPerformerNote)) {
            html += '<div style="font-family: ' + FONT + '; font-size: 13px; '
                + 'font-weight: 300; font-style: italic; color: ' + GRAY + '; '
                + 'margin-top: 10px;">'
                + escapeHtml(narrative.topPerformerNote) + '</div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderDealsWon(WeeklyDigestDataService.WeeklyDigestData data) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('DEALS WON THIS WEEK');

        for (Opportunity opp : data.topDealsThisWeek) {
            html += '<div style="font-family: ' + FONT + '; margin-top: 10px; '
                + 'padding-bottom: 10px; border-bottom: 1px solid ' + DIVIDER + ';">'
                + '<div style="font-size: 18px; font-weight: 300; color: ' + BLACK + ';">'
                + formatCurrency(opp.Amount) + '</div>'
                + '<div style="font-size: 14px; font-weight: 400; color: ' + BLACK + '; '
                + 'margin-top: 2px;">' + escapeHtml(opp.Name) + '</div>'
                + '<div style="font-size: 12px; font-weight: 300; color: ' + GRAY + ';">'
                + escapeHtml(nullSafe(opp.Account?.Name))
                + (String.isNotBlank(opp.Primary_Interested_Designer__c)
                    ? ' &middot; ' + escapeHtml(opp.Primary_Interested_Designer__c) : '')
                + ' &middot; ' + escapeHtml(nullSafe(opp.Owner?.Name))
                + '</div></div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderFactoryFloor(WeeklyDigestDataService.WeeklyDigestData data) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('FACTORY FLOOR');

        // Production stage breakdown
        if (!data.productionStages.isEmpty()) {
            html += '<table cellpadding="0" cellspacing="0" border="0" '
                + 'style="width: 100%; margin-top: 8px;">';

            for (String stage : data.productionStages.keySet()) {
                Integer count = data.productionStages.get(stage);
                html += '<tr>'
                    + '<td style="font-family: ' + FONT + '; font-size: 13px; '
                    + 'font-weight: 300; color: ' + BLACK + '; padding: 4px 12px 4px 0;">'
                    + escapeHtml(stage) + '</td>'
                    + '<td style="font-family: ' + FONT + '; font-size: 13px; '
                    + 'font-weight: 500; color: ' + BLACK + '; padding: 4px 0; '
                    + 'text-align: right; width: 60px;">'
                    + count + ' order' + (count != 1 ? 's' : '') + '</td>'
                    + '</tr>';
            }

            html += '</table>';
        }

        // Shipped + Completed
        html += '<div style="margin-top: 12px;">';
        if (data.ordersShippedThisWeek > 0) {
            html += '<div style="font-family: ' + FONT + '; font-size: 13px; '
                + 'font-weight: 300; color: ' + GREEN + '; margin-bottom: 4px;">'
                + '&#10003; Shipped This Week: ' + data.ordersShippedThisWeek + ' order'
                + (data.ordersShippedThisWeek != 1 ? 's' : '') + '</div>';
        }
        if (data.ordersCompletedThisWeek > 0) {
            html += '<div style="font-family: ' + FONT + '; font-size: 13px; '
                + 'font-weight: 300; color: ' + GREEN + '; margin-bottom: 4px;">'
                + '&#10003; Completed This Week: ' + data.ordersCompletedThisWeek + ' order'
                + (data.ordersCompletedThisWeek != 1 ? 's' : '') + '</div>';
        }
        html += '</div>';

        // Rush orders
        if (!data.rushOrders.isEmpty()) {
            html += '<div style="margin-top: 12px;">'
                + '<div style="font-family: ' + FONT + '; font-size: 11px; '
                + 'font-weight: 500; letter-spacing: 2px; text-transform: uppercase; '
                + 'color: ' + RED + '; margin-bottom: 6px;">RUSH ORDERS</div>';

            for (Opportunity opp : data.rushOrders) {
                html += '<div style="font-family: ' + FONT + '; font-size: 13px; '
                    + 'font-weight: 300; color: ' + BLACK + '; margin-bottom: 3px;">'
                    + '&#9679; ' + escapeHtml(opp.Name)
                    + ' <span style="color: ' + LIGHT + ';">&mdash; '
                    + escapeHtml(nullSafe(opp.Ralph_Factory_Status__c)) + '</span>'
                    + '</div>';
            }

            html += '</div>';
        }

        // Pending payment (due amount on synced Quote, not Opportunity)
        if (!data.pendingPayment.isEmpty()) {
            Decimal totalPending = 0;
            for (Opportunity opp : data.pendingPayment) {
                Decimal due = opp.SyncedQuote?.QB_Due_Amount__c;
                if (due != null) {
                    totalPending += due;
                }
            }

            html += '<div style="margin-top: 12px;">'
                + '<div style="font-family: ' + FONT + '; font-size: 11px; '
                + 'font-weight: 500; letter-spacing: 2px; text-transform: uppercase; '
                + 'color: ' + GRAY + '; margin-bottom: 6px;">PENDING PAYMENT</div>'
                + '<div style="font-family: ' + FONT + '; font-size: 14px; '
                + 'font-weight: 400; color: ' + BLACK + '; margin-bottom: 6px;">'
                + formatCurrency(totalPending) + ' across '
                + data.pendingPayment.size() + ' order'
                + (data.pendingPayment.size() != 1 ? 's' : '') + '</div>';

            for (Opportunity opp : data.pendingPayment) {
                html += '<div style="font-family: ' + FONT + '; font-size: 12px; '
                    + 'font-weight: 300; color: ' + GRAY + '; margin-bottom: 2px;">'
                    + formatCurrency(opp.SyncedQuote?.QB_Due_Amount__c) + ' &mdash; '
                    + escapeHtml(nullSafe(opp.Account?.Name)) + '</div>';
            }

            html += '</div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderInsights(ClaudeApiService.AINarrative narrative) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('INSIGHTS');

        for (String insight : narrative.insights) {
            html += '<div style="font-family: ' + FONT + '; font-size: 13px; '
                + 'font-weight: 300; color: ' + BLACK + '; margin-top: 8px; '
                + 'padding-left: 12px; border-left: 2px solid ' + DIVIDER + ';">'
                + escapeHtml(insight) + '</div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderActionItems(ClaudeApiService.AINarrative narrative) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('ACTION ITEMS');

        for (String action : narrative.actionItems) {
            html += '<div style="font-family: ' + FONT + '; font-size: 13px; '
                + 'font-weight: 300; color: ' + BLACK + '; margin-top: 6px;">'
                + '&#9744; ' + escapeHtml(action) + '</div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderNewLeads(WeeklyDigestDataService.WeeklyDigestData data) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('NEW LEADS');

        Integer count = 0;
        for (Lead ld : data.newLeads) {
            if (count >= 5) break;
            String leadName = '';
            if (String.isNotBlank(ld.FirstName)) leadName += ld.FirstName + ' ';
            if (String.isNotBlank(ld.LastName)) leadName += ld.LastName;

            html += '<div style="font-family: ' + FONT + '; margin-top: 8px; '
                + 'padding-bottom: 8px; border-bottom: 1px solid ' + DIVIDER + ';">'
                + '<div style="font-size: 14px; font-weight: 400; color: ' + BLACK + ';">'
                + escapeHtml(leadName.trim()) + '</div>'
                + '<div style="font-size: 12px; font-weight: 300; color: ' + GRAY + ';">'
                + escapeHtml(nullSafe(ld.Company))
                + (String.isNotBlank(ld.Primary_Interested_Designer__c)
                    ? ' &middot; ' + escapeHtml(ld.Primary_Interested_Designer__c) : '')
                + (String.isNotBlank(ld.LeadSource)
                    ? ' &middot; ' + escapeHtml(ld.LeadSource) : '')
                + '</div></div>';
            count++;
        }

        if (data.newLeadsThisWeek > 5) {
            html += '<div style="font-family: ' + FONT + '; font-size: 12px; '
                + 'font-weight: 300; color: ' + LIGHT + '; margin-top: 8px;">'
                + '+ ' + (data.newLeadsThisWeek - 5) + ' more leads this week</div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderTopPipeline(WeeklyDigestDataService.WeeklyDigestData data) {
        String html =
            divider()
            + '<tr><td style="padding: 0 40px;">'
            + sectionLabel('TOP PIPELINE');

        for (Opportunity opp : data.topOpenDeals) {
            html += '<div style="font-family: ' + FONT + '; margin-top: 8px; '
                + 'padding-bottom: 8px; border-bottom: 1px solid ' + DIVIDER + ';">'
                + '<div style="font-size: 16px; font-weight: 300; color: ' + BLACK + ';">'
                + formatCurrency(opp.Amount) + '</div>'
                + '<div style="font-size: 13px; font-weight: 400; color: ' + BLACK + ';">'
                + escapeHtml(opp.Name) + '</div>'
                + '<div style="font-size: 12px; font-weight: 300; color: ' + GRAY + ';">'
                + escapeHtml(nullSafe(opp.StageName))
                + ' &middot; Due ' + formatDateShort(opp.CloseDate)
                + ' &middot; ' + escapeHtml(nullSafe(opp.Owner?.Name))
                + '</div></div>';
        }

        html += '</td></tr>';
        return html;
    }

    private static String renderFooter() {
        return
            '<tr><td style="padding: 32px 40px 40px 40px; text-align: center;">'
            + '<div style="height: 1px; background: ' + BLACK + '; margin: 0 auto 20px; '
            + 'max-width: 60px;"></div>'
            + '<div style="font-family: ' + FONT + '; font-size: 12px; font-weight: 300; '
            + 'color: ' + LIGHT + '; letter-spacing: 1px;">'
            + 'Ralph Pucci International</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
            + 'color: ' + LIGHT + '; margin-top: 4px;">'
            + 'New York &middot; Miami &middot; Los Angeles</div>'
            + '</td></tr>';
    }

    // ── Layout helpers ────────────────────────────────────────────────────

    private static String wrapEmail(String body) {
        return '<!DOCTYPE html>'
            + '<html><head><meta charset="utf-8"/>'
            + '<meta name="viewport" content="width=device-width, initial-scale=1.0"/>'
            + '</head><body style="margin: 0; padding: 0; background: #f4f4f4;">'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="width: 100%; background: #f4f4f4;">'
            + '<tr><td align="center" style="padding: 20px 0;">'
            + '<table cellpadding="0" cellspacing="0" border="0" '
            + 'style="max-width: 640px; width: 100%; background: #ffffff;">'
            + body
            + '</table></td></tr></table></body></html>';
    }

    private static String sectionLabel(String label) {
        return '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 400; '
            + 'letter-spacing: 3px; text-transform: uppercase; color: ' + LIGHT + ';">'
            + label + '</div>';
    }

    private static String divider() {
        return '<tr><td style="padding: 20px 40px;">'
            + '<div style="border-top: 1px solid ' + DIVIDER + ';"></div>'
            + '</td></tr>';
    }

    private static String metricCell(
        String value, String label, Decimal changePercent, Boolean showChange
    ) {
        String changeHtml = '';
        if (showChange && changePercent != null) {
            String arrow;
            String color;
            if (changePercent > 0) {
                arrow = '&#9650;';
                color = GREEN;
            } else if (changePercent < 0) {
                arrow = '&#9660;';
                color = RED;
            } else {
                arrow = '&#9644;';
                color = LIGHT;
            }
            changeHtml = '<span style="font-size: 12px; font-weight: 300; color: ' + color + '; '
                + 'margin-left: 6px;">' + arrow + ' '
                + formatChange(changePercent) + '</span>';
        }

        return '<td style="padding: 8px 8px 8px 0; width: 50%; vertical-align: top;">'
            + '<div style="font-family: ' + FONT + '; font-size: 24px; font-weight: 300; '
            + 'color: ' + BLACK + '; letter-spacing: -0.5px;">'
            + value + changeHtml + '</div>'
            + '<div style="font-family: ' + FONT + '; font-size: 11px; font-weight: 300; '
            + 'color: ' + LIGHT + '; letter-spacing: 1px; text-transform: uppercase; '
            + 'margin-top: 2px;">' + label + '</div>'
            + '</td>';
    }

    // ── Formatting helpers ────────────────────────────────────────────────

    @TestVisible
    private static String formatCurrency(Decimal amount) {
        if (amount == null) return '$0';
        if (amount >= 1000000) {
            return '$' + (amount / 1000000).setScale(1) + 'M';
        }
        if (amount >= 1000) {
            return '$' + (amount / 1000).setScale(1) + 'K';
        }
        return '$' + amount.setScale(0).format();
    }

    @TestVisible
    private static String formatChange(Decimal percent) {
        if (percent == null) return '0%';
        String sign = percent > 0 ? '+' : '';
        return sign + percent.setScale(0) + '%';
    }

    private static String formatDateRange(Date startDate, Date endDate) {
        if (startDate == null || endDate == null) return '';
        return formatDateShort(startDate) + ' - ' + formatDateShort(endDate)
            + ', ' + startDate.year();
    }

    @TestVisible
    private static String formatDateShort(Date d) {
        if (d == null) return '';
        String[] months = new String[]{
            'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
            'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        };
        return months[d.month() - 1] + ' ' + d.day();
    }

    private static String escapeHtml(String text) {
        if (String.isBlank(text)) return '';
        return text.escapeHtml4();
    }

    private static String nullSafe(String value) {
        return String.isNotBlank(value) ? value : '';
    }

    /**
     * Builds the email subject line.
     */
    public static String buildSubject(WeeklyDigestDataService.WeeklyDigestData data) {
        String amountStr = formatCurrency(data.revenueThisWeek);
        return 'Ralph Pucci | Week of '
            + formatDateRange(data.weekStart, data.weekEnd)
            + ' | ' + amountStr + ' Won';
    }
}