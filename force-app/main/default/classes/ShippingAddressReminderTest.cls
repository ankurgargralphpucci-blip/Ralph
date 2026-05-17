@isTest
private class ShippingAddressReminderTest {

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
            Disable_UpdateProductEntriesTrigger__c = true,
            Shipping_Reminder_Recipients__c = 'taylor@ralphpucci.com',
            Disable_Shipping_Reminders__c = false
        );
        insert cs;

        AVA_SFCLOUD__AvaTax__c avaTaxSettings = new AVA_SFCLOUD__AvaTax__c(
            Name = 'AvaTax Config',
            AVA_SFCLOUD__Disable_AvaTax_Triggers__c = true
        );
        insert avaTaxSettings;

        Account acct = new Account(Name = 'Test Client');
        insert acct;

        Id stdPricebookId = Test.getStandardPricebookId();

        // Opp 1: 35 days old, no shipping address — should get 30-day reminder
        Opportunity opp1 = new Opportunity(
            Name        = 'Test Order No Address',
            AccountId   = acct.Id,
            StageName   = 'Closed/ Won (Deposit Received)',
            CloseDate   = Date.today().addDays(-35),
            Amount      = 10000
        );
        insert opp1;

        Quote q1 = new Quote(
            Name            = 'MK26-NOADDR',
            OpportunityId   = opp1.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q1;

        opp1.SyncedQuoteId = q1.Id;
        update opp1;

        // Opp 2: 85 days old, 30-day already sent — should get 80-day reminder
        Opportunity opp2 = new Opportunity(
            Name        = 'Test Order 80 Day',
            AccountId   = acct.Id,
            StageName   = 'Closed/ Won (Deposit Received)',
            CloseDate   = Date.today().addDays(-85),
            Amount      = 20000,
            Shipping_Reminder_30_Sent__c = Date.today().addDays(-55)
        );
        insert opp2;

        Quote q2 = new Quote(
            Name            = 'MK26-80DAY',
            OpportunityId   = opp2.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q2;

        opp2.SyncedQuoteId = q2.Id;
        update opp2;

        // Opp 3: 35 days old, HAS shipping address — should be skipped
        Opportunity opp3 = new Opportunity(
            Name        = 'Test Order With Address',
            AccountId   = acct.Id,
            StageName   = 'Closed/ Won (Deposit Received)',
            CloseDate   = Date.today().addDays(-35),
            Amount      = 15000
        );
        insert opp3;

        Quote q3 = new Quote(
            Name               = 'MK26-HASADDR',
            OpportunityId      = opp3.Id,
            Pricebook2Id       = stdPricebookId,
            Payment_Terms__c   = '50% Deposit',
            ShippingStreet     = '260 Park Avenue South',
            ShippingCity       = 'New York',
            ShippingStateCode  = 'NY',
            ShippingPostalCode = '10010',
            ShippingCountryCode = 'US'
        );
        insert q3;

        opp3.SyncedQuoteId = q3.Id;
        update opp3;

        // Opp 4: 35 days old, Fulfillment_Status__c = 'Shipped' — should be skipped
        Opportunity opp4 = new Opportunity(
            Name                  = 'Test Order Shipped',
            AccountId             = acct.Id,
            StageName             = 'Closed/ Won (Deposit Received)',
            CloseDate             = Date.today().addDays(-35),
            Amount                = 12000,
            Fulfillment_Status__c = 'Shipped'
        );
        insert opp4;

        Quote q4 = new Quote(
            Name            = 'MK26-SHIPPED',
            OpportunityId   = opp4.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q4;

        opp4.SyncedQuoteId = q4.Id;
        update opp4;
    }

    @isTest
    static void testSchedulerExecutes() {
        Test.startTest();
        String jobId = System.schedule(
            'Test Shipping Reminder',
            '0 0 13 ? * MON-FRI',
            new ShippingAddressReminder()
        );
        Test.stopTest();

        CronTrigger ct = [SELECT State FROM CronTrigger WHERE Id = :jobId];
        System.assertEquals('WAITING', ct.State, 'Job should be scheduled');
    }

    @isTest
    static void testSends30DayReminder() {
        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        Opportunity opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test Order No Address'];
        System.assertNotEquals(null, opp.Shipping_Reminder_30_Sent__c, '30-day reminder date should be stamped');
        System.assertEquals(Date.today(), opp.Shipping_Reminder_30_Sent__c, 'Should be stamped with today');
    }

    @isTest
    static void testSends80DayReminder() {
        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        Opportunity opp = [SELECT Shipping_Reminder_80_Sent__c FROM Opportunity WHERE Name = 'Test Order 80 Day'];
        System.assertNotEquals(null, opp.Shipping_Reminder_80_Sent__c, '80-day reminder date should be stamped');
        System.assertEquals(Date.today(), opp.Shipping_Reminder_80_Sent__c, 'Should be stamped with today');
    }

    @isTest
    static void testSkipsWhenAddressPresent() {
        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        Opportunity opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test Order With Address'];
        System.assertEquals(null, opp.Shipping_Reminder_30_Sent__c, 'Should not send reminder when address exists');
    }

    @isTest
    static void testSkipsWhenShipped() {
        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        Opportunity opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test Order Shipped'];
        System.assertEquals(null, opp.Shipping_Reminder_30_Sent__c, 'Should not send reminder when shipped');
    }

    @isTest
    static void testSkipsWhenFulfilled() {
        // Verify the SOQL NOT IN filter works — the 'Test Order Shipped' opp
        // has Fulfillment_Status__c = 'Shipped' and should be excluded.
        // 'Delivered' is also excluded by the same NOT IN clause.
        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        // Verify the Shipped opp was not touched
        Opportunity shipped = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test Order Shipped'];
        System.assertEquals(null, shipped.Shipping_Reminder_30_Sent__c,
            'Should not send reminder when Fulfillment Status is Shipped or Delivered');

        // Verify the non-shipped opp WAS touched (control check)
        Opportunity noAddr = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test Order No Address'];
        System.assertNotEquals(null, noAddr.Shipping_Reminder_30_Sent__c,
            'Non-shipped opp without address should receive reminder');
    }

    @isTest
    static void testSkipsWhenAlreadySent() {
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Order No Address'];
        opp.Shipping_Reminder_30_Sent__c = Date.today().addDays(-5);
        update opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(Date.today().addDays(-5), opp.Shipping_Reminder_30_Sent__c,
            'Should not overwrite existing reminder date');
    }

    @isTest
    static void testDisabledViaKillSwitch() {
        Config__c config = Config__c.getInstance('Default');
        config.Disable_Shipping_Reminders__c = true;
        update config;

        Test.startTest();
        new ShippingAddressReminder().execute(null);
        Test.stopTest();

        System.assertEquals(0, Limits.getEmailInvocations(), 'Should not send when disabled');
    }

    @isTest
    static void testNoRecipientsStillSendsToOwner() {
        Config__c config = Config__c.getInstance('Default');
        config.Shipping_Reminder_Recipients__c = null;
        update config;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        Opportunity opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test Order No Address'];
        System.assertNotEquals(null, opp.Shipping_Reminder_30_Sent__c,
            'Should still send to owner even without additional recipients');
    }

    @isTest
    static void testEmailContent() {
        ShippingAddressReminder reminder = new ShippingAddressReminder();
        Opportunity opp = [
            SELECT Id, Name, CloseDate, Owner.Name, Owner.Email, Owner.FirstName,
                   SyncedQuoteId, SyncedQuote.Name, SyncedQuote.QuoteNumber
            FROM Opportunity WHERE Name = 'Test Order No Address'
        ];

        Test.startTest();
        String html = reminder.renderHtml(opp, 'MK26-NOADDR', 'Q-0001', 35, false, 'https://test.salesforce.com');
        Test.stopTest();

        System.assert(html.contains('alt="Ralph Pucci"'), 'Should contain brand logo image');
        System.assert(html.contains('Test Order No Address'), 'Should contain opportunity name');
        System.assert(html.contains('SHIPPING ADDRESS'), 'Should contain shipping address text');
        System.assert(html.contains('MK26-NOADDR'), 'Should contain quote name');
        System.assert(html.contains('35 days'), 'Should contain days since close');
        System.assert(html.contains('VIEW IN SALESFORCE'), 'Should contain CTA');

        // Test urgent version
        String urgentHtml = reminder.renderHtml(opp, 'MK26-NOADDR', 'Q-0001', 85, true, 'https://test.salesforce.com');
        System.assert(urgentHtml.contains('URGENT'), 'Urgent email should contain URGENT');
        System.assert(urgentHtml.contains('#c0392b'), 'Urgent email should use red accent');
    }

    @isTest
    static void testOppQualifiesForBothReminders() {
        // Regression test: an opp 85+ days old with neither reminder sent
        // used to cause "Duplicate id in list" because it appeared in both queries
        Account acct = [SELECT Id FROM Account LIMIT 1];
        Id stdPricebookId = Test.getStandardPricebookId();

        Opportunity opp = new Opportunity(
            Name      = 'Test Both Reminders',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today().addDays(-85),
            Amount    = 30000
        );
        insert opp;

        Quote q = new Quote(
            Name            = 'MK26-BOTH',
            OpportunityId   = opp.Id,
            Pricebook2Id    = stdPricebookId,
            Payment_Terms__c = '50% Deposit'
        );
        insert q;

        opp.SyncedQuoteId = q.Id;
        update opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_30_Sent__c, Shipping_Reminder_80_Sent__c
               FROM Opportunity WHERE Name = 'Test Both Reminders'];
        System.assertNotEquals(null, opp.Shipping_Reminder_80_Sent__c,
            'Should receive the urgent 80-day reminder');
        System.assertNotEquals(null, opp.Shipping_Reminder_30_Sent__c,
            '30-day field should also be stamped to prevent future mild reminder');
    }

    @isTest
    static void testSkipsWhenClientNeedByDateFarFuture() {
        // The Leigh fix: client said "not needed until end of year" — far future
        // need-by dates should suppress the reminder regardless of opp age.
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Order No Address'];
        opp.Client_Need_By_Date__c = Date.today().addDays(180);
        update opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(null, opp.Shipping_Reminder_30_Sent__c,
            'Should skip reminder when Client Need-By Date is more than 60 days out');
    }

    @isTest
    static void testStillSendsWhenClientNeedByDateSoon() {
        // Need-By within 60 days — client deadline is real, send reminder.
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Order No Address'];
        opp.Client_Need_By_Date__c = Date.today().addDays(30);
        update opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertNotEquals(null, opp.Shipping_Reminder_30_Sent__c,
            'Should send reminder when Client Need-By Date is within 60 days (real deadline)');
    }

    @isTest
    static void testStillSendsWhenClientNeedByDateBlank() {
        // Regression: blank Need-By Date = client is flexible / unspecified.
        // Original behavior unchanged — reminder still fires based on age.
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Order No Address'];
        // Client_Need_By_Date__c is null by default; verify we don't accidentally regress
        opp.Client_Need_By_Date__c = null;
        update opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertNotEquals(null, opp.Shipping_Reminder_30_Sent__c,
            'Should send reminder when Client Need-By Date is blank (no specific deadline)');
    }

    @isTest
    static void testEightyDaySuppressionWithFarFutureNeedBy() {
        // The 80-day urgent reminder also gets suppressed by far-future Need-By.
        Opportunity opp = [SELECT Id FROM Opportunity WHERE Name = 'Test Order 80 Day'];
        opp.Client_Need_By_Date__c = Date.today().addDays(180);
        update opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_80_Sent__c FROM Opportunity WHERE Id = :opp.Id];
        System.assertEquals(null, opp.Shipping_Reminder_80_Sent__c,
            'Should skip 80-day urgent reminder when Client Need-By Date is more than 60 days out');
    }

    @isTest
    static void testNoSyncedQuote() {
        // Create an opp without a synced quote
        Account acct = [SELECT Id FROM Account LIMIT 1];
        Opportunity opp = new Opportunity(
            Name      = 'Test No Synced Quote',
            AccountId = acct.Id,
            StageName = 'Closed/ Won (Deposit Received)',
            CloseDate = Date.today().addDays(-35),
            Amount    = 5000
        );
        insert opp;

        Test.startTest();
        new ShippingAddressReminder().sendReminders();
        Test.stopTest();

        opp = [SELECT Shipping_Reminder_30_Sent__c FROM Opportunity WHERE Name = 'Test No Synced Quote'];
        System.assertNotEquals(null, opp.Shipping_Reminder_30_Sent__c,
            'Should send reminder when no synced quote exists');
    }
}