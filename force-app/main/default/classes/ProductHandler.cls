public class ProductHandler {
    public static void onBeforeInsert(List<Product2> lstProduct) {
        stripDesc(lstProduct);
    }
    
    public static void onBeforeUpdate(List<Product2> lstProduct) {
        stripDesc(lstProduct);
    }
    
    private static void stripDesc(List<Product2> productRecords) {
        for(Product2 productRecord : productRecords) {
            productRecord.Description_Title__c = productRecord.Name;
            
            if(String.isNotBlank(productRecord.Description)) {
                String description = productRecord.Description;
                if (description.contains('Description:')) {
                    String descriptionData = description.substringBefore('Dimensions:');
                    String descriptionDimensions = 'Dimensions:' + description.substringAfter('Dimensions:');
                    productRecord.Description_Data__c = descriptionData.length() > 255 ? descriptionData.left(255) : descriptionData;
                    productRecord.Description_Dimensions__c = descriptionDimensions.length() > 255 ? descriptionDimensions.left(255) : descriptionDimensions;
                } else {
                    productRecord.Description_Data__c = ( description.length() > 255 ? description.left(255) : description );
                    productRecord.Description_Dimensions__c = null;
                }
            } 
        }
    }
}