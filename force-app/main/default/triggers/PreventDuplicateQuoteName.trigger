trigger PreventDuplicateQuoteName on Quote (before insert, before update) {
    // Only validate Name when it is actually being inserted or changed.
    // Status/field-only updates on Quotes that share a name with a legacy duplicate
    // must pass through (otherwise flows like Opportunity_Lost_Means_Quote_Rejected break).
    List<Quote> recordsToCheck = new List<Quote>();
    Set<String> quoteNames = new Set<String>();
    for (Quote q : Trigger.new) {
        if (String.isBlank(q.Name)) continue;
        if (Trigger.isUpdate && q.Name == Trigger.oldMap.get(q.Id).Name) continue;
        recordsToCheck.add(q);
        quoteNames.add(q.Name);
    }
    if (recordsToCheck.isEmpty()) return;

    // Build Name -> Set<Id> so we still detect collisions even when multiple legacy
    // records share a name in the org.
    Map<String, Set<Id>> existingQuotes = new Map<String, Set<Id>>();
    for (Quote existing : [SELECT Id, Name FROM Quote WHERE Name IN :quoteNames]) {
        if (!existingQuotes.containsKey(existing.Name)) {
            existingQuotes.put(existing.Name, new Set<Id>());
        }
        existingQuotes.get(existing.Name).add(existing.Id);
    }

    Set<String> seenInBatch = new Set<String>();
    for (Quote q : recordsToCheck) {
        Set<Id> matches = existingQuotes.get(q.Name);
        if (matches != null) {
            Boolean onlySelf = Trigger.isUpdate && matches.size() == 1 && matches.contains(q.Id);
            if (!onlySelf) {
                q.Name.addError('This quote name "' + q.Name + '" is already in use. Please use the next available number.');
            }
        }
        if (seenInBatch.contains(q.Name)) {
            q.Name.addError('This quote name "' + q.Name + '" is duplicated in this save.');
        }
        seenInBatch.add(q.Name);
    }
}