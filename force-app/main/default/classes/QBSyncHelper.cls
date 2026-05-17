public class QBSyncHelper {
    
static QuickBooks_Settings__c settings;
    static String accessToken;
    static String qbAccountId;
    static Map<Id, String> qbItems = new Map<Id, String>();
    Static  String qbState;
    Static String[] taxCode;
    public void init(){
        if(test.IsRunningTest()){
            settings = [SELECT Id, Refresh_Token__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c,Shipping_and_Handling_Product_Name__c
                        FROM QuickBooks_Settings__c 
                        LIMIT 1];
        }
    }
    
    public static void processOpportunities(Set<Id> oportunityIds) {
        for (Quote quote : [SELECT Id 
                            FROM Quote 
                            WHERE OpportunityId IN :oportunityIds]) {
                                sendQuote(quote.Id);
                            }
    }

    @future(callout = true)
    public static void sendQuote(Id quoteId) {
        accessToken = getAccessToken();
        try{
            Quote quoteRecord = [
                SELECT Id, ShippingState,Account.Quick_Books_Id__c,QB_Due_Amount__c,AccountId,Quick_Books_Id__c,Quick_Books_Sync_Status__c,QB_Sync_Token__c
                FROM Quote 
                WHERE Id = :quoteId
                LIMIT 1
            ];
            
            
            qbState = getQBStateCodeFromQuote(quoteRecord.ShippingState);        
            if(qbState == 'Not Found'){
                quoteRecord.Quick_Books_Sync_Status__c = 'State Tax Not Found/Configured';
                update quoteRecord;
                return;
            }else if (accessToken != null) {
                taxCode = getQBOTaxCode(qbState);
                
                Account accountRecord = accountRequest(quoteRecord.AccountId);
                List<Product2> products = productSync(quoteRecord.Id);
                getQuote(quoteRecord);
                quoteSync(quoteRecord);
                
                update accountRecord;
                
                if (!products.isEmpty()) {
                    update products;
                }
                update quoteRecord;
                update settings;
            }
        }catch(DmlException e) {
            System.debug('The following exception has occurred: ' + e.getMessage());
            update settings;
        }
    }
    
    public static Account accountRequest(Id accountId) {
        Account accountRecord = [
            SELECT Id, Name, BillingStreet, BillingCity, BillingState, BillingPostalCode, BillingCountry,
            BillingStateCode, BillingCountryCode, Phone, Website, Quick_Books_Id__c, QB_Sync_Token__c
            FROM Account
            WHERE Id = :accountId
        ];
        
        getAccountRequest(accountRecord);
        if(accountRecord.Quick_Books_Id__c == null){
            createAccountRequest(accountRecord);
            updateAccountRequest(accountRecord);
        }
        
        return accountRecord;
    }
    
    public static List<Product2> productSync(Id quoteId) {
        List<Id> productIds = new List<Id>();
        List<QuoteLineItem> lineItems = [SELECT Id, Product2Id
                                         FROM QuoteLineItem
                                         WHERE QuoteId = :quoteId AND Product2Id != null];
        
        for (QuoteLineItem lineItem : lineItems) {
            productIds.add(lineItem.Product2Id);
        }
        
        List<Product2> products = [
            SELECT Id, Name, OnHand__c, QuickBooks_Item_Type__c, Quick_Books_Id__c, Designer__c
            FROM Product2
            WHERE Id IN: productIds OR Name =: settings.Shipping_and_Handling_Product_Name__c
        ];
        
        if (!products.isEmpty()) {
            for (Product2 prod : products) {
                getItem(prod);
                if (prod.Quick_Books_Id__c == null) {
                    CreateItem(prod);
                }
            }
        }
        
        return products;
    }
    
    public static void getQuote(Quote quote) {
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
    
    public static Void getSyncToken(String jsonResponse, Quote quote) {
        try {
            // Deserialize JSON into the class
            EstimateQBResponseUpdate parsedResponse = (EstimateQBResponseUpdate) JSON.deserialize(jsonResponse, EstimateQBResponseUpdate.class);
            
            // Check if there are any items in the response
            if (parsedResponse.QueryResponse != null && parsedResponse.QueryResponse.Estimate != null && !parsedResponse.QueryResponse.Estimate.isEmpty()) {
                for (EstimateQBResponseUpdate.Estimate item : parsedResponse.QueryResponse.Estimate) {
                    quote.QB_Sync_Token__c = item.SyncToken;
                    
                    qbItems.put(quote.Id,quote.QB_Sync_Token__c);
                    system.debug('qbItems@@'+qbItems);
                    system.debug('qbItems@@'+quote.QB_Sync_Token__c);
                }
            }
        } catch (Exception e) {
            System.debug('Error parsing SyncToken: ' + e.getMessage());
        }
    }
    
    public static Quote quoteSync(Quote quote) {
        string payload = getQuotePayload(quote.Id);
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'estimate?minorversion=75');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(payload);
        
        HttpResponse response = http.send(request);
        System.debug('@@quoteSync Status: ' + response.getStatus());
        System.debug('@@quoteSync Body: ' + response.getBody()); 
        if (response.getStatusCode() == 200) {
            UpdateQuoteSuccess(response.getBody(),quote);
        } else if (response.getStatusCode() == 400) {
            handleItemErrorResponseQuote(response,quote);
        }
        return quote;
    }
    
    public static void UpdateQuoteSuccess(String response, Quote quote){
        String jsonString = response;
        
        EstimateQBResponse wrapper = (EstimateQBResponse) JSON.deserialize(jsonString, EstimateQBResponse.class);
        
        quote.QB_Sync_Token__c = wrapper.Estimate.SyncToken;
        quote.Quick_Books_Id__c = wrapper.Estimate.Id;
        quote.Quick_Books_Sync_Status__c = 'Synced';
        
        System.debug('Main Estimate Id: ' + quote.Quick_Books_Id__c);
        System.debug('SyncToken: ' + quote.QB_Sync_Token__c);
    }
    
    public static quote handleItemErrorResponseQuote(HttpResponse response, Quote quote) {
        Map<String, Object> parsedJson = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        Map<String, Object> fault = (Map<String, Object>) parsedJson.get('Fault');
        List<Object> errors = (List<Object>) fault.get('Error');
        String message = 'Error:';
        
        for (Object errorObj : errors) {
            Map<String, Object> errorDetails = (Map<String, Object>) errorObj;
            message += ' ' + (String) errorDetails.get('Message');
            //ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, (String) errorDetails.get('Detail')));
        }
        
        quote.Quick_Books_Sync_Status__c = message.trim();
        
        return quote;
    }
    
    public static void getAccountRequest(Account accRec){
        String query = 'Select * from Customer where DisplayName = \'' + accRec.Name.replaceAll('\'', '\\\'') + '\'';
        String encodedQuery = EncodingUtil.urlEncode(query, 'UTF-8');
        String endpoint = settings.Base_Url__c+'query?query=' + encodedQuery;
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(endpoint);
        system.debug('@@endpoint'+endpoint);

        request.setMethod('GET');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Accept', 'application/json');
        
        HttpResponse response;
        response = http.send(request);
        system.debug('@@getAccount'+response.getBody());
        if (response.getStatusCode() == 200) {
            QBAccountResponseJSON customerData = (QBAccountResponseJSON) JSON.deserialize(response.getBody(), QBAccountResponseJSON.class);
            if (customerData.QueryResponse.Customer != null) {
                for (QBAccountResponseJSON.Customer customer : customerData.QueryResponse.Customer) {
                    accRec.Quick_Books_Id__c = customer.Id ;
                    accRec.Quick_Books_Sync_Status__c = 'Synced';
                    accRec.QB_Sync_Token__c = customer.SyncToken ;
                    
                    qbItems.put(accRec.Id, customer.Id);
                    qbAccountId = customer.Id;
                }  
            }
            
        } else if (response.getStatusCode() == 400) {
            handleErrorResponse(response, accRec);
        }
    }
    
    public static void createAccountRequest(Account accRec) {
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'customer?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(CreateAccountJSON(accRec));
        
        HttpResponse response = http.send(request);
        system.debug('@@createAccount'+response.getBody());
        handleResponse(response, accRec);
    }
    
    public static void updateAccountRequest(Account accRec) {
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'customer?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        system.debug('JSON@@'+FieldMappingHandler.generateJsonPayload(accRec));
        request.setBody(FieldMappingHandler.generateJsonPayload(accRec));
        
        HttpResponse response = http.send(request);
        system.debug('@@updateAccount'+response.getBody());
        handleResponse(response, accRec);
    }
    
    public static void getItem(Product2 product) {
        String query = 'SELECT * FROM Item WHERE Name LIKE \'%' + product.Name.replaceAll('\'', '\\\'') + '%\'';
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
        handleGetItemResponse(response, product);
    }
    
    private static void handleGetItemResponse(HttpResponse response, Product2 prod) {
        if (response.getStatusCode() == 200) {
            QBItemResponseJSON parsedResponse = (QBItemResponseJSON) JSON.deserialize(response.getBody(), QBItemResponseJSON.class);
            
            // Check if there are any items in the response
            if (parsedResponse.QueryResponse != null && parsedResponse.QueryResponse.Item != null && !parsedResponse.QueryResponse.Item.isEmpty()) {
                for (QBItemResponseJSON.Item item : parsedResponse.QueryResponse.Item) {
                    prod.Quick_Books_Id__c = item.Id;
                    prod.Quick_Books_Sync_Status__c = 'Synced';
                    prod.QB_Sync_Token__c = item.SyncToken;
                    
                    qbItems.put(prod.Id, prod.Quick_Books_Id__c);
                }
            } 
        } else if (response.getStatusCode() == 400) {
            handleItemErrorResponse(response, prod);
        }
    }
    
    public static void CreateItem(Product2 product) {
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'item?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(CreateItemJSON(product));
        
        HttpResponse response = http.send(request);
        System.debug('@@CreateItem '+ response.getBody());
        handleCreateItemResponse(response, product);
    }
    
    private static void handleCreateItemResponse(HttpResponse response, Product2 product) {
        System.debug('Response@@' + response.getBody());
        
        if (response.getStatusCode() == 200) {
            QBProductParser productData = (QBProductParser) JSON.deserialize(response.getBody(), QBProductParser.class);
            product.Quick_Books_Id__c = productData.Item.Id;
            product.Quick_Books_Sync_Status__c = 'Synced';
            product.QB_Sync_Token__c = productData.Item.SyncToken;
            
            qbItems.put(product.Id, product.Quick_Books_Id__c);
        } else if (response.getStatusCode() == 400) {
            handleItemErrorResponse(response, product);
        }
    }
    
    private static void handleItemErrorResponse(HttpResponse response, Product2 product) {
        Map<String, Object> parsedJson = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        Map<String, Object> fault = (Map<String, Object>) parsedJson.get('Fault');
        List<Object> errors = (List<Object>) fault.get('Error');
        String message = 'Error:';
        
        for (Object errorObj : errors) {
            Map<String, Object> errorDetails = (Map<String, Object>) errorObj;
            message += ' ' + (String) errorDetails.get('Message');
            //ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, (String) errorDetails.get('Detail')));
        }
        
        product.Quick_Books_Sync_Status__c = message.trim();
    }
    
    public Static String validateURL(String url){
        if (!url.startsWith('https://') && !url.startsWith('http://')) {
            return 'https://'+url;
        }
        return url;
    }
    
    private static void handleResponse(HttpResponse response, Account accRec) {
        if (response.getStatusCode() == 200) {
            QBAccountParser customerData = (QBAccountParser) JSON.deserialize(response.getBody(), QBAccountParser.class);
            accRec.Quick_Books_Id__c = customerData.Customer.Id;
            accRec.Quick_Books_Sync_Status__c = 'Synced';
            accRec.QB_Sync_Token__c = customerData.customer.SyncToken ;
            
            qbAccountId =  customerData.Customer.Id;
            qbItems.put(accRec.Id, customerData.Customer.Id);
        } else if (response.getStatusCode() == 400) {
            handleErrorResponse(response, accRec);
        }
    }
    
    private static void handleErrorResponse(HttpResponse response, Account accRec) {
        Map<String, Object> parsedJson = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        Map<String, Object> fault = (Map<String, Object>) parsedJson.get('Fault');
        List<Object> errors = (List<Object>) fault.get('Error');
        String message = 'Error:';
        
        for (Object errorObj : errors) {
            Map<String, Object> errorDetails = (Map<String, Object>) errorObj;
            message += ' ' + (String) errorDetails.get('Message');
            //ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, (String) errorDetails.get('Detail')));
        }
        
        accRec.Quick_Books_Sync_Status__c = message.trim();
    }
    
    public static String getAccessToken() {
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
            
            if (responseBody.containsKey('refresh_token')) {
                settings.Refresh_Token__c = (String) responseBody.get('refresh_token');
                settings.Refresh_Token_Updated_Time__c = System.now();
            }
            
            return token;
        } else {
            throw new AuthenticationException('Failed to authenticate with QuickBooks Online. Status: ' + response.getBody());
        }
    }
    
    public static String getQuotePayload(Id quoteId) {
        Quote q = [
            SELECT Id, Name,Discount,TotalPrice,ShippingHandling,Account.Quick_Books_Id__c,BillingStreet,BillingCity,BillingName, 
            BillingCountry, BillingState, BillingPostalCode,BillingCountryCode,ShippingName,
            ShippingCity,ShippingCountry,ShippingState,ShippingPostalCode,ShippingStreet,Quick_Books_Id__c,QB_Sync_Token__c ,
            ShippingCountryCode,Email, AccountId,Tax 
            FROM Quote 
            WHERE Id = :quoteId
            LIMIT 1
        ];
        
        List<QuoteLineItem> qlis = [
            SELECT Id, Product2.Quick_Books_Id__c,Product2.Designer__c, Description,UnitPrice, Quantity, Product2.Name, Product2Id,TotalPrice
            FROM QuoteLineItem 
            WHERE QuoteId = :q.Id
        ];
        
        Product2 shippingProduct = [Select Id,Name,Quick_Books_Id__c,Description from Product2 where Name=: settings.Shipping_and_Handling_Product_Name__c limit 1];
        
        QBEstimateJSON estimate = new QBEstimateJSON();
        
        if(q.Quick_Books_Id__c != null && q.QB_Sync_Token__c != null){
            if(qbItems.containsKey(q.Id) &&  qbItems.get(q.Id) != null){
                estimate.SyncToken  = qbItems.get(q.Id);
            }else{
                estimate.SyncToken  = q.QB_Sync_Token__c;
            }
            estimate.Id = q.Quick_Books_Id__c ;
        }
        
        estimate.DocNumber = q.Name;
        estimate.PrivateNote = q.Name;
        estimate.sparse = 'true';
        estimate.TotalAmt = q.TotalPrice;
        
        estimate.CustomField = new List<QBEstimateJSON.CustomField>();
        
        
        QBEstimateJSON.CustomField SalesRep = new QBEstimateJSON.CustomField();
        SalesRep.StringValue = q.Name.left(2);
        SalesRep.Type = 'StringType';
        SalesRep.Name = 'Sales Rep';        
        SalesRep.DefinitionId = '2';
        
        estimate.CustomField.add(SalesRep);
        
        
        QBEstimateJSON.CustomField soNumber= new QBEstimateJSON.CustomField();
        soNumber.StringValue = q.Name;
        soNumber.Type = 'StringType';
        soNumber.Name = 'S.O. Number';
        soNumber.DefinitionId = '1';
        
        estimate.CustomField.add(soNumber);
        
        
        estimate.BillEmail = new QBEstimateJSON.BillEmail();
        estimate.BillEmail.Address = q.Email;
        
        estimate.BillAddr = new QBEstimateJSON.BillAddr();
        estimate.BillAddr.Line1 = q.BillingName;
        estimate.BillAddr.Line2 = q.BillingStreet;
        estimate.BillAddr.City = q.BillingCity;
        estimate.BillAddr.PostalCode = q.BillingPostalCode;
        estimate.BillAddr.CountrySubDivisionCode = q.BillingState +' '+q.BillingCountryCode;
        
        estimate.ShipAddr = new QBEstimateJSON.ShipAddr();
        estimate.ShipAddr.Line1 = q.ShippingName;
        estimate.ShipAddr.Line2 = q.ShippingStreet;
        estimate.ShipAddr.City = q.ShippingCity;
        estimate.ShipAddr.PostalCode = q.ShippingPostalCode;
        estimate.ShipAddr.CountrySubDivisionCode = q.ShippingState  +' '+q.ShippingCountryCode;
        
        
        estimate.CustomerRef = new QBEstimateJSON.CustomerRef();
        estimate.CustomerRef.value = qbItems.get(q.AccountId);
        System.debug('@@qbItems'+qbItems);
        estimate.Line = new List<QBEstimateJSON.Line>();
        
        
        
        for (QuoteLineItem qli : qlis) {
            QBEstimateJSON.Line lineItem = new QBEstimateJSON.Line();
            lineItem.Description = qli.Product2.Name+' '+qli.Description;
            lineItem.DetailType = 'SalesItemLineDetail';
            lineItem.Amount = qli.Quantity * qli.UnitPrice;
            lineItem.LineNum = qlis.indexOf(qli) + 1;
            
            QBEstimateJSON.SalesItemLineDetail detail = new QBEstimateJSON.SalesItemLineDetail();
            detail.Qty = qli.Quantity.intValue();
            detail.UnitPrice = qli.UnitPrice;
            
            QBEstimateJSON.ItemRef itemRef = new QBEstimateJSON.ItemRef();
            itemRef.value = qbItems.get(qli.Product2.Id);
            detail.ItemRef = itemRef;
            
            QBEstimateJSON.TaxCodeRef taxCodeRef = new QBEstimateJSON.TaxCodeRef();
            taxCodeRef.value = 'TAX';
            detail.TaxCodeRef = taxCodeRef;
            
            lineItem.SalesItemLineDetail = detail;
            estimate.Line.add(lineItem);
            
        }
        if(q.ShippingHandling != null){
            QBEstimateJSON.Line lineItem = new QBEstimateJSON.Line();
            lineItem.Description = shippingProduct.Description;
            lineItem.DetailType = 'SalesItemLineDetail';
            lineItem.Amount = 1 * q.ShippingHandling;
            lineItem.LineNum = qlis.size() + 1;
            
            QBEstimateJSON.SalesItemLineDetail detail = new QBEstimateJSON.SalesItemLineDetail();
            detail.Qty = 1;
            detail.UnitPrice = q.ShippingHandling;
            
            QBEstimateJSON.ItemRef itemRef = new QBEstimateJSON.ItemRef();
            itemRef.value = shippingProduct.Quick_Books_Id__c;
            detail.ItemRef = itemRef;
            
            QBEstimateJSON.TaxCodeRef taxCodeRef = new QBEstimateJSON.TaxCodeRef();
            taxCodeRef.value = 'TAX';
            detail.TaxCodeRef = taxCodeRef;
            
            lineItem.SalesItemLineDetail = detail;
            
            estimate.Line.add(lineItem);
        }
        
        
        estimate.TxnTaxDetail = new QBEstimateJSON.TxnTaxDetail();
        estimate.TxnTaxDetail.TxnTaxCodeRef = new QBEstimateJSON.TxnTaxCodeRef();
        if(taxCode != null)
        estimate.TxnTaxDetail.TxnTaxCodeRef.value = taxCode[0];
        estimate.TxnTaxDetail.TotalTax = q.Tax;
        estimate.TxnTaxDetail.TaxLine = new List<QBEstimateJSON.TaxLine>();

        
        QBEstimateJSON.TaxLine taxLine = new QBEstimateJSON.TaxLine();
        taxLine.Amount = q.tax;
        taxLine.DetailType = 'TaxLineDetail';
        taxLine.TaxLineDetail = new QBEstimateJSON.TaxLineDetail();
        taxLine.TaxLineDetail.TaxRateRef = new QBEstimateJSON.TaxRateRef();
        if(taxCode != null)
        taxLine.TaxLineDetail.TaxRateRef.value = taxCode[1];
        taxLine.TaxLineDetail.PercentBased = true;
        taxLine.TaxLineDetail.TaxPercent = 20;
        taxLine.TaxLineDetail.NetAmountTaxable = q.TotalPrice;
        estimate.TxnTaxDetail.TaxLine.add(taxLine);
        
        estimate.ApplyTaxAfterDiscount = false;
        
        String jsonPayload = JSON.serializePretty(estimate);
        System.debug('jsonPayload@@'+jsonPayload);
        return jsonPayload;
    }
    
    public static String CreateAccountJSON(Account accRec) {
        QBCustomerParser account = new QBCustomerParser();
        account.FullyQualifiedName = accRec.Name;
        account.CompanyName = accRec.Name;
        account.DisplayName = accRec.Name;
        account.Notes = 'Asset';
        account.Title = 'Asset';
        account.Active = 'True';
        
        QBCustomerParser.WebAddr web = new QBCustomerParser.WebAddr();
        system.debug(accRec.Website);
     /*   if(accRec.Website != null){
            web.URI = validateURL(accRec.Website);
        }else{
            web.URI = null;
        }*/
         web.URI = null;
        account.WebAddr = web;
        
        QBCustomerParser.BillAddr billAddress = new QBCustomerParser.BillAddr();
        billAddress.City = accRec.BillingCity;
        billAddress.Country = accRec.BillingCountry;
        billAddress.PostalCode = accRec.BillingPostalCode;
        billAddress.Line1 = accRec.BillingStreet;
        billAddress.CountrySubDivisionCode = accRec.BillingCountryCode;
        account.BillAddr = billAddress;
        
        QBCustomerParser.PrimaryPhone phoneCus = new QBCustomerParser.PrimaryPhone();
        phoneCus.FreeFormNumber = accRec.Phone;
        account.PrimaryPhone = phoneCus;
        System.debug('Json@@'+ JSON.serialize(account));
        return JSON.serialize(account);
    }
    
    public static String CreateItemJSON(Product2 product) {
        Map<String, Object> itemPayload = new Map<String, Object>();
        itemPayload.put('Name', product.Name);
        if (product.QuickBooks_Item_Type__c == 'Inventory') {
            itemPayload.put('TrackQtyOnHand', true);
            itemPayload.put('QtyOnHand', product.OnHand__c);
        }
        
        itemPayload.put('Active', true);
        
        Map<String, Object> incomeAccountRef = new Map<String, Object>();
        incomeAccountRef.put('name', 'Sales of Product Income');
        incomeAccountRef.put('value', '79');
        itemPayload.put('IncomeAccountRef', incomeAccountRef);
        
        Map<String, Object> assetAccountRef = new Map<String, Object>();
        assetAccountRef.put('name', 'Inventory Asset');
        assetAccountRef.put('value', '81');
        itemPayload.put('AssetAccountRef', assetAccountRef);
        
        itemPayload.put('InvStartDate', '2015-01-01');
        itemPayload.put('Type', product.QuickBooks_Item_Type__c != null 
                        ? product.QuickBooks_Item_Type__c : 'NonInventory' );
        
        Map<String, Object> expenseAccountRef = new Map<String, Object>();
        expenseAccountRef.put('name', 'Cost of Goods Sold');
        expenseAccountRef.put('value', '80');
        itemPayload.put('ExpenseAccountRef', expenseAccountRef);
        itemPayload.put('Description', product.Designer__c);
        String jsonPayload = JSON.serialize(itemPayload);
        
        System.debug('Generated JSON Payload for QBO: ' + jsonPayload);
        return jsonPayload;
    }
    
