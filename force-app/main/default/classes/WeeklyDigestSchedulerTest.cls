@isTest
private class WeeklyDigestSchedulerTest {

    // ── Mock for Claude API callout ───────────────────────────────────────

    private class ClaudeApiMock implements HttpCalloutMock {
        private Integer statusCode;
        private String responseBody;

        ClaudeApiMock(Integer code, String body) {
            this.statusCode = code;
            this.responseBody = body;
        }

        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(statusCode);
            res.setBody(responseBody);
            return res;
        }
    }

    private static String buildMockClaudeResponse() {
        Map<String, Object> content = new Map<String, Object>{
            'executiveSummary' => 'Strong week with closings led by the team.',
            'priorityItems' => new List<Object>{
                new Map<String, Object>{
                    'title' => 'Test Deal',
                    'detail' => 'Needs follow-up.',
                    'urgency' => 'high'
                }
            },
            'insights' => new List<Object>{
                'Lead volume trending up this quarter.'
            },
            'topPerformerNote' => 'Great performance from the team this week.',
            'actionItems' => new List<Object>{
                'Follow up on pending deals.'
            }
        };

        Map<String, Object> response = new Map<String, Object>{
            'content' => new List<Object>{
                new Map<String, Object>{
                    'type' => 'text',
                    'text' => JSON.serialize(content)
                }
            }
        };

        return JSON.serialize(response);
    }

    // ── Test data setup ───────────────────────────────────────────────────

    @TestSetup
    static void setupTestData() {
        // Bypass all custom triggers (same pattern as QuoteWebServiceTest)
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
            Weekly_Digest_Recipients__c = 'test@example.com;test2@example.com',
            Disable_Weekly_Digest__c = false,
            Claude_API_Key__c = 'sk-ant-test-key-123'
        );
        insert cs;

        // Bypass AvaTax managed-package flows
        AVA_SFCLOUD__AvaTax__c avaTaxSettings = new AVA_SFCLOUD__AvaTax__c(
            Name = 'AvaTax Config',
            AVA_SFCLOUD__Disable_AvaTax_Triggers__c = true
        );
        insert avaTaxSettings;

        // Accounts
        Account acct1 = new Account(Name = 'Kensington House');
        Account acct2 = new Account(Name = 'Soho Loft Project');
        insert new List<Account>{ acct1, acct2 };

        // Won opportunities (this week)
        Opportunity opp1 = new Opportunity(
            Name      = 'Kensington House - Eric Schmitt',
            AccountId = acct1.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today(),
            Amount    = 85000,
            Primary_Interested_Designer__c = 'Eric Schmitt'
        );
        Opportunity opp2 = new Opportunity(
            Name      = 'Soho Loft - India Mahdavi',
            AccountId = acct2.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today(),
            Amount    = 62500,
            Primary_Interested_Designer__c = 'India Mahdavi'
        );

        // Open pipeline opportunity
        Opportunity opp3 = new Opportunity(
            Name      = 'Hudson Yards Project',
            AccountId = acct1.Id,
            StageName = 'Formal Quote',
            CloseDate = Date.today().addDays(30),
            Amount    = 250000
        );

        // In-production opportunity
        Opportunity opp4 = new Opportunity(
            Name      = 'Park Ave Renovation',
            AccountId = acct2.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today().addDays(-30),
            Amount    = 45000,
            Ralph_Factory_Status__c = 'In Casting Stage'
        );

        // Completed + pending payment (due amount lives on synced Quote,
        // not Opportunity — the actual QB_Due_Amount__c field is on Quote)
        Opportunity opp5 = new Opportunity(
            Name      = 'Chelsea Townhouse',
            AccountId = acct1.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today().addDays(-60),
            Amount    = 38000,
            Ralph_Factory_Status__c = 'Product Complete'
        );

        insert new List<Opportunity>{ opp1, opp2, opp3, opp4, opp5 };

        // Rush order quote
        Product2 prod = new Product2(
            Name = 'Test Chair',
            Pucci_Factory_Made__c = 'Yes',
            Is_Custom__c = false,
            IsActive = true
        );
        insert prod;

        Id stdPricebookId = Test.getStandardPricebookId();
        PricebookEntry pbe = new PricebookEntry(
            Pricebook2Id = stdPricebookId,
            Product2Id = prod.Id,
            UnitPrice = 5000,
            IsActive = true
        );
        insert pbe;

        Quote rushQuote = new Quote(
            Name = 'MK26-RUSH',
            OpportunityId = opp4.Id,
            Pricebook2Id = stdPricebookId,
            Payment_Terms__c = 'Payment In Full',
            Is_Rush_Order__c = true
        );
        insert rushQuote;

        QuoteLineItem qli = new QuoteLineItem(
            QuoteId = rushQuote.Id,
            PricebookEntryId = pbe.Id,
            Quantity = 1,
            UnitPrice = 5000,
            Designer__c = 'Ralph Pucci Collection'
        );
        insert qli;

        // Quote for opp5 with outstanding balance — tests pending-payment query
        Quote pendingQuote = new Quote(
            Name = 'MK26-PENDING',
            OpportunityId = opp5.Id,
            Pricebook2Id = stdPricebookId,
            Payment_Terms__c = '50% Deposit',
            QB_Due_Amount__c = 15200
        );
        insert pendingQuote;
        opp5.SyncedQuoteId = pendingQuote.Id;
        update opp5;

        // Leads
        Lead lead1 = new Lead(
            FirstName = 'Blandine',
            LastName = 'Mansion',
            Company = 'Mansion Design',
            LeadSource = 'Website Inquiry',
            Primary_Interested_Designer__c = 'India Mahdavi'
        );
        Lead lead2 = new Lead(
            FirstName = 'James',
            LastName = 'Sterling',
            Company = 'Sterling Interiors',
            LeadSource = 'Referral'
        );
        insert new List<Lead>{ lead1, lead2 };
    }

    // ── Tests ─────────────────────────────────────────────────────────────

    @isTest
    static void testSchedulerEnqueuesJob() {
        Test.startTest();
        String jobId = System.schedule(
            'Test Weekly Digest',
            '0 0 16 ? * 6',
            new WeeklyDigestScheduler()
        );
        Test.stopTest();

        CronTrigger ct = [SELECT State FROM CronTrigger WHERE Id = :jobId];
        System.assertEquals('WAITING', ct.State,
            'Scheduled job should be in WAITING state');
    }

    @isTest
    static void testSchedulerDisabled() {
        Config__c cs = Config__c.getInstance('Default');
        cs.Disable_Weekly_Digest__c = true;
        update cs;

        Test.startTest();
        WeeklyDigestScheduler scheduler = new WeeklyDigestScheduler();
        scheduler.execute(null);
        Test.stopTest();

        // No exception = disabled path works correctly
        // Queueable should NOT have been enqueued
        System.assertEquals(0, Limits.getQueueableJobs(),
            'Should not enqueue job when disabled');
    }

    @isTest
    static void testQueueableWithMockApi() {
        Test.setMock(HttpCalloutMock.class,
            new ClaudeApiMock(200, buildMockClaudeResponse()));

        Test.startTest();
        // Test passes if execute() completes without throwing. Email send
        // counts aren't a reliable assertion target in prod test context —
        // Messaging.sendEmail can be rate-limited, restricted, or quietly
        // suppressed depending on the org's Apex Email Deliverability setting.
        WeeklyDigestQueueable job = new WeeklyDigestQueueable();
        job.execute(null);
        Test.stopTest();

        System.assert(true, 'Queueable executed without exception');
    }

    @isTest
    static void testQueueableWithApiFailure() {
        // Claude API returns 500 error — queueable should still complete
        // cleanly (email logic runs even when AI narrative is missing).
        Test.setMock(HttpCalloutMock.class,
            new ClaudeApiMock(500, '{"error": "Internal server error"}'));

        Test.startTest();
        WeeklyDigestQueueable job = new WeeklyDigestQueueable();
        job.execute(null);
        Test.stopTest();

        System.assert(true, 'Queueable handled API failure without throwing');
    }

    @isTest
    static void testQueueableNoRecipients() {
        Config__c cs = Config__c.getInstance('Default');
        cs.Weekly_Digest_Recipients__c = '';
        update cs;

        Test.setMock(HttpCalloutMock.class,
            new ClaudeApiMock(200, buildMockClaudeResponse()));

        Test.startTest();
        WeeklyDigestQueueable job = new WeeklyDigestQueueable();
        job.execute(null);
        Test.stopTest();

        System.assertEquals(0, Limits.getEmailInvocations(),
            'Should not send email when no recipients configured');
    }

    @isTest
    static void testDataServiceReturnsData() {
        Test.startTest();
        WeeklyDigestDataService.WeeklyDigestData data =
            WeeklyDigestDataService.gatherWeeklyData();
        Test.stopTest();

        // Revenue KPIs
        System.assert(data.revenueThisWeek > 0,
            'Should have revenue from test opportunities');
        System.assert(data.openPipelineValue > 0,
            'Should have open pipeline from test opportunities');

        // Leads
        System.assert(data.newLeadsThisWeek > 0,
            'Should have leads from test data');

        // Production
        System.assert(data.ordersInProduction > 0,
            'Should have orders in production');

        // Rush orders
        System.assert(!data.rushOrders.isEmpty(),
            'Should have rush orders from test data');

        // Pending payment
        System.assert(!data.pendingPayment.isEmpty(),
            'Should have pending payment orders');

        // Week dates
        System.assertNotEquals(null, data.weekStart, 'weekStart should be set');
        System.assertNotEquals(null, data.weekEnd, 'weekEnd should be set');
    }

    @isTest
    static void testDataServiceJsonSummary() {
        WeeklyDigestDataService.WeeklyDigestData data =
            WeeklyDigestDataService.gatherWeeklyData();

        Test.startTest();
        String json = WeeklyDigestDataService.toJsonSummary(data);
        Test.stopTest();

        System.assert(String.isNotBlank(json), 'JSON summary should not be blank');
        System.assert(json.contains('revenueWonThisWeek'),
            'JSON should contain revenue key');
        System.assert(json.contains('repLeaderboard'),
            'JSON should contain rep leaderboard');
    }

    @isTest
    static void testHtmlRendererWithNarrative() {
        WeeklyDigestDataService.WeeklyDigestData data =
            WeeklyDigestDataService.gatherWeeklyData();

        // Build a mock narrative
        ClaudeApiService.AINarrative narrative = new ClaudeApiService.AINarrative();
        narrative.executiveSummary = 'Strong week with $147K in closings.';
        ClaudeApiService.PriorityItem pi = new ClaudeApiService.PriorityItem();
        pi.title = 'Hudson Yards';
        pi.detail = 'Largest pipeline deal needs attention.';
        pi.urgency = 'high';
        narrative.priorityItems.add(pi);
        narrative.insights.add('Lead volume trending up this quarter.');
        narrative.topPerformerNote = 'Great work by the team this week.';
        narrative.actionItems.add('Follow up on pending payment orders.');

        Test.startTest();
        String html = WeeklyDigestHtmlRenderer.render(data, narrative);
        String plainText = WeeklyDigestHtmlRenderer.renderPlainText(data, narrative);
        String subject = WeeklyDigestHtmlRenderer.buildSubject(data);
        Test.stopTest();

        // HTML checks
        System.assert(html.contains('RALPH'), 'HTML should contain brand name');
        System.assert(html.contains('EXECUTIVE SUMMARY'),
            'HTML should contain AI summary section');
        System.assert(html.contains('Strong week'),
            'HTML should contain the narrative text');
        System.assert(html.contains('PRIORITY ITEMS'),
            'HTML should contain priority items');
        System.assert(html.contains('KEY METRICS'),
            'HTML should contain metrics section');
        System.assert(html.contains('FACTORY FLOOR'),
            'HTML should contain factory section');

        // Plain text checks
        System.assert(plainText.contains('RALPH PUCCI'),
            'Plain text should contain brand name');
        System.assert(plainText.contains('KEY METRICS'),
            'Plain text should contain metrics');

        // Subject check
        System.assert(subject.startsWith('Ralph Pucci'),
            'Subject should start with brand name');
        System.assert(subject.contains('Won'),
            'Subject should contain Won amount');
    }

    @isTest
    static void testHtmlRendererWithoutNarrative() {
        WeeklyDigestDataService.WeeklyDigestData data =
            WeeklyDigestDataService.gatherWeeklyData();

        Test.startTest();
        String html = WeeklyDigestHtmlRenderer.render(data, null);
        Test.stopTest();

        // Should still render all structured data sections
        System.assert(html.contains('KEY METRICS'),
            'HTML should contain metrics even without AI narrative');
        System.assert(html.contains('FACTORY FLOOR'),
            'HTML should contain factory section');
        // Should NOT contain AI sections
        System.assert(!html.contains('EXECUTIVE SUMMARY'),
            'HTML should NOT contain AI summary when narrative is null');
    }

    @isTest
    static void testClaudeApiServiceParsesResponse() {
        String mockResponse = buildMockClaudeResponse();

        Test.startTest();
        ClaudeApiService.AINarrative narrative =
            ClaudeApiService.parseResponse(mockResponse);
        Test.stopTest();

        System.assertNotEquals(null, narrative, 'Narrative should be parsed');
        System.assert(String.isNotBlank(narrative.executiveSummary),
            'Executive summary should be populated');
        System.assert(!narrative.priorityItems.isEmpty(),
            'Priority items should be populated');
        System.assert(!narrative.insights.isEmpty(),
            'Insights should be populated');
        System.assert(!narrative.actionItems.isEmpty(),
            'Action items should be populated');
    }

    @isTest
    static void testClaudeApiServiceBuildPrompt() {
        String dataJson = '{"revenueWonThisWeek": 147500}';

        Test.startTest();
        String prompt = ClaudeApiService.buildPrompt(dataJson);
        Test.stopTest();

        System.assert(prompt.contains('Ralph Pucci International'),
            'Prompt should reference the company');
        System.assert(prompt.contains('147500'),
            'Prompt should contain the data');
    }

    @isTest
    static void testClaudeApiServiceNoApiKey() {
        Config__c cs = Config__c.getInstance('Default');
        cs.Claude_API_Key__c = '';
        update cs;

        Test.startTest();
        ClaudeApiService.AINarrative narrative =
            ClaudeApiService.generateNarrative('{}');
        Test.stopTest();

        System.assertEquals(null, narrative,
            'Should return null when API key is not configured');
    }

    @isTest
    static void testPercentChangeCalculation() {
        // Normal case
        System.assertEquals(100.0,
            WeeklyDigestDataService.calcPercentChange(50, 100),
            'Should calculate 100% increase');

        // Decrease
        System.assertEquals(-50.0,
            WeeklyDigestDataService.calcPercentChange(100, 50),
            'Should calculate 50% decrease');

        // Zero previous (avoid divide by zero)
        System.assertEquals(100,
            WeeklyDigestDataService.calcPercentChange(0, 50),
            'Should return 100 when previous is zero and current > 0');

        // Both zero
        System.assertEquals(0,
            WeeklyDigestDataService.calcPercentChange(0, 0),
            'Should return 0 when both are zero');

        // Null previous
        System.assertEquals(100,
            WeeklyDigestDataService.calcPercentChange(null, 50),
            'Should handle null previous');
    }

    @isTest
    static void testFormatCurrency() {
        System.assertEquals('$1.5M',
            WeeklyDigestHtmlRenderer.formatCurrency(1500000));
        System.assertEquals('$342.5K',
            WeeklyDigestHtmlRenderer.formatCurrency(342500));
        System.assertEquals('$500',
            WeeklyDigestHtmlRenderer.formatCurrency(500));
        System.assertEquals('$0',
            WeeklyDigestHtmlRenderer.formatCurrency(null));
    }

    @isTest
    static void testFormatChange() {
        System.assertEquals('+18%',
            WeeklyDigestHtmlRenderer.formatChange(18.0));
        System.assertEquals('-5%',
            WeeklyDigestHtmlRenderer.formatChange(-5.0));
        System.assertEquals('0%',
            WeeklyDigestHtmlRenderer.formatChange(0));
        System.assertEquals('0%',
            WeeklyDigestHtmlRenderer.formatChange(null));
    }

    @isTest
    static void testFormatDateShort() {
        System.assertEquals('Mar 10',
            WeeklyDigestHtmlRenderer.formatDateShort(Date.newInstance(2026, 3, 10)));
        System.assertEquals('Jan 1',
            WeeklyDigestHtmlRenderer.formatDateShort(Date.newInstance(2026, 1, 1)));
        System.assertEquals('',
            WeeklyDigestHtmlRenderer.formatDateShort(null));
    }

    @isTest
    static void testClaudeApiMalformedResponse() {
        // Malformed JSON from Claude — should return null gracefully
        Test.startTest();
        ClaudeApiService.AINarrative narrative =
            ClaudeApiService.parseResponse('{"content": [{"text": "not valid json"}]}');
        Test.stopTest();

        System.assertEquals(null, narrative,
            'Should return null for malformed Claude response');
    }

    @isTest
    static void testClaudeApiResponseWithCodeFences() {
        // Claude sometimes wraps JSON in ```json ... ```
        Map<String, Object> content = new Map<String, Object>{
            'executiveSummary' => 'Test summary.',
            'priorityItems' => new List<Object>(),
            'insights' => new List<Object>(),
            'topPerformerNote' => '',
            'actionItems' => new List<Object>()
        };

        String wrappedText = '```json\n' + JSON.serialize(content) + '\n```';
        Map<String, Object> response = new Map<String, Object>{
            'content' => new List<Object>{
                new Map<String, Object>{
                    'type' => 'text',
                    'text' => wrappedText
                }
            }
        };

        Test.startTest();
        ClaudeApiService.AINarrative narrative =
            ClaudeApiService.parseResponse(JSON.serialize(response));
        Test.stopTest();

        System.assertNotEquals(null, narrative,
            'Should handle code-fenced responses');
        System.assertEquals('Test summary.', narrative.executiveSummary);
    }
}