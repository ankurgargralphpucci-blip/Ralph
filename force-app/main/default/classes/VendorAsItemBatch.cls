public class VendorAsItemBatch  implements Database.Batchable<String>, Database.AllowsCallouts {
    static QuickBooks_Settings__c settings;
    static String accessToken;
    
    public Iterable<String> start(Database.BatchableContext bc) {
        // Use normalized key map to ensure uniqueness
        Map<String, String> normalizedToOriginal = new Map<String, String>();
        
        // Step 1: Describe picklist values from both fields
        List<Schema.PicklistEntry> productPicklistValues = Product2.QB_Vendor__c.getDescribe().getPicklistValues();
        List<Schema.PicklistEntry> qliPicklistValues = QuoteLineItem.QB_Vendor__c.getDescribe().getPicklistValues();
        
        // Step 2: Fetch all custom settings
        Map<String, QB_Vendor_As_Product_List__c> vendorSettings = new Map<String, QB_Vendor_As_Product_List__c>();
        for (QB_Vendor_As_Product_List__c setting : [
            SELECT Vendor_Name__c, QB_ID__c FROM QB_Vendor_As_Product_List__c
        ]) {
            if (setting.Vendor_Name__c != null) {
                vendorSettings.put(setting.Vendor_Name__c.trim().toLowerCase(), setting);
            }
        }
        
        // Step 3: Process picklist values from Product2
        for (Schema.PicklistEntry entry : productPicklistValues) {
            String original = entry.getValue();
            String normalized = original.trim().toLowerCase();
            QB_Vendor_As_Product_List__c setting = vendorSettings.get(normalized);
            
            if ((setting == null || String.isBlank(setting.QB_ID__c)) && !Test.isRunningTest()) {
                normalizedToOriginal.put(normalized, original);
            }
        }
        
        // Step 4: Process picklist values from QuoteLineItem
        for (Schema.PicklistEntry entry : qliPicklistValues) {
            String original = entry.getValue();
            String normalized = original.trim().toLowerCase();
            QB_Vendor_As_Product_List__c setting = vendorSettings.get(normalized);
            
            if ((setting == null || String.isBlank(setting.QB_ID__c)) && !Test.isRunningTest()) {
                normalizedToOriginal.put(normalized, original);
            }
        }
        
        // Step 5: Handle test context
        if (Test.isRunningTest()) {
            normalizedToOriginal.put('test vendor', 'Test Vendor');
        }
        
        return normalizedToOriginal.values(); // Unique vendor names only
    }
    
    public void execute(Database.BatchableContext BC, List<String> scope)
    {
        accessToken = getAccessToken();
        
        for(String s: scope){
            System.debug(s);
            QB_Vendor_As_Product_List__c	 newObj = CreateItem(s);
            update settings;
            upsert newObj;
        }
    }
    public void finish(Database.BatchableContext BC) {
    }
    
    public static QB_Vendor_As_Product_List__c	 CreateItem(String vendor) {
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(settings.Base_Url__c+'item?minorversion=73');
        request.setMethod('POST');
        request.setHeader('Authorization', 'Bearer ' + accessToken);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Accept', 'application/json');
        request.setBody(CreateItemJSON(vendor));
        
        HttpResponse response = http.send(request);
        System.debug('@@CreateItem '+ response.getBody());
        QB_Vendor_As_Product_List__c	 newObj = handleCreateItemResponse(response, vendor);
        return newObj;
    }
    
    public static String CreateItemJSON(String Vendor) {
        Map<String, Object> itemPayload = new Map<String, Object>();
        itemPayload.put('Name', Vendor);
        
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
        itemPayload.put('Type','NonInventory');
        
        Map<String, Object> expenseAccountRef = new Map<String, Object>();
        expenseAccountRef.put('name', 'Cost of Goods Sold');
        expenseAccountRef.put('value', '80');
        itemPayload.put('ExpenseAccountRef', expenseAccountRef);
        itemPayload.put('Description', 'Vendor As Item'+ Vendor);
        String jsonPayload = JSON.serialize(itemPayload);
        
        System.debug('Generated JSON Payload for QBO: ' + jsonPayload);
        return jsonPayload;
    }
    
    private static QB_Vendor_As_Product_List__c	 handleCreateItemResponse(HttpResponse response, String product) {
        System.debug('Response@@' + response.getBody());
        
        if (response.getStatusCode() == 200) {
            QBProductParser productData = (QBProductParser) JSON.deserialize(response.getBody(), QBProductParser.class);
            String newQBId = productData.Item.Id;
            
            // Update the custom setting or custom object
            List<QB_Vendor_As_Product_List__c> vendorRecords = [
                SELECT Id, Vendor_Name__c, QB_ID__c
                FROM QB_Vendor_As_Product_List__c
                WHERE Vendor_Name__c = :product
                LIMIT 1
            ];
            QB_Vendor_As_Product_List__c newObj = new QB_Vendor_As_Product_List__c();
            if (!vendorRecords.isEmpty()) {
                newObj = vendorRecords[0];
                newObj.QB_ID__c = newQBId;
            } else {
                NewObj.name = product;
                newObj.Vendor_Name__c = product;
                newObj.QB_ID__c = newQBId;
            }
            return newObj;
        }
        return null;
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
    
    public class AuthenticationException extends Exception {}
    
}