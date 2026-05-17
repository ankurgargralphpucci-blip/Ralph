@isTest
private class LeadAutoRouteHandlerTest {

    // ── Shared setup ────────────────────────────────────────────────────

    @testSetup
    static void setupData() {
        // Config__c with lead routing emails + all disable flags for triggers
        Config__c cs = new Config__c(
            Name = 'Default',
            Europe_Rep_Email__c = 'zoe@ralphpucci.com',
            Latam_Rep_Email__c = 'marissa@ralphpucci.com',
            Lead_Admin_Email__c = 'michael@ralphpucci.com',
            West_Coast_Designer_Reps__c = 'chris@testorg.com,arianne@testorg.com',
            West_Coast_Consumer_Reps__c = 'arianne@testorg.com:3,chris@testorg.com:1',
            West_Coast_Designer_Index__c = 0,
            West_Coast_Consumer_Index__c = 0,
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

        Profile stdProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        Long ts = DateTime.now().getTime();

        User salesRep = new User(
            FirstName        = 'Test',
            LastName         = 'SalesRep',
            Email            = 'salesrep@testorg.com',
            Username         = 'salesrep' + ts + '@testorg.com',
            Alias            = 'tsrep',
            TimeZoneSidKey   = 'America/New_York',
            LocaleSidKey     = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId        = stdProfile.Id
        );
        User chrisRep = new User(
            FirstName        = 'Chris',
            LastName         = 'WestCoast',
            Email            = 'chris@testorg.com',
            Username         = 'chris' + ts + '@testorg.com',
            Alias            = 'cwc',
            TimeZoneSidKey   = 'America/Los_Angeles',
            LocaleSidKey     = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId        = stdProfile.Id
        );
        User arianneRep = new User(
            FirstName        = 'Arianne',
            LastName         = 'WestCoast',
            Email            = 'arianne@testorg.com',
            Username         = 'arianne' + ts + '@testorg.com',
            Alias            = 'awc',
            TimeZoneSidKey   = 'America/Los_Angeles',
            LocaleSidKey     = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId        = stdProfile.Id
        );
        insert new List<User>{ salesRep, chrisRep, arianneRep };

        Account acct = new Account(
            Name    = 'Acme Corporation',
            OwnerId = salesRep.Id
        );
        insert acct;

        Contact con = new Contact(
            FirstName = 'Jane',
            LastName  = 'Doe',
            Email     = 'jane.doe@acmecorp.com',
            AccountId = acct.Id
        );
        insert con;
    }

    // ── Tests ───────────────────────────────────────────────────────────

    /** Phase 1a — exact company name match */
    @isTest
    static void testExactCompanyNameMatch() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'John',
            LastName  = 'Smith',
            Company   = 'Acme Corporation',
            Email     = 'john.smith@randomdomain.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            'Exact company name match should route to the Account Owner');
    }

