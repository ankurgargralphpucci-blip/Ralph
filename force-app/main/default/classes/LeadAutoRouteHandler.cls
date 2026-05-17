/**
 * Automatically routes new Web-to-Lead records to the salesperson (Account Owner)
 * when the Lead matches an existing Account by Company Name or Email Domain.
 *
 * Matching priority:
 *   1a. Exact match on Lead.Company → Account.Name
 *   1b. Normalized match (strips Inc/LLC/Corp/etc., ignores case & punctuation)
 *   1c. "Contains" match (Lead company name found inside an Account name, or vice versa)
 *   2.  Lead email domain → Contact email domain on an existing Account
 *
 * If no match is found, the Lead keeps its default owner for manual assignment.
 *
 * Notifications are sent asynchronously (@future) so that assignment rules,
 * flows, and other automations finish first. The async method re-queries the
 * lead to confirm the owner before sending.
 */
public class LeadAutoRouteHandler {

    // Common suffixes to strip when normalizing company names
    private static final List<String> COMPANY_SUFFIXES = new List<String>{
        'international', 'incorporated', 'corporation', 'enterprises',
        'associates', 'consulting', 'company', 'limited', 'partners',
        'group', 'corp', 'inc', 'llc', 'llp', 'ltd', 'co', 'lp',
        'plc', 'gmbh', 'intl', 'svcs', 'svc',
        'architects', 'architecture', 'design', 'designs',
        'studio', 'studios', 'interiors', 'interior',
        'gallery', 'agency', 'atelier'
    };

    // Placeholder values that web forms insert when Company is left blank.
    // These should NOT trigger account matching.
    @TestVisible
    private static final Set<String> PLACEHOLDER_COMPANIES = new Set<String>{
        '[not provided]', 'not provided', 'n/a', 'na', 'none', 'unknown',
        'test', 'self', 'myself', 'personal', '-', '--', '---', '.'
    };

    // ── Geographic routing for unmatched leads ────────────────────────
    // Leads from these regions that don't match an existing Account are
    // automatically assigned to the regional salesperson.
    // Email addresses are configurable via Config__c custom setting.

    private static final String DEFAULT_EUROPE_REP_EMAIL = 'zoe@ralphpucci.com';
    private static final String DEFAULT_LATAM_REP_EMAIL  = 'marissa@ralphpucci.com';

    // ── West Coast round-robin routing ──────────────────────────────────
    // Unmatched leads from these states/provinces are assigned via
    // round-robin to the LA gallery team instead of going to the admin.

    private static final String DEFAULT_WEST_COAST_DESIGNER_REPS =
        'chris@ralphpucci.com,arianne@ralphpucci.com';
    private static final String DEFAULT_WEST_COAST_CONSUMER_REPS =
        'arianne@ralphpucci.com:3,chris@ralphpucci.com:1';

    // Account Record Type values from the "I am a..." web form dropdown
    private static final String LEAD_TYPE_DESIGNER  = 'Interior Designer or Architect';
    private static final String LEAD_TYPE_CONSUMER  = 'Private Individual or Collector';

    @TestVisible
    private static final Set<String> WEST_COAST_STATES = new Set<String>{
        // US state abbreviations
        'ca', 'or', 'wa', 'nv', 'az', 'ut', 'co', 'nm', 'id', 'mt', 'wy', 'hi', 'ak',
        // US full state names
        'california', 'oregon', 'washington', 'nevada', 'arizona', 'utah',
        'colorado', 'new mexico', 'idaho', 'montana', 'wyoming', 'hawaii', 'alaska',
        // Canadian provinces
        'bc', 'ab', 'british columbia', 'alberta'
    };

    @TestVisible
    private static final Set<String> EUROPEAN_COUNTRIES = new Set<String>{
        // Full names
        'albania', 'andorra', 'armenia', 'austria', 'azerbaijan',
        'belarus', 'belgium', 'bosnia and herzegovina', 'bulgaria',
        'croatia', 'cyprus', 'czech republic', 'czechia',
        'denmark', 'estonia', 'finland', 'france',
        'georgia', 'germany', 'greece',
        'hungary', 'iceland', 'ireland', 'italy',
        'kazakhstan', 'kosovo', 'latvia', 'liechtenstein', 'lithuania', 'luxembourg',
        'malta', 'moldova', 'monaco', 'montenegro',
        'netherlands', 'the netherlands', 'north macedonia', 'norway',
        'poland', 'portugal', 'romania', 'russia',
        'san marino', 'serbia', 'slovakia', 'slovenia', 'spain', 'sweden', 'switzerland',
        'turkey', 'ukraine', 'united kingdom', 'vatican city',
        // Common variations
        'uk', 'gb', 'great britain', 'england', 'scotland', 'wales', 'northern ireland',
        'holland', 'deutschland', 'italia', 'espana', 'españa', 'suisse', 'schweiz',
        'österreich', 'osterreich', 'belgique', 'nederland', 'norge', 'sverige',
        'danmark', 'suomi', 'hellas', 'polska', 'magyarorszag', 'magyarország',
        'cesko', 'česko', 'slovensko', 'slovenija', 'hrvatska', 'srbija',
        'crna gora', 'shqiperia', 'shqipëria', 'bosna i hercegovina',
        'republika srpska', 'türkiye', 'turkiye',
        // ISO 2-letter codes
        'al', 'ad', 'am', 'at', 'az', 'by', 'be', 'ba', 'bg',
        'hr', 'cy', 'cz', 'dk', 'ee', 'fi', 'fr',
        'ge', 'de', 'gr', 'hu', 'is', 'ie', 'it',
        'kz', 'xk', 'lv', 'li', 'lt', 'lu',
        'mt', 'md', 'mc', 'me', 'nl', 'mk', 'no',
        'pl', 'pt', 'ro', 'ru', 'sm', 'rs', 'sk', 'si', 'es', 'se', 'ch',
        'tr', 'ua', 'gb', 'va'
    };

    @TestVisible
    private static final Set<String> LATIN_AMERICAN_COUNTRIES = new Set<String>{
        // Mexico
        'mexico', 'méxico',
        // Central America
        'belize', 'costa rica', 'el salvador', 'guatemala', 'honduras', 'nicaragua', 'panama', 'panamá',
        // South America
        'argentina', 'bolivia', 'brazil', 'brasil', 'chile', 'colombia',
        'ecuador', 'guyana', 'paraguay', 'peru', 'perú', 'suriname',
        'uruguay', 'venezuela',
        // Caribbean (Spanish/Portuguese-speaking)
        'cuba', 'dominican republic', 'puerto rico',
        // ISO 2-letter codes
        'mx', 'bz', 'cr', 'sv', 'gt', 'hn', 'ni', 'pa',
        'ar', 'bo', 'br', 'cl', 'co', 'ec', 'gy', 'py', 'pe', 'sr', 'uy', 've',
        'cu', 'do', 'pr'
    };

    /**
     * Returns 'EUROPE', 'LATAM', or null based on the lead's Country value.
     */
    @TestVisible
    private static String getGeographicRegion(String country) {
        if (String.isBlank(country)) return null;
        String normalized = country.toLowerCase().trim();
        if (EUROPEAN_COUNTRIES.contains(normalized)) return 'EUROPE';
        if (LATIN_AMERICAN_COUNTRIES.contains(normalized)) return 'LATAM';
        return null;
    }

