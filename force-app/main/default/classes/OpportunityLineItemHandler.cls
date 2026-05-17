public class OpportunityLineItemHandler
{
    //This method is called on after insert event of trigger.
    public void onAfterInsert(List<OpportunityLineItem> lstLineItem){
        updateDesigner(lstLineItem);
    }
    
    //This method us used to update the designer field from quoteLineItem
    private void updateDesigner(List<OpportunityLineItem> lstLineItem){
        Set<Id> setOppLineId = new Set<Id>();
        for(OpportunityLineItem objLineITem : lstLineItem){
            setOppLineId.add(objLineITem.Id);
        }
        
        if(!setOppLineId.isEmpty()){
            List<OpportunityLineItem> lstLineItemToUpdate = new List<OpportunityLineItem>();
            for(QuoteLineItem objLineItem : [
                    SELECT Id, Designer__c, OpportunityLineItemId
                    FROM QuoteLineItem 
                    WHERE OpportunityLineItemId IN :setOppLineId])
            {
                OpportunityLineItem objOppLineItem = new OpportunityLineItem();
                objOppLineItem.Id = objLineItem.OpportunityLineItemId;
                objOppLineItem.Designer__c = objLineItem.Designer__c;
                lstLineItemToUpdate.add(objOppLineItem);
            }
            
            if(!lstLineItemToUpdate.isEmpty())
                update lstLineItemToUpdate;
        }
    }
}