public static String[] getQBOTaxCode(String stateAbbr) {
        String query = 'SELECT * FROM TaxCode WHERE Name LIKE \'%' + stateAbbr.replaceAll('\'', '\\\'') + '%\'';
        String encodedQuery = EncodingUtil.urlEncode(query, 'UTF-8');
        
        String endpoint = settings.Base_Url__c+'query?query=' + encodedQuery;
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(endpoint);
        request.setMethod('GET');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Accept', 'application/json');
        
        HttpResponse res = http.send(request);
        
        if (res.getStatusCode() == 200) {
            Map<String, Object> response = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
            
            // Ensure QueryResponse exists in the JSON
            if (response.containsKey('QueryResponse')) {
                Map<String, Object> queryResponse = (Map<String, Object>) response.get('QueryResponse');
                
                // Ensure TaxCode list exists in QueryResponse
                if (queryResponse.containsKey('TaxCode')) {
                    List<Object> taxCodes = (List<Object>) queryResponse.get('TaxCode');
                    
                    // Ensure the list is not empty
                    if (!taxCodes.isEmpty()) {
                        // Extract the first TaxCode object
                        Map<String, Object> firstTaxCode = (Map<String, Object>) taxCodes[0];
                        
                        // Get the TaxCode ID
                        String taxCodeId = (String) firstTaxCode.get('Id');
                        
                        // Now check for the TaxRateRef value under SalesTaxRateList
                        if (firstTaxCode.containsKey('SalesTaxRateList')) {
                            Map<String, Object> salesTaxRateList = (Map<String, Object>) firstTaxCode.get('SalesTaxRateList');
                            
                            if (salesTaxRateList.containsKey('TaxRateDetail')) {
                                List<Object> taxRateDetails = (List<Object>) salesTaxRateList.get('TaxRateDetail');
                                
                                // If there are any tax rate details, get the value from TaxRateRef
                                if (!taxRateDetails.isEmpty()) {
                                    Map<String, Object> firstTaxRateDetail = (Map<String, Object>) taxRateDetails[0];
                                    
                                    if (firstTaxRateDetail.containsKey('TaxRateRef')) {
                                        Map<String, Object> taxRateRef = (Map<String, Object>) firstTaxRateDetail.get('TaxRateRef');
                                        
                                        // Fetch the 'value' from TaxRateRef
                                        String taxRateRefValue = (String) taxRateRef.get('value');
                                        
                                        // Return the Tax Code ID and TaxRateRef value
                                        return new String[]{taxCodeId, taxRateRefValue};
                                            }
                                }
                            }
                        }
                    }
                }
            }
            
        }
        return null;
    }
    
    public static String getQBStateCodeFromQuote(String stateName) {
        try {
            Map<String, String> stateTaxCodeMap = new Map<String, String>();
            
            // Query all state mappings from Custom Metadata at once
            for (SFQB_State_Tax_Code_Mapping__mdt config : [
                SELECT QB_State__c, SF_State__c FROM SFQB_State_Tax_Code_Mapping__mdt
            ]) {
                stateTaxCodeMap.put(config.SF_State__c, config.QB_State__c);
            }
            String returnState;
            if(stateTaxCodeMap != null && stateTaxCodeMap.containsKey(stateName)){
                returnState = stateTaxCodeMap.get(stateName);
            }else{
                returnState = 'Out Of State';
            }
            return returnState;
        } catch (Exception e) {
            System.debug('Error fetching QB State Tax Code: ' + e.getMessage());
            return null;
        }
    }

    
    public class AuthenticationException extends Exception {}
   
}