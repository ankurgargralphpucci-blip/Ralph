global class SalesGoalBatch implements database.Batchable<sObject> {
    
    global database.QueryLocator start(Database.BatchableContext bc) {
        Sales_Goal_Setup__mdt cm = [SELECT Sales_Users__c FROM Sales_Goal_Setup__mdt LIMIT 1];            
        List<Id> userIds = cm.Sales_Users__c.split(',');
        String query = 'SELECT Id,Name, Email, FirstName, LastName, Profile.Name '+
            'FROM User '+ 
            'WHERE Id IN : userIds';
        return database.getQueryLocator(query);
    }
    
    global void execute(Database.BatchableContext bc, List<User> users) {
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();

        for (User usr : users) {
            Messaging.SingleEmailMessage semail = new Messaging.SingleEmailMessage();
            
            Messaging.EmailFileAttachment attach = new Messaging.EmailFileAttachment();
            PageReference pRef = page.SalesGoalBatchTemplate;
            pRef.getParameters().put('Id',(String)usr.id);
            
            Blob blb;
            if(Test.isRunningTest()) { 
                blb = blob.valueOf('Test.pdf');
            } else {
                blb = pRef.getContent();
            }
            attach.setFileName(usr.Name+' - Sales Goal.pdf');
            attach.setBody(blb);

            semail.setSubject('Sales Goals Report');
            semail.setToAddresses(new List<String> {usr.email});
            semail.setHtmlBody('Hi '+usr.FirstName+',<br/><br/>Please find the attached Sales Goal reports for this quarter.');
            semail.setFileAttachments(new List<Messaging.EmailFileAttachment>{attach});
            semail.setBccAddresses(new List<String> {'ankur824@gmail.com'});
            emails.add(semail);
        }

        messaging.sendEmail(emails);
    }
    
    global void finish(Database.BatchableContext bc) {
        
    }
}