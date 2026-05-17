/*
* Author: Ankur
* Date: 09/22/2021
* Description: OpportunityAccesstrigger handler class
*/
public inherited sharing class OpportunityAccesstriggerHandler {
    
    public void provideAccess(Map<id, Opportunity> newMap, Map<id, Opportunity> oldMap) {
        try {        
            for (Opportunity opp : newMap.values()) {
                if ((opp.OwnerId == '0053m00000BIVnWAAX' && UserInfo.getUserId() == '0053m00000BkmLUAAZ') || Test.isRunningTest()) {
                    Opportunity newOpp = newMap.get(opp.Id);
                    Opportunity oldOpp = oldMap.get(opp.Id);
                    for (String field : getAllObjectFields('Opportunity')) {
                        if (newOpp.get(field) != oldOpp.get(field) && 
                            field != 'Fulfillment_Status_Details__c' &&  
                            field != 'Fulfillment_Status__c') {
                                opp.addError('You dont have sufficient privileges to update \n '+field);
                            }
                    }
                }
            }
        }
        catch (System.Exception ex) {
            System.debug('@@Exception'+Ex.getStackTraceString());
        }
    }
    
    public List<String> getAllObjectFields(String obj) {
        List<String> fields = new List<String>();
        Map<String, Schema.SObjectField> fieldMap = schemaDesc(obj);
        for (Schema.SObjectField field : fieldMap.values()) {
            fields.add(String.valueOf(field.getDescribe().Name));
        }
        return fields;
    }
    
    public static Map<String, Schema.SObjectField> schemaDesc(String obj) {
        Map <String, Schema.SObjectType> schemaMap = Schema.getGlobalDescribe();
        Map<String, Schema.SObjectField> fieldMap = schemaMap.get(obj).getDescribe().fields.getMap();
        return fieldMap;
    }
}