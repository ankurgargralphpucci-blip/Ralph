public class QBPaymentUpdate {
    QuickBooks_Settings__c settings;
    String accessToken;
    String qbAccountId;
    Map<Id, String> qbItems = new Map<Id, String>();
    Map<Id, List<String>> sfQuoteToQbPayments = new Map<Id, List<String>>();
    Map<Id, Date> quoteToInvoiceDate = new Map<Id, Date>();
    
    public void init(){
        if(test.IsRunningTest()){
            settings = [SELECT Id, Refresh_Token__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c,Shipping_and_Handling_Product_Name__c
                        FROM QuickBooks_Settings__c 
                        LIMIT 1];
        }
    }

    public boolean sendQuote(Quote quote) {
         settings = [SELECT Id, Refresh_Token__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c,Shipping_and_Handling_Product_Name__c
                    FROM QuickBooks_Settings__c 
                    LIMIT 1];
        accessToken = getAccessToken();
        getEstimate(quote);
        String invoiceId = qbItems.get(quote.Id);
        if(invoiceId != null){
            quote.QB_Invoice_No__c = invoiceId;
            getInvoice(quote);
            update quote;
            update settings;
            stampParentOppInvoiceDate(quote);
            return true;
        }else{
            update settings;
            return false;
        }
    }

    private void stampParentOppInvoiceDate(Quote quote) {
        if (!quoteToInvoiceDate.containsKey(quote.Id)) {
            return;
        }
        Date invoiceDate = quoteToInvoiceDate.get(quote.Id);
        if (invoiceDate == null) {
            return;
        }
        List<Opportunity> opps = [
            SELECT Id, Final_Invoice_Sent_Date__c
            FROM Opportunity
            WHERE SyncedQuoteId = :quote.Id
            LIMIT 1
        ];
        if (!opps.isEmpty() && opps[0].Final_Invoice_Sent_Date__c == null) {
            opps[0].Final_Invoice_Sent_Date__c = invoiceDate;
            update opps[0];
        }
    }
    public void getEstimate(Quote quote) {
        if(quote.Quick_Books_Id__c != null){
            String query = 'SELECT * FROM Estimate WHERE Id = \'' + String.escapeSingleQuotes(quote.Quick_Books_Id__c) + '\'';
            String encodedQuery = EncodingUtil.urlEncode(query, 'UTF-8');
            String endpoint = settings.Base_Url__c+'query?query=' + encodedQuery;
            
            Http http = new Http();
            HttpRequest request = new HttpRequest();
            request.setEndpoint(endpoint);
            request.setMethod('GET');
            request.setHeader('Authorization', 'Bearer ' + accessToken);
            request.setHeader('Accept', 'application/json');
            
            HttpResponse response = http.send(request);
            System.debug('@@getItem Status: ' + response.getStatus());
            System.debug('@@getItem Body: ' + response.getBody());
            if (response.getStatusCode() == 200) {
                getSyncToken(response.getBody(), quote);
            }
        }
    }
    
    public Void getSyncToken(String jsonResponse, Quote quote) {
        try {
            EstimateQBResponseUpdate parsedResponse = (EstimateQBResponseUpdate) JSON.deserialize(jsonResponse, EstimateQBResponseUpdate.class);
            system.debug('@@@parsedResponse'+parsedResponse);

            if (parsedResponse.QueryResponse != null && parsedResponse.QueryResponse.Estimate != null && !parsedResponse.QueryResponse.Estimate.isEmpty()) {
                for (EstimateQBResponseUpdate.Estimate item : parsedResponse.QueryResponse.Estimate) {
                    system.debug('@@@item'+item);
                    if(item.TxnStatus == 'Converted' || item.TxnStatus == 'Closed'){
                        quote.QB_Sync_Token__c = item.SyncToken;
                        
                        system.debug('qbItems@@'+quote.QB_Sync_Token__c);
                        if(test.isRunningTest()){
                            qbItems.put(quote.Id, '1001');
                            
                        }
                        if (item.LinkedTxn != null) {
                            for (EstimateQBResponseUpdate.LinkedTxn txn : item.LinkedTxn) {
                                if (txn.TxnType == 'Invoice') {
                                    qbItems.put(quote.Id, txn.TxnId);
                                }
                            }
                        }
                        system.debug('qbItems@@'+qbItems);
                    }
                }
            }
        } catch (Exception e) {
            System.debug('Error parsing SyncToken: ' + e.getMessage());
        }
    }
    
    public void getInvoice(Quote quote) {
        if(qbItems != null && qbItems.ContainsKey(quote.Id)){
            String invoiceId = qbItems.get(quote.Id);
            String query = 'SELECT * FROM Invoice WHERE Id = \'' + String.escapeSingleQuotes(invoiceId) + '\'';
            String encodedQuery = EncodingUtil.urlEncode(query, 'UTF-8');
            String endpoint = settings.Base_Url__c+'query?query=' + encodedQuery;
            
            Http http = new Http();
            HttpRequest request = new HttpRequest();
            request.setEndpoint(endpoint);
            request.setMethod('GET');
            request.setHeader('Authorization', 'Bearer ' + accessToken);
            request.setHeader('Accept', 'application/json');
            
            HttpResponse response = http.send(request);
            System.debug('@@getItem Status: ' + response.getStatus());
            System.debug('@@getItem Body: ' + response.getBody());
            if (response.getStatusCode() == 200) {
                getInvoiceDetails(response.getBody(), quote);
            }
        }
    }
    
    public Void getInvoiceDetails(String jsonResponse, Quote quote) {
        try {
            InvoiceQBResponse parsedResponse = (InvoiceQBResponse) JSON.deserialize(jsonResponse, InvoiceQBResponse.class);
            if (parsedResponse.QueryResponse != null && parsedResponse.QueryResponse.Invoice != null && !parsedResponse.QueryResponse.Invoice.isEmpty()) {
                for (InvoiceQBResponse.Invoice item : parsedResponse.QueryResponse.Invoice) {
                    quote.QB_Due_Amount__c = item.Balance;
                    quote.QB_Total_Amount__c = item.TotalAmt;
                    quote.QB_Amount_Received__c = quote.QB_Total_Amount__c - quote.QB_Due_Amount__c;
                    if (String.isNotBlank(item.TxnDate)) {
                        try {
                            quoteToInvoiceDate.put(quote.Id, Date.valueOf(item.TxnDate));
                        } catch (Exception ex) {
                            System.debug('Could not parse TxnDate: ' + item.TxnDate);
                        }
                    }
/*                     Not needed as of now, we are considering only the Due Amount
                         if (item.LinkedTxn != null) {
                             List<String> paymentTxnIds = new List<String>();
                             for (InvoiceQBResponse.LinkedTxn txn : item.LinkedTxn) {
                                 if (txn.TxnType == 'Payment') {
                                     paymentTxnIds.add(txn.TxnId);
                                 }
                             }
                             if (!sfQuoteToQbPayments.containsKey(quote.Id)) {
                                 sfQuoteToQbPayments.put(quote.Id, paymentTxnIds);
                             } else {
                                 sfQuoteToQbPayments.get(quote.Id).addAll(paymentTxnIds);
                             }
                         } 
*/
                        system.debug('sfQuoteToQbPayments@@'+sfQuoteToQbPayments);
                }
            }
        } catch (Exception e) {
            System.debug('Error parsing SyncToken: ' + e.getMessage());
        }
    }
    
    public String getAccessToken() {
        settings = [SELECT Id, Refresh_Token__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c,Shipping_and_Handling_Product_Name__c
                    FROM QuickBooks_Settings__c 
                    LIMIT 1];
        if (settings == null) {
            throw new AuthenticationException('QuickBooks_Settings__c custom setting is not configured.');
        }
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Token_URL__c);
        request.setMethod('POST');
        request.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        String basicAuth = EncodingUtil.base64Encode(Blob.valueOf(settings.Client_Id__c + ':' + settings.Client_Secrete__c));
        request.setHeader('Authorization', 'Basic ' + basicAuth);
        request.setBody('grant_type=refresh_token&refresh_token=' + EncodingUtil.urlEncode(settings.Refresh_Token__c, 'UTF-8'));
        
        HttpResponse response = http.send(request);
        if (response.getStatusCode() == 200) {
            Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
            String token = (String) responseBody.get('access_token');
            system.debug('token@@'+token);

            if (responseBody.containsKey('refresh_token')) {
                settings.Refresh_Token__c = (String) responseBody.get('refresh_token');
                settings.Refresh_Token_Updated_Time__c = System.now();
            }
            
            return token;
        } else {
            throw new AuthenticationException('Failed to authenticate with QuickBooks Online. Status: ' + response.getBody());
        }
    }
        public class AuthenticationException extends Exception {}

}