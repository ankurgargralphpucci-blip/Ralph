/**
 * Calls the Anthropic Claude API to generate an AI narrative for the
 * weekly executive digest. Returns structured JSON with executive summary,
 * priority items, insights, and action items.
 *
 * Falls back gracefully if the API is unavailable — the email still sends
 * with structured data only (no narrative sections).
 */
public class ClaudeApiService {

    private static final String API_ENDPOINT = 'https://api.anthropic.com/v1/messages';
    private static final String API_VERSION = '2023-06-01';
    private static final String MODEL = 'claude-sonnet-4-6';
    private static final Integer MAX_TOKENS = 1500;
    private static final Integer TIMEOUT_MS = 30000;

    // ── AI narrative wrapper ──────────────────────────────────────────────

    public class AINarrative {
        public String executiveSummary;
        public List<PriorityItem> priorityItems;
        public List<String> insights;
        public String topPerformerNote;
        public List<String> actionItems;

        public AINarrative() {
            this.priorityItems = new List<PriorityItem>();
            this.insights = new List<String>();
            this.actionItems = new List<String>();
        }
    }

    public class PriorityItem {
        public String title;
        public String detail;
        public String urgency; // 'high', 'medium', 'low'
    }

    // ── Main entry point ──────────────────────────────────────────────────

    /**
     * Calls Claude API with the weekly data and returns an AI-generated
     * narrative. Returns null if the API call fails for any reason.
     */
    public static AINarrative generateNarrative(String dataJson) {
        String apiKey = getApiKey();
        if (String.isBlank(apiKey)) {
            System.debug(LoggingLevel.WARN,
                'WeeklyDigest: Claude API key not configured — skipping AI narrative');
            return null;
        }

        try {
            HttpRequest req = new HttpRequest();
            req.setEndpoint(API_ENDPOINT);
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setHeader('anthropic-version', API_VERSION);
            req.setHeader('x-api-key', apiKey);
            req.setTimeout(TIMEOUT_MS);
            req.setBody(buildRequestBody(dataJson));

            HttpResponse res = new Http().send(req);

            if (res.getStatusCode() == 200) {
                return parseResponse(res.getBody());
            } else {
                System.debug(LoggingLevel.ERROR,
                    'WeeklyDigest: Claude API returned ' + res.getStatusCode()
                    + ': ' + res.getBody());
                return null;
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'WeeklyDigest: Claude API call failed — ' + ex.getMessage());
            return null;
        }
    }

    // ── Request builder ───────────────────────────────────────────────────

    @TestVisible
    private static String buildRequestBody(String dataJson) {
        String prompt = buildPrompt(dataJson);

        Map<String, Object> requestBody = new Map<String, Object>{
            'model' => MODEL,
            'max_tokens' => MAX_TOKENS,
            'messages' => new List<Object>{
                new Map<String, Object>{
                    'role' => 'user',
                    'content' => prompt
                }
            }
        };

        return JSON.serialize(requestBody);
    }

    @TestVisible
    private static String buildPrompt(String dataJson) {
        return
            'You are the executive analyst for Ralph Pucci International, a world-class '
            + 'luxury furniture company and art gallery with showrooms in New York, Miami, '
            + 'and Los Angeles. Write a weekly executive brief for the CEO and management team.\n\n'
            + 'Tone: Sophisticated, precise, direct. No fluff. Think gallery exhibition catalog, '
            + 'not corporate newsletter.\n\n'
            + 'IMPORTANT: Return ONLY valid JSON (no markdown, no code fences) with these keys:\n'
            + '- "executiveSummary": 2-3 sentences capturing the week in one breath. Lead with the most '
            + 'important number or trend.\n'
            + '- "priorityItems": array of objects with "title" (short label), "detail" (one sentence), '
            + 'and "urgency" ("high", "medium", or "low"). Flag big deals that need attention, '
            + 'at-risk opportunities, unusual patterns. Max 4 items.\n'
            + '- "insights": array of 2-4 short observations about trends, comparisons, or anomalies. '
            + 'Compare to averages when available.\n'
            + '- "topPerformerNote": 1 sentence celebrating the top sales rep if any deals were closed.\n'
            + '- "actionItems": array of 2-4 specific things that need attention next week.\n\n'
            + 'If revenue or leads are zero this week, acknowledge the quiet week but still provide '
            + 'pipeline and production insights.\n\n'
            + 'DATA FOR THIS WEEK:\n'
            + dataJson;
    }