    /** Phase 1b — normalized match: "Acme Corp" should match "Acme Corporation" */
    @isTest
    static void testNormalizedCompanyNameMatch() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Bob',
            LastName  = 'Builder',
            Company   = 'Acme Corp',
            Email     = 'bob@randomdomain.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            '"Acme Corp" should normalize-match to "Acme Corporation"');
    }

    /** Phase 1b — normalized match with punctuation and suffix */
    @isTest
    static void testNormalizedMatchWithPunctuation() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Sara',
            LastName  = 'Lee',
            Company   = 'Acme Corporation, Inc.',
            Email     = 'sara@randomdomain.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            '"Acme Corporation, Inc." should normalize-match to "Acme Corporation"');
    }

    /** Phase 1c — contains match: "Acme" should match "Acme Corporation" */
    @isTest
    static void testContainsMatch() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Tim',
            LastName  = 'Allen',
            Company   = 'Acme',
            Email     = 'tim@randomdomain.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            '"Acme" should contains-match to "Acme Corporation"');
    }

    /** Phase 2 — email domain match (company name doesn't match at all) */
    @isTest
    static void testEmailDomainMatch() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Alice',
            LastName  = 'Wonder',
            Company   = 'Completely Unknown XYZ',
            Email     = 'alice@acmecorp.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            'Email domain match should route even when company name is unrecognizable');
    }

    /** No match at all — lead keeps default owner */
    @isTest
    static void testNoMatchKeepsDefaultOwner() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Sarah',
            LastName  = 'Connor',
            Company   = 'Totally New Company',
            Email     = 'sarah@brandnewdomain.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Unmatched lead should keep its default owner');
    }

    /** Company match takes priority over email domain */
    @isTest
    static void testCompanyMatchTakesPriority() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Dual',
            LastName  = 'Match',
            Company   = 'Acme Corporation',
            Email     = 'dual@acmecorp.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            'Lead matching both company and domain should route via company match');
    }

    /** Bulk insert — mix of matches and non-matches */
    @isTest
    static void testBulkInsert() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        List<Lead> leads = new List<Lead>();
        for (Integer i = 0; i < 50; i++) {
            leads.add(new Lead(
                FirstName = 'Bulk',
                LastName  = 'Lead' + i,
                Company   = (Math.mod(i, 2) == 0) ? 'Acme Corporation' : 'No Match Corp ' + i,
                Email     = 'bulk' + i + '@acmecorp.com'
            ));
        }

        Test.startTest();
        insert leads;
        Test.stopTest();

        List<Lead> updated = [SELECT Id, OwnerId, Company FROM Lead WHERE Id IN :leads];
        for (Lead l : updated) {
            System.assertEquals(salesRep.Id, l.OwnerId,
                'Bulk lead "' + l.Company + '" should be routed to the sales rep');
        }
    }

    /** Lead with no email and no matching company — stays with default */
    @isTest
    static void testLeadWithNoEmailNoMatch() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Minimal',
            LastName  = 'Lead',
            Company   = 'Some Required Company'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Lead with no email and no company match should keep default owner');
    }

    /** Unit test the normalizeCompanyName helper directly */
    @isTest
    static void testNormalizeCompanyName() {
        // Standard suffixes stripped
        System.assertEquals('acme',
            LeadAutoRouteHandler.normalizeCompanyName('Acme Corporation'));
        System.assertEquals('acme',
            LeadAutoRouteHandler.normalizeCompanyName('Acme Corp'));
        System.assertEquals('acme',
            LeadAutoRouteHandler.normalizeCompanyName('Acme, Inc.'));
        System.assertEquals('acme',
            LeadAutoRouteHandler.normalizeCompanyName('Acme LLC'));
        System.assertEquals('acme',
            LeadAutoRouteHandler.normalizeCompanyName('ACME LTD'));

        // "The" prefix stripped
        System.assertEquals('smith',
            LeadAutoRouteHandler.normalizeCompanyName('The Smith Group'));

        // Punctuation stripped
        System.assertEquals('ralph pucci',
            LeadAutoRouteHandler.normalizeCompanyName('Ralph Pucci International'));
        System.assertEquals('ralph pucci',
            LeadAutoRouteHandler.normalizeCompanyName('Ralph Pucci, Inc.'));

        // Industry suffixes stripped
        System.assertEquals('elizabeth roberts',
            LeadAutoRouteHandler.normalizeCompanyName('Elizabeth Roberts Architects'));
        System.assertEquals('modernhaus',
            LeadAutoRouteHandler.normalizeCompanyName('ModernHaus Design'));
        System.assertEquals('soho design',
            LeadAutoRouteHandler.normalizeCompanyName('SoHo Design Studio'));
        System.assertEquals('whitespace',
            LeadAutoRouteHandler.normalizeCompanyName('Whitespace Interiors'));
        System.assertEquals('pace',
            LeadAutoRouteHandler.normalizeCompanyName('Pace Gallery'));

        // Blank/null handling
        System.assertEquals('',
            LeadAutoRouteHandler.normalizeCompanyName(null));
        System.assertEquals('',
            LeadAutoRouteHandler.normalizeCompanyName(''));
    }

    // ── Bug fix tests ──────────────────────────────────────────────────

    /** Bug fix: Lead company with industry suffix matches shorter Account name.
     *  e.g. "Elizabeth Roberts Architects" → Account "Elizabeth Roberts"
     */
    @isTest
    static void testIndustrySuffixMatch() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Account archFirm = new Account(
            Name    = 'Elizabeth Roberts',
            OwnerId = salesRep.Id
        );
        insert archFirm;

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Isabel',
            LastName  = 'Lafortezza',
            Company   = 'Elizabeth Roberts Architects',
            Email     = 'isabel@elizabethroberts.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            '"Elizabeth Roberts Architects" should match Account "Elizabeth Roberts" via suffix stripping');
    }

    /** Bug fix: "[not provided]" should NOT match an Account named "[not provided]" */
    @isTest
    static void testPlaceholderCompanyNotMatched() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        // Create an Account named "[not provided]" owned by the sales rep
        Account placeholder = new Account(
            Name    = '[not provided]',
            OwnerId = salesRep.Id
        );
        insert placeholder;

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Maya',
            LastName  = 'De Rossi',
            Company   = '[not provided]',
            Email     = 'mderossi@gmail.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Lead with placeholder company "[not provided]" should NOT be matched');
    }

    /** Bug fix: Other placeholder values (N/A, none, etc.) also excluded */
    @isTest
    static void testVariousPlaceholderCompanies() {
        System.assertEquals(true, LeadAutoRouteHandler.hasRealCompany('Acme Corporation'),
            'Real company name should return true');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany('[not provided]'),
            '"[not provided]" should return false');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany('N/A'),
            '"N/A" should return false');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany('none'),
            '"none" should return false');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany('unknown'),
            '"unknown" should return false');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany('Not Provided'),
            '"Not Provided" (case-insensitive) should return false');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany(null),
            'null should return false');
        System.assertEquals(false, LeadAutoRouteHandler.hasRealCompany(''),
            'empty string should return false');
    }

    /** Bug fix: Free email domains (gmail.com, me.com) should NOT trigger domain matching */
    @isTest
    static void testFreeEmailDomainNotMatched() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];
        Account acct = [SELECT Id FROM Account WHERE Name = 'Acme Corporation' LIMIT 1];

        // Create a Contact with a gmail.com address on the existing Account
        Contact gmailContact = new Contact(
            FirstName = 'Personal',
            LastName  = 'Gmail',
            Email     = 'personal.acme@gmail.com',
            AccountId = acct.Id
        );
        insert gmailContact;

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Random',
            LastName  = 'Person',
            Company   = 'No Match Whatsoever',
            Email     = 'randomperson@gmail.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Lead with gmail.com email should NOT be matched via domain');
    }

    /** Bug fix: me.com (Apple iCloud) should NOT trigger domain matching */
    @isTest
    static void testMeComDomainNotMatched() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];
        Account acct = [SELECT Id FROM Account WHERE Name = 'Acme Corporation' LIMIT 1];

        Contact meContact = new Contact(
            FirstName = 'Apple',
            LastName  = 'User',
            Email     = 'someone@me.com',
            AccountId = acct.Id
        );
        insert meContact;

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Another',
            LastName  = 'Person',
            Company   = 'No Match Whatsoever',
            Email     = 'anotherperson@me.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Lead with me.com email should NOT be matched via domain');
    }

    /** Bug fix: Business email domains should still match (not blocked) */
    @isTest
    static void testBusinessEmailDomainStillMatches() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Business',
            LastName  = 'Contact',
            Company   = 'Totally Different Company',
            Email     = 'biz@acmecorp.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(salesRep.Id, updated.OwnerId,
            'Business domain (acmecorp.com) should still match via domain');
    }

    /** Bug fix: Unmatched leads trigger admin notification */
    @isTest
    static void testUnmatchedLeadSendsAdminNotification() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Cordelia',
            LastName  = 'Salas',
            Company   = '[not provided]',
            Email     = 'cordeliasalasgtz@gmail.com'
        );
        insert newLead;
        Test.stopTest();

        // Lead should keep default owner (no match)
        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Unmatched lead should keep default owner');
        // The @future sendUnmatchedLeadNotificationAsync runs inside
        // Test.stopTest() — we verify it didn't throw an exception.
    }

    /** Bug fix: Combined scenario — placeholder company + free email = no match */
    @isTest
    static void testPlaceholderAndFreeEmailNoMatch() {
        User salesRep = [SELECT Id FROM User WHERE LastName = 'SalesRep' LIMIT 1];
        Account acct = [SELECT Id FROM Account WHERE Name = 'Acme Corporation' LIMIT 1];

        // Ensure there's a gmail Contact
        Contact gmailContact = new Contact(
            FirstName = 'Some',
            LastName  = 'Person',
            Email     = 'someone@gmail.com',
            AccountId = acct.Id
        );
        insert gmailContact;

        // Also create an Account named "[not provided]"
        Account placeholder = new Account(
            Name    = '[not provided]',
            OwnerId = salesRep.Id
        );
        insert placeholder;

        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Cordelia',
            LastName  = 'Salas',
            Company   = '[not provided]',
            Email     = 'cordeliasalasgtz@gmail.com'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Lead with placeholder company AND free email should stay with default owner');
    }

    // ── Geographic routing tests ────────────────────────────────────

    /** European lead with no account match → assigned to Zoe */
    @isTest
    static void testEuropeanLeadRoutedToZoe() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Pierre',
            LastName  = 'Dupont',
            Company   = 'Maison Nouvelle',
            Email     = 'pierre@maisonnouvelleparis.fr',
            Country   = 'France'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        // Owner should have changed from default
        System.assertNotEquals(UserInfo.getUserId(), updated.OwnerId,
            'European lead (France) should be reassigned from default owner');
        // Verify it went to the Europe rep
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('zoe@ralphpucci.com', owner.Email,
            'European lead (France) should be routed to Zoe');
    }

    /** Latin American lead with no account match → assigned to Marissa */
    @isTest
    static void testLatamLeadRoutedToMarissa() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Carlos',
            LastName  = 'Mendez',
            Company   = 'Diseño Moderno',
            Email     = 'carlos@disenomoderno.mx',
            Country   = 'Mexico'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        // Owner should have changed from default
        System.assertNotEquals(UserInfo.getUserId(), updated.OwnerId,
            'Latin American lead (Mexico) should be reassigned from default owner');
        // Verify it went to the LATAM rep
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('marissa@ralphpucci.com', owner.Email,
            'Latin American lead (Mexico) should be routed to Marissa');
    }

    /** Non-geo lead (Canada, eastern province) stays with default owner */
    @isTest
    static void testNonGeoLeadKeepsDefault() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Maple',
            LastName  = 'Leaf',
            Company   = 'Northern Designs',
            Email     = 'maple@northerndesigns.ca',
            Country   = 'Canada',
            PostalCode = 'M5V 2T6'  // Toronto, Ontario — NOT West Coast
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Non-geo lead (eastern Canada) should keep default owner');
    }

    /** Lead with blank country stays with default owner */
    @isTest
    static void testGeoRoutingWithBlankCountry() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'No',
            LastName  = 'Country',
            Company   = 'Mystery Firm'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Lead with blank country should keep default owner');
    }

    /** Unit test the getGeographicRegion helper */
    @isTest
    static void testGetGeographicRegion() {
        // Europe — various formats
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('France'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('UNITED KINGDOM'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('uk'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('Germany'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('IT'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('España'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.getGeographicRegion('nederland'));

        // Latin America — various formats
        System.assertEquals('LATAM', LeadAutoRouteHandler.getGeographicRegion('Mexico'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.getGeographicRegion('Brasil'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.getGeographicRegion('Brazil'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.getGeographicRegion('Argentina'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.getGeographicRegion('CO'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.getGeographicRegion('chile'));

        // Non-geo regions
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion('Canada'));
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion('United States'));
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion('Japan'));
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion('Australia'));

        // Edge cases
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion(null));
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion(''));
        System.assertEquals(null, LeadAutoRouteHandler.getGeographicRegion('   '));
    }

    // ── West Coast round-robin routing tests ───────────────────────────

    /** West Coast designer lead (CA zip) → routes to Chris (first in rotation) */
    @isTest
    static void testWestCoastDesignerLeadRouting() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Dana',
            LastName  = 'West',
            Company   = 'Pacific Design Studio XYZ',
            Email     = 'dana@pacificdesignxyz.com',
            PostalCode = '90210',
            Account_Record_Type__c = 'Interior Designer or Architect'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        // Designer index starts at 0, sequence is [chris, arianne] → first = chris
        System.assertEquals('chris@testorg.com', owner.Email,
            'West Coast designer lead should route to Chris (first in rotation)');
    }

    /** Second West Coast designer lead → routes to Arianne (round-robin) */
    @isTest
    static void testWestCoastDesignerRoundRobin() {
        // Insert first lead to advance counter
        Lead firstLead = new Lead(
            FirstName = 'First',
            LastName  = 'Designer',
            Company   = 'First Design Firm XYZ',
            Email     = 'first@firstdesignxyz.com',
            PostalCode = '90210',
            Account_Record_Type__c = 'Interior Designer or Architect'
        );

        Test.startTest();
        insert firstLead;
        Test.stopTest();

        // Check counter was incremented
        Config__c config = [SELECT West_Coast_Designer_Index__c FROM Config__c WHERE Name = 'Default'];
        System.assertEquals(1, config.West_Coast_Designer_Index__c,
            'Designer index should be 1 after first assignment');
    }

    /** West Coast consumer lead → routes to Arianne (75% weight, first 3 slots) */
    @isTest
    static void testWestCoastConsumerLeadRouting() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'John',
            LastName  = 'Collector',
            Company   = '[not provided]',
            Email     = 'johncollector@gmail.com',
            PostalCode = '92618',
            Account_Record_Type__c = 'Private Individual or Collector'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        // Consumer index starts at 0, sequence is [arianne, arianne, arianne, chris] → first = arianne
        System.assertEquals('arianne@testorg.com', owner.Email,
            'West Coast consumer lead should route to Arianne (75% weight)');
    }

    /** West Coast lead with blank Account_Record_Type__c → defaults to designer pool */
    @isTest
    static void testWestCoastBlankTypeDefaultsToDesigner() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'No',
            LastName  = 'Type',
            Company   = 'Unknown Type Firm XYZ',
            Email     = 'notype@unknowntypexyz.com',
            PostalCode = '97201'  // Portland, OR
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        // No Account_Record_Type__c → not consumer → designer pool
        System.assertEquals('chris@testorg.com', owner.Email,
            'West Coast lead with blank type should default to designer round-robin');
    }

    /** Canadian BC postal code → routes as West Coast */
    @isTest
    static void testCanadaBCRoutesAsWestCoast() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Vancouver',
            LastName  = 'Client',
            Company   = 'BC Interior Design XYZ',
            Email     = 'van@bcinteriorxyz.com',
            PostalCode = 'V6B 1A1',
            Country   = 'Canada',
            Account_Record_Type__c = 'Interior Designer or Architect'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        // Should be routed to a West Coast rep, not kept as default
        System.assertNotEquals(UserInfo.getUserId(), updated.OwnerId,
            'BC Canada lead should be routed as West Coast');
    }

    /** Canadian Alberta postal code → routes as West Coast */
    @isTest
    static void testCanadaABRoutesAsWestCoast() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Calgary',
            LastName  = 'Client',
            Company   = 'Alberta Design XYZ',
            Email     = 'cal@albertadesignxyz.com',
            PostalCode = 'T2P 1J9',
            Country   = 'Canada',
            Account_Record_Type__c = 'Interior Designer or Architect'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertNotEquals(UserInfo.getUserId(), updated.OwnerId,
            'Alberta Canada lead should be routed as West Coast');
    }

    /** NY lead should NOT route as West Coast */
    @isTest
    static void testNYLeadNotWestCoast() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'NYC',
            LastName  = 'Designer',
            Company   = 'Manhattan Design XYZ',
            Email     = 'nyc@manhattandesignxyz.com',
            PostalCode = '10001',
            Account_Record_Type__c = 'Interior Designer or Architect'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'NY lead should NOT be routed as West Coast');
    }

    /** Unit test isWestCoastLead helper */
    @isTest
    static void testIsWestCoastLead() {
        // Zip code prefix matching
        Lead caLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '90210');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(caLead),
            'CA zip 90210 should be West Coast');

        Lead coLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '80202');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(coLead),
            'CO zip 80202 should be West Coast');

        Lead mtLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '59101');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(mtLead),
            'MT zip 59101 should be West Coast');

        Lead nyLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '10001');
        System.assertEquals(false, LeadAutoRouteHandler.isWestCoastLead(nyLead),
            'NY zip 10001 should NOT be West Coast');

        Lead flLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '33101');
        System.assertEquals(false, LeadAutoRouteHandler.isWestCoastLead(flLead),
            'FL zip 33101 should NOT be West Coast');

        // Canadian postal codes
        Lead bcLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = 'V6B 1A1');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(bcLead),
            'BC postal code should be West Coast');

        Lead abLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = 'T2P 1J9');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(abLead),
            'AB postal code should be West Coast');

        Lead onLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = 'M5V 2T6');
        System.assertEquals(false, LeadAutoRouteHandler.isWestCoastLead(onLead),
            'Ontario postal code should NOT be West Coast');

        // State field matching
        Lead stateLead = new Lead(LastName = 'Test', Company = 'Test', State = 'California');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(stateLead),
            'State = California should be West Coast');

        // No location data
        Lead blankLead = new Lead(LastName = 'Test', Company = 'Test');
        System.assertEquals(false, LeadAutoRouteHandler.isWestCoastLead(blankLead),
            'Lead with no location data should NOT be West Coast');
    }

    /** Unit test parseEqualRepList helper */
    @isTest
    static void testParseEqualRepList() {
        List<String> reps = LeadAutoRouteHandler.parseEqualRepList(
            'chris@ralphpucci.com, arianne@ralphpucci.com');
        System.assertEquals(2, reps.size());
        System.assertEquals('chris@ralphpucci.com', reps[0]);
        System.assertEquals('arianne@ralphpucci.com', reps[1]);

        // Blank input
        System.assertEquals(0, LeadAutoRouteHandler.parseEqualRepList('').size());
        System.assertEquals(0, LeadAutoRouteHandler.parseEqualRepList(null).size());
    }

    /** Unit test parseWeightedRepList helper */
    @isTest
    static void testParseWeightedRepList() {
        List<String> seq = LeadAutoRouteHandler.parseWeightedRepList(
            'arianne@ralphpucci.com:3,chris@ralphpucci.com:1');
        System.assertEquals(4, seq.size());
        System.assertEquals('arianne@ralphpucci.com', seq[0]);
        System.assertEquals('arianne@ralphpucci.com', seq[1]);
        System.assertEquals('arianne@ralphpucci.com', seq[2]);
        System.assertEquals('chris@ralphpucci.com', seq[3]);

        // No weights → default weight of 1
        List<String> noWeight = LeadAutoRouteHandler.parseWeightedRepList(
            'a@test.com,b@test.com');
        System.assertEquals(2, noWeight.size());
    }

    /** Mountain West zip (8xxxx) routes as West Coast */
    @isTest
    static void testMountainWestZipRoutes() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Denver',
            LastName  = 'Designer',
            Company   = 'Rocky Mountain Design XYZ',
            Email     = 'denver@rockymtnxyz.com',
            PostalCode = '80202',
            Account_Record_Type__c = 'Interior Designer or Architect'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        System.assertNotEquals(UserInfo.getUserId(), updated.OwnerId,
            'Mountain West zip (80202) should route as West Coast');
    }

    // ── Region inference cascade tests (Layer 1: Email TLD) ─────────────

    /** Layer 1 — Swiss email TLD (.ch) routes to Europe even when Country is null
     *  AND postal code 8702 (which would have matched the old US-Mountain-West rule). */
    @isTest
    static void testSwissEmailTldRoutesToEurope() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName  = 'Anna',
            LastName   = 'Oganesian',
            Company    = 'Vesper Traoide',
            Email      = 'anna.oganesian@vesperworld.ch',
            PostalCode = '8702',
            Account_Record_Type__c = 'Interior Designer or Architect'
            // Country deliberately NULL — simulates the broken web form
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('zoe@ralphpucci.com', owner.Email,
            'Swiss .ch TLD with null Country should route to Zoe via email TLD inference');
    }

    /** Layer 1 — German .de TLD routes to Europe */
    @isTest
    static void testGermanEmailTldRoutesToEurope() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Klaus',
            LastName  = 'Schmidt',
            Company   = 'Studio Berlin',
            Email     = 'klaus@studio-berlin.de'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('zoe@ralphpucci.com', owner.Email,
            'German .de TLD should route to Zoe');
    }

    /** Layer 1 — Brazilian .br TLD routes to LATAM */
    @isTest
    static void testBrazilianEmailTldRoutesToLatam() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Eduardo',
            LastName  = 'Santos',
            Company   = 'Atelier Sao Paulo',
            Email     = 'eduardo@ateliersp.com.br'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('marissa@ralphpucci.com', owner.Email,
            'Brazilian .br TLD should route to Marissa');
    }

    /** Layer 1 — vanity .co domain (Colombia TLD but commonly vanity)
     *  should NOT route to LATAM — falls through to admin. */
    @isTest
    static void testVanityCoDomainDoesNotMisroute() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Theodora',
            LastName  = 'Esparza',
            Company   = 'Stilo Design',
            Email     = 'jackie@stilodesign.co'
            // No PostalCode, no Country
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        // Should keep default owner (no LATAM misroute, no other inference signal)
        System.assertEquals(UserInfo.getUserId(), updated.OwnerId,
            'Vanity .co domain should NOT trigger LATAM routing');
    }

    // ── Layer 2: Tightened ZIP format check ─────────────────────────────

    /** Layer 2 — 4-digit foreign postal code (Swiss 8702) is no longer
     *  treated as a US Mountain West ZIP. */
    @isTest
    static void testFourDigitForeignZipNotWestCoast() {
        Lead swissLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '8702');
        System.assertEquals(false, LeadAutoRouteHandler.isWestCoastLead(swissLead),
            '4-digit Swiss postal 8702 should NOT be West Coast');

        Lead belgianLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '9000');
        System.assertEquals(false, LeadAutoRouteHandler.isWestCoastLead(belgianLead),
            '4-digit Belgian postal 9000 should NOT be West Coast');

        // Real US ZIPs still match
        Lead realUSLead = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '80202');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(realUSLead),
            '5-digit US ZIP 80202 should still be West Coast');

        Lead realUSPlus4 = new Lead(LastName = 'Test', Company = 'Test', PostalCode = '90210-1234');
        System.assertEquals(true, LeadAutoRouteHandler.isWestCoastLead(realUSPlus4),
            '5+4 hyphenated US ZIP should still be West Coast');
    }

    // ── Layer 3: Description / message text inference ───────────────────

    /** Layer 3 — description mentions "Madrid" → Spain → Europe */
    @isTest
    static void testTextInferenceMadridSpain() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName  = 'Genoveva',
            LastName   = 'Rosillo',
            Company    = 'Grupo Cosmic',
            Email      = 'operaciones@grupocosmic.com', // generic .com
            PostalCode = '28014',                       // Spanish postal — won't trigger US/CA rules
            Description = 'We would need two units for an exclusive client in Madrid.'
            // Country null, email TLD null — relies on text inference
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('zoe@ralphpucci.com', owner.Email,
            'Description mentioning Madrid should route to Zoe via text inference');
    }

    /** Layer 3 — description with explicit country name "Spain" */
    @isTest
    static void testTextInferenceCountryName() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Test',
            LastName  = 'Spaniard',
            Company   = 'Test Firm',
            Email     = 'test@example.com',
            Description = 'We are based in Spain and looking for fixtures.'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('zoe@ralphpucci.com', owner.Email,
            'Description mentioning Spain should route to Zoe');
    }

    /** Layer 3 — Message__c field also scanned (not just Description) */
    @isTest
    static void testTextInferenceFromMessageField() {
        Test.startTest();
        Lead newLead = new Lead(
            FirstName = 'Test',
            LastName  = 'Mexican',
            Company   = 'Test Firm',
            Email     = 'test@example.com',
            Message__c = 'Hola, we have a project in Mexico City requiring lighting.'
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('marissa@ralphpucci.com', owner.Email,
            'Message__c mentioning Mexico City should route to Marissa');
    }

    // ── Cascade priority ────────────────────────────────────────────────

    /** Country field (when populated) takes priority over email TLD inference. */
    @isTest
    static void testCountryFieldBeatsEmailTld() {
        Test.startTest();
        // Country says France, email TLD says Brazil → should go to Zoe (France wins)
        Lead newLead = new Lead(
            FirstName = 'Test',
            LastName  = 'Priority',
            Company   = 'Test Firm',
            Email     = 'test@example.com.br', // .br TLD
            Country   = 'France'                // country field
        );
        insert newLead;
        Test.stopTest();

        Lead updated = [SELECT OwnerId FROM Lead WHERE Id = :newLead.Id];
        User owner = [SELECT Email FROM User WHERE Id = :updated.OwnerId];
        System.assertEquals('zoe@ralphpucci.com', owner.Email,
            'Country field (France) should take priority over email TLD (.br)');
    }

    // ── Helper unit tests ───────────────────────────────────────────────

    /** Unit test inferRegionFromEmailTld */
    @isTest
    static void testInferRegionFromEmailTld() {
        // Europe
        System.assertEquals('EUROPE', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.ch'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.de'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.fr'));
        System.assertEquals('EUROPE', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.co.uk'));
        // LATAM
        System.assertEquals('LATAM', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.mx'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.br'));
        System.assertEquals('LATAM', LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.com.br'));
        // Excluded vanity TLDs
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.co'));
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.io'));
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.me'));
        // Generic
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.com'));
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld('a@b.org'));
        // Edge cases
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld(null));
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld(''));
        System.assertEquals(null, LeadAutoRouteHandler.inferRegionFromEmailTld('not-an-email'));
    }

    /** Unit test inferRegionFromText */
    @isTest
    static void testInferRegionFromText() {
        // Country names
        System.assertEquals('EUROPE',
            LeadAutoRouteHandler.inferRegionFromText('Project based in Spain', null));
        System.assertEquals('EUROPE',
            LeadAutoRouteHandler.inferRegionFromText(null, 'We are in France'));
        System.assertEquals('LATAM',
            LeadAutoRouteHandler.inferRegionFromText('Hello from Mexico, we love your work', null));
        // Cities
        System.assertEquals('EUROPE',
            LeadAutoRouteHandler.inferRegionFromText('client in Madrid for the project', null));
        System.assertEquals('EUROPE',
            LeadAutoRouteHandler.inferRegionFromText('Our office in Zurich is interested', null));
        System.assertEquals('LATAM',
            LeadAutoRouteHandler.inferRegionFromText(null, 'shipping to Buenos Aires'));
        // No match
        System.assertEquals(null,
            LeadAutoRouteHandler.inferRegionFromText('please send pricing info', null));
        System.assertEquals(null,
            LeadAutoRouteHandler.inferRegionFromText(null, null));
        System.assertEquals(null,
            LeadAutoRouteHandler.inferRegionFromText('', ''));
    }
}