    // ── Email TLD inference (Layer 1 fallback) ──────────────────────────
    // Used when Country field is blank — many web-form leads arrive with
    // no Country populated. Country-code TLDs are a high-signal proxy.
    // Excluded TLDs that are commonly used as vanity domains and would
    // produce false positives: .co (Colombia), .me (Montenegro),
    // .io (BIOT), .ai (Anguilla), .ly (Libya), .tv (Tuvalu).

    @TestVisible
    private static final Set<String> EUROPE_TLDS = new Set<String>{
        // Western Europe
        'ch', 'de', 'fr', 'it', 'es', 'pt', 'nl', 'be', 'at', 'lu', 'ie', 'uk', 'gb',
        // Nordics
        'se', 'no', 'dk', 'fi', 'is',
        // Central / Eastern Europe
        'pl', 'cz', 'sk', 'hu', 'ro', 'bg', 'gr', 'hr', 'si', 'ee', 'lv', 'lt',
        // Microstates
        'mt', 'cy', 'li', 'mc', 'sm', 'ad', 'va',
        // Eastern Europe / former Soviet
        'ru', 'ua', 'by', 'md',
        // Caucasus / Central Asia (treated as Europe per existing country list)
        'am', 'ge', 'az', 'kz',
        // Balkans
        'rs', 'ba', 'mk', 'al',
        // Turkey
        'tr'
    };

    @TestVisible
    private static final Set<String> LATAM_TLDS = new Set<String>{
        // Mexico
        'mx',
        // South America (excluding .co for Colombia — too many vanity false positives)
        'br', 'ar', 'cl', 'pe', 've', 'ec', 'bo', 'py', 'uy', 'gy', 'sr',
        // Central America
        'cr', 'gt', 'hn', 'ni', 'sv', 'bz', 'pa',
        // Caribbean (Spanish/Portuguese-speaking)
        'cu', 'do', 'pr'
    };

    /**
     * Returns 'EUROPE', 'LATAM', or null based on the email's country-code TLD.
     * Examples: anna@example.ch → EUROPE; carlos@studio.mx → LATAM;
     *           kelsey@butlerid.com → null
     */
    @TestVisible
    private static String inferRegionFromEmailTld(String email) {
        if (String.isBlank(email) || !email.contains('@')) return null;
        String domain = email.substringAfter('@').toLowerCase().trim();
        if (String.isBlank(domain) || !domain.contains('.')) return null;
        String tld = domain.substringAfterLast('.');
        if (String.isBlank(tld)) return null;
        if (EUROPE_TLDS.contains(tld)) return 'EUROPE';
        if (LATAM_TLDS.contains(tld)) return 'LATAM';
        return null;
    }

    // ── Description text inference (Layer 3 fallback) ───────────────────
    // Last-resort scan of free-text fields for unambiguous country / city
    // mentions. Used when Country field is blank AND email TLD didn't
    // resolve. Cities are a small high-confidence list; country names
    // reuse the existing EUROPEAN_COUNTRIES / LATIN_AMERICAN_COUNTRIES sets.

    @TestVisible
    private static final Set<String> EUROPEAN_CITIES = new Set<String>{
        // Major Spanish cities
        'madrid', 'barcelona', 'valencia', 'seville', 'sevilla', 'bilbao',
        // French
        'paris', 'lyon', 'marseille', 'nice', 'bordeaux', 'toulouse',
        // UK
        'london', 'manchester', 'edinburgh', 'glasgow', 'birmingham', 'liverpool',
        // German
        'berlin', 'munich', 'munchen', 'hamburg', 'frankfurt', 'cologne', 'koln', 'dusseldorf',
        // Italian
        'rome', 'roma', 'milan', 'milano', 'florence', 'firenze', 'venice', 'venezia', 'naples', 'napoli', 'turin', 'torino',
        // Swiss
        'zurich', 'geneva', 'geneve', 'bern', 'basel', 'lausanne', 'lugano',
        // Austrian
        'vienna', 'wien', 'salzburg',
        // Portuguese
        'lisbon', 'lisboa', 'porto',
        // Dutch
        'amsterdam', 'rotterdam', 'the hague',
        // Belgian
        'brussels', 'bruxelles', 'antwerp', 'antwerpen',
        // Nordic
        'stockholm', 'gothenburg', 'oslo', 'bergen', 'copenhagen', 'helsinki', 'reykjavik',
        // Eastern European
        'prague', 'praha', 'warsaw', 'warszawa', 'krakow', 'budapest', 'bucharest', 'sofia',
        // Greek
        'athens', 'thessaloniki',
        // Irish
        'dublin', 'cork',
        // Russian / Eastern
        'moscow', 'st petersburg', 'kyiv', 'kiev', 'minsk',
        // Turkish
        'istanbul', 'ankara'
    };

    @TestVisible
    private static final Set<String> LATAM_CITIES = new Set<String>{
        // Mexico
        'mexico city', 'cdmx', 'guadalajara', 'monterrey', 'puebla', 'cancun',
        // Brazil
        'sao paulo', 'são paulo', 'rio de janeiro', 'brasilia', 'brasília', 'salvador', 'fortaleza',
        // Argentina
        'buenos aires', 'cordoba argentina', 'mendoza',
        // Chile
        'santiago de chile',
        // Colombia
        'bogota', 'bogotá', 'medellin', 'medellín', 'cartagena',
        // Peru
        'cusco', 'cuzco',
        // Other
        'caracas', 'quito', 'montevideo', 'asuncion', 'asunción', 'la paz bolivia',
        'havana', 'la habana', 'santo domingo', 'panama city', 'ciudad de panama'
        // Note: ambiguous standalone cities like "Lima", "San Jose", "Cordoba",
        // "Santiago" are excluded — they overlap with US/other locations.
    };

    /**
     * Scans description / message text for unambiguous country or city
     * mentions. Returns 'EUROPE', 'LATAM', or null.
     * Country names take priority over city names.
     */
    @TestVisible
    private static String inferRegionFromText(String description, String message) {
        String combined = '';
        if (String.isNotBlank(description)) combined += ' ' + description;
        if (String.isNotBlank(message)) combined += ' ' + message;
        if (String.isBlank(combined)) return null;
        // Lowercase + replace non-alpha with spaces so word boundaries work.
        // Preserve hyphens within compound country names like "north-macedonia".
        String haystack = ' ' + combined.toLowerCase()
            .replaceAll('[^a-zà-ÿ\\s-]', ' ')
            .replaceAll('\\s+', ' ').trim() + ' ';

        // Country name scan first (highest confidence)
        for (String country : EUROPEAN_COUNTRIES) {
            // Skip 2-letter ISO codes — too ambiguous in free text
            if (country.length() <= 2) continue;
            if (haystack.contains(' ' + country + ' ')) return 'EUROPE';
        }
        for (String country : LATIN_AMERICAN_COUNTRIES) {
            if (country.length() <= 2) continue;
            if (haystack.contains(' ' + country + ' ')) return 'LATAM';
        }

        // City scan
        for (String city : EUROPEAN_CITIES) {
            if (haystack.contains(' ' + city + ' ')) return 'EUROPE';
        }
        for (String city : LATAM_CITIES) {
            if (haystack.contains(' ' + city + ' ')) return 'LATAM';
        }
        return null;
    }

