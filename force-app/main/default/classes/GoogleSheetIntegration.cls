global class GoogleSheetIntegration implements Schedulable {
    
    global void execute(SchedulableContext sc) {
        makeCallout();
    }
    
    @Future(Callout=true)
    public static void makeCallout() {
        List<Product2> productsToInsert = new List<Product2>();
        List<Product2> productsToUpdate = new List<Product2>();
        
        Http http = new Http();
        HttpRequest request = new HttpRequest();
        request.setEndpoint(System.Label.Google_Sheet_Integration_Endpoint);
        request.setMethod('GET');
        request.setTimeout(120000);
        HttpResponse response = http.send(request);

        if (response.getStatusCode() == 302) {
            HttpRequest requestNew = new HttpRequest();
            requestNew.setEndpoint(response.getHeader('Location'));
            requestNew.setMethod('GET');
            requestNew.setTimeout(120000);
            HttpResponse responseNew = http.send(requestNew);
            
            try {
                if (responseNew.getStatusCode() == 200 || test.isRunningTest()) {
                    List<ProductsParser> products = (List<ProductsParser>)JSON.deserialize(responseNew.getBody(), List<ProductsParser>.class);
                    for (ProductsParser product : products) {
                        Product2 tempProduct = new Product2();
                        tempProduct.Designer__c = product.designer;
                        tempProduct.Collection__c = product.collection;
                        tempProduct.Name = product.productName;
                        tempProduct.Description = product.productDescription;
                        tempProduct.Price__c = !String.isBlank(product.netPrice) ? Decimal.valueOf(product.netPrice) : 0;
                        tempProduct.DisplayUrl = product.link;
                        tempProduct.Notes__c = product.notes;
                        tempProduct.ProductCode = product.code;
                        tempProduct.IsActive = true;
                        if (String.isNotBlank(product.finishes)) {
                            tempProduct.Finishes__c = getFinish(product.finishes);
                        }
                        if (String.isNotBlank(product.PucciFactoryMade)) {
                            tempProduct.Pucci_Factory_Made__c = product.PucciFactoryMade;
                        }
                        if (String.isNotBlank(product.PucciMade)) {
                            tempProduct.Pucci_Made__c = product.PucciMade;
                        }
                        if (String.isNotBlank(product.manufacturingLocation)) {
                            tempProduct.Manufacturing_Location__c = product.manufacturingLocation;
                        }
                        if (String.isNotBlank(product.producturl)) {
                            tempProduct.Product_Image_URL__c = product.producturl;
                        }
                        if (String.isBlank(product.productId)) {
                            productsToInsert.add(tempProduct);
                        } else {
                            tempProduct.Id = product.productId?.trim();
                            productsToUpdate.add(tempProduct);
                        }
                    }
                }
                System.debug('@@productsToInsert '+productsToInsert.size());
                System.debug('@@productsToUpdate '+productsToUpdate.size());
                updateAndCreateProducts(productsToInsert, productsToUpdate);
            } catch (System.exception ex) {
                system.debug('@@Exception'+ex.getStackTraceString());
                sendEmail('Exception :'+ex.getStackTraceString() +'<br/><br/> Message :'+ex.getMessage());
            }
        }
    }
    
    public static String getFinish(String finishValues) {
        List<String> finishes = new List<String>();
        for (String finish : finishValues.split(',')) {
            finishes.add(finish?.trim());
        }
        return String.join(finishes, ';');
    }
    
    public static void updateAndCreateProducts(List<Product2> productsToInsert, List<Product2> productsToUpdate) {
        List<Product2> changedProductsToUpdate = new List<Product2>();
        Map<Id, Product2> newMap = new Map<Id, Product2>(productsToUpdate);
        Map<Id, Product2> oldMap = new Map<Id, Product2>([SELECT Id, Designer__c, Collection__c, Name, Description, Price__c, DisplayUrl, 
                                                          Notes__c, ProductCode, Finishes__c, Pucci_Factory_Made__c, Pucci_Made__c, Manufacturing_Location__c,
                                                          Product_Image_URL__c
                                                          FROM Product2
                                                          WHERE Id IN :newMap.keySet()]);
        
        for (Product2 newProduct : newMap.values()) {
            Product2 oldProduct = oldMap.get(newProduct.Id);
            if (oldProduct != null) {
                if (isStringChanged(newProduct.Designer__c, oldProduct.Designer__c) 
                    || isStringChanged(newProduct.Collection__c, oldProduct.Collection__c)
                    || isStringChanged(newProduct.Name, oldProduct.Name)
                    || isStringChanged(newProduct.Description, oldProduct.Description)
                    || isDecimalChanged(newProduct.Price__c, oldProduct.Price__c)
                    || isStringChanged(newProduct.DisplayUrl, oldProduct.DisplayUrl)
                    || isStringChanged(newProduct.Notes__c, oldProduct.Notes__c)
                    || isStringChanged(newProduct.ProductCode, oldProduct.ProductCode)
                    || isStringChanged(newProduct.Finishes__c, oldProduct.Finishes__c)
                    || isStringChanged(newProduct.Pucci_Factory_Made__c, oldProduct.Pucci_Factory_Made__c)
                    || isStringChanged(newProduct.Pucci_Made__c, oldProduct.Pucci_Made__c)
                    || isStringChanged(newProduct.Manufacturing_Location__c, oldProduct.Manufacturing_Location__c)
                    || isStringChanged(newProduct.Product_Image_URL__c, oldProduct.Product_Image_URL__c)) {
                        System.debug('@@changedProductsToUpdate '+oldProduct);
                        changedProductsToUpdate.add(newProduct);
                    }
            }
            
        }
        
        System.debug('@@productsToInsert'+productsToInsert);
        if (!productsToInsert.isEmpty()) {
            insert productsToInsert;
            String successMessage = 'Hi Team,<br/>From the Google Sheet, '+
                'new product records are generated in Salesforce. '+
                'To prevent the creation of duplicates, kindly incorporate Salesforce IDs into the sheet.';
            sendEmail(successMessage);
        }
        
        System.debug('@@changedProductsToUpdate'+changedProductsToUpdate);
        if (!changedProductsToUpdate.isEmpty()) {
            update changedProductsToUpdate;
        }  
    }
    
    public static void sendEmail(String message) {
        Config__c cs = Config__c.getInstance('Default');
        List<String> emails = cs.Google_Integration_Email_Notification__c.split(';');
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setToAddresses(emails);
        mail.setSubject('Google Integration Notification');
        mail.setHtmlBody(message);
        messaging.sendEmail(new Messaging.SingleEmailMessage[]{mail});
    }
    
    public static boolean isStringChanged(String newValue, String oldValue) {
        if ((String.isNotBlank(newValue) || String.isNotBlank(oldValue))) {
            String newValueTemp = String.isNotBlank(newValue) ? newValue.trim() : null;
            String oldValueTemp = String.isNotBlank(oldValue) ? oldValue.trim() : null;
            if (newValueTemp != oldValueTemp) {
                return true;
            }
        }
        return false;
    }
    
    public static boolean isDecimalChanged(Decimal newValue, Decimal oldValue) {
        return newValue != oldValue ? true : false;
    }
    
    public class ProductsParser {
        public String productID;
        public String designer;
        public String collection;
        public String productName;
        public String productDescription;
        public String netPrice;
        public String link;
        public String notes;
        public String code;
        public String finishes;
        public String pucciFactoryMade;
        public String pucciMade;
        public String manufacturingLocation;
        public String productUrl;
    }
}