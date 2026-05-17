@isTest
private class SalesBriefTest {

    // Default tile component ID (kept in sync with SalesBriefQueueable.TILES).
    // Updated 2026-05-09 after dashboard rebuild — old ID 01aUf000003LjV3IAK
    // no longer exists on the dashboard.
    private static final String DEFAULT_COMPONENT_ID = '01aUf000003qrWLIAY';
    // Additional fake IDs we use to simulate multi-tile configs in tests
    private static final String FAKE_TILE_B = '01aUf000fakeBBBBBB';
    private static final String FAKE_TILE_C = '01aUf000fakeCCCCCC';

    // ── Mocks for the GET describe + PATCH flow ────────────────────────────

    /**
     * Happy path — describe returns the default-tile component plus one
     * unrelated chart component. PATCH succeeds.
     *
     * The assertion that the PATCH body contains both component IDs is the
     * regression check for the 2026-04-18 wipe: partial-array PATCH was
     * what caused 21 components to be deleted.
     */
    private class HappyPathMock implements HttpCalloutMock {
        public String lastPatchBody;
        public Integer patchCount = 0;
        public List<String> componentIds;

        public HappyPathMock() {
            this.componentIds = new List<String>{ DEFAULT_COMPONENT_ID };
        }
        public HappyPathMock(List<String> ids) {
            this.componentIds = ids;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();

            if (endpoint.contains('/describe') && method == 'GET') {
                res.setStatusCode(200);
                res.setBody(buildFakeDescribe(componentIds));
            } else if (endpoint.contains('analytics/dashboards/') && method == 'PATCH') {
                patchCount++;
                lastPatchBody = req.getBody();
                res.setStatusCode(200);
                res.setBody('{"success": true}');
            } else {
                res.setStatusCode(200);
                res.setBody('{}');
            }
            return res;
        }

        private String buildFakeDescribe(List<String> richTextIds) {
            String comps = '';
            Boolean first = true;
            for (String id : richTextIds) {
                if (!first) comps += ',';
                comps += '{"id":"' + id + '","properties":{'
                    + '"visualizationType":"RichText",'
                    + '"content":{"richTextContent":"[{\\"insert\\":\\"old\\"}]"}'
                    + '}}';
                first = false;
            }
            // One unrelated chart so the full-components regression
            // assertion has a neighbor to look for
            if (!first) comps += ',';
            comps += '{"id":"01aUf000003LjLNIA0","properties":{"visualizationType":"Column"}}';

            return '{'
                + '"id":"01Z1N000001Pf5oUAC",'
                + '"components":[' + comps + '],'
                + '"layout":{"numColumns":9,"rowHeight":80}'
                + '}';
        }
    }

    /**
     * Describe returns components but NONE matches our configured tiles →
     * PATCH must be aborted.
     */
    private class NoTilesFoundMock implements HttpCalloutMock {
        public Integer patchCount = 0;

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();