    /**
     * Returns true if the lead is from the West Coast region.
     * Checks State/StateCode first, then falls back to PostalCode prefix
     * (since the web form may not capture State).
     *
     * US zip prefixes: 8xxxx = Mountain West, 9xxxx = Pacific
     * Canada postal prefixes: V = BC, T = Alberta
     * Special case: 59xxx = Montana
     */
    @TestVisible
    private static Boolean isWestCoastLead(Lead l) {
        // Try State or StateCode first
        String state = String.isNotBlank(l.State) ? l.State.toLowerCase().trim() : null;
        if (state != null && WEST_COAST_STATES.contains(state)) return true;

        String stateCode = String.isNotBlank(l.StateCode) ? l.StateCode.toLowerCase().trim() : null;
        if (stateCode != null && WEST_COAST_STATES.contains(stateCode)) return true;

        // Fall back to PostalCode prefix matching.
        // CRITICAL: require valid US/Canada postal code FORMAT before
        // prefix-matching. A bare "8702" is a Swiss postal code, not a
        // US Mountain West ZIP — earlier versions of this handler
        // misrouted those to the West Coast designer rotation.
        if (String.isNotBlank(l.PostalCode)) {
            String zip = l.PostalCode.trim();

            // ── US ZIP: must be exactly 5 digits, or 5+4 hyphenated ──
            // Swiss/Belgian/Dutch/etc. postal codes are 4 digits (or 4+letter
            // patterns) and must NOT match. Strip whitespace; allow hyphen.
            String zipClean = zip.replaceAll('\\s+', '');
            String digitsOnly = zipClean.replaceAll('[^0-9]', '');
            // Valid US ZIP: clean form contains only digits + optional hyphen,
            // with 5 digits total (5-digit) or 9 digits total (5+4 hyphenated).
            String nonDigitNonHyphen = zipClean.replaceAll('[0-9-]', '');
            Boolean looksLikeUSZip = String.isBlank(nonDigitNonHyphen)
                && (digitsOnly.length() == 5 || digitsOnly.length() == 9);
            if (looksLikeUSZip) {
                String firstDigit = digitsOnly.substring(0, 1);
                // 8xxxx = Mountain West (CO, WY, UT, ID, NV, AZ, NM)
                // 9xxxx = Pacific (CA, OR, WA, HI, AK)
                if (firstDigit == '8' || firstDigit == '9') return true;
                // 59xxx = Montana
                if (digitsOnly.substring(0, 2) == '59') return true;
            }

            // ── Canadian postal code: V (BC) or T (AB) followed by digit ──
            // Real CA postal: V8X 1A1 or T2P-1J9. Require letter-then-digit
            // to filter out coincidences (e.g. an English text starting "T...").
            if (zip.length() >= 2) {
                String firstChar = zip.substring(0, 1).toUpperCase();
                String secondChar = zip.substring(1, 2);
                if ((firstChar == 'V' || firstChar == 'T')
                    && String.isNotBlank(secondChar)
                    && secondChar.isNumeric()) {
                    return true;
                }
            }
        }

        return false;
    }

    // Common free/consumer email providers — matching on these produces
    // false positives (e.g., every gmail.com lead matches one random Contact).
    @TestVisible
    private static final Set<String> FREE_EMAIL_DOMAINS = new Set<String>{
        'gmail.com', 'yahoo.com', 'hotmail.com', 'outlook.com', 'aol.com',
        'icloud.com', 'me.com', 'mac.com', 'live.com', 'msn.com',
        'mail.com', 'protonmail.com', 'proton.me', 'zoho.com',
        'ymail.com', 'rocketmail.com', 'comcast.net', 'att.net',
        'verizon.net', 'sbcglobal.net', 'cox.net', 'charter.net',
        'earthlink.net', 'optonline.net', 'gmx.com', 'gmx.net',
        'fastmail.com', 'hushmail.com', 'inbox.com', 'yahoo.co.uk',
        'yahoo.co.jp', 'yahoo.fr', 'hotmail.co.uk', 'hotmail.fr',
        'outlook.fr', 'wanadoo.fr', 'orange.fr', 'free.fr'
    };

