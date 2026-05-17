@RestResource(urlMapping='/quoteDetails/*')
global with sharing class QuoteWebService {

    // Mode constants — selects which QLIs to include in the response.
    // Passed as the `mode` URL query parameter.
    //   'pucci' (default) — factory-made QLIs except Designer = 'David Weeks'
    //   'dw'              — only QLIs where Designer = 'David Weeks'
    //   'all'             — all factory-made QLIs regardless of designer
    private static final String MODE_PUCCI = 'pucci';
    private static final String MODE_DW    = 'dw';
    private static final String MODE_ALL   = 'all';

    // ── GET: Fetch quote details for the production sheet ────
    // Called by Google Sheet when a quote number is entered or re-synced.
    // Returns product description, salesperson, status, quantity,
    // product image, and salesperson email.
    @HttpGet
    global static void getQuoteDetails() {
        RestRequest req = RestContext.request;
        RestResponse response = RestContext.response;
        response.addHeader('Content-Type', 'application/json');

        // URL-decode the path parameter — Apex returns the raw URI segment,
        // so quote names with spaces or special chars arrive here as %20/etc.
        // Without decoding, SOQL `WHERE Name = :quoteName` fails to match
        // any stored Name with real spaces (e.g., "CK1545 BK Interior Design").
        String quoteName = EncodingUtil.urlDecode(
            req.requestURI.substringAfterLast('/'), 'UTF-8');
        String mode = resolveMode(req);

        // Route to the auto-populate endpoint if requested
        if (quoteName == 'newWonQuotes') {
            getNewWonQuotes(response, mode);
            return;
        }

        Map<String, Object> result = new Map<String, Object>();

        try {
            System.debug('@@quoteName' + quoteName);

            List<Quote> quoteRecords = [
                SELECT Id, QuoteNumber, Name, Status, QB_Due_Amount__c,
                       Is_Rush_Order__c,
                       Opportunity.Owner.Name, Opportunity.Owner.Email,
                       Opportunity.CloseDate, Opportunity.Ralph_Factory_Status__c,
                       Opportunity.DW_Factory_Status__c,
                       Opportunity.StageName, Opportunity.IsWon,
                       (SELECT Id, TotalPrice, Description, Quantity, Designer__c,
                               Finishes_Text__c, Factory_Made__c, Ships_From_Stock__c,
                               Notes__c,
                               UL_For_Product__c, UL_For_Product__r.Name,
                               Product2.Is_Custom__c,
                               Product2.Name, Product2.Designer__c,
                               Product2.Description_Title__c,
                               Product2.Description_Data__c,
                               Product2.Description_Dimensions__c,
                               Product2.Product_Image_URL__c,
                               Product2.Pucci_Factory_Made__c,
                               Product2.Is_UL_Listing__c
                        FROM QuoteLineItems)
                FROM Quote
                WHERE Name = :quoteName OR QuoteNumber = :quoteName
                LIMIT 1
            ];

            if (!quoteRecords.isEmpty()) {
                Quote quoteRecord = quoteRecords[0];

                // Accept any won opportunity stage. The original check was too
                // narrow — it only allowed "Closed/ Won (Deposit Received)" and
                // rejected orders that had legitimately progressed past deposit
                // (Final Payment Made, Picked Up & Shipped, etc.), causing
                // Re-sync All Orders to wipe Order Details for in-progress rows.
                if (quoteRecord.Opportunity.IsWon == true) {
                    result = buildQuoteResponse(quoteRecord, mode);
                    response.statusCode = 200;
                } else {
                    // Return proper HTTP status so the Apps Script caller doesn't
                    // mistake the error text for a valid product description.
                    result.put('error', 'Opportunity is not yet Closed/Won');
                    result.put('stage', quoteRecord.Opportunity.StageName);
                    response.statusCode = 409;  // Conflict — resource exists but wrong state
                }
            } else {
                result.put('error', 'No quote found with name "' + quoteName + '"');
                response.statusCode = 404;
            }
        } catch (Exception ex) {
            response.statusCode = 500;
            result.put('QuoteNumber', quoteName);
            result.put('error', ex.getMessage());
        }

        response.responseBody = Blob.valueOf(JSON.serialize(result));
    }

    // Reads the `mode` URL query parameter. Defaults to MODE_PUCCI so the
    // existing Pucci Apps Script (which doesn't pass mode) gets the new
    // DW-excluding behavior automatically. DW sheet must pass mode=dw.
    private static String resolveMode(RestRequest req) {
        String mode = null;
        if (req.params != null) {
            mode = req.params.get('mode');
        }
        if (String.isBlank(mode)) return MODE_PUCCI;
        mode = mode.toLowerCase();
        if (mode == MODE_DW || mode == MODE_ALL) return mode;
        return MODE_PUCCI;
    }

    // ── GET: Return newly won quotes not yet on the production sheet ──
    // Called by Google Sheet on a timer to auto-populate new orders.
    // Returns quotes where the opportunity is Closed/Won but the
    // factory status has not yet been set. `mode` routes to the right
    // sheet: pucci mode (default) excludes quotes whose factory-made
    // QLIs are all DW; dw mode includes only quotes with at least one
    // DW QLI.
    private static void getNewWonQuotes(RestResponse response, String mode) {
        List<Map<String, Object>> results = new List<Map<String, Object>>();

        try {
            // Status-field filter + inner QLI filter both depend on mode.
            // Pucci mode uses Ralph_Factory_Status__c = null and requires a
            // non-DW factory-made QLI. DW mode uses DW_Factory_Status__c = null
            // and requires a DW QLI (Factory_Made flag still required for
            // transition — DW pieces are factory-made).
            String statusField = (mode == MODE_DW)
                ? 'DW_Factory_Status__c' : 'Ralph_Factory_Status__c';

            String qliFilter;
            if (mode == MODE_DW) {
                qliFilter =
                    '(Designer__c = \'David Weeks\') ' +
                    'AND (Factory_Made__c = \'Yes\' OR Product2.Pucci_Factory_Made__c = \'Yes\') ' +
                    'AND Ships_From_Stock__c != true';
            } else if (mode == MODE_ALL) {
                qliFilter =
                    '(Factory_Made__c = \'Yes\' OR Product2.Pucci_Factory_Made__c = \'Yes\') ' +
                    'AND Ships_From_Stock__c != true';
            } else {
                // MODE_PUCCI — exclude DW pieces so they don't leak to the factory sheet
                qliFilter =
                    '(Designer__c != \'David Weeks\' OR Designer__c = null) ' +
                    'AND (Factory_Made__c = \'Yes\' OR Product2.Pucci_Factory_Made__c = \'Yes\') ' +
                    'AND Ships_From_Stock__c != true';
            }

            String soql =
                'SELECT Id, QuoteNumber, Name, Status, QB_Due_Amount__c, ' +
                '       Is_Rush_Order__c, ' +
                '       Opportunity.Owner.Name, Opportunity.Owner.Email, ' +
                '       Opportunity.CloseDate, Opportunity.Ralph_Factory_Status__c, ' +
                '       Opportunity.DW_Factory_Status__c, Opportunity.StageName, ' +
                '       (SELECT Id, TotalPrice, Description, Quantity, Designer__c, ' +
                '               Finishes_Text__c, Factory_Made__c, Ships_From_Stock__c, ' +
                '               Notes__c, ' +
                '               UL_For_Product__c, UL_For_Product__r.Name, ' +
                '               Product2.Is_Custom__c, ' +
                '               Product2.Name, Product2.Designer__c, ' +
                '               Product2.Description_Title__c, ' +
                '               Product2.Description_Data__c, ' +
                '               Product2.Description_Dimensions__c, ' +
                '               Product2.Product_Image_URL__c, ' +
                '               Product2.Pucci_Factory_Made__c, ' +
                '               Product2.Is_UL_Listing__c ' +
                '        FROM QuoteLineItems) ' +
                'FROM Quote ' +
                'WHERE Opportunity.StageName = \'Closed/ Won (Deposit Received)\' ' +
                '  AND Opportunity.' + statusField + ' = null ' +
                '  AND Opportunity.CloseDate >= LAST_N_DAYS:90 ' +
                '  AND Id IN (SELECT QuoteId FROM QuoteLineItem WHERE ' + qliFilter + ') ' +
                'ORDER BY Opportunity.CloseDate DESC ' +
                'LIMIT 50';

            List<Quote> wonQuotes = Database.query(soql);

            for (Quote q : wonQuotes) {
                if (!q.QuoteLineItems.isEmpty()) {
                    Map<String, Object> quoteResult = buildQuoteResponse(q, mode);
                    quoteResult.put('Quote Name', q.Name);
                    results.add(quoteResult);
                }
            }

            response.statusCode = 200;
        } catch (Exception ex) {
            response.statusCode = 400;
            Map<String, Object> errorResult = new Map<String, Object>();
            errorResult.put('error', ex.getMessage());
            results.add(errorResult);
        }

        response.responseBody = Blob.valueOf(JSON.serialize(results));
    }

    // ── Shared helper: build the response map for a single quote ──
    private static Map<String, Object> buildQuoteResponse(Quote quoteRecord, String mode) {
        Map<String, Object> result = new Map<String, Object>();

        String description = '';
        Integer quantity = 0;
        List<String> allImageUrls = new List<String>();

        for (QuoteLineItem item : quoteRecord.QuoteLineItems) {

            // Filter applied in code (was previously in the SOQL WHERE clause).
            // We pull all QuoteLineItems now so that UL Listing rows can reference
            // their parent artist piece by Id, but we still only EMIT factory-made
            // non-stock items to the sheet — existing behavior unchanged.
            Boolean isFactoryMade = (item.Factory_Made__c == 'Yes'
                                     || item.Product2.Pucci_Factory_Made__c == 'Yes');
            Boolean isStock = (item.Ships_From_Stock__c == true);
            if (!isFactoryMade || isStock) {
                continue;
            }

            // Designer filter — routes QLIs to the right sheet.
            //   MODE_PUCCI: skip DW pieces (they belong on the DW sheet)
            //   MODE_DW:    skip non-DW pieces (they belong on the Pucci sheet)
            //   MODE_ALL:   no designer filter (legacy / reporting)
            Boolean isDW = (item.Designer__c == 'David Weeks');
            if (mode == MODE_PUCCI && isDW) continue;
            if (mode == MODE_DW && !isDW) continue;

            // UL Listing detection — prefer the structured Is_UL_Listing__c flag,
            // fall back to the legacy Product2.Name string match for products
            // that haven't been tagged yet.
            Boolean isUL = (item.Product2.Is_UL_Listing__c == true)
                           || (item.Product2.Name != null
                               && item.Product2.Name.containsIgnoreCase('UL Listing'));

            // When this line item is linked to a parent artist piece via
            // UL_For_Product__c, prepend a "UL Listing for <product name>"
            // header so the factory team knows which piece this UL paperwork
            // covers. Phrasing mirrors the Quote PDF for consistency.
            //
            // The presence of UL_For_Product__c is itself the UL signal —
            // the field's lookup filter prevents pointing it at anything
            // other than a non-UL piece, and the validation rule requires
            // it on Is_UL_Listing products. We don't gate on Product2 flags
            // because salespeople also build UL lines using $0 custom-category
            // products (e.g., Product2.Name = "Wall Lighting") where the
            // Is_UL_Listing__c flag and the Name-based fallback would both
            // miss.
            if (item.UL_For_Product__c != null
                && item.UL_For_Product__r != null
                && String.isNotBlank(item.UL_For_Product__r.Name)) {
                description += 'UL Listing for ' + item.UL_For_Product__r.Name + '\n';
            }

            // Line item description takes priority (custom pieces, salesperson overrides)
            // Falls back to Product2 structured fields for standard products
            if (String.isNotBlank(item.Description)) {
                // Category name as title line (bolded by sheet formatting)
                // then custom description as detail (regular weight)
                description += item.Product2.Name + '\n';
                if (String.isNotBlank(item.Notes__c)) {
                    description += 'ORDER NOTE: ' + item.Notes__c + '\n';
                }
                description += item.Description + '\n';
            } else if (String.isNotBlank(item.Product2.Description_Title__c)) {
                description += item.Product2.Description_Title__c + '\n';
                if (String.isNotBlank(item.Notes__c)) {
                    description += 'ORDER NOTE: ' + item.Notes__c + '\n';
                }
                if (String.isNotBlank(item.Product2.Description_Data__c)) {
                    // Strip pricing info — factory doesn't need dollar amounts
                    description += stripPricing(item.Product2.Description_Data__c) + '\n';
                }
            } else {
                description += item.Product2.Name + '\n';
                if (String.isNotBlank(item.Notes__c)) {
                    description += 'ORDER NOTE: ' + item.Notes__c + '\n';
                }
            }

            if (String.isNotBlank(item.Finishes_Text__c)) {
                description += item.Finishes_Text__c + '\n';
            }

            // Dedup: some Product2 records have dimensions/lighting/weight info
            // in BOTH Description_Data__c and Description_Dimensions__c (legacy
            // data drift). Skip appending if the same text already appears in
            // what we've built so far.
            if (String.isNotBlank(item.Product2.Description_Dimensions__c)) {
                String dims = item.Product2.Description_Dimensions__c.trim();
                if (!description.contains(dims)) {
                    description += dims + '\n';
                }
            }

            // Category products (Designer = 'Custom') are always custom pieces
            if (item.Product2.Is_Custom__c || item.Product2.Designer__c == 'Custom') {
                description += 'Custom: Yes\n';
            } else {
                description += 'Custom: No\n';
            }

            if (item.Quantity != null) {
                quantity += Integer.valueOf(item.Quantity);
                description += 'Quantity: ' + Integer.valueOf(item.Quantity) + '\n';
            }

            // Collect all unique product images
            if (String.isNotBlank(item.Product2.Product_Image_URL__c)
                && !allImageUrls.contains(item.Product2.Product_Image_URL__c)) {
                allImageUrls.add(item.Product2.Product_Image_URL__c);
            }

            description += '\n';
        }

        if (description.endsWith('\n\n')) {
            description = description.removeEnd('\n\n');
        }
        if (String.isBlank(description)) {
            description = 'No factory-made products were found on this quote.';
        }

        result.put('QuoteNumber', quoteRecord.QuoteNumber);
        result.put('Salesforce Id', quoteRecord.Id);
        result.put('Product Description', description);
        result.put('Sales Person', quoteRecord.Opportunity.Owner.Name);
        result.put('Sales Person Email', quoteRecord.Opportunity.Owner.Email);
        // Return the relevant factory status for this mode. Pucci mode =
        // Ralph status (unchanged behavior). DW mode = DW status.
        String statusValue = (mode == MODE_DW)
            ? quoteRecord.Opportunity.DW_Factory_Status__c
            : quoteRecord.Opportunity.Ralph_Factory_Status__c;
        result.put('Status', statusValue);
        result.put('Quantity', quantity);
        result.put('Date Order Received', quoteRecord.Opportunity.CloseDate);
        result.put('QB Due Amount', quoteRecord.QB_Due_Amount__c);
        result.put('Rush Order', quoteRecord.Is_Rush_Order__c == true);

        // Primary image (backward compatible)
        if (!allImageUrls.isEmpty()) {
            result.put('Product Image', allImageUrls[0]);
            // Additional images for multi-product orders
            if (allImageUrls.size() > 1) {
                List<String> additionalImages = new List<String>();
                for (Integer i = 1; i < allImageUrls.size(); i++) {
                    additionalImages.add(allImageUrls[i]);
                }
                result.put('Additional Images', additionalImages);
            }
        }

        return result;
    }

    // ── Helper: strip dollar amounts from description text ───
    // Removes patterns like "$250", "$1,500", "$1,500.00"
    // so the factory doesn't see pricing info in their description.
    @TestVisible
    private static String stripPricing(String text) {
        if (String.isBlank(text)) return text;
        return text.replaceAll('\\$[\\d,]+(\\.[\\d]{1,2})?', '')
                   .replaceAll('\\s{2,}', ' ')
                   .trim();
    }

    // ── POST: Update production stage from the Google Sheet ──
    // Called when a production sheet changes the stage dropdown.
    // Updates either Ralph_Factory_Status__c or DW_Factory_Status__c
    // on the Opportunity based on the optional fieldName parameter
    // (defaults to Ralph_Factory_Status__c for backward compatibility).
    // Sends email notifications at key milestones (Pucci: In Casting
    // Stage / Product Complete; DW: Complete only — Apps Script
    // handles the DW Order Acknowledged ping to Ryan client-side).
    @HttpPost
    global static void updateQuoteStatus() {
        RestResponse response = RestContext.response;
        response.addHeader('Content-Type', 'application/json');

        try {
            RestRequest req = RestContext.request;
            Map<String, Object> params =
                (Map<String, Object>) JSON.deserializeUntyped(req.requestBody.toString());
            String quoteName = (String) params.get('quoteName');
            String status    = (String) params.get('status');
            String fieldName = (String) params.get('fieldName');

            // Default to Pucci field for backward compatibility
            if (String.isBlank(fieldName)) {
                fieldName = 'Ralph_Factory_Status__c';
            }

            // Allowlist — prevent arbitrary field updates via the endpoint
            Set<String> allowedFields = new Set<String>{
                'Ralph_Factory_Status__c',
                'DW_Factory_Status__c'
            };
            if (!allowedFields.contains(fieldName)) {
                response.statusCode = 400;
                response.responseBody = Blob.valueOf('{"error": "Invalid fieldName"}');
                return;
            }

            Quote quoteRecord = [
                SELECT Id, Name, Status, QuoteNumber,
                       Opportunity.Owner.Name, Opportunity.Owner.Email,
                       OpportunityId
                FROM Quote
                WHERE Name = :quoteName OR QuoteNumber = :quoteName
                LIMIT 1
            ];

            if (quoteRecord.OpportunityId != null) {
                Opportunity existing = [
                    SELECT Id, Production_Start_Date__c,
                           Product_Complete_Date__c, Shipped_Date__c,
                           DW_Production_Start_Date__c,
                           Fulfillment_Status__c
                    FROM Opportunity
                    WHERE Id = :quoteRecord.OpportunityId
                    LIMIT 1
                ];

                Opportunity opportunity = new Opportunity();
                opportunity.Id = quoteRecord.OpportunityId;
                opportunity.put(fieldName, status);

                // Milestone stages + triggers differ per factory path
                Set<String> completionStages;
                String shippedStage;
                String completeNotificationStage;

                if (fieldName == 'DW_Factory_Status__c') {
                    completionStages = new Set<String>{
                        'Complete', 'Packed', 'Shipped'
                    };
                    shippedStage = 'Shipped';
                    completeNotificationStage = 'Complete';
                } else {
                    completionStages = new Set<String>{
                        'Product Complete', 'Quality Control',
                        'Awaiting Pick Up', 'Picked Up And Shipped'
                    };
                    shippedStage = 'Picked Up And Shipped';
                    completeNotificationStage = 'Product Complete';
                }

                // Production start — semantics differ per factory path:
                //   Pucci: shared Production_Start_Date__c on first stage set (stage 1 is production-y)
                //   DW: DW_Production_Start_Date__c on first hit of 'Fabrication' (stages 1-3 are admin/procurement)
                if (fieldName == 'DW_Factory_Status__c') {
                    if (existing.DW_Production_Start_Date__c == null && status == 'Fabrication') {
                        opportunity.DW_Production_Start_Date__c = Date.today();
                    }
                } else {
                    if (existing.Production_Start_Date__c == null) {
                        opportunity.Production_Start_Date__c = Date.today();
                    }
                }

                // Product complete + Shipped — shared across both factory paths
                if (existing.Product_Complete_Date__c == null
                    && completionStages.contains(status)) {
                    opportunity.Product_Complete_Date__c = Date.today();
                }
                if (existing.Shipped_Date__c == null && status == shippedStage) {
                    opportunity.Shipped_Date__c = Date.today();
                }

                // Auto-mirror factory shipping → Fulfillment_Status__c
                // Skip if already at Shipped or Delivered (never downgrade)
                if (status == shippedStage
                    && existing.Fulfillment_Status__c != 'Shipped'
                    && existing.Fulfillment_Status__c != 'Delivered') {
                    opportunity.Fulfillment_Status__c = 'Shipped';
                }

                // Auto-mirror factory completion → Fulfillment_Status__c
                // Only advance from earlier stages; never downgrade
                Set<String> earlierStages = new Set<String>{
                    null, '', 'Deposit Received', 'PO Sent', 'In Production'
                };
                if (status == completeNotificationStage
                    && earlierStages.contains(existing.Fulfillment_Status__c)) {
                    opportunity.Fulfillment_Status__c = 'Product Complete';
                }

                update opportunity;

                // Pucci-only: "In Casting Stage" triggers the accounting ping
                if (fieldName == 'Ralph_Factory_Status__c' && status == 'In Casting Stage') {
                    sendQuoteNotification(quoteRecord, true);
                }
                // Both paths: completion triggers salesperson payment-status email
                if (status == completeNotificationStage) {
                    sendQuoteNotification(quoteRecord, false);
                }
            }

            response.responseBody = Blob.valueOf('{"message": "Status updated successfully"}');
            response.statusCode = 200;

        } catch (Exception ex) {
            response.statusCode = 400;
            response.responseBody = Blob.valueOf('{"error": "Failed to update Quote status"}');
            System.debug('@@Ex' + ex.getStackTraceString());
        }
    }

    // ── Email notifications at key production milestones ─────
    public static void sendQuoteNotification(Quote quoteRecord, Boolean isInCasting) {

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();

        Config__c config = Config__c.getInstance('Default');

        List<String> toAddresses = new List<String>();
        toAddresses.add(quoteRecord.Opportunity.Owner.Email);

        EmailTemplate template = null;
        if (isInCasting) {
            template = [SELECT Id, Subject, htmlValue
                        FROM EmailTemplate
                        WHERE DeveloperName = 'Lead_In_Casting_Notification' LIMIT 1];
            if (config.Lead_In_Casting_Notification_Emails__c != null) {
                toAddresses.addAll(config.Lead_In_Casting_Notification_Emails__c.split(';'));
            }
        } else {
            template = [SELECT Id, Subject, htmlValue
                        FROM EmailTemplate
                        WHERE DeveloperName = 'Lead_Complete_Notification' LIMIT 1];
            if (config.Lead_Complete_Notification_Emails__c != null) {
                toAddresses.addAll(config.Lead_Complete_Notification_Emails__c.split(';'));
            }
        }

        System.debug('@@toAddresses' + toAddresses);
        email.setToAddresses(toAddresses);

        String subject = template.Subject;
        subject = subject.replace('{!Quote.Name}', quoteRecord.Name);
        subject = subject.replace('{!User.Name}', quoteRecord.Opportunity.Owner.Name);
        String body = template.HtmlValue.replace('{!Quote.Name}', quoteRecord.Name);
        body = body.replace('{!User.Name}', quoteRecord.Opportunity.Owner.Name);

        email.setTargetObjectId(quoteRecord.Opportunity.OwnerId);
        email.setSubject(subject);
        email.setHtmlBody(body);
        email.setUseSignature(true);
        email.setSaveAsActivity(false);

        Messaging.sendEmail(new Messaging.SingleEmailMessage[] { email });
    }
}