public with sharing class RefreshQBStatusAction {

    @InvocableMethod(label='Refresh QB Status' description='Pulls the latest invoice balance from QuickBooks for the synced quote on the given Opportunity. Reuses QBPaymentUpdate.sendQuote, so the same logic that runs in the nightly batch fires on demand.')
    public static List<Result> refresh(List<Request> requests) {
        List<Result> results = new List<Result>();

        for (Request req : requests) {
            Result r = new Result();

            try {
                if (req.opportunityId == null) {
                    r.success = false;
                    r.message = 'No Opportunity Id provided.';
                    results.add(r);
                    continue;
                }

                List<Opportunity> opps = [
                    SELECT Id, SyncedQuoteId
                    FROM Opportunity
                    WHERE Id = :req.opportunityId
                    LIMIT 1
                ];

                if (opps.isEmpty() || opps[0].SyncedQuoteId == null) {
                    r.success = false;
                    r.message = 'No synced quote on this opportunity yet — nothing to refresh.';
                    results.add(r);
                    continue;
                }

                List<Quote> quotes = [
                    SELECT Id, Name, Account.Quick_Books_Id__c, QB_Due_Amount__c,
                           AccountId, Quick_Books_Id__c, Quick_Books_Sync_Status__c,
                           QB_Sync_Token__c
                    FROM Quote
                    WHERE Id = :opps[0].SyncedQuoteId
                    LIMIT 1
                ];

                if (quotes.isEmpty() || quotes[0].Quick_Books_Id__c == null) {
                    r.success = false;
                    r.message = 'This quote has not been pushed to QuickBooks yet.';
                    results.add(r);
                    continue;
                }

                QBPaymentUpdate qbu = new QBPaymentUpdate();
                Boolean invoiced = qbu.sendQuote(quotes[0]);

                if (invoiced) {
                    r.success = true;
                    r.message = 'QuickBooks status refreshed. Page will update with the latest invoice balance.';
                } else {
                    r.success = false;
                    r.message = 'No QuickBooks invoice exists for this quote yet.';
                }
            } catch (Exception ex) {
                r.success = false;
                r.message = 'Refresh failed: ' + ex.getMessage();
            }

            results.add(r);
        }

        return results;
    }

    public class Request {
        @InvocableVariable(label='Opportunity Id' required=true)
        public Id opportunityId;
    }

    public class Result {
        @InvocableVariable(label='Success')
        public Boolean success;
        @InvocableVariable(label='Message')
        public String message;
    }
}