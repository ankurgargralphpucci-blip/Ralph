/**
 * Queueable job that refreshes the Weekly Executive Brief + any other
 * Apex-driven Rich Text tiles on the Sales Management Dashboard.
 *
 *   1. Gathers metrics (SalesBriefDataService)
 *   2. Builds a deterministic "what's at stake this week" sentence from
 *      real values in the data payload (no LLM — see 2026-04-18 incident)
 *   3. For each configured tile (see TILES list below), renders the tile
 *      JSON via SalesBriefRichTextBuilder.renderTile()
 *   4. Retrieve-then-merge PATCH:
 *        a. GET the dashboard describe
 *        b. For each configured tile, locate its Rich Text component by ID
 *           in the full components list
 *        c. If NONE of the configured tiles found → abort PATCH, email
 *           JSON for manual paste (avoids wipe)
 *        d. Mutate only those components' richTextContent
 *        e. PATCH with the FULL components array (all others echoed verbatim)
 *   5. If some tiles were missing: email alert naming the missing IDs so
 *      the user can verify the dashboard state. If ALL failed: full
 *      fallback with JSON payload for manual paste.
 *
 *   Adding a new tile:
 *     1. User creates a Rich Text component on the dashboard, grabs its ID.
 *     2. Add a new TileSpec entry to the TILES list below.
 *     3. If the tile type is new, add the enum constant + render method in
 *        SalesBriefRichTextBuilder.cls and the dispatch in renderTile().
 *     4. Deploy.
 */
public class SalesBriefQueueable implements Queueable, Database.AllowsCallouts {

    // Dashboard ID — rebuilt 2026-04-18 after the PATCH-wipe incident.
    @TestVisible
    private static final Id DASHBOARD_ID = '01Z1N000001Pf5oUAC';

    /**
     * A (componentId, tileType) pair. The tileType string maps to a builder
     * in SalesBriefRichTextBuilder (TILE_FULL_BRIEF, TILE_PIPELINE_FLOW, etc.).
     */
    @TestVisible
    private class TileSpec {
        public Id componentId;
        public String tileType;
        public TileSpec(Id cId, String t) {
            this.componentId = cId;
            this.tileType = t;
        }
    }

    /**
     * Configured tiles. Each corresponds to a Rich Text component on the
     * Sales Management Dashboard. Order doesn't matter for the PATCH.
     *
     * To add a standalone metric tile, create the Rich Text component on
     * the dashboard, grab its ID, append an entry here, redeploy.
     */
    @TestVisible
    private static List<TileSpec> TILES = new List<TileSpec>{
        // Weekly Executive Brief — the only Rich Text component on the
        // current dashboard (rebuilt after the 4/18 wipe). ID re-discovered
        // 2026-05-09 via scripts/apex/listDashboardRichTextComponents.apex.
        // To re-add the compact metric tiles (PIPELINE_FLOW / TOP_PERFORMERS
        // / NEW_LEADS), create new Rich Text components on the dashboard,
        // grab their IDs from the same script, append entries here.
        new TileSpec('01aUf000003qrWLIAY', SalesBriefRichTextBuilder.TILE_FULL_BRIEF)
    };

    /**
     * Safety net — default column sets for FlexTable dashboard components that
     * were saved with empty tableColumns (the Salesforce API rejects any PATCH
     * that echoes an empty-columns FlexTable, which blocks tile refreshes for
     * the WHOLE dashboard).
     *
     * Keyed by reportId. When autoFixEmptyFlexTables() finds a FlexTable with
     * no configured columns, it looks up this map and populates defaults so
     * the PATCH succeeds.
     *
     * To support a new report as a FlexTable default: add its reportId + column
     * list here. Columns use standard Salesforce report column keys (e.g.
     * OPPORTUNITY_NAME, AMOUNT, CLOSE_DATE, FULL_NAME) or qualified custom
     * fields (Opportunity.Fulfillment_Status__c).
     *
     * See docs/reference/Dashboard-PATCH-Gotchas.md §2.
     */
    @TestVisible
    public static Map<String, List<String>> FLEXTABLE_DEFAULTS = new Map<String, List<String>>{
        // Revenue Forecast — Next 90 Days
        '00OUf00000IcjhmMAB' => new List<String>{
            'OPPORTUNITY_NAME', 'AMOUNT', 'EXP_AMOUNT',
            'STAGE_NAME', 'CLOSE_DATE', 'FULL_NAME'
        },
        // Deliveries Slipping Past Deadline
        '00OUf00000Icz0AMAR' => new List<String>{
            'OPPORTUNITY_NAME', 'AMOUNT',
            'Opportunity.Delivered_Date__c',
            'Opportunity.Fulfillment_Status__c',
            'FULL_NAME'
        }
    };

