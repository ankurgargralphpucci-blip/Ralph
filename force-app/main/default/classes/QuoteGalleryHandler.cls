public class QuoteGalleryHandler {

    private static final String DEFAULT_GALLERY = 'New York';

    // Test override — set this in tests to bypass Custom Setting cache
    @TestVisible
    private static Map<String, String> testMappingOverride;

    public static void setGallery(List<Quote> newQuotes) {
        Set<Id> oppIds = new Set<Id>();
        for (Quote q : newQuotes) {
            if (String.isBlank(q.Gallery__c) && q.OpportunityId != null) {
                oppIds.add(q.OpportunityId);
            }
        }

        if (oppIds.isEmpty()) return;

        Map<String, String> emailToGallery = (testMappingOverride != null)
            ? testMappingOverride
            : buildMapping();

        Map<Id, String> oppToOwnerEmail = new Map<Id, String>();
        for (Opportunity opp : [
            SELECT Id, Owner.Email FROM Opportunity WHERE Id IN :oppIds
        ]) {
            if (opp.Owner != null && String.isNotBlank(opp.Owner.Email)) {
                oppToOwnerEmail.put(opp.Id, opp.Owner.Email.toLowerCase());
            }
        }

        for (Quote q : newQuotes) {
            if (String.isBlank(q.Gallery__c) && q.OpportunityId != null) {
                String ownerEmail = oppToOwnerEmail.get(q.OpportunityId);
                if (ownerEmail != null && emailToGallery.containsKey(ownerEmail)) {
                    q.Gallery__c = emailToGallery.get(ownerEmail);
                } else {
                    q.Gallery__c = DEFAULT_GALLERY;
                }
            }
        }
    }

    @TestVisible
    private static Map<String, String> buildMapping() {
        Map<String, String> emailToGallery = new Map<String, String>();

        Config__c config = Config__c.getInstance('Default');
        if (config == null || String.isBlank(config.Gallery_Rep_Mapping__c)) {
            return emailToGallery;
        }

        for (String entry : config.Gallery_Rep_Mapping__c.split(',')) {
            String trimmed = entry.trim();
            Integer colonIdx = trimmed.indexOf(':');
            if (colonIdx > 0) {
                String email = trimmed.substring(0, colonIdx).trim().toLowerCase();
                String gallery = trimmed.substring(colonIdx + 1).trim();
                emailToGallery.put(email, gallery);
            }
        }

        return emailToGallery;
    }
}