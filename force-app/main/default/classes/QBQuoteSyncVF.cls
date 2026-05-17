public class QBQuoteSyncVF {
    public Id quoteId { get; private set; }
    public Boolean disableButton { get; set; }
    
    public QBQuoteSyncVF(ApexPages.StandardController controller) {
        if (controller != null && controller.getRecord() != null) {
            quoteId = controller.getId();
            if (quoteId == null) {
                ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, ' No Quote Id provided.'));
            }
        }
        
        QuickBooks_Settings__c settings = QuickBooks_Settings__c.getInstance();
        if (settings.QB_Users_List__c != null) {
            List<Id> validUserIds = settings.QB_Users_List__c.split(';');
            if (!validUserIds.contains( UserInfo.getUserId())) {
                disableButton = true;
                ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Warning, 'You do not have sufficient privileges.')); 
            } else {
                disableButton = false;
            }
        }
    }
    
    public void init() {
        //QBQuoteSync.sendQuote(quoteId);
        Quote quoteRecord = [
            SELECT Account.Website
            FROM Quote 
            WHERE Id = :quoteId
            LIMIT 1
        ];
        
        if (quoteRecord.Account.Website == null) {
            ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Warning, ' Please update website on Account')); 
            
        }
        
        List<Id> productIds = new List<Id>();
        List<QuoteLineItem> lineItems = [SELECT Id, Product2Id
                                         FROM QuoteLineItem
                                         WHERE QuoteId = :quoteId AND Product2Id != null];
        
        for (QuoteLineItem lineItem : lineItems) {
            productIds.add(lineItem.Product2Id);
        }
        
        List<Product2> products = [
            SELECT Id, Name, OnHand__c, QuickBooks_Item_Type__c, Quick_Books_Id__c
            FROM Product2
            WHERE Id IN: productIds
        ];
        
        
        if (ApexPages.hasMessages()) {
            return;
        } 
        
        QBSyncHelper.sendQuote(quoteId);	
        ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Info, ' Records Synced Successfully.'));        
    }
    
    public void getPayment() {
        Quote quoteRecord = [
            SELECT Id, Account.Quick_Books_Id__c,QB_Due_Amount__c, AccountId,Quick_Books_Id__c,Quick_Books_Sync_Status__c,QB_Sync_Token__c,QB_Invoice_No__c,QB_Amount_Received__c, QB_Total_Amount__c
            FROM Quote 
            WHERE Id =: quoteId
            LIMIT 1
        ];
        
        if (quoteRecord.Quick_Books_Id__c == null) {
            ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Warning, ' Please Sync quote first'));
            
        }else{
            QBPaymentUpdate qbu = new QBPaymentUpdate();
            Boolean invoiced = qbu.sendQuote(quoteRecord);
            if(invoiced){
                ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Info, ' Record Updated Successfully.'));
            }else{
                ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR, ' Invoice is not yet created for this quote'));
            }
        }
    }
    
    public void createPO() {
        //QBQuoteSync.sendQuote(quoteId);
        Quote quoteRecord = [
            SELECT Account.Website
            FROM Quote 
            WHERE Id = :quoteId
            LIMIT 1
        ];
        
         List<QuoteLineItem> lineItems = [SELECT Id, Product2Id
                                         FROM QuoteLineItem
                                         WHERE QuoteId = :quoteId AND Product2Id != null AND Product2.QB_Vendor__c != null AND QB_Vendor__c != 'Ralph Pucci Factory'];
        
        if(lineItems.Size() == 0){
            ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Warning, ' Please update vendor to products to proceed further'));             
        }
        
        if(!test.isRunningTest()){
            QBSyncPoHelper.sendPO(quoteId);
        }
        ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.Info, ' Records Synced Successfully.'));        
    }
    
    public PageReference goBack() {
        if (quoteId != null) {
            PageReference pageRef = new PageReference('/' + quoteId);
            pageRef.setRedirect(true);
            return pageRef;
        }
        return null;
    }
}