    // ── Response parser ───────────────────────────────────────────────────

    @TestVisible
    private static AINarrative parseResponse(String responseBody) {
        try {
            Map<String, Object> response =
                (Map<String, Object>) JSON.deserializeUntyped(responseBody);

            List<Object> content = (List<Object>) response.get('content');
            if (content == null || content.isEmpty()) return null;

            Map<String, Object> firstBlock = (Map<String, Object>) content[0];
            String text = (String) firstBlock.get('text');
            if (String.isBlank(text)) return null;

            // Strip any markdown code fences the model might add
            text = text.trim();
            if (text.startsWith('```')) {
                text = text.substringAfter('\n');
                if (text.endsWith('```')) {
                    text = text.substringBeforeLast('```');
                }
                text = text.trim();
            }

            Map<String, Object> parsed =
                (Map<String, Object>) JSON.deserializeUntyped(text);

            AINarrative narrative = new AINarrative();

            narrative.executiveSummary = (String) parsed.get('executiveSummary');
            narrative.topPerformerNote = (String) parsed.get('topPerformerNote');

            // Priority items
            List<Object> items = (List<Object>) parsed.get('priorityItems');
            if (items != null) {
                for (Object item : items) {
                    Map<String, Object> itemMap = (Map<String, Object>) item;
                    PriorityItem pi = new PriorityItem();
                    pi.title = (String) itemMap.get('title');
                    pi.detail = (String) itemMap.get('detail');
                    pi.urgency = (String) itemMap.get('urgency');
                    narrative.priorityItems.add(pi);
                }
            }

            // Insights
            List<Object> insightsList = (List<Object>) parsed.get('insights');
            if (insightsList != null) {
                for (Object insight : insightsList) {
                    narrative.insights.add((String) insight);
                }
            }

            // Action items
            List<Object> actionsList = (List<Object>) parsed.get('actionItems');
            if (actionsList != null) {
                for (Object action : actionsList) {
                    narrative.actionItems.add((String) action);
                }
            }

            return narrative;

        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'WeeklyDigest: Failed to parse Claude response — ' + ex.getMessage());
            return null;
        }
    }

    // ── Generic text completion ───────────────────────────────────────────

    /**
     * Send a free-form prompt to Claude and return plain text.
     * Returns null on any failure (missing key, HTTP error, parse error).
     * Use this when you need prose rather than the structured JSON
     * narrative that generateNarrative() produces.
     */
    public static String generateText(String prompt) {
        String apiKey = getApiKey();
        if (String.isBlank(apiKey)) {
            System.debug(LoggingLevel.WARN,
                'Claude: API key not configured — skipping text generation');
            return null;
        }

        try {
            HttpRequest req = new HttpRequest();
            req.setEndpoint(API_ENDPOINT);
            req.setMethod('POST');
            req.setHeader('Content-Type', 'application/json');
            req.setHeader('anthropic-version', API_VERSION);
            req.setHeader('x-api-key', apiKey);
            req.setTimeout(TIMEOUT_MS);

            Map<String, Object> body = new Map<String, Object>{
                'model' => MODEL,
                'max_tokens' => 400,
                'messages' => new List<Object>{
                    new Map<String, Object>{
                        'role' => 'user',
                        'content' => prompt
                    }
                }
            };
            req.setBody(JSON.serialize(body));

            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() == 200) {
                Map<String, Object> response =
                    (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                List<Object> content = (List<Object>) response.get('content');
                if (content != null && !content.isEmpty()) {
                    Map<String, Object> firstBlock = (Map<String, Object>) content[0];
                    String text = (String) firstBlock.get('text');
                    return text != null ? text.trim() : null;
                }
            } else {
                System.debug(LoggingLevel.ERROR,
                    'Claude generateText returned ' + res.getStatusCode()
                    + ': ' + res.getBody());
            }
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR,
                'Claude generateText failed — ' + ex.getMessage());
        }
        return null;
    }

    // ── API key helper ────────────────────────────────────────────────────

    @TestVisible
    private static String getApiKey() {
        Config__c config = Config__c.getInstance('Default');
        if (config != null && String.isNotBlank(config.Claude_API_Key__c)) {
            return config.Claude_API_Key__c;
        }
        return null;
    }
}