    public static void routeLeadsToAccountOwners(List<Lead> newLeads) {

        // Final map: LeadId → matched Account (with Owner info)
        Map<Id, Account> leadToAccount = new Map<Id, Account>();

        // ── Phase 1a: Exact match by Company Name ─────────────────────────

        Set<String> companyNames = new Set<String>();
        for (Lead l : newLeads) {
            if (hasRealCompany(l.Company)) {
                companyNames.add(l.Company);
            }
        }

        // Query a broad set of accounts — we'll use these for exact, normalized,
        // and contains matching. Pulling them once avoids repeated queries.
        Map<String, Account> accountsByExactName = new Map<String, Account>();
        Map<String, Account> accountsByNormalized = new Map<String, Account>();
        List<Account> allCandidateAccounts = new List<Account>();

        if (!companyNames.isEmpty()) {
            // First query: exact name matches
            for (Account a : [
                SELECT Id, Name, OwnerId, Owner.Email, Owner.Name, Owner.IsActive
                FROM Account
                WHERE Name IN :companyNames
            ]) {
                accountsByExactName.put(a.Name.toLowerCase(), a);
                allCandidateAccounts.add(a);
            }
        }

        Set<Id> matchedLeadIds = new Set<Id>();

        // Try exact match first
        for (Lead l : newLeads) {
            if (hasRealCompany(l.Company)
                && accountsByExactName.containsKey(l.Company.toLowerCase())) {
                leadToAccount.put(l.Id, accountsByExactName.get(l.Company.toLowerCase()));
                matchedLeadIds.add(l.Id);
            }
        }

        // ── Phase 1b: Normalized match for unmatched leads ────────────────
        // Handles: "Acme Corp" vs "Acme Corporation", "Ralph Pucci Inc." vs
        // "Ralph Pucci International", extra spaces, punctuation, etc.

        // Collect unmatched leads that have a company name
        List<Lead> unmatchedWithCompany = new List<Lead>();
        Set<String> normalizedLeadCompanies = new Set<String>();
        for (Lead l : newLeads) {
            if (!matchedLeadIds.contains(l.Id) && hasRealCompany(l.Company)) {
                unmatchedWithCompany.add(l);
                normalizedLeadCompanies.add(normalizeCompanyName(l.Company));
            }
        }

        if (!unmatchedWithCompany.isEmpty()) {
            // Query a wider set of accounts using LIKE on the core company words
            // to catch variations the exact query missed
            Set<String> likePatterns = new Set<String>();
            for (Lead l : unmatchedWithCompany) {
                String core = normalizeCompanyName(l.Company);
                if (core.length() >= 3) {
                    likePatterns.add('%' + core + '%');
                }
            }

            if (!likePatterns.isEmpty()) {
                // Build dynamic SOQL for LIKE matching
                List<String> likeClauses = new List<String>();
                for (String pat : likePatterns) {
                    likeClauses.add(
                        'Name LIKE \'' + String.escapeSingleQuotes(pat) + '\''
                    );
                }
                String acctQuery =
                    'SELECT Id, Name, OwnerId, Owner.Email, Owner.Name, Owner.IsActive FROM Account WHERE '
                    + String.join(likeClauses, ' OR ')
                    + ' LIMIT 500';

                for (Account a : Database.query(acctQuery)) {
                    String normName = normalizeCompanyName(a.Name);
                    if (!accountsByNormalized.containsKey(normName)) {
                        accountsByNormalized.put(normName, a);
                    }
                    allCandidateAccounts.add(a);
                }
            }

            // Try normalized exact match
            for (Lead l : unmatchedWithCompany) {
                if (matchedLeadIds.contains(l.Id)) continue;
                String normLead = normalizeCompanyName(l.Company);
                if (accountsByNormalized.containsKey(normLead)) {
                    leadToAccount.put(l.Id, accountsByNormalized.get(normLead));
                    matchedLeadIds.add(l.Id);
                }
            }

            // ── Phase 1c: Contains match ──────────────────────────────────
            // Catches cases like lead="Acme" matching account="Acme Corporation"
            // or lead="The Acme Group LLC" matching account="Acme"

            for (Lead l : unmatchedWithCompany) {
                if (matchedLeadIds.contains(l.Id)) continue;
                String normLead = normalizeCompanyName(l.Company);
                if (normLead.length() < 3) continue; // too short to match safely

                for (Account a : allCandidateAccounts) {
                    String normAcct = normalizeCompanyName(a.Name);
                    if (normAcct.length() < 3) continue;

                    // Check if one contains the other
                    if (normAcct.contains(normLead) || normLead.contains(normAcct)) {
                        leadToAccount.put(l.Id, a);
                        matchedLeadIds.add(l.Id);
                        break;
                    }
                }
            }
        }

        // ── Phase 2: Match remaining Leads by Email Domain ────────────────

        Map<String, Set<Id>> domainToLeadIds = new Map<String, Set<Id>>();
        for (Lead l : newLeads) {
            if (!matchedLeadIds.contains(l.Id)
                && String.isNotBlank(l.Email)
                && l.Email.contains('@')) {
                String domain = l.Email.substringAfter('@').toLowerCase();
                // Skip free/consumer email providers to avoid false matches
                if (FREE_EMAIL_DOMAINS.contains(domain)) {
                    continue;
                }
                if (!domainToLeadIds.containsKey(domain)) {
                    domainToLeadIds.put(domain, new Set<Id>());
                }
                domainToLeadIds.get(domain).add(l.Id);
            }
        }

        if (!domainToLeadIds.isEmpty()) {
            // Build dynamic SOQL with LIKE conditions per domain
            List<String> likeConditions = new List<String>();
            for (String domain : domainToLeadIds.keySet()) {
                likeConditions.add(
                    'Email LIKE \'%@' + String.escapeSingleQuotes(domain) + '\''
                );
            }

            String contactQuery =
                'SELECT Id, Email, AccountId FROM Contact '
                + 'WHERE AccountId != null AND ('
                + String.join(likeConditions, ' OR ')
                + ') LIMIT 200';

            // Map each domain to the first Account found
            Map<String, Id> domainToAccountId = new Map<String, Id>();
            for (Contact c : Database.query(contactQuery)) {
                if (String.isNotBlank(c.Email) && c.Email.contains('@')) {
                    String cDomain = c.Email.substringAfter('@').toLowerCase();
                    if (domainToLeadIds.containsKey(cDomain)
                        && !domainToAccountId.containsKey(cDomain)) {
                        domainToAccountId.put(cDomain, c.AccountId);
                    }
                }
            }

            if (!domainToAccountId.isEmpty()) {
                Set<Id> acctIds = new Set<Id>(domainToAccountId.values());
                Map<Id, Account> accountsById = new Map<Id, Account>([
                    SELECT Id, Name, OwnerId, Owner.Email, Owner.Name, Owner.IsActive
                    FROM Account
                    WHERE Id IN :acctIds
                ]);

                for (String domain : domainToAccountId.keySet()) {
                    Id acctId = domainToAccountId.get(domain);
                    Account acct = accountsById.get(acctId);
                    if (acct != null) {
                        for (Id leadId : domainToLeadIds.get(domain)) {
                            leadToAccount.put(leadId, acct);
                        }
                    }
                }
            }
        }

        // ── Phase 3: Collect matches for async owner update ─────────────
        // Owner updates are deferred to the @future method so they run
        // AFTER assignment rules (which override synchronous trigger changes).

        Map<Id, Id> leadIdToAccountId = new Map<Id, Id>();

        if (!leadToAccount.isEmpty()) {
            for (Id leadId : leadToAccount.keySet()) {
                Account acct = leadToAccount.get(leadId);
                if (acct.Owner != null && acct.Owner.IsActive) {
                    leadIdToAccountId.put(leadId, acct.Id);
                }
            }
        }

        // ── Phase 4: Notifications (async) ──────────────────────────────
        // Emails are sent in a @future context so that assignment rules,
        // flows, and other automations finish first. The async method
        // re-queries the lead to confirm the owner before sending.

        if (!leadIdToAccountId.isEmpty()) {
            sendNotificationEmailsAsync(leadIdToAccountId);
        }

        // Notify admin about leads that couldn't be auto-routed
        Set<Id> unmatchedLeadIds = new Set<Id>();
        for (Lead l : newLeads) {
            if (!leadToAccount.containsKey(l.Id)) {
                unmatchedLeadIds.add(l.Id);
            }
        }
        if (!unmatchedLeadIds.isEmpty()) {
            sendUnmatchedLeadNotificationAsync(unmatchedLeadIds);
        }
    }

    // ────────────────────────────────────────────────────────────────────
    //  Company name helpers
    // ────────────────────────────────────────────────────────────────────

    /**
     * Returns true if the company value is a real name (not blank,
     * not a placeholder like "[not provided]" or "N/A").
     */
    @TestVisible
    private static Boolean hasRealCompany(String company) {
        if (String.isBlank(company)) return false;
        return !PLACEHOLDER_COMPANIES.contains(company.toLowerCase().trim());
    }

    /**
     * Strips a company name down to its core words for fuzzy comparison.
     *
     * "Ralph Pucci International, Inc." → "ralph pucci"
     * "Acme Corporation"               → "acme"
     * "The Smith Group LLC"             → "smith"
     */
    @TestVisible
    private static String normalizeCompanyName(String name) {
        if (String.isBlank(name)) return '';

        // Lowercase and strip punctuation (periods, commas, dashes, etc.)
        String normalized = name.toLowerCase()
            .replaceAll('[^a-z0-9\\s]', '')
            .replaceAll('\\s+', ' ')
            .trim();

        // Remove leading "the"
        if (normalized.startsWith('the ')) {
            normalized = normalized.substring(4).trim();
        }

        // Remove common company suffixes
        for (String suffix : COMPANY_SUFFIXES) {
            // Remove suffix at the end of the string
            if (normalized.endsWith(' ' + suffix)) {
                normalized = normalized.substring(0, normalized.length() - suffix.length() - 1).trim();
            }
            // Also check if the entire string is just the suffix (edge case)
            if (normalized == suffix) {
                return normalized; // nothing left to strip
            }
        }

        return normalized.trim();
    }

