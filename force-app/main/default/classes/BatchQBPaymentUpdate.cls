public class BatchQBPaymentUpdate implements Database.Batchable<sObject>, Database.Stateful,Database.AllowsCallouts  {
    public List<String> messages = new List<String>();
    QuickBooks_Settings__c  settings = QuickBooks_Settings__c.getInstance();

    public Database.QueryLocator start(Database.BatchableContext BC) {
        return Database.getQueryLocator([
            SELECT Id, Name,Account.Quick_Books_Id__c, QB_Due_Amount__c, AccountId, Quick_Books_Id__c, Quick_Books_Sync_Status__c, QB_Sync_Token__c 
            FROM Quote 
            WHERE Quick_Books_Id__c != NULL AND ( QB_Due_Amount__c > 0 OR QB_Due_Amount__c = null)
        ]);
    }
    
    public void execute(Database.BatchableContext BC, List<Quote> quoteList) {
        QBPaymentUpdate qbu = new QBPaymentUpdate();
        
        for (Quote quoteRecord : quoteList) {
            Boolean invoiced = qbu.sendQuote(quoteRecord);
            if (invoiced) {
                messages.add('Quote ID ' + quoteRecord.Name + ': Record Updated Successfully.');
            } else {
                messages.add('Quote ID ' + quoteRecord.Name + ': Invoice is not yet created for this quote.');
            }
        }
    }
    
    public void finish(Database.BatchableContext BC) {
        for (String msg : messages) {
            System.debug(msg);
        }
        if (!messages.isEmpty() && settings.Payment_Process_Receiver_Email__c != null) {
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{settings.Payment_Process_Receiver_Email__c});
            email.setSubject('Batch QB Payment Update Completed');
            email.setPlainTextBody(String.join(messages, '\n'));
            if(!test.isrunningTest())
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{email});
        }
    }  
    
}