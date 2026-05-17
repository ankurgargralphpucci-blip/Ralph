public class GetPOPDFByPONumberBatch implements Database.Batchable<String>, Database.AllowsCallouts, Database.Stateful {

    String accessToken;
    QuickBooks_Settings__c settings;
    @TestVisible private List<String> failureMessages = new List<String>();
     
         
    public Iterable<String> start(Database.BatchableContext bc) {
        if(test.isRunningtest()){
            settings = QuickBooks_Settings__c.getOrgDefaults();
        }
        // Collect unique PO numbers needing PDFs
        settings = QuickBooks_Settings__c.getOrgDefaults();

        Set<String> poNumbers = new Set<String>();
        for (AggregateResult ar : [
            SELECT QB_PO_Id__c po
            FROM QuoteLineItem
            WHERE QB_PO_Id__c != NULL AND PO_PDF_Created__c = false AND QuoteId != null
            GROUP BY QB_PO_Id__c
        ]) {
            poNumbers.add((String) ar.get('po'));
        }
        return poNumbers;
    }
    
    public void execute(Database.BatchableContext bc, List<String> scope) { 
        String poNumber = scope[0];
        
        try {
            if (settings == null) throw new AuthenticationException('QuickBooks_Settings__c not configured.');
            
            System.debug('@@execute'+poNumber);
            if (String.isBlank(accessToken)) {
                System.debug('@@accessToken'+accessToken);
                accessToken = getAccessToken(settings);
            }
            
            // Callout to QuickBooks for PDF
            String endpoint = settings.Base_Url__c + 'purchaseorder/' + poNumber + '/pdf?minorversion=73';
            
            HttpRequest req = new HttpRequest();
            req.setEndpoint(endpoint);
            req.setMethod('GET');
            req.setHeader('Authorization', 'Bearer ' + accessToken);
            req.setHeader('Accept', 'application/pdf');
            req.setTimeout(120000);
            
            HttpResponse res = new Http().send(req);
            if (res.getStatusCode() != 200) {
                throw new CalloutException('Failed to fetch PDF: ' + res.getBody());
            }
            
            Blob pdfBlob = res.getBodyAsBlob();
            
            // Get all QuoteLineItems for this PO that are unprocessed
            List<QuoteLineItem> qlis = [
                SELECT Id, QuoteId, Quote.Name
                FROM QuoteLineItem
                WHERE QB_PO_Id__c = :poNumber AND PO_PDF_Created__c = false
            ];
            
            if (qlis.isEmpty()) return;
            
            // Link file to the first related Quote (arbitrary choice)
            Id quoteId = qlis[0].QuoteId;
            String quoteName = qlis[0].Quote.Name;
            
            // Insert ContentVersion for the PDF
            ContentVersion cv = new ContentVersion();
            cv.Title = quoteName;
            cv.PathOnClient = quoteName + '.pdf';
            cv.VersionData = pdfBlob;
            insert cv;
            
            // Retrieve ContentDocumentId from the inserted ContentVersion
            Id contentDocId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :cv.Id].ContentDocumentId;
            
            // Link ContentDocument to the Quote
            ContentDocumentLink link = new ContentDocumentLink();
            link.ContentDocumentId = contentDocId;
            link.LinkedEntityId = quoteId;
            link.ShareType = 'V';
            link.Visibility = 'AllUsers';
            insert link;
            
            // Mark all related QuoteLineItems as processed
            for (QuoteLineItem qli : qlis) {
                qli.PO_PDF_Created__c = true;
            }
            update qlis;
            
        } catch (Exception e) {
            String msg = 'PO ' + poNumber + ': ' + e.getMessage();
            System.debug('Error processing ' + msg);
            failureMessages.add(msg);
        }
    }

    public void finish(Database.BatchableContext bc) {
        if (!failureMessages.isEmpty()) {
            sendFailureAlert();
        }
        system.debug('settings@@@'+settings);
        update settings;
    }

    @TestVisible
    private void sendFailureAlert() {
        try {
            Messaging.SingleEmailMessage msg = new Messaging.SingleEmailMessage();
            msg.setToAddresses(new String[]{
                'michael@ralphpucci.com',
                'shirley@ralphpucci.com'
            });
            msg.setSubject('QuickBooks PO PDF batch - ' + failureMessages.size() + ' failure(s)');
            String body = 'The Get Po PDF QB batch encountered the following errors during the most recent run:\n\n';
            for (String fm : failureMessages) {
                body += '- ' + fm + '\n';
            }
            body += '\nThese POs will be retried on the next batch run (every 30 minutes). If failures persist, check Apex Jobs > Job Details in Salesforce for the full error trace.';
            msg.setPlainTextBody(body);
            msg.setSaveAsActivity(false);
            Messaging.sendEmail(new Messaging.SingleEmailMessage[]{msg});
        } catch (Exception e) {
            System.debug('Failed to send PO PDF failure alert email: ' + e.getMessage());
        }
    }
    
    private String getAccessToken(QuickBooks_Settings__c settings) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(settings.Token_URL__c);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        
        String auth = EncodingUtil.base64Encode(
            Blob.valueOf(settings.Client_Id__c + ':' + settings.Client_Secrete__c)
        );
        req.setHeader('Authorization', 'Basic ' + auth);
        req.setBody('grant_type=refresh_token&refresh_token=' + 
                    EncodingUtil.urlEncode(settings.Refresh_Token__c, 'UTF-8'));
        
        HttpResponse res = new Http().send(req);
        if (res.getStatusCode() != 200) {
            throw new AuthenticationException('Token failed: ' + res.getBody());
        }
        
        Map<String, Object> json = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        String token = (String) json.get('access_token');
        
        // Update refresh token if available
        if (json.containsKey('refresh_token')) {
            settings.Refresh_Token__c = (String) json.get('refresh_token');
            settings.Refresh_Token_Updated_Time__c = System.now();
        }
        return token;
    }
    
    public class AuthenticationException extends Exception {}
}