    // ────────────────────────────────────────────────────────────────────
    //  Email notification (async)
    // ────────────────────────────────────────────────────────────────────

    /**
     * Sends notification emails in a @future context. This runs after all
     * synchronous automations (assignment rules, workflows, flows) have
     * completed, so we can verify the lead is still owned by the matched
     * account owner before sending.
     */
    @future
    @TestVisible
    private static void sendNotificationEmailsAsync(Map<Id, Id> leadIdToAccountId) {
        // Re-query leads with their CURRENT state
        Map<Id, Lead> freshLeads = new Map<Id, Lead>([
            SELECT Id, FirstName, LastName, Company, Email, Phone,
                   PostalCode, Country, LeadSource, OwnerId, Description,
                   Artist_s_Name__c, Product_Name__c, Message__c
            FROM Lead
            WHERE Id IN :leadIdToAccountId.keySet()
        ]);

        // Re-query accounts
        Set<Id> accountIds = new Set<Id>(leadIdToAccountId.values());
        Map<Id, Account> accountsById = new Map<Id, Account>([
            SELECT Id, Name, OwnerId, Owner.Email, Owner.Name, Owner.IsActive
            FROM Account
            WHERE Id IN :accountIds
        ]);

        // ── Update lead owners (after assignment rules have finished) ──
        List<Lead> leadsToReassign = new List<Lead>();
        for (Id leadId : leadIdToAccountId.keySet()) {
            Lead l = freshLeads.get(leadId);
            if (l == null) continue;

            Account acct = accountsById.get(leadIdToAccountId.get(leadId));
            if (acct == null || acct.Owner == null || !acct.Owner.IsActive) continue;

            if (l.OwnerId != acct.OwnerId) {
                leadsToReassign.add(new Lead(
                    Id      = leadId,
                    OwnerId = acct.OwnerId
                ));
            }
        }

        if (!leadsToReassign.isEmpty()) {
            // Suppress assignment rules to prevent re-override
            Database.DMLOptions dmo = new Database.DMLOptions();
            dmo.assignmentRuleHeader.useDefaultRule = false;
            Database.update(leadsToReassign, dmo);
        }

        // ── Send notification emails ──────────────────────────────────
        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        for (Id leadId : leadIdToAccountId.keySet()) {
            Lead l = freshLeads.get(leadId);
            if (l == null) continue;

            Account acct = accountsById.get(leadIdToAccountId.get(leadId));
            if (acct == null) continue;

            if (acct.Owner == null || !acct.Owner.IsActive
                || String.isBlank(acct.Owner.Email)) {
                continue;
            }

            String leadName = buildLeadName(l);
            String leadUrl = URL.getOrgDomainUrl().toExternalForm() + '/' + leadId;

            String artistName  = l.Artist_s_Name__c;
            String productName = l.Product_Name__c;
            String message     = l.Message__c;

            // Build subject: "New Lead: Blandine Mansion — India Mahdavi, Henri Bench"
            String subject = 'New Lead: ' + leadName;
            if (String.isNotBlank(productName)) {
                subject += ' — ' + productName;
            } else if (String.isNotBlank(artistName)) {
                subject += ' — ' + artistName;
            }

            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{ acct.Owner.Email });
            email.setSubject(subject);

            // Build a rich HTML email so the salesperson sees everything at a glance
            String htmlBody =
                '<div style="font-family: Helvetica Neue, Arial, sans-serif; color: #333; max-width: 600px;">'
                + '<p>Hi ' + acct.Owner.Name + ',</p>'
                + '<p>A new lead has been automatically assigned to you because it '
                + 'matches your account <strong>"' + acct.Name + '"</strong>.</p>';

            // Highlight the product/artist inquiry prominently
            if (String.isNotBlank(productName) || String.isNotBlank(artistName)) {
                htmlBody +=
                    '<div style="background: #f7f7f7; border-left: 4px solid #333; '
                    + 'padding: 12px 16px; margin: 16px 0;">'
                    + '<strong style="font-size: 13px; color: #888; '
                    + 'text-transform: uppercase; letter-spacing: 1px;">Inquiry About</strong><br/>'
                    + (String.isNotBlank(productName)
                        ? '<span style="font-size: 18px; font-weight: bold;">'
                          + productName + '</span><br/>' : '')
                    + (String.isNotBlank(artistName)
                        ? '<span style="font-size: 14px; color: #555;">by '
                          + artistName + '</span>' : '')
                    + '</div>';
            }

            htmlBody +=
                '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
                + '<h3 style="margin-bottom: 4px;">Contact Details</h3>'
                + '<table style="border-collapse: collapse; width: 100%; font-size: 14px;">'
                + emailRow('Name', leadName)
                + emailRow('Company', fallback(l.Company))
                + emailRow('Email', String.isNotBlank(l.Email)
                    ? '<a href="mailto:' + l.Email + '">' + l.Email + '</a>' : '—')
                + emailRow('Phone', fallback(l.Phone))
                + emailRow('Zip / Postal Code', fallback(l.PostalCode))
                + emailRow('Country', fallback(l.Country))
                + emailRow('Lead Source', fallback(l.LeadSource))
                + '</table>';

            // Include the client's message if they wrote one
            String clientMessage = String.isNotBlank(message) ? message
                : (String.isNotBlank(l.Description) ? l.Description : null);
            if (String.isNotBlank(clientMessage)) {
                htmlBody +=
                    '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
                    + '<h3 style="margin-bottom: 4px;">Client Message</h3>'
                    + '<div style="background: #f7f7f7; padding: 12px 16px; '
                    + 'border-left: 3px solid #333; font-style: italic; white-space: pre-wrap;">'
                    + clientMessage.escapeHtml4()
                    + '</div>';
            }

            htmlBody +=
                '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
                + '<p><a href="' + leadUrl + '" style="display: inline-block; '
                + 'background: #333; color: #fff; padding: 10px 24px; '
                + 'text-decoration: none; font-size: 14px;">View Lead in Salesforce</a></p>'
                + '<p style="color: #999; font-size: 12px; margin-top: 24px;">'
                + 'This is an automated notification from Salesforce.</p>'
                + '</div>';

            email.setHtmlBody(htmlBody);

            // Plain-text fallback
            email.setPlainTextBody(
                'Hi ' + acct.Owner.Name + ',\n\n'
                + 'A new lead has been automatically assigned to you because it '
                + 'matches your account "' + acct.Name + '".\n\n'
                + (String.isNotBlank(productName)
                    ? 'Inquiry About: ' + productName + '\n' : '')
                + (String.isNotBlank(artistName)
                    ? 'Artist: ' + artistName + '\n\n' : '\n')
                + 'Contact Details:\n'
                + '  Name:         ' + leadName + '\n'
                + '  Company:      ' + fallback(l.Company) + '\n'
                + '  Email:        ' + fallback(l.Email) + '\n'
                + '  Phone:        ' + fallback(l.Phone) + '\n'
                + '  Zip/Postal:   ' + fallback(l.PostalCode) + '\n'
                + '  Country:      ' + fallback(l.Country) + '\n'
                + '  Lead Source:   ' + fallback(l.LeadSource) + '\n'
                + (String.isNotBlank(clientMessage)
                    ? '\nClient Message:\n  "' + clientMessage + '"\n' : '')
                + '\nView the Lead: ' + leadUrl + '\n\n'
                + 'This is an automated notification from Salesforce.'
            );
            email.setSaveAsActivity(false);
            emails.add(email);
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }

    // ────────────────────────────────────────────────────────────────────
    //  Unmatched lead notification (async)
    // ────────────────────────────────────────────────────────────────────

    private static final String DEFAULT_ADMIN_EMAIL = 'michael@ralphpucci.com';

    /**
     * Handles leads that couldn't be matched to an existing Account.
     *
     * Geographic routing: Leads from Europe are assigned to Zoe; leads from
     * Mexico / South America are assigned to Marissa. All other unmatched
     * leads trigger an admin notification to Michael for manual assignment.
     */
    @future
    @TestVisible
    private static void sendUnmatchedLeadNotificationAsync(Set<Id> leadIds) {
        Map<Id, Lead> leads = new Map<Id, Lead>([
            SELECT Id, FirstName, LastName, Company, Email, Phone,
                   PostalCode, State, StateCode, Country, LeadSource,
                   OwnerId, Description,
                   Artist_s_Name__c, Product_Name__c, Message__c,
                   Account_Record_Type__c
            FROM Lead
            WHERE Id IN :leadIds
        ]);

        if (leads.isEmpty()) return;

        // ── Load config ──────────────────────────────────────────────
        Config__c config = Config__c.getInstance('Default');
        String europeRepEmail = (config != null && String.isNotBlank(config.Europe_Rep_Email__c))
            ? config.Europe_Rep_Email__c.trim().toLowerCase()
            : DEFAULT_EUROPE_REP_EMAIL;
        String latamRepEmail = (config != null && String.isNotBlank(config.Latam_Rep_Email__c))
            ? config.Latam_Rep_Email__c.trim().toLowerCase()
            : DEFAULT_LATAM_REP_EMAIL;
        String adminEmail = (config != null && String.isNotBlank(config.Lead_Admin_Email__c))
            ? config.Lead_Admin_Email__c.trim()
            : DEFAULT_ADMIN_EMAIL;

        // West Coast rep config
        String designerRepsConfig = (config != null && String.isNotBlank(config.West_Coast_Designer_Reps__c))
            ? config.West_Coast_Designer_Reps__c
            : DEFAULT_WEST_COAST_DESIGNER_REPS;
        String consumerRepsConfig = (config != null && String.isNotBlank(config.West_Coast_Consumer_Reps__c))
            ? config.West_Coast_Consumer_Reps__c
            : DEFAULT_WEST_COAST_CONSUMER_REPS;
        Integer designerIndex = (config != null && config.West_Coast_Designer_Index__c != null)
            ? config.West_Coast_Designer_Index__c.intValue() : 0;
        Integer consumerIndex = (config != null && config.West_Coast_Consumer_Index__c != null)
            ? config.West_Coast_Consumer_Index__c.intValue() : 0;

        // Parse rep lists
        List<String> designerSequence = parseEqualRepList(designerRepsConfig);
        List<String> consumerSequence = parseWeightedRepList(consumerRepsConfig);

        // ── Look up all regional + West Coast reps ──────────────────
        Set<String> allRepEmails = new Set<String>{ europeRepEmail, latamRepEmail };
        allRepEmails.addAll(designerSequence);
        for (String email : consumerSequence) {
            allRepEmails.add(email);
        }

        Map<String, User> activeRepsByEmail = new Map<String, User>();
        for (User u : [
            SELECT Id, Email, Name, IsActive
            FROM User
            WHERE Email IN :allRepEmails
              AND IsActive = true
        ]) {
            activeRepsByEmail.put(u.Email.toLowerCase(), u);
        }

        User europeRep = activeRepsByEmail.get(europeRepEmail);
        User latamRep  = activeRepsByEmail.get(latamRepEmail);

        // ── Sort leads into buckets ─────────────────────────────────
        List<Lead> europeLeads    = new List<Lead>();
        List<Lead> latamLeads     = new List<Lead>();
        List<Lead> westCoastLeads = new List<Lead>();
        List<Lead> otherLeads     = new List<Lead>();

        for (Lead l : leads.values()) {
            // Cascade region detection so Country-blank leads still route correctly.
            // Order: Country field → Email TLD → Description/Message text.
            // Each layer is short-circuited as soon as it returns a hit.
            String region = getGeographicRegion(l.Country);
            if (region == null) region = inferRegionFromEmailTld(l.Email);
            if (region == null) region = inferRegionFromText(l.Description, l.Message__c);

            if (region == 'EUROPE' && europeRep != null) {
                europeLeads.add(l);
            } else if (region == 'LATAM' && latamRep != null) {
                latamLeads.add(l);
            } else if (isWestCoastLead(l)) {
                westCoastLeads.add(l);
            } else {
                otherLeads.add(l);
            }
        }

        // ── Reassign geo-routed leads ────────────────────────────────
        List<Lead> leadsToReassign = new List<Lead>();
        for (Lead l : europeLeads) {
            leadsToReassign.add(new Lead(Id = l.Id, OwnerId = europeRep.Id));
        }
        for (Lead l : latamLeads) {
            leadsToReassign.add(new Lead(Id = l.Id, OwnerId = latamRep.Id));
        }

        // ── West Coast round-robin assignment ────────────────────────
        Map<Id, User> westCoastAssignments = new Map<Id, User>();

        for (Lead l : westCoastLeads) {
            String leadType = l.Account_Record_Type__c;
            Boolean isConsumer = (leadType == LEAD_TYPE_CONSUMER);

            List<String> sequence = isConsumer ? consumerSequence : designerSequence;
            Integer currentIndex  = isConsumer ? consumerIndex : designerIndex;

            User assignedRep = getNextActiveRep(sequence, currentIndex, activeRepsByEmail);

            if (assignedRep != null) {
                leadsToReassign.add(new Lead(Id = l.Id, OwnerId = assignedRep.Id));
                westCoastAssignments.put(l.Id, assignedRep);

                // Advance the counter
                if (isConsumer) {
                    consumerIndex = consumerIndex + 1;
                } else {
                    designerIndex = designerIndex + 1;
                }
            } else {
                // No active West Coast reps — fall back to admin notification
                otherLeads.add(l);
            }
        }

        if (!leadsToReassign.isEmpty()) {
            Database.DMLOptions dmo = new Database.DMLOptions();
            dmo.assignmentRuleHeader.useDefaultRule = false;
            Database.update(leadsToReassign, dmo);
        }

        // ── Persist round-robin counters ─────────────────────────────
        if (!westCoastAssignments.isEmpty()) {
            try {
                Config__c configToUpdate = [
                    SELECT Id, West_Coast_Designer_Index__c, West_Coast_Consumer_Index__c
                    FROM Config__c
                    WHERE Name = 'Default'
                    LIMIT 1
                ];
                configToUpdate.West_Coast_Designer_Index__c = designerIndex;
                configToUpdate.West_Coast_Consumer_Index__c = consumerIndex;
                update configToUpdate;
            } catch (Exception e) {
                // Non-critical — counter resets if config can't be updated.
                // Leads are already assigned; only the rotation position is lost.
            }
        }

        // ── Send notification emails ─────────────────────────────────
        List<Messaging.SingleEmailMessage> emails =
            new List<Messaging.SingleEmailMessage>();

        // Geo-routed leads → notify the assigned rep
        for (Lead l : europeLeads) {
            emails.add(buildGeoRoutedEmail(l, europeRep, 'Europe'));
        }
        for (Lead l : latamLeads) {
            emails.add(buildGeoRoutedEmail(l, latamRep, 'Latin America'));
        }

        // West Coast leads → notify the assigned rep
        for (Id leadId : westCoastAssignments.keySet()) {
            Lead l = leads.get(leadId);
            User rep = westCoastAssignments.get(leadId);
            emails.add(buildGeoRoutedEmail(l, rep, 'West Coast'));
        }

        // Non-geo leads → notify admin (existing behavior)
        for (Lead l : otherLeads) {
            emails.add(buildUnmatchedAdminEmail(l, adminEmail));
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }

    /**
     * Builds a notification email for a lead that was geo-routed to a
     * regional salesperson.
     */
    private static Messaging.SingleEmailMessage buildGeoRoutedEmail(
        Lead l, User rep, String regionLabel
    ) {
        String leadName = buildLeadName(l);
        String leadUrl  = URL.getOrgDomainUrl().toExternalForm() + '/' + l.Id;

        String artistName  = l.Artist_s_Name__c;
        String productName = l.Product_Name__c;
        String message     = l.Message__c;

        String subject = 'New Lead (' + regionLabel + '): ' + leadName;
        if (String.isNotBlank(productName)) {
            subject += ' — ' + productName;
        } else if (String.isNotBlank(artistName)) {
            subject += ' — ' + artistName;
        }

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(new List<String>{ rep.Email });
        email.setSubject(subject);

        String htmlBody =
            '<div style="font-family: Helvetica Neue, Arial, sans-serif; color: #333; max-width: 600px;">'
            + '<p>Hi ' + rep.Name + ',</p>'
            + '<p>A new lead from <strong>' + fallback(l.Country)
            + '</strong> has been automatically assigned to you.</p>';

        if (String.isNotBlank(productName) || String.isNotBlank(artistName)) {
            htmlBody +=
                '<div style="background: #f7f7f7; border-left: 4px solid #333; '
                + 'padding: 12px 16px; margin: 16px 0;">'
                + '<strong style="font-size: 13px; color: #888; '
                + 'text-transform: uppercase; letter-spacing: 1px;">Inquiry About</strong><br/>'
                + (String.isNotBlank(productName)
                    ? '<span style="font-size: 18px; font-weight: bold;">'
                      + productName + '</span><br/>' : '')
                + (String.isNotBlank(artistName)
                    ? '<span style="font-size: 14px; color: #555;">by '
                      + artistName + '</span>' : '')
                + '</div>';
        }

        htmlBody +=
            '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
            + '<h3 style="margin-bottom: 4px;">Contact Details</h3>'
            + '<table style="border-collapse: collapse; width: 100%; font-size: 14px;">'
            + emailRow('Name', leadName)
            + emailRow('Company', fallback(l.Company))
            + emailRow('Email', String.isNotBlank(l.Email)
                ? '<a href="mailto:' + l.Email + '">' + l.Email + '</a>' : '—')
            + emailRow('Phone', fallback(l.Phone))
            + emailRow('Zip / Postal Code', fallback(l.PostalCode))
            + emailRow('Country', fallback(l.Country))
            + emailRow('Lead Source', fallback(l.LeadSource))
            + '</table>';

        String clientMessage = String.isNotBlank(message) ? message
            : (String.isNotBlank(l.Description) ? l.Description : null);
        if (String.isNotBlank(clientMessage)) {
            htmlBody +=
                '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
                + '<h3 style="margin-bottom: 4px;">Client Message</h3>'
                + '<div style="background: #f7f7f7; padding: 12px 16px; '
                + 'border-left: 3px solid #333; font-style: italic; white-space: pre-wrap;">'
                + clientMessage.escapeHtml4()
                + '</div>';
        }

        htmlBody +=
            '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
            + '<p><a href="' + leadUrl + '" style="display: inline-block; '
            + 'background: #333; color: #fff; padding: 10px 24px; '
            + 'text-decoration: none; font-size: 14px;">View Lead in Salesforce</a></p>'
            + '<p style="color: #999; font-size: 12px; margin-top: 24px;">'
            + 'This is an automated notification from Salesforce.</p>'
            + '</div>';

        email.setHtmlBody(htmlBody);

        email.setPlainTextBody(
            'Hi ' + rep.Name + ',\n\n'
            + 'A new lead from ' + fallback(l.Country)
            + ' has been automatically assigned to you.\n\n'
            + (String.isNotBlank(productName)
                ? 'Inquiry About: ' + productName + '\n' : '')
            + (String.isNotBlank(artistName)
                ? 'Artist: ' + artistName + '\n\n' : '\n')
            + 'Contact Details:\n'
            + '  Name:         ' + leadName + '\n'
            + '  Company:      ' + fallback(l.Company) + '\n'
            + '  Email:        ' + fallback(l.Email) + '\n'
            + '  Phone:        ' + fallback(l.Phone) + '\n'
            + '  Zip/Postal:   ' + fallback(l.PostalCode) + '\n'
            + '  Country:      ' + fallback(l.Country) + '\n'
            + '  Lead Source:   ' + fallback(l.LeadSource) + '\n'
            + (String.isNotBlank(clientMessage)
                ? '\nClient Message:\n  "' + clientMessage + '"\n' : '')
            + '\nView the Lead: ' + leadUrl + '\n\n'
            + 'This is an automated notification from Salesforce.'
        );
        email.setSaveAsActivity(false);
        return email;
    }

    /**
     * Builds the admin notification email for a lead that couldn't be
     * auto-routed (no account match and no geographic match).
     */
    private static Messaging.SingleEmailMessage buildUnmatchedAdminEmail(Lead l, String adminEmail) {
        String leadName = buildLeadName(l);
        String leadUrl  = URL.getOrgDomainUrl().toExternalForm() + '/' + l.Id;

        String artistName  = l.Artist_s_Name__c;
        String productName = l.Product_Name__c;
        String message     = l.Message__c;

        String subject = 'Unassigned Lead: ' + leadName;
        if (String.isNotBlank(productName)) {
            subject += ' — ' + productName;
        } else if (String.isNotBlank(artistName)) {
            subject += ' — ' + artistName;
        }

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(new List<String>{ adminEmail });
        email.setSubject(subject);

        String htmlBody =
            '<div style="font-family: Helvetica Neue, Arial, sans-serif; color: #333; max-width: 600px;">'
            + '<p>Hi,</p>'
            + '<p>A new web lead could not be automatically assigned to a salesperson. '
            + 'Please review and assign manually.</p>';

        if (String.isNotBlank(productName) || String.isNotBlank(artistName)) {
            htmlBody +=
                '<div style="background: #f7f7f7; border-left: 4px solid #333; '
                + 'padding: 12px 16px; margin: 16px 0;">'
                + '<strong style="font-size: 13px; color: #888; '
                + 'text-transform: uppercase; letter-spacing: 1px;">Inquiry About</strong><br/>'
                + (String.isNotBlank(productName)
                    ? '<span style="font-size: 18px; font-weight: bold;">'
                      + productName + '</span><br/>' : '')
                + (String.isNotBlank(artistName)
                    ? '<span style="font-size: 14px; color: #555;">by '
                      + artistName + '</span>' : '')
                + '</div>';
        }

        htmlBody +=
            '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
            + '<h3 style="margin-bottom: 4px;">Contact Details</h3>'
            + '<table style="border-collapse: collapse; width: 100%; font-size: 14px;">'
            + emailRow('Name', leadName)
            + emailRow('Company', fallback(l.Company))
            + emailRow('Email', String.isNotBlank(l.Email)
                ? '<a href="mailto:' + l.Email + '">' + l.Email + '</a>' : '—')
            + emailRow('Phone', fallback(l.Phone))
            + emailRow('Zip / Postal Code', fallback(l.PostalCode))
            + emailRow('Country', fallback(l.Country))
            + emailRow('Lead Source', fallback(l.LeadSource))
            + '</table>';

        String clientMessage = String.isNotBlank(message) ? message
            : (String.isNotBlank(l.Description) ? l.Description : null);
        if (String.isNotBlank(clientMessage)) {
            htmlBody +=
                '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
                + '<h3 style="margin-bottom: 4px;">Client Message</h3>'
                + '<div style="background: #f7f7f7; padding: 12px 16px; '
                + 'border-left: 3px solid #333; font-style: italic; white-space: pre-wrap;">'
                + clientMessage.escapeHtml4()
                + '</div>';
        }

        htmlBody +=
            '<hr style="border: none; border-top: 1px solid #ccc; margin: 20px 0;" />'
            + '<p><a href="' + leadUrl + '" style="display: inline-block; '
            + 'background: #333; color: #fff; padding: 10px 24px; '
            + 'text-decoration: none; font-size: 14px;">View Lead in Salesforce</a></p>'
            + '<p style="color: #999; font-size: 12px; margin-top: 24px;">'
            + 'This is an automated notification from Salesforce.</p>'
            + '</div>';

        email.setHtmlBody(htmlBody);

        email.setPlainTextBody(
            'Hi,\n\n'
            + 'A new web lead could not be automatically assigned to a salesperson. '
            + 'Please review and assign manually.\n\n'
            + (String.isNotBlank(productName)
                ? 'Inquiry About: ' + productName + '\n' : '')
            + (String.isNotBlank(artistName)
                ? 'Artist: ' + artistName + '\n\n' : '\n')
            + 'Contact Details:\n'
            + '  Name:         ' + leadName + '\n'
            + '  Company:      ' + fallback(l.Company) + '\n'
            + '  Email:        ' + fallback(l.Email) + '\n'
            + '  Phone:        ' + fallback(l.Phone) + '\n'
            + '  Zip/Postal:   ' + fallback(l.PostalCode) + '\n'
            + '  Country:      ' + fallback(l.Country) + '\n'
            + '  Lead Source:   ' + fallback(l.LeadSource) + '\n'
            + (String.isNotBlank(clientMessage)
                ? '\nClient Message:\n  "' + clientMessage + '"\n' : '')
            + '\nView the Lead: ' + leadUrl + '\n\n'
            + 'This is an automated notification from Salesforce.'
        );
        email.setSaveAsActivity(false);
        return email;
    }

    // ── West Coast round-robin helpers ─────────────────────────────────

    /**
     * Parses a comma-separated list of emails into a list.
     * e.g. "chris@ralphpucci.com,arianne@ralphpucci.com"
     */
    @TestVisible
    private static List<String> parseEqualRepList(String configValue) {
        List<String> reps = new List<String>();
        if (String.isBlank(configValue)) return reps;
        for (String entry : configValue.split(',')) {
            String email = entry.trim().toLowerCase();
            if (String.isNotBlank(email)) {
                reps.add(email);
            }
        }
        return reps;
    }

    /**
     * Parses a weighted rep list (email:weight,email:weight) into an
     * expanded sequence for round-robin.
     * e.g. "arianne@ralphpucci.com:3,chris@ralphpucci.com:1"
     *   → [arianne, arianne, arianne, chris]
     */
    @TestVisible
    private static List<String> parseWeightedRepList(String configValue) {
        List<String> sequence = new List<String>();
        if (String.isBlank(configValue)) return sequence;
        for (String entry : configValue.split(',')) {
            entry = entry.trim();
            if (String.isBlank(entry)) continue;
            String email;
            Integer weight = 1;
            if (entry.contains(':')) {
                List<String> parts = entry.split(':');
                email = parts[0].trim().toLowerCase();
                try {
                    weight = Integer.valueOf(parts[1].trim());
                } catch (Exception e) {
                    weight = 1;
                }
            } else {
                email = entry.toLowerCase();
            }
            for (Integer i = 0; i < weight; i++) {
                sequence.add(email);
            }
        }
        return sequence;
    }

    /**
     * Selects the next active rep from a rotation sequence, skipping
     * inactive users. Returns the User to assign, or null if none active.
     *
     * @param sequence  The ordered list of emails (may contain duplicates for weighting)
     * @param startIndex  The current counter value
     * @param activeUsers  Map of lowercase email → active User record
     * @return The next active User in the rotation, or null
     */
    private static User getNextActiveRep(
        List<String> sequence, Integer startIndex, Map<String, User> activeUsers
    ) {
        if (sequence.isEmpty()) return null;
        Integer size = sequence.size();
        // Try each position in the sequence starting from startIndex
        for (Integer attempt = 0; attempt < size; attempt++) {
            Integer idx = Math.mod(startIndex + attempt, size);
            String email = sequence[idx];
            if (activeUsers.containsKey(email)) {
                return activeUsers.get(email);
            }
        }
        return null; // all reps inactive
    }

    // ── Helpers ─────────────────────────────────────────────────────────

    private static String buildLeadName(Lead l) {
        String name = '';
        if (String.isNotBlank(l.FirstName)) {
            name += l.FirstName + ' ';
        }
        if (String.isNotBlank(l.LastName)) {
            name += l.LastName;
        }
        return name.trim();
    }

    private static String fallback(String value) {
        return String.isNotBlank(value) ? value : '—';
    }

    private static String emailRow(String label, String value) {
        return '<tr>'
            + '<td style="padding: 6px 12px 6px 0; font-weight: bold; '
            + 'vertical-align: top; white-space: nowrap; color: #555;">'
            + label + '</td>'
            + '<td style="padding: 6px 0;">' + value + '</td>'
            + '</tr>';
    }
}