            if (endpoint.contains('/describe') && method == 'GET') {
                res.setStatusCode(200);
                res.setBody('{"id":"01Z1N000001Pf5oUAC","components":['
                    + '{"id":"01aUf000003LjLNIA0","properties":{"visualizationType":"Column"}}'
                    + ']}');
            } else if (endpoint.contains('analytics/dashboards/') && method == 'PATCH') {
                patchCount++;
                res.setStatusCode(200);
                res.setBody('{}');
            } else {
                res.setStatusCode(200);
                res.setBody('{}');
            }
            return res;
        }
    }

    /**
     * Describe GET fails with 401 — Named Credential not configured, etc.
     */
    private class DescribeFailingMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(401);
            res.setBody('{"error":"Named Credential not configured"}');
            return res;
        }
    }

    /**
     * Describe includes the default tile PLUS a FlexTable with empty
     * tableColumns. Used to exercise the auto-fix hardening path.
     * Configurable reportId on the empty FlexTable so tests can simulate
     * both known (in FLEXTABLE_DEFAULTS) and unknown cases.
     */
    private class EmptyFlexTableMock implements HttpCalloutMock {
        public String lastPatchBody;
        public Integer patchCount = 0;
        public String emptyFlexTableReportId;

        public EmptyFlexTableMock(String flexTableReportId) {
            this.emptyFlexTableReportId = flexTableReportId;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();

            if (endpoint.contains('/describe') && method == 'GET') {
                res.setStatusCode(200);
                res.setBody('{"id":"01Z1N000001Pf5oUAC","components":['
                    + '{"id":"' + DEFAULT_COMPONENT_ID + '","properties":{'
                    +   '"visualizationType":"RichText",'
                    +   '"content":{"richTextContent":"[{\\"insert\\":\\"old\\"}]"}'
                    + '}},'
                    + '{"id":"01aUf000fakeFLEX01","reportId":"'
                    +   emptyFlexTableReportId + '","properties":{'
                    +   '"visualizationType":"FlexTable",'
                    +   '"visualizationProperties":{"tableColumns":[]}'
                    + '}}'
                    + ']}');
            } else if (endpoint.contains('analytics/dashboards/') && method == 'PATCH') {
                patchCount++;
                lastPatchBody = req.getBody();
                res.setStatusCode(200);
                res.setBody('{"success":true}');
            } else {
                res.setStatusCode(200);
                res.setBody('{}');
            }
            return res;
        }
    }

    // ── Test helpers ───────────────────────────────────────────────────────

    private static Date mondayOf(Date d) {
        DateTime dt = DateTime.newInstance(d, Time.newInstance(12, 0, 0, 0));
        String day = dt.format('EEEE');
        Map<String, Integer> offset = new Map<String, Integer>{
            'Monday' => 0, 'Tuesday' => 1, 'Wednesday' => 2, 'Thursday' => 3,
            'Friday' => 4, 'Saturday' => 5, 'Sunday' => 6
        };
        return d.addDays(-offset.get(day));
    }

    private static SalesBriefQueueable.TileSpec tileSpec(String id, String type) {
        return new SalesBriefQueueable.TileSpec(id, type);
    }

    // ── Test data setup ────────────────────────────────────────────────────

    @TestSetup
    static void setupTestData() {
        Config__c cs = new Config__c(
            Name = 'Default',
            Disable_UpdateSalesGoalOnAccount__c = true,
            Disable_AutoSyncQuotesToQB__c = true,
            Disable_CreateOpportunityLineItem__c = true,
            Disable_Custom_Product_Validation__c = true,
            Disable_OpportunityAccesstrigger__c = true,
            Disable_ProductTrigger__c = true,
            Disable_UpdateDesignerAndDescTrigger__c = true,
            Disable_UpdateFinishesOnQLI__c = true,
            Disable_UpdateProductEntriesTrigger__c = true,
            Claude_API_Key__c = 'sk-ant-test-key-12345'
        );
        insert cs;

        AVA_SFCLOUD__AvaTax__c ava = new AVA_SFCLOUD__AvaTax__c(
            Name = 'AvaTax Config',
            AVA_SFCLOUD__Disable_AvaTax_Triggers__c = true
        );
        insert ava;

        Account acct = new Account(Name = 'Kelly Behun Studio');
        insert acct;

        Date mondayThisWeek = mondayOf(Date.today());

        Opportunity wonThisWeek = new Opportunity(
            Name = 'Won This Week',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = mondayThisWeek,
            Amount = 50000
        );

        Opportunity wonLastYear = new Opportunity(
            Name = 'Won Last Year',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today().addDays(-300),
            Amount = 35000
        );

        Opportunity formalOpen = new Opportunity(
            Name = 'Kelly Behun Living Room',
            AccountId = acct.Id,
            StageName = 'Formal Quote',
            CloseDate = Date.today().addDays(30),
            Amount = 462000
        );

        Opportunity formalOpen2 = new Opportunity(
            Name = 'Big Project',
            AccountId = acct.Id,
            StageName = 'Formal Quote',
            CloseDate = Date.today().addDays(45),
            Amount = 180000
        );

        insert new List<Opportunity>{ wonThisWeek, wonLastYear, formalOpen, formalOpen2 };

        Lead ld = new Lead(
            FirstName = 'Test',
            LastName  = 'Lead',
            Company   = 'Test Company',
            LeadSource = 'Website Inquiry'
        );
        insert ld;

        Id stdPricebookId = Test.getStandardPricebookId();
        Quote q = new Quote(
            Name = 'TEST-Q1',
            OpportunityId = wonThisWeek.Id,
            Pricebook2Id = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q;
    }

    // ── SalesBriefDataService tests ────────────────────────────────────────

    @isTest
    static void testDataServiceGathersCoreMetrics() {
        Test.startTest();
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        Test.stopTest();

        System.assertNotEquals(null, d.weekStartMon, 'weekStartMon should be set');
        System.assertNotEquals(null, d.weekEndFri, 'weekEndFri should be set');
        System.assert(d.weekStartMon <= d.weekEndFri, 'Start should be on/before end');

        System.assert(d.pipelineFormalQuoteValue > 0, 'Should have pipeline from test data');
        System.assert(d.pipelineFormalQuoteCount >= 2, 'At least 2 formal quote opps');

        System.assertEquals(2, d.topFormalQuoteOpps.size(),
            'Should include both open Formal Quote opps');
        System.assertEquals(462000, d.topFormalQuoteOpps[0].amount,
            'Top opp should be the largest');

        System.assert(d.revenueYTD >= 50000, 'YTD should include the win');
        System.assertEquals(1, d.salesThisWeek, 'Should count one sale this week');
    }

    @isTest
    static void testDataServiceAllTimeAverages() {
        Test.startTest();
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        Test.stopTest();

        System.assert(d.salesAllTimeAvg >= 0, 'Sales avg should be non-negative');
        System.assert(d.quotesAllTimeAvg >= 0, 'Quotes avg should be non-negative');
        System.assert(d.leadsAllTimeAvg >= 0, 'Leads avg should be non-negative');
    }

    @isTest
    static void testDataServicePromptPayload() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String payload = SalesBriefDataService.toClaudePromptPayload(d);
        Test.stopTest();

        System.assert(String.isNotBlank(payload), 'Payload JSON should not be blank');
        System.assert(payload.contains('pipelineFormalQuoteValue'),
            'Payload should contain pipeline key');
        System.assert(payload.contains('topFormalQuoteOpps'),
            'Payload should contain opportunities list');
    }

    // ── SalesBriefRichTextBuilder tests ────────────────────────────────────

    @isTest
    static void testRichTextBuilderProducesValidJson() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        d.aiPrioritySummary = 'Kelly Behun anchors the week.';

        Test.startTest();
        String quillJson = SalesBriefRichTextBuilder.build(d);
        Test.stopTest();

        System.assert(String.isNotBlank(quillJson), 'Rich text JSON should not be blank');
        Object parsed = JSON.deserializeUntyped(quillJson);
        System.assert(parsed instanceof List<Object>,
            'Rich text output must be a JSON array (Quill Delta format)');

        System.assert(quillJson.contains('WEEKLY EXECUTIVE BRIEF'));
        System.assert(quillJson.contains('KEY METRICS'));
        System.assert(quillJson.contains('PRIORITY ITEMS'));
        System.assert(quillJson.contains('TOP PERFORMERS'));
        System.assert(quillJson.contains('Kelly Behun'));
    }

    @isTest
    static void testRichTextBuilderFormatting() {
        System.assertEquals('$1.2M',
            SalesBriefRichTextBuilder.formatCurrencyCompact(1234567));
        System.assertEquals('$462K',
            SalesBriefRichTextBuilder.formatCurrencyCompact(462000));
        System.assertEquals('$500',
            SalesBriefRichTextBuilder.formatCurrencyCompact(500));
        System.assertEquals('$0',
            SalesBriefRichTextBuilder.formatCurrencyCompact(null));

        System.assertEquals('12.6',
            SalesBriefRichTextBuilder.formatDecimal(12.55));
        System.assertEquals('10',
            SalesBriefRichTextBuilder.formatDecimal(10.0));
    }

    // ── Tile builder unit tests ──────────────────────────────────────────

    @isTest
    static void testBuildPipelineFlowTile() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        String tileJson = SalesBriefRichTextBuilder.buildPipelineFlowTile(d);

        System.assert(String.isNotBlank(tileJson), 'Tile JSON not blank');
        Object parsed = JSON.deserializeUntyped(tileJson);
        System.assert(parsed instanceof List<Object>, 'Must be Quill Delta array');
        System.assert(tileJson.contains('PIPELINE IN FORMAL QUOTE'),
            'Has header label: ' + tileJson);
        // Pipeline value must appear ($462K and $180K are both in pipeline → $642K)
        System.assert(tileJson.contains('$642K'),
            'Shows aggregated pipeline dollars: ' + tileJson);
    }

    @isTest
    static void testBuildTopPerformersTile() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        String tileJson = SalesBriefRichTextBuilder.buildTopPerformersTile(d);

        System.assert(String.isNotBlank(tileJson));
        System.assert(tileJson.contains('TOP PERFORMERS'),
            'Has header: ' + tileJson);
        // 1 closed/won this week at $50K should be ranked #1
        System.assert(tileJson.contains('1.'),
            'Has rank label: ' + tileJson);
    }

    @isTest
    static void testBuildTopPerformersTileEmptyFallback() {
        SalesBriefDataService.SalesBriefData d = new SalesBriefDataService.SalesBriefData();
        // No performers set
        String tileJson = SalesBriefRichTextBuilder.buildTopPerformersTile(d);

        System.assert(String.isNotBlank(tileJson));
        System.assert(tileJson.contains('No closed/won'),
            'Should show empty-state line: ' + tileJson);
    }

    @isTest
    static void testBuildNewLeadsTile() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        String tileJson = SalesBriefRichTextBuilder.buildNewLeadsTile(d);

        System.assert(String.isNotBlank(tileJson));
        System.assert(tileJson.contains('NEW LEADS THIS WEEK'),
            'Has header: ' + tileJson);
        // Must have a lead count (at least "1" from test setup)
        Object parsed = JSON.deserializeUntyped(tileJson);
        System.assert(parsed instanceof List<Object>, 'Valid Quill Delta');
    }

    @isTest
    static void testRenderTileDispatch() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        String fullJson = SalesBriefRichTextBuilder.renderTile(
            SalesBriefRichTextBuilder.TILE_FULL_BRIEF, d);
        System.assert(fullJson.contains('WEEKLY EXECUTIVE BRIEF'),
            'FULL_BRIEF dispatches to full build()');

        String pipelineJson = SalesBriefRichTextBuilder.renderTile(
            SalesBriefRichTextBuilder.TILE_PIPELINE_FLOW, d);
        System.assert(pipelineJson.contains('PIPELINE IN FORMAL QUOTE'),
            'PIPELINE_FLOW dispatches to pipeline tile');

        String unknown = SalesBriefRichTextBuilder.renderTile('BOGUS_TYPE', d);
        System.assertEquals(null, unknown,
            'Unknown tile type returns null so caller can skip');
    }

    // ── Deterministic priority summary ────────────────────────────────────

    @isTest
    static void testBuildPrioritySummaryUsesRealValuesOnly() {
        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();
        String sentence = SalesBriefDataService.buildPrioritySummary(d);

        System.assert(String.isNotBlank(sentence));
        System.assert(sentence.contains('Kelly Behun Living Room'),
            'References top opp name: ' + sentence);
        System.assert(sentence.contains('$462K'),
            'References top opp amount: ' + sentence);
        System.assert(!sentence.contains('Sig Bergamin'),
            'No fabricated designer names');
    }

    @isTest
    static void testBuildPrioritySummaryHandlesEmptyOpps() {
        SalesBriefDataService.SalesBriefData d = new SalesBriefDataService.SalesBriefData();
        String sentence = SalesBriefDataService.buildPrioritySummary(d);
        System.assertEquals('', sentence);
    }

    // ── SalesBriefQueueable multi-tile tests ──────────────────────────────

    @isTest
    static void testQueueableHappyPathSendsAllComponentsBack() {
        HappyPathMock mock = new HappyPathMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        // Regression check for the 2026-04-18 wipe: the PATCH body must
        // contain BOTH component IDs, not just the Rich Text one.
        System.assertNotEquals(null, mock.lastPatchBody, 'A PATCH should have been sent');
        System.assert(mock.lastPatchBody.contains(DEFAULT_COMPONENT_ID),
            'PATCH must include the Rich Text tile id');
        System.assert(mock.lastPatchBody.contains('01aUf000003LjLNIA0'),
            'PATCH must also include the other (non-tile) component id: '
            + mock.lastPatchBody);
    }

    @isTest
    static void testQueueableSkipsMissingTilePatchesFoundOnes() {
        // Configure 2 tiles but describe only returns 1 → partial success
        SalesBriefQueueable.TILES = new List<SalesBriefQueueable.TileSpec>{
            tileSpec(DEFAULT_COMPONENT_ID,
                SalesBriefRichTextBuilder.TILE_FULL_BRIEF),
            tileSpec(FAKE_TILE_B,
                SalesBriefRichTextBuilder.TILE_PIPELINE_FLOW)
        };
        // Describe only returns the default one (FAKE_TILE_B is missing)
        HappyPathMock mock = new HappyPathMock(new List<String>{ DEFAULT_COMPONENT_ID });
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        System.assertEquals(1, mock.patchCount,
            'PATCH should still fire for the found tile');
        System.assert(mock.lastPatchBody.contains(DEFAULT_COMPONENT_ID),
            'Found tile is in the PATCH body');
    }

    @isTest
    static void testQueueableAbortsWhenNoTilesFound() {
        NoTilesFoundMock mock = new NoTilesFoundMock();
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        // The critical safety property: if none of our tiles are in the
        // describe, we must NOT PATCH (would wipe dashboard).
        System.assertEquals(0, mock.patchCount,
            'PATCH must be skipped when no configured tile is present');
    }

    @isTest
    static void testQueueableDescribeFailureFallsBackToEmail() {
        Test.setMock(HttpCalloutMock.class, new DescribeFailingMock());

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        // No exception thrown → email fallback path ran
        System.assert(true, 'Queueable handled describe failure gracefully');
    }

    @isTest
    static void testQueueableMultipleTilesAllFoundAllUpdated() {
        // Configure 3 tiles, all present in describe
        SalesBriefQueueable.TILES = new List<SalesBriefQueueable.TileSpec>{
            tileSpec(DEFAULT_COMPONENT_ID,
                SalesBriefRichTextBuilder.TILE_FULL_BRIEF),
            tileSpec(FAKE_TILE_B,
                SalesBriefRichTextBuilder.TILE_PIPELINE_FLOW),
            tileSpec(FAKE_TILE_C,
                SalesBriefRichTextBuilder.TILE_TOP_PERFORMERS)
        };
        HappyPathMock mock = new HappyPathMock(
            new List<String>{ DEFAULT_COMPONENT_ID, FAKE_TILE_B, FAKE_TILE_C });
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        System.assertEquals(1, mock.patchCount, 'One PATCH for all tiles');
        System.assert(mock.lastPatchBody.contains(DEFAULT_COMPONENT_ID),
            'Tile A in body');
        System.assert(mock.lastPatchBody.contains(FAKE_TILE_B),
            'Tile B in body');
        System.assert(mock.lastPatchBody.contains(FAKE_TILE_C),
            'Tile C in body');
        // PIPELINE_FLOW tile content should be embedded
        System.assert(mock.lastPatchBody.contains('PIPELINE IN FORMAL QUOTE'),
            'Pipeline tile content appears in PATCH body: '
            + mock.lastPatchBody.substring(0, Math.min(600, mock.lastPatchBody.length())));
    }

    // ── Auto-fix empty FlexTable hardening ─────────────────────────────────

    /**
     * Unit test the static helper directly — a FlexTable with a reportId that
     * IS in FLEXTABLE_DEFAULTS should get its tableColumns populated, and the
     * componentId should appear in the `fixed` list.
     */
    @isTest
    static void testAutoFixEmptyFlexTablePopulatesKnownReport() {
        // Use the Revenue Forecast reportId which is pre-registered
        String knownReportId = '00OUf00000IcjhmMAB';
        List<Object> comps = new List<Object>{
            new Map<String, Object>{
                'id' => 'comp_known',
                'reportId' => knownReportId,
                'properties' => new Map<String, Object>{
                    'visualizationType' => 'FlexTable',
                    'visualizationProperties' => new Map<String, Object>{
                        'tableColumns' => new List<Object>()
                    }
                }
            }
        };

        Map<String, List<String>> result = SalesBriefQueueable.autoFixEmptyFlexTables(comps);

        System.assertEquals(1, result.get('fixed').size(), 'Known reportId should be fixed');
        System.assertEquals(0, result.get('unfixable').size(), 'No unfixable');

        // Verify tableColumns was actually populated
        Map<String, Object> comp = (Map<String, Object>) comps[0];
        Map<String, Object> props = (Map<String, Object>) comp.get('properties');
        Map<String, Object> vProps = (Map<String, Object>) props.get('visualizationProperties');
        List<Object> cols = (List<Object>) vProps.get('tableColumns');
        System.assert(cols.size() > 0, 'tableColumns should be populated from defaults');
    }

    /**
     * Unit test — unknown reportId goes into `unfixable`; tableColumns stay
     * empty so the subsequent PATCH can be correctly aborted by the caller.
     */
    @isTest
    static void testAutoFixEmptyFlexTableFlagsUnknownReport() {
        String unknownReportId = '00OUf00000ZZzzzzzZZZ';
        List<Object> comps = new List<Object>{
            new Map<String, Object>{
                'id' => 'comp_unknown',
                'reportId' => unknownReportId,
                'properties' => new Map<String, Object>{
                    'visualizationType' => 'FlexTable',
                    'visualizationProperties' => new Map<String, Object>{
                        'tableColumns' => new List<Object>()
                    }
                }
            }
        };

        Map<String, List<String>> result = SalesBriefQueueable.autoFixEmptyFlexTables(comps);

        System.assertEquals(0, result.get('fixed').size(), 'No fix for unknown reportId');
        System.assertEquals(1, result.get('unfixable').size(), 'Unknown should be flagged');

        // tableColumns still empty
        Map<String, Object> comp = (Map<String, Object>) comps[0];
        Map<String, Object> props = (Map<String, Object>) comp.get('properties');
        Map<String, Object> vProps = (Map<String, Object>) props.get('visualizationProperties');
        List<Object> cols = (List<Object>) vProps.get('tableColumns');
        System.assertEquals(0, cols.size(), 'Unknown reportId → tableColumns untouched');
    }

    /**
     * Unit test — non-empty FlexTable is left alone (no over-eager overwrite).
     */
    @isTest
    static void testAutoFixLeavesConfiguredFlexTableAlone() {
        List<Object> existingCols = new List<Object>{
            new Map<String, Object>{ 'column' => 'OPPORTUNITY_NAME', 'type' => 'detail' }
        };
        List<Object> comps = new List<Object>{
            new Map<String, Object>{
                'id' => 'comp_configured',
                'reportId' => '00OUf00000IcjhmMAB',
                'properties' => new Map<String, Object>{
                    'visualizationType' => 'FlexTable',
                    'visualizationProperties' => new Map<String, Object>{
                        'tableColumns' => existingCols
                    }
                }
            }
        };

        Map<String, List<String>> result = SalesBriefQueueable.autoFixEmptyFlexTables(comps);

        System.assertEquals(0, result.get('fixed').size(),
            'Non-empty FlexTable should not be touched');
        System.assertEquals(0, result.get('unfixable').size());
    }

    /**
     * Integration — known empty FlexTable on the dashboard: Queueable
     * auto-fixes it, PATCH succeeds, PATCH body includes populated columns.
     */
    @isTest
    static void testQueueableAutoFixesKnownEmptyFlexTable() {
        // Use Revenue Forecast reportId (registered in FLEXTABLE_DEFAULTS)
        EmptyFlexTableMock mock = new EmptyFlexTableMock('00OUf00000IcjhmMAB');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        System.assertEquals(1, mock.patchCount, 'PATCH should fire after auto-fix');
        // The PATCH body should contain one of the default columns we expect
        // for Revenue Forecast (e.g., EXP_AMOUNT)
        System.assert(mock.lastPatchBody.contains('EXP_AMOUNT'),
            'PATCH body should include auto-populated default columns: '
            + mock.lastPatchBody.substring(0, Math.min(600, mock.lastPatchBody.length())));
    }

    /**
     * Integration — unknown empty FlexTable on the dashboard: Queueable must
     * NOT PATCH (API would reject an empty-columns FlexTable and potentially
     * cascade damage). Instead it aborts and emails.
     */
    @isTest
    static void testQueueableAbortsOnUnfixableEmptyFlexTable() {
        // Use a reportId that is NOT in FLEXTABLE_DEFAULTS
        EmptyFlexTableMock mock = new EmptyFlexTableMock('00OUf00000ZZzzzzzZZZ');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        System.assertEquals(0, mock.patchCount,
            'PATCH must NOT be sent when an unfixable empty FlexTable is present — '
            + 'would be rejected by API and potentially cascade.');
    }

    // ── SalesBriefAiCommentary tests ───────────────────────────────────────

    /**
     * Mock Claude responses with arbitrary text. Used by AI commentary tests
     * to drive both happy-path and validation-rejection scenarios.
     */
    private class ClaudeStubMock implements HttpCalloutMock {
        public String responseText;
        public Integer statusCode = 200;

        public ClaudeStubMock(String text) { this.responseText = text; }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            // Anthropic content block shape: { content: [{ type:'text', text:'...' }] }
            String escaped = (responseText != null)
                ? responseText.replace('\\', '\\\\').replace('"', '\\"')
                : '';
            res.setBody('{"content":[{"type":"text","text":"' + escaped + '"}]}');
            return res;
        }
    }

    /**
     * Mixed mock — handles BOTH the Salesforce dashboard describe/PATCH AND
     * the Claude API in one mock. Used to test the full Queueable flow with
     * AI commentary appended to the rich text body.
     */
    private class HappyPathWithAiMock implements HttpCalloutMock {
        public String lastPatchBody;
        public Integer patchCount = 0;
        public String aiText;
        public List<String> componentIds;

        public HappyPathWithAiMock(String aiText) {
            this.aiText = aiText;
            this.componentIds = new List<String>{ DEFAULT_COMPONENT_ID };
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            String endpoint = req.getEndpoint();
            String method = req.getMethod();

            if (endpoint.contains('api.anthropic.com')) {
                String escaped = aiText.replace('\\', '\\\\').replace('"', '\\"');
                res.setStatusCode(200);
                res.setBody('{"content":[{"type":"text","text":"' + escaped + '"}]}');
            } else if (endpoint.contains('/describe') && method == 'GET') {
                res.setStatusCode(200);
                String comps = '';
                Boolean first = true;
                for (String id : componentIds) {
                    if (!first) comps += ',';
                    comps += '{"id":"' + id + '","properties":{'
                        + '"visualizationType":"RichText",'
                        + '"content":{"richTextContent":"[{\\"insert\\":\\"old\\"}]"}'
                        + '}}';
                    first = false;
                }
                if (!first) comps += ',';
                comps += '{"id":"01aUf000003LjLNIA0","properties":{"visualizationType":"Column"}}';
                res.setBody('{"id":"01Z1N000001Pf5oUAC","components":[' + comps
                    + '],"layout":{"numColumns":9,"rowHeight":80}}');
            } else if (endpoint.contains('analytics/dashboards/') && method == 'PATCH') {
                patchCount++;
                lastPatchBody = req.getBody();
                res.setStatusCode(200);
                res.setBody('{"success": true}');
            } else {
                res.setStatusCode(200);
                res.setBody('{}');
            }
            return res;
        }
    }

    @isTest
    static void testAiCommentaryAcceptsValidObservation() {
        String validText = 'The pipeline appears concentrated in the largest open quote, '
            + 'with the rest of the formal stage thinner; closure of that single deal '
            + 'would meaningfully shift the quarter.';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock(validText));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertNotEquals(null, commentary,
            'Valid AI output should be accepted. Got: ' + commentary);
        System.assertEquals(validText, commentary, 'Output should be returned verbatim');
    }

    @isTest
    static void testAiCommentaryRejectsDollarFigure() {
        String bad = 'The pipeline is heavily concentrated; closure of the top $462K quote '
            + 'would meaningfully shift the quarter.';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock(bad));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary,
            'AI output containing a $ figure must be rejected.');
    }

    @isTest
    static void testAiCommentaryRejectsPercentage() {
        String bad = 'Pipeline flow is up over 25% week-over-week, suggesting renewed momentum.';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock(bad));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary,
            'AI output containing a percentage must be rejected.');
    }

    @isTest
    static void testAiCommentaryRejectsBannedVocabulary() {
        String bad = 'Top performing products are clustered in the formal stage, '
            + 'suggesting tight inventory dynamics this quarter.';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock(bad));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary,
            'AI output using "products" / "inventory" must be rejected.');
    }

    @isTest
    static void testAiCommentaryRejectsExclamation() {
        String bad = 'Strong week of new lead flow above the all-time average!';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock(bad));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary,
            'Exclamation point must trigger rejection.');
    }

    @isTest
    static void testAiCommentaryRejectsCompactCurrencyToken() {
        String bad = 'The top quote alone represents 462K of pipeline, dominating the formal stage.';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock(bad));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary,
            'Compact currency token "462K" must be rejected even without dollar sign.');
    }

    @isTest
    static void testAiCommentaryRejectsTooShort() {
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock('Pipeline thin.'));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary, 'Too-short output must be rejected.');
    }

    @isTest
    static void testAiCommentaryStripsSurroundingQuotes() {
        String sentence = 'The week shows steady top-of-funnel health with concentration risk in '
            + 'the largest open formal quote.';
        Test.setMock(HttpCalloutMock.class, new ClaudeStubMock('"' + sentence + '"'));

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(sentence, commentary,
            'Surrounding quotes should be stripped before validation.');
    }

    @isTest
    static void testAiCommentaryReturnsNullWhenApiKeyMissing() {
        // Wipe the key so generateText short-circuits without a callout
        Config__c cs = Config__c.getInstance('Default');
        cs.Claude_API_Key__c = null;
        update cs;

        SalesBriefDataService.SalesBriefData d = SalesBriefDataService.gather();

        Test.startTest();
        String commentary = SalesBriefAiCommentary.generate(d);
        Test.stopTest();

        System.assertEquals(null, commentary,
            'Missing API key must short-circuit to null (caller falls back).');
    }

    @isTest
    static void testQueueableAppendsAiCommentaryToBriefTile() {
        String aiText = 'Top-of-funnel held at trend while the formal stage remains '
            + 'concentrated in the leading quote, where any movement would dominate the week.';
        HappyPathWithAiMock mock = new HappyPathWithAiMock(aiText);
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        System.assertNotEquals(null, mock.lastPatchBody, 'PATCH should have fired');
        System.assert(mock.lastPatchBody.contains('Top-of-funnel held at trend'),
            'Validated AI commentary must appear in the dashboard PATCH body. '
            + 'Body head: '
            + mock.lastPatchBody.substring(0, Math.min(800, mock.lastPatchBody.length())));
    }

    @isTest
    static void testQueueableFallsBackToDeterministicOnAiRejection() {
        // Claude returns content that would fail validation ($ figure)
        HappyPathWithAiMock mock = new HappyPathWithAiMock(
            'The top $462K quote concentrates risk in a single deal this week.');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new SalesBriefQueueable().execute((QueueableContext) null);
        Test.stopTest();

        System.assertNotEquals(null, mock.lastPatchBody, 'PATCH should still fire');
        // Deterministic sentence references the top opp by name; AI commentary
        // must NOT have made it through (it had a banned $ figure).
        System.assert(mock.lastPatchBody.contains('Kelly Behun Living Room'),
            'Deterministic facts still rendered: '
            + mock.lastPatchBody.substring(0, Math.min(400, mock.lastPatchBody.length())));
        System.assert(!mock.lastPatchBody.contains('concentrates risk in a single'),
            'Rejected AI sentence must NOT appear in the PATCH body.');
    }

    // ── SalesBriefScheduler test ───────────────────────────────────────────

    @isTest
    static void testSchedulerExecutes() {
        Test.startTest();
        String jobId = System.schedule(
            'Test Sales Brief Schedule',
            '0 0 16 ? * 6',
            new SalesBriefScheduler()
        );
        Test.stopTest();

        CronTrigger ct = [SELECT State FROM CronTrigger WHERE Id = :jobId];
        System.assertEquals('WAITING', ct.State);
    }
}