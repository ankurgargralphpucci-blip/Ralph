@isTest
private class PreventDuplicateQuoteNameTest {

    @TestSetup
    static void setupTestData() {
        Config__c cs = new Config__c(
            Name = 'Default',
            Disable_UpdateSalesGoalOnAccount__c = true,
            Disable_AutoSyncQuotesToQB__c = true,
            Disable_CreateOpportunityLineItem__c = true,
            Disable_Custom_Product_Validation__c = true,
            Disable_OpportunityAccesstrigger__c = true,
            Disable_ProductTrigger__c = true,
            Disable_UpdateDesignerAndDescTrigger__c = true,
            Disable_UpdateFinishesOnQLI__c = true,
            Disable_UpdateProductEntriesTrigger__c = true
        );
        insert cs;

        AVA_SFCLOUD__AvaTax__c avaTaxSettings = new AVA_SFCLOUD__AvaTax__c(
            Name = 'AvaTax Config',
            AVA_SFCLOUD__Disable_AvaTax_Triggers__c = true
        );
        insert avaTaxSettings;

        Account acct = new Account(Name = 'Dup Quote Name Test Account');
        insert acct;

        Opportunity opp = new Opportunity(
            Name      = 'Dup Quote Name Test Opp',
            AccountId = acct.Id,
            StageName = 'Proposal',
            CloseDate = Date.today().addDays(30)
        );
        insert opp;
    }

    private static Quote buildQuote(String name) {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Dup Quote Name Test Opp' LIMIT 1];
        return new Quote(
            Name             = name,
            OpportunityId    = opp.Id,
            Pricebook2Id     = Test.getStandardPricebookId(),
            Payment_Terms__c = '50% Deposit'
        );
    }

    // Baseline: a fresh, unique name inserts cleanly.
    @isTest
    static void uniqueInsertAllowed() {
        Test.startTest();
        insert buildQuote('DUPTEST-001');
        Test.stopTest();

        System.assertEquals(1,
            [SELECT COUNT() FROM Quote WHERE Name = 'DUPTEST-001'],
            'Unique-named Quote should insert.'
        );
    }

    // Inserting a second Quote whose Name already exists in the org is blocked.
    @isTest
    static void duplicateInsertBlocked() {
        insert buildQuote('DUPTEST-002');

        Test.startTest();
        Boolean errored = false;
        try {
            insert buildQuote('DUPTEST-002');
        } catch (DmlException e) {
            errored = true;
            System.assert(e.getMessage().contains('already in use'),
                'Expected duplicate-name error, got: ' + e.getMessage());
        }
        Test.stopTest();

        System.assert(errored, 'Duplicate-named insert should have been blocked.');
    }

    // Two new Quotes with the same Name in a single save fail (in-batch dup).
    @isTest
    static void duplicatesInSameBatchBlocked() {
        Test.startTest();
        Boolean errored = false;
        try {
            insert new List<Quote>{
                buildQuote('DUPTEST-003'),
                buildQuote('DUPTEST-003')
            };
        } catch (DmlException e) {
            errored = true;
        }
        Test.stopTest();

        System.assert(errored, 'In-batch duplicate insert should have been blocked.');
    }

    // The fix: updating a Quote without touching Name must pass through, even though
    // the trigger previously ran the uniqueness check on every update.
    @isTest
    static void statusOnlyUpdateAllowed() {
        Quote q = buildQuote('DUPTEST-004');
        insert q;

        Test.startTest();
        q.Status = 'Denied';
        update q;
        Test.stopTest();

        Quote reloaded = [SELECT Status FROM Quote WHERE Id = :q.Id];
        System.assertEquals('Denied', reloaded.Status,
            'Status-only update on Quote should succeed without tripping name-uniqueness check.');
    }

    // Renaming a Quote to a Name that exists on another Quote is blocked.
    @isTest
    static void renameToExistingNameBlocked() {
        insert buildQuote('DUPTEST-005-A');
        Quote q2 = buildQuote('DUPTEST-005-B');
        insert q2;

        Test.startTest();
        Boolean errored = false;
        try {
            q2.Name = 'DUPTEST-005-A';
            update q2;
        } catch (DmlException e) {
            errored = true;
            System.assert(e.getMessage().contains('already in use'),
                'Expected duplicate-name error, got: ' + e.getMessage());
        }
        Test.stopTest();

        System.assert(errored, 'Renaming to an existing Name should be blocked.');
    }

    // Renaming a Quote to a fresh Name is allowed.
    @isTest
    static void renameToFreshNameAllowed() {
        Quote q = buildQuote('DUPTEST-006-OLD');
        insert q;

        Test.startTest();
        q.Name = 'DUPTEST-006-NEW';
        update q;
        Test.stopTest();

        Quote reloaded = [SELECT Name FROM Quote WHERE Id = :q.Id];
        System.assertEquals('DUPTEST-006-NEW', reloaded.Name,
            'Rename to a fresh Name should succeed.');
    }
}