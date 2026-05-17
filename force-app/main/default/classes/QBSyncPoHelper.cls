public class QBSyncPoHelper {
    static QuickBooks_Settings__c settings;
    static String accessToken;
    static String qbAccountId;
    static Map<String, List<QuoteLineItem>>vendorToQuoteLineItemsMap;
    static Map<String, List<QuoteLineItem>>vendorToQuoteLineItemsMapUpdate;
    static Map<String, String>vendorToQBID;
    static Map<String, PurchaseOrderWrapper>vendorToPOMap;
    static List<PurchaseOrderWrapper> poWrapperList;
    Static Map<String, String> vendorToPrice;
    Static Map<String, String> vendorToItemId;
    static Map<Id, String> qbItems;
    
    public void init(Id quoteId){
        if(test.IsRunningTest()){
            vendorToQBID = new Map<String, String>();
            vendorToItemId =  new Map<String, String>();
            vendorToPOMap = new Map<String, PurchaseOrderWrapper>();
            poWrapperList = new List<PurchaseOrderWrapper>();
            qbItems = new Map<Id, String>();
            vendorToQuoteLineItemsMap = groupByVendor(quoteId);
            vendorToQuoteLineItemsMapUpdate = groupByVendorUpdate(quoteId);
            settings = [SELECT Id, Refresh_Token__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c,Shipping_and_Handling_Product_Name__c,APAccountRef_Name__c,APAccountRef_Value__c,S_O_Number_Value__c 
                        FROM QuickBooks_Settings__c 
                        LIMIT 1];
        }
    }
    
    public static void processOpportunities(Set<Id> oportunityIds) {
        for (Quote quote : [SELECT Id 
                            FROM Quote 
                            WHERE OpportunityId IN :oportunityIds]) {
                                sendPO(quote.Id);
                            }
    }
    
    @future(callout = true)
    public static void sendPO(Id quoteId) {
        
        accessToken = getAccessToken();
        try{
            
            vendorToQBID = new Map<String, String>();
            vendorToPOMap = new Map<String, PurchaseOrderWrapper>();
            poWrapperList = new List<PurchaseOrderWrapper>();
            qbItems = new Map<Id, String>();
            vendorToQuoteLineItemsMap = groupByVendor(quoteId);
            vendorToQuoteLineItemsMapUpdate = groupByVendorUpdate(quoteId);
            vendorToItemId = new Map<String, String>();
            
      //      List<Product2> products = productSync(quoteId);
            
            
            List<QB_Vendor_Rates__mdt> configRecords = [
                SELECT Vendor_Name__c, Cost__c	
                FROM QB_Vendor_Rates__mdt
            ];
            
            vendorToPrice = new Map<String, String>();
            
            for (QB_Vendor_Rates__mdt config : configRecords) {
                vendorToPrice.put(config.Vendor_Name__c, config.Cost__c);
            }
            
            List<QB_Vendor_As_Product_List__c> vendorIdsToMap = [SELECT Id, Vendor_Name__c, QB_ID__c
                                                                 FROM QB_Vendor_As_Product_List__c];
            
            for(QB_Vendor_As_Product_List__c cs: vendorIdsToMap){
                vendorToItemId.put(cs.Vendor_Name__c,cs.QB_ID__c);
            }
            
            //   getVendorRequest('Cal Telephone56');
            Integer index = 0;
            for(String vendor: vendorToQuoteLineItemsMap.keySet()){
                getVendorRequest(vendor);
                getPurchaseOrder(vendor);
                
                
                for (PurchaseOrderWrapper wrapper : poWrapperList) {
                    vendorToPOMap.put(wrapper.vendorName, wrapper);
                }
                
                CreatePurchaseOrder(vendor, index);
                index ++;
            }
            
            List<QuoteLineItem> toUpdate = new List<QuoteLineItem>();
            for (List<QuoteLineItem> qliList : vendorToQuoteLineItemsMap.values()) {
                toUpdate.addAll(qliList);
            }
            
            update settings;
   //         update products;
            system.debug('toUpdate@@'+toUpdate);
            update toUpdate;
        }catch(DmlException e) {
                System.debug('The following exception has occurred: ' + e.getMessage());
                update settings;
            }
        }
    
    public static void getVendorRequest(String vendorName){
      //  String query = 'Select * from vendor where DisplayName = \'' + vendorName.replaceAll('\'', '\\\'') + '\'';
        String safeVendorName = vendorName.replace('\'', '\\\'');
        String query = 'SELECT * FROM Vendor WHERE DisplayName = \'' + safeVendorName + '\'';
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
            QBVendorResponseJSON customerData = (QBVendorResponseJSON) JSON.deserialize(response.getBody(), QBVendorResponseJSON.class);
            system.debug('@@customerData'+customerData);
            if (customerData.QueryResponse.Vendor != null) {
                for (QBVendorResponseJSON.Vendor vendor : customerData.QueryResponse.Vendor) {
                   System.debug('VendorId@@'+vendor.Id);
                    vendorToQBID.put(vendorName,vendor.Id);
                     System.debug('vendorToQBID@@'+vendorToQBID);
                }  
            }else{
                CreateVendor(vendorName); 
            }
        } else if (response.getStatusCode() == 400) {

        }
    }
    
    public static void CreateVendor(String vendorName){
        QBVendorParser vendor = new QBVendorParser();
        vendor.CompanyName = vendorName;
        vendor.DisplayName = vendorName;
        System.debug('Json@@'+ JSON.serialize(vendor));
                
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'vendor?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(JSON.serialize(vendor));
        
        HttpResponse response = http.send(request);
        handleResponse(response,vendorName);
        system.debug('@@createVendor'+response.getBody());
        
    }
    
    private static void handleResponse(HttpResponse response, String vendorName) {
        if (response.getStatusCode() == 200) {
            QBCreateVendorResponse customerData = (	QBCreateVendorResponse) JSON.deserialize(response.getBody(), 	QBCreateVendorResponse.class);
           String vendorId = customerData.Vendor.Id;
           
            vendorToQBID.put(vendorName,vendorId);
            System.debug('vendorToQBID@@'+vendorToQBID);
            for(QuoteLineItem qli: vendorToQuoteLineItemsMap.get(vendorName)){
                qli.QB_PO_Id__c = vendorToQBID.get(vendorName);
                qli.QB_Sync_Status__c = 'Synced';
            }
        } else if (response.getStatusCode() == 400) {
            handleErrorResponse(response, vendorName);
        }
    }
    
    private static void handleErrorResponse(HttpResponse response, String vendorName) {
        Map<String, Object> parsedJson = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        Map<String, Object> fault = (Map<String, Object>) parsedJson.get('Fault');
        List<Object> errors = (List<Object>) fault.get('Error');
        String message = 'Error:';
        
        for (Object errorObj : errors) {
            Map<String, Object> errorDetails = (Map<String, Object>) errorObj;
            message += ' ' + (String) errorDetails.get('Message');
            //ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, (String) errorDetails.get('Detail')));
        }
        
        for(QuoteLineItem qli: vendorToQuoteLineItemsMap.get(vendorName)){
            qli.QB_Sync_Status__c = message.trim();
        }
    }
    
 /*   public static List<Product2> productSync(Id quoteId) {
        List<Id> productIds = new List<Id>();
        List<QuoteLineItem> lineItems = [SELECT Id, Product2Id,Product2.Quick_Books_Id__c,Product2.Designer__c, Description,UnitPrice, Quantity,TotalPrice,QB_PO_Id__c,QB_Sync_Token__c 
                                         FROM QuoteLineItem
                                         WHERE QuoteId = :quoteId AND Product2Id != null];
        
        for (QuoteLineItem lineItem : lineItems) {
            productIds.add(lineItem.Product2Id);
        }
        
        List<Product2> products = [
            SELECT Id, Name, OnHand__c, QuickBooks_Item_Type__c, Quick_Books_Id__c, Designer__c
            FROM Product2
            WHERE Id IN: productIds
        ];
        
        if (!products.isEmpty()) {
            for (Product2 prod : products) {
                System.debug('Product2@@' + prod);

                getItem(prod);
                if (prod.Quick_Books_Id__c == null) {
                    CreateItem(prod);
                }
            }
        }
        return products;
    } */
    
   public static Map<String, List<QuoteLineItem>> groupByVendor(Id quoteId) {
    Map<String, List<QuoteLineItem>> vendorToLineItemsMap = new Map<String, List<QuoteLineItem>>();
    
    List<QuoteLineItem> qlis = [
        SELECT Id, QuoteId, Product2Id, 
               QB_Vendor__c, // Include this field from QuoteLineItem
               Product2.QB_Vendor__c,
               Quote.Name, Quote.QuoteNumber,
               Product2.Quick_Books_Id__c, Product2.Designer__c, Finishes_Text__c,product2.Notes__c, Notes__c,
               Quote.Account.ShippingCity, Quote.Account.ShippingCountry,
               Quote.Account.ShippingState, Quote.Account.ShippingPostalCode,
               Quote.Account.ShippingStreet, Quote.Account.ShippingCountryCode,
               Quantity, UnitPrice, TotalPrice, Product2.Name, Description,Overall_Drop__c,COM__c,
               QB_PO_Id__c, QB_Sync_Token__c 
        FROM QuoteLineItem
        WHERE QuoteId = :quoteId AND QB_Vendor__c != 'Ralph Pucci Factory'
    ];
    
    for (QuoteLineItem qli : qlis) {
        // Priority: QuoteLineItem.QB_Vendor__c, fallback: Product2.QB_Vendor__c
        String vendorId = qli.QB_Vendor__c != null ? qli.QB_Vendor__c 
                          : (qli.Product2 != null ? qli.Product2.QB_Vendor__c : null);
        
        if (vendorId != null) {
            if (!vendorToLineItemsMap.containsKey(vendorId)) {
                vendorToLineItemsMap.put(vendorId, new List<QuoteLineItem>());
            }
            vendorToLineItemsMap.get(vendorId).add(qli);
        }
    }

    System.debug('vendorToLineItemsMap@@' + vendorToLineItemsMap);
    return vendorToLineItemsMap;
}

    
    public static Map<String, List<QuoteLineItem>> groupByVendorUpdate(Id quoteId) {
        Map<String, List<QuoteLineItem>> vendorToLineItemsMap = new Map<String, List<QuoteLineItem>>();
        
        List<QuoteLineItem> qlis = [
            SELECT Id, QuoteId, Product2Id, Product2.QB_Vendor__c,
            Quote.Account.ShippingCity,Quote.Account.ShippingCountry,Quote.Account.ShippingState,Quote.Account.ShippingPostalCode,Quote.Account.ShippingStreet,Quote.Account.ShippingCountryCode,
            Product2.Quick_Books_Id__c, Product2.Designer__c,Finishes_Text__c,product2.Notes__c, Notes__c,
            Quantity, UnitPrice, TotalPrice, Product2.Name,Description,Overall_Drop__c,COM__c 
            FROM QuoteLineItem
            WHERE QuoteId = :quoteId AND QB_PO_Id__c != null
        ];
        
        for (QuoteLineItem qli : qlis) {
            String vendorId = qli.Product2 != null ? qli.Product2.QB_Vendor__c : null;
            
            if (vendorId != null) {
                if (!vendorToLineItemsMap.containsKey(vendorId)) {
                    vendorToLineItemsMap.put(vendorId, new List<QuoteLineItem>());
                }
                vendorToLineItemsMap.get(vendorId).add(qli);
            }
        }
    
    System.debug('vendorToLineItemsMap@@' + vendorToLineItemsMap);
    return vendorToLineItemsMap;
}


    
 /*   public static void getItem(Product2 product) {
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
                    system.debug('qbItems@@'+qbItems);
                }
            } 
        } else if (response.getStatusCode() == 400) {
            handleItemErrorResponse(response, prod);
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
        }
        
        product.Quick_Books_Sync_Status__c = message.trim();
    }
    
     public static void CreateItem(Product2 product) {
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'item?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(QBSyncHelper.CreateItemJSON(product));
        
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
            system.debug('qbItems@@'+qbItems);
        } else if (response.getStatusCode() == 400) {
            handleItemErrorResponse(response, product);
        }
    } */
    
    public static void CreatePurchaseOrder(String vendorName, Integer poIndex) {
        string payload = getPurchaseOrderPayload(vendorName, poIndex);

        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'purchaseorder?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(payload);
        
        HttpResponse response = http.send(request);
        System.debug('@@CreateItem '+ response.getBody());
        
         if (response.getStatusCode() == 200) {
            UpdatePOSuccess(response.getBody(),vendorName);
        }  else if (response.getStatusCode() == 400) {
            handleItemErrorResponseQuote(response,vendorName);
        } 
    }
    

    public static void handleItemErrorResponseQuote(HttpResponse response, String vendorName) {
        Map<String, Object> parsedJson = (Map<String, Object>) JSON.deserializeUntyped(response.getBody());
        Map<String, Object> fault = (Map<String, Object>) parsedJson.get('Fault');
        List<Object> errors = (List<Object>) fault.get('Error');
        String message = 'Error:';
        
        for (Object errorObj : errors) {
            Map<String, Object> errorDetails = (Map<String, Object>) errorObj;
            message += ' ' + (String) errorDetails.get('Message');
             message += ' ' + (String) errorDetails.get('element');
            //ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, (String) errorDetails.get('Detail')));
        }
        
        for(QuoteLineItem qli : vendorToQuoteLineItemsMap.get(vendorName)){
            qli.QB_Sync_Status__c = message.trim();
        }
   }
    
    
    public static void UpdatePOSuccess(String response, String vendorName){
        String jsonString = response;
        
        QBPOResponseJSON  wrapper = (QBPOResponseJSON ) JSON.deserialize(jsonString, QBPOResponseJSON .class);
        for(QuoteLineItem qli : vendorToQuoteLineItemsMap.get(vendorName)){
            qli.QB_PO_Id__c = wrapper.PurchaseOrder.Id;
            qli.QB_Sync_Status__c = 'Synced';
            qli.QB_Sync_Token__c = wrapper.PurchaseOrder.SyncToken;
            System.debug('PO ID: ' + qli.QB_PO_Id__c);
        }
    }
    //PurchaseOrderQBResponseUpdate
    public static void getPurchaseOrder(String vendorName) {
        for(QuoteLineItem qli : vendorToQuoteLineItemsMap.get(vendorName)){
            if(qli.QB_PO_Id__c != null){
                String query = 'SELECT * FROM purchaseorder WHERE Id = \'' + String.escapeSingleQuotes(qli.QB_PO_Id__c) + '\'';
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
                    getSyncToken(response.getBody(), vendorName);
                }
                
            }
        }
    }
    
    public static Void getSyncToken(String jsonResponse, String vName) {
        try {
            // Deserialize JSON into the class
            PurchaseOrderQBResponseUpdate parsedResponse = (PurchaseOrderQBResponseUpdate) JSON.deserialize(jsonResponse, PurchaseOrderQBResponseUpdate.class);
            system.debug('parsedResponse@@'+parsedResponse);
            system.debug('parsedResponse@@'+parsedResponse.QueryResponse.PurchaseOrder);
            // Check if there are any items in the response
            if (parsedResponse.QueryResponse != null && parsedResponse.QueryResponse.PurchaseOrder != null && !parsedResponse.QueryResponse.PurchaseOrder.isEmpty()) {
                for (PurchaseOrderQBResponseUpdate.PurchaseOrder item : parsedResponse.QueryResponse.PurchaseOrder) {
                   
                    String vendorName = vName;
                    String poId = item.Id;
                    String syncToken = item.SyncToken;
                    
                    PurchaseOrderWrapper wrapper = new PurchaseOrderWrapper(vendorName, poId, syncToken);
                    poWrapperList.add(wrapper);
                    system.debug('vendorToSyncToken@@'+item);
                }
            }
        } catch (Exception e) {
            System.debug('Error parsing SyncToken: ' + e.getMessage());
        }
    }
    
    public static String getPurchaseOrderPayload(String vendorName, Integer poIndex) {
       
        
        QBPurchaseOrderJSON purchaseOrder = new QBPurchaseOrderJSON(); 
        
        if(vendorToPOMap != null && vendorToPOMap.containsKey(vendorName)){
            purchaseOrder.Id  = vendorToPOMap .get(vendorName).purchaseOrderId;
            purchaseOrder.SyncToken  = vendorToPOMap .get(vendorName).syncToken;
        }
        
        purchaseOrder.VendorRef = new QBPurchaseOrderJSON.VendorRef();
        purchaseOrder.VendorRef.name = vendorName;
        purchaseOrder.VendorRef.value = vendorToQBID.get(vendorName);
        
        
        purchaseOrder.APAccountRef = new QBPurchaseOrderJSON.APAccountRef();
        purchaseOrder.APAccountRef.name =    settings.APAccountRef_Name__c;                                       // 'Accounts Payable';                                      //'Accounts Payable (A/P)'; 
        purchaseOrder.APAccountRef.value =   settings.APAccountRef_Value__c;                                          //'179';                                     //'33';
        

       
        
        List<QuoteLineItem> qliList = vendorToQuoteLineItemsMap.get(vendorName);
        purchaseOrder.DocNumber = generateQuoteName(qliList[0].quote.Name, poIndex);

        purchaseOrder.CustomField = new List<QBPurchaseOrderJSON.CustomField>();

        QBPurchaseOrderJSON.CustomField soNumber= new QBPurchaseOrderJSON.CustomField();
        //soNumber.StringValue = qliList[0].quote.Name.length() > 31 ? qliList[0].quote.Name.substring(0, 31) : qliList[0].quote.Name;

        soNumber.StringValue = qliList[0].quote.Name.length() > 31 ? qliList[0].quote.Name.substring(0, 31) : qliList[0].quote.Name;
        soNumber.Type = 'StringType';
        soNumber.Name = 'S.O. Number';
        soNumber.DefinitionId = settings.S_O_Number_Value__c;
        
        purchaseOrder.PrivateNote = qliList[0].quote.QuoteNumber;

        
   /*     purchaseOrder.ShipAddr = new QBPurchaseOrderJSON.ShipAddr();
        purchaseOrder.ShipAddr.Line1 = qliList[0].quote.Account.ShippingStreet;
       // purchaseOrder.ShipAddr.Line2 = qliList[0].quote.Account.ShippingStreet;
        purchaseOrder.ShipAddr.City = qliList[0].quote.Account.ShippingCity;
        purchaseOrder.ShipAddr.PostalCode = qliList[0].quote.Account.ShippingPostalCode;
        purchaseOrder.ShipAddr.CountrySubDivisionCode = qliList[0].quote.Account.ShippingState  +' '+qliList[0].quote.Account.ShippingCountryCode;*/
        
        purchaseOrder.CustomField.add(soNumber);
        
        purchaseOrder.Line = new List<QBPurchaseOrderJSON.LineItem>();
        Integer lineCounter = 1;
        Set<String> notesSet = new Set<String>();

        for(QuoteLineItem qli : vendorToQuoteLineItemsMap.get(vendorName)){
            QBPurchaseOrderJSON.LineItem lineItem = new QBPurchaseOrderJSON.LineItem();
            lineItem.Id = String.valueOf(lineCounter);
            
            lineItem.DetailType = 'ItemBasedExpenseLineDetail';
            String finish =  qli.Finishes_Text__c != null?  qli.Finishes_Text__c:'';
            String notes = qli.Notes__c != null ? qli.Notes__c : (qli.Product2.Notes__c != null ? qli.Product2.Notes__c : '');
            List<String> descParts = new List<String>();
            if (qli.Product2 != null && String.isNotBlank(qli.Product2.Name)) descParts.add(qli.Product2.Name);
            if (String.isNotBlank(qli.Description)) descParts.add(qli.Description);
            if (String.isNotBlank(finish)) descParts.add('Finishes: ' + finish);
            if (String.isNotBlank(qli.Overall_Drop__c)) descParts.add('Overall Drop: ' + qli.Overall_Drop__c);
            if (String.isNotBlank(qli.COM__c)) descParts.add('COM: ' + qli.COM__c);
            if (String.isNotBlank(notes)) descParts.add('Notes: ' + notes);
            String description = String.join(descParts, '\n');

            if (description.length() > 4000) {
                description = description.substring(0, 4000);
            }

            lineItem.Description = description;

            if (String.isNotBlank(notes)) {
                notesSet.add(notes.trim());
            }
            
            QBPurchaseOrderJSON.ItemBasedExpenseLineDetail detail = new QBPurchaseOrderJSON.ItemBasedExpenseLineDetail();
            
            QBPurchaseOrderJSON.ItemRef itemRef = new QBPurchaseOrderJSON.ItemRef();
            System.debug('ProductId@@'+qli.Product2.Id);
            itemRef.value = vendorToItemId.get(vendorName); //qli.Product2.Quick_Books_Id__c;
            itemRef.name = vendorName;
            detail.ItemRef = itemRef;
            if(vendorToPrice != null && vendorToPrice.containsKey(vendorName)){
                Integer percentage = Integer.valueOf(vendorToPrice.get(vendorName));
                
                if (percentage > 0) {
                    Integer discountPercentage = Math.min(100, percentage);
                    detail.UnitPrice = qli.UnitPrice * (100 - discountPercentage) / 100;
                } else {
                    detail.UnitPrice = qli.UnitPrice; // No discount if 0
                }
            }else{
                detail.UnitPrice = qli.UnitPrice;
            }
            lineItem.Amount = detail.UnitPrice * Integer.valueOf(qli.Quantity);
            detail.Qty = Integer.valueOf(qli.Quantity);
            
            QBPurchaseOrderJSON.TaxCodeRef taxCode = new QBPurchaseOrderJSON.TaxCodeRef();
            taxCode.value = 'TAX';
            detail.TaxCodeRef = taxCode;
            
            lineItem.ItemBasedExpenseLineDetail = detail;
            
            purchaseOrder.Line.add(lineItem);
            lineCounter++;
        }
        purchaseOrder.Memo = String.join(new List<String>(notesSet), '\n');
        String jsonPayload = JSON.serializePretty(purchaseOrder);
        System.debug('jsonPayload@@'+jsonPayload);
        
        return jsonPayload;
    }
    
    public static String getAccessToken() {
        settings = [SELECT Id, Refresh_Token__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c,Shipping_and_Handling_Product_Name__c,APAccountRef_Name__c,APAccountRef_Value__c,S_O_Number_Value__c 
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
    
        public class AuthenticationException extends Exception {}
    
     public class PurchaseOrderWrapper {
        public String vendorName;
        public String purchaseOrderId;
        public String syncToken;
        
        public PurchaseOrderWrapper(String vendorName, String purchaseOrderId, String syncToken) {
            this.vendorName = vendorName;
            this.purchaseOrderId = purchaseOrderId;
            this.syncToken = syncToken;
        }
    }

    public static String generateQuoteName(String baseName, Integer poIndex) {
        if (poIndex == 0) {
            return baseName.length() > 21 ? baseName.substring(0, 21) : baseName;
        }
        
        String suffix = getSuffix(poIndex);
        Integer maxBaseLength = 21 - suffix.length();
        String adjustedName = baseName.length() > maxBaseLength 
            ? baseName.substring(0, maxBaseLength) 
            : baseName;
        
        return adjustedName + suffix;
    }
    
    private static String getSuffix(Integer index) {
        Integer letterIndex = Math.mod(index - 1, 26);
        String letter = String.fromCharArray(new Integer[]{65 + letterIndex});
        
        if (index > 26) {
            Integer numberSuffix = (index - 1) / 26;
            letter += String.valueOf(numberSuffix);
        }
        
        return '_' + letter;
    }
}