    // Named Credential pointing back at this org (must be set up via Setup UI).
    private static final String NAMED_CRED = 'callout:Salesforce_Self';

    private static final List<String> ALERT_RECIPIENTS = new List<String>{
        'michael@ralphpucci.com',
        'nicole@ralphpucci.com'
    };

    public void execute(QueueableContext ctx) {
        execute();
    }

    @TestVisible
    private void execute() {
        // 1. Gather metrics
        SalesBriefDataService.SalesBriefData d;
        try {
            d = SalesBriefDataService.gather();
        } catch (Exception ex) {
            sendFailureAlert('Data gathering failed: ' + ex.getMessage(),
                null, null, null, null);
            return;
        }

        // 2. Deterministic facts (always) + optional AI commentary appended
        // The deterministic sentence states the top opp + remaining-deals total.
        // The AI layer adds 1-2 sentences of qualitative observation, validated
        // against a strict gate (see SalesBriefAiCommentary). On any failure or
        // rejection the brief shows the deterministic sentence alone.
        String deterministic = SalesBriefDataService.buildPrioritySummary(d);
        String commentary = SalesBriefAiCommentary.generate(d);
        d.aiPrioritySummary = String.isNotBlank(commentary)
            ? deterministic + ' ' + commentary
            : deterministic;

        // 3. Retrieve-then-merge PATCH for all configured tiles
        UpdateResult result = updateDashboardTiles(d);

        // 4. Handle outcomes
        if (result.status == 'TOTAL_FAILURE') {
            // Dashboard describe or PATCH failed outright — email full fallback.
            // If we aborted specifically because of unfixable empty FlexTables,
            // flag that in the message so user knows what to fix.
            String msg;
            if (!result.unfixableFlexTables.isEmpty()) {
                msg = 'Dashboard auto-update aborted. ' + result.unfixableFlexTables.size()
                    + ' FlexTable component(s) on the dashboard have empty columns and no '
                    + 'SalesBriefQueueable.FLEXTABLE_DEFAULTS entry — either configure the '
                    + 'component\'s columns in the UI, or add the reportId + default columns '
                    + 'to FLEXTABLE_DEFAULTS and redeploy. The JSON below is ready for manual '
                    + 'paste in the meantime.';
            } else {
                msg = 'Dashboard auto-update failed. The JSON below is ready to paste '
                    + 'manually into the Weekly Executive Brief rich text component.';
            }
            sendFailureAlert(msg, result.fallbackJson,
                result.missingTiles, result.autoFixedFlexTables, result.unfixableFlexTables);
        } else if (result.status == 'PARTIAL' || !result.autoFixedFlexTables.isEmpty()) {
            // Either some tiles were missing OR we auto-fixed a FlexTable —
            // in either case, send an info email so the user can take action.
            String msg = (result.status == 'PARTIAL')
                ? 'Dashboard partially updated. Some configured tiles were not found (see list below). Other tiles refreshed successfully.'
                : 'Dashboard refreshed. Heads up — auto-fixed one or more empty-column FlexTables with default columns (see list below). Review and customize columns in the UI when convenient.';
            sendFailureAlert(msg, null,
                result.missingTiles, result.autoFixedFlexTables, result.unfixableFlexTables);
        }
        // 'SUCCESS' with no auto-fixes → no email, silent success
    }

    // ── Dashboard update: retrieve-then-merge for N tiles ────────────────

    @TestVisible
    private class UpdateResult {
        public String status;          // 'SUCCESS' | 'PARTIAL' | 'TOTAL_FAILURE'
        public List<String> missingTiles = new List<String>();
        public List<String> autoFixedFlexTables = new List<String>();  // componentIds auto-fixed this run
        public List<String> unfixableFlexTables = new List<String>();  // componentIds we couldn't auto-fix (unknown reportId)
        public String fallbackJson;    // populated on TOTAL_FAILURE (full brief only)
    }

    /**
     * Scans components for FlexTables with empty tableColumns and populates
     * default columns from FLEXTABLE_DEFAULTS. Mutates the components list in
     * place. Returns a pair of lists: fixed (componentIds we populated) and
     * unfixable (componentIds with empty columns but no defaults map entry).
     *
     * Exposed as public static so the push-now anonymous script (pushSalesBriefNow.apex)
     * can reuse this same logic — single source of truth.
     */
    public static Map<String, List<String>> autoFixEmptyFlexTables(List<Object> components) {
        List<String> fixed = new List<String>();
        List<String> unfixable = new List<String>();

        for (Object c : components) {
            Map<String, Object> comp = (Map<String, Object>) c;
            Map<String, Object> props = (Map<String, Object>) comp.get('properties');
            if (props == null) continue;
            String viz = (String) props.get('visualizationType');
            if (viz != 'FlexTable') continue;

            Map<String, Object> vProps = (Map<String, Object>) props.get('visualizationProperties');
            if (vProps == null) continue;
            List<Object> tableColumns = (List<Object>) vProps.get('tableColumns');
            if (tableColumns != null && !tableColumns.isEmpty()) continue; // already configured

            String componentId = String.valueOf(comp.get('id'));
            String reportId = String.valueOf(comp.get('reportId'));
            List<String> defaults = FLEXTABLE_DEFAULTS.get(reportId);

            if (defaults == null) {
                unfixable.add(componentId + ' (reportId=' + reportId + ')');
                continue;
            }

            List<Object> newCols = new List<Object>();
            for (String col : defaults) {
                newCols.add(new Map<String, Object>{
                    'column' => col,
                    'showSubTotal' => false,
                    'showTotal' => false,
                    'type' => 'detail'
                });
            }
            vProps.put('tableColumns', newCols);
            fixed.add(componentId);
        }

        return new Map<String, List<String>>{
            'fixed' => fixed,
            'unfixable' => unfixable
        };
    }

    /**
     * Retrieve dashboard describe, merge new content for every configured
     * tile that exists in the describe, PATCH the full components array.
     */
    private UpdateResult updateDashboardTiles(SalesBriefDataService.SalesBriefData d) {
        UpdateResult result = new UpdateResult();

        // --- GET describe ----------------------------------------------------
        Map<String, Object> describeBody;
        try {
            HttpRequest getReq = new HttpRequest();
            getReq.setEndpoint(NAMED_CRED + '/services/data/v61.0/analytics/dashboards/'
                + DASHBOARD_ID + '/describe');
            getReq.setMethod('GET');
            getReq.setHeader('Content-Type', 'application/json');
            getReq.setTimeout(60000);

            HttpResponse getRes = new Http().send(getReq);
            Integer code = getRes.getStatusCode();
            if (code < 200 || code >= 300) {
                System.debug(LoggingLevel.ERROR,
                    'SalesBrief: describe GET returned ' + code + ': ' + getRes.getBody());
                result.status = 'TOTAL_FAILURE';
                result.fallbackJson = SalesBriefRichTextBuilder.build(d);
                return result;
            }
            describeBody = (Map<String, Object>) JSON.deserializeUntyped(getRes.getBody());
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'SalesBrief: describe GET threw — ' + ex.getMessage());
            result.status = 'TOTAL_FAILURE';
            result.fallbackJson = SalesBriefRichTextBuilder.build(d);
            return result;
        }

        List<Object> components = (List<Object>) describeBody.get('components');
        if (components == null || components.isEmpty()) {
            System.debug(LoggingLevel.ERROR,
                'SalesBrief: describe returned no components — aborting PATCH.');
            result.status = 'TOTAL_FAILURE';
            result.fallbackJson = SalesBriefRichTextBuilder.build(d);
            return result;
        }

        // --- Locate + merge each configured tile ----------------------------
        Integer tilesUpdated = 0;
        for (TileSpec tile : TILES) {
            Boolean found = mergeTileContent(components, tile, d);
            if (found) {
                tilesUpdated++;
            } else {
                result.missingTiles.add(tile.tileType + ' (' + tile.componentId + ')');
                System.debug(LoggingLevel.WARN,
                    'SalesBrief: tile ' + tile.tileType + ' component '
                    + tile.componentId + ' not found in describe.');
            }
        }

        if (tilesUpdated == 0) {
            // Nothing found at all — abort PATCH (would send unchanged payload,
            // but also guarantees we never PATCH a mismatched config).
            System.debug(LoggingLevel.ERROR,
                'SalesBrief: none of ' + TILES.size()
                + ' configured tiles found in describe. Aborting PATCH.');
            result.status = 'TOTAL_FAILURE';
            result.fallbackJson = SalesBriefRichTextBuilder.build(d);
            return result;
        }

        // --- Auto-fix any empty-column FlexTables so the PATCH doesn't 400 ---
        // A half-configured FlexTable (empty tableColumns) makes the Analytics
        // API reject the entire PATCH, blocking every tile refresh for the
        // whole dashboard. This is the hardening for that scenario.
        // See docs/reference/Dashboard-PATCH-Gotchas.md §2.
        Map<String, List<String>> autoFixResult = autoFixEmptyFlexTables(components);
        result.autoFixedFlexTables = autoFixResult.get('fixed');
        result.unfixableFlexTables = autoFixResult.get('unfixable');

        if (!result.unfixableFlexTables.isEmpty()) {
            // Can't PATCH — unknown empty FlexTable would be rejected by the API.
            // Abort and alert so user adds a defaults entry or configures the component.
            System.debug(LoggingLevel.ERROR,
                'SalesBrief: ' + result.unfixableFlexTables.size()
                + ' empty FlexTable(s) have no FLEXTABLE_DEFAULTS entry — aborting PATCH.');
            result.status = 'TOTAL_FAILURE';
            result.fallbackJson = SalesBriefRichTextBuilder.build(d);
            return result;
        }

        // --- PATCH with full components array --------------------------------
        Map<String, Object> patchBody = new Map<String, Object>{
            'components' => components
        };
        Object layout = describeBody.get('layout');
        if (layout != null) {
            patchBody.put('layout', layout);
        }

        try {
            HttpRequest patchReq = new HttpRequest();
            patchReq.setEndpoint(NAMED_CRED + '/services/data/v61.0/analytics/dashboards/'
                + DASHBOARD_ID);
            patchReq.setMethod('PATCH');
            patchReq.setHeader('Content-Type', 'application/json');
            patchReq.setBody(JSON.serialize(patchBody));
            patchReq.setTimeout(60000);

            HttpResponse patchRes = new Http().send(patchReq);
            Integer code = patchRes.getStatusCode();
            if (code >= 200 && code < 300) {
                System.debug('SalesBrief: dashboard updated. Tiles: '
                    + tilesUpdated + '/' + TILES.size());
                result.status = result.missingTiles.isEmpty() ? 'SUCCESS' : 'PARTIAL';
                return result;
            }
            System.debug(LoggingLevel.ERROR,
                'SalesBrief: dashboard PATCH returned ' + code + ': ' + patchRes.getBody());
            result.status = 'TOTAL_FAILURE';
            result.fallbackJson = SalesBriefRichTextBuilder.build(d);
            return result;
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'SalesBrief: dashboard PATCH threw — ' + ex.getMessage());
            result.status = 'TOTAL_FAILURE';
            result.fallbackJson = SalesBriefRichTextBuilder.build(d);
            return result;
        }
    }

    /**
     * Find the component for this TileSpec and overwrite its richTextContent
     * with the rendered tile JSON. Returns true if found, false if missing.
     */
    private Boolean mergeTileContent(List<Object> components, TileSpec tile,
            SalesBriefDataService.SalesBriefData d) {
        for (Object c : components) {
            Map<String, Object> comp = (Map<String, Object>) c;
            if (tile.componentId.equals(comp.get('id'))) {
                String newJson = SalesBriefRichTextBuilder.renderTile(tile.tileType, d);
                if (String.isBlank(newJson)) {
                    System.debug(LoggingLevel.WARN,
                        'SalesBrief: tile type ' + tile.tileType
                        + ' returned null from renderTile — skipping.');
                    return false;
                }
                Map<String, Object> props = (Map<String, Object>) comp.get('properties');
                if (props == null) {
                    props = new Map<String, Object>{ 'visualizationType' => 'RichText' };
                    comp.put('properties', props);
                }
                Map<String, Object> content = (Map<String, Object>) props.get('content');
                if (content == null) {
                    content = new Map<String, Object>();
                    props.put('content', content);
                }
                content.put('richTextContent', newJson);
                return true;
            }
        }
        return false;
    }

    // ── Failure alerting ─────────────────────────────────────────────────

    private void sendFailureAlert(String message, String quillJsonFallback,
            List<String> missingTiles, List<String> autoFixedFlexTables,
            List<String> unfixableFlexTables) {
        String body = '[Sales Brief Automation]\n\n' + message + '\n\n';
        if (missingTiles != null && !missingTiles.isEmpty()) {
            body += '── Missing tiles ──────────────────────\n';
            for (String t : missingTiles) body += '  • ' + t + '\n';
            body += '\nThese Rich Text components were configured in TILES but '
                + 'not found on the dashboard. Either the component was deleted, '
                + 'or the ID in TILES is stale. Update SalesBriefQueueable.TILES '
                + 'and redeploy.\n\n';
        }
        if (unfixableFlexTables != null && !unfixableFlexTables.isEmpty()) {
            body += '── FlexTables needing manual fix ──────────────────────\n';
            for (String t : unfixableFlexTables) body += '  • ' + t + '\n';
            body += '\nThese FlexTable components have empty tableColumns but '
                + 'their reportId is not in SalesBriefQueueable.FLEXTABLE_DEFAULTS. '
                + 'Either configure the component\'s columns in the dashboard UI '
                + '(open the component → select columns → Save), or add the '
                + 'reportId + default column list to FLEXTABLE_DEFAULTS and redeploy.\n\n';
        }
        if (autoFixedFlexTables != null && !autoFixedFlexTables.isEmpty()) {
            body += '── FlexTables auto-fixed this run ──────────────────────\n';
            for (String t : autoFixedFlexTables) body += '  • ' + t + '\n';
            body += '\nThese FlexTable components had empty columns; the Queueable '
                + 'populated defaults from FLEXTABLE_DEFAULTS so the PATCH would succeed. '
                + 'Review each in the dashboard UI and customize columns if the defaults '
                + 'are not what you want.\n\n';
        }
        if (String.isNotBlank(quillJsonFallback)) {
            body += '── JSON to paste manually ──────────────────────\n\n'
                + 'Go to: Sales Management Dashboard → Edit → click the '
                + 'Weekly Executive Brief Rich Text component → View source/edit '
                + 'HTML.\n\n'
                + 'Or ask Michael to set up the Salesforce_Self Named Credential '
                + 'so future runs update automatically.\n\n'
                + quillJsonFallback + '\n';
        }

        try {
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(ALERT_RECIPIENTS);
            email.setSubject('[Sales Brief Automation] ' + Date.today().format());
            email.setCharset('UTF-8');
            email.setPlainTextBody(body);
            email.setHtmlBody(buildHtmlBody(message, quillJsonFallback,
                missingTiles, autoFixedFlexTables, unfixableFlexTables));
            email.setSaveAsActivity(false);
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email }, false);
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'SalesBrief: alert email failed — '
                + ex.getMessage());
        }
    }

    private String buildHtmlBody(String message, String quillJsonFallback,
            List<String> missingTiles, List<String> autoFixedFlexTables,
            List<String> unfixableFlexTables) {
        String esc = escapeHtml(message);
        String html = '<!DOCTYPE html><html><head><meta charset="UTF-8"></head><body '
            + 'style="font-family:\'Helvetica Neue\',Arial,sans-serif;color:#1a1a1a;'
            + 'max-width:720px;">';
        html += '<h3 style="margin:0 0 12px 0;">Sales Brief Automation</h3>';
        html += '<p style="font-size:14px;line-height:1.5;">' + esc + '</p>';

        if (missingTiles != null && !missingTiles.isEmpty()) {
            html += '<h4 style="margin:20px 0 6px 0;">Missing tiles</h4>';
            html += '<ul style="font-size:13px;">';
            for (String t : missingTiles) html += '<li>' + escapeHtml(t) + '</li>';
            html += '</ul>';
        }

        if (unfixableFlexTables != null && !unfixableFlexTables.isEmpty()) {
            html += '<h4 style="margin:20px 0 6px 0;color:#c0392b;">'
                + 'FlexTables needing manual fix</h4>';
            html += '<ul style="font-size:13px;">';
            for (String t : unfixableFlexTables) html += '<li>' + escapeHtml(t) + '</li>';
            html += '</ul>';
        }

        if (autoFixedFlexTables != null && !autoFixedFlexTables.isEmpty()) {
            html += '<h4 style="margin:20px 0 6px 0;color:#d68910;">'
                + 'FlexTables auto-fixed this run</h4>';
            html += '<ul style="font-size:13px;">';
            for (String t : autoFixedFlexTables) html += '<li>' + escapeHtml(t) + '</li>';
            html += '</ul>';
        }

        if (String.isNotBlank(quillJsonFallback)) {
            html += '<hr style="border:none;border-top:1px solid #e0e0e0;margin:20px 0;">';
            html += '<p style="font-size:13px;color:#666;margin:0 0 8px 0;">'
                + 'Copy the JSON below and paste into the Weekly Executive Brief '
                + 'Rich Text component on the Sales Management Dashboard '
                + '(Edit → click the component → source/code view):</p>';
            html += '<pre style="background:#f7f7f7;padding:14px;border-radius:4px;'
                + 'font-family:Consolas,Monaco,monospace;font-size:12px;'
                + 'white-space:pre-wrap;word-break:break-all;">'
                + escapeHtml(quillJsonFallback)
                + '</pre>';
        }
        html += '</body></html>';
        return html;
    }

    private String escapeHtml(String s) {
        if (s == null) return '';
        return s.replace('&', '&amp;')
                .replace('<', '&lt;')
                .replace('>', '&gt;');
    }
}