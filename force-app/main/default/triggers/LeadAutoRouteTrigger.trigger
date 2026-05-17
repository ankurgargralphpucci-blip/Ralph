trigger LeadAutoRouteTrigger on Lead (after insert) {
    LeadAutoRouteHandler.routeLeadsToAccountOwners(Trigger.new);
}