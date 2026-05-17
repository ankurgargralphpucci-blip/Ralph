public class FieldMappingHandler {
    public static String generateJsonPayload(Account acc) {
        if (acc == null || acc.Id == null) {
            throw new IllegalArgumentException('The Account parameter cannot be null or have a null Id.');
        }
        
        // Initialize the JSON payload map
        Map<String, Object> jsonPayload = new Map<String, Object>();
        
        // Retrieve field mappings from custom metadata
        List<Field_Configuration_QB__mdt> fieldMappings = [
            SELECT JSON_Field__c, Object_Field__c, Related_Object__c
            FROM Field_Configuration_QB__mdt
        ];
        
        // Get Account fields dynamically
        Map<String, Schema.SObjectField> accountFields = Account.SObjectType.getDescribe().fields.getMap();
        
        // Temporary maps for nested objects
        BillAddr billAddr = new BillAddr();
        PrimaryEmailAddr primaryEmail = new PrimaryEmailAddr();
        PrimaryPhone primaryPhone = new PrimaryPhone();
        WebAddr webAddr = new WebAddr();
        
        for (Field_Configuration_QB__mdt mapping : fieldMappings) {
            String jsonField = mapping.JSON_Field__c;
            String objectField = mapping.Object_Field__c;
            String relatedObject = mapping.Related_Object__c;
            
            // Handle Account fields
            if (relatedObject == null || relatedObject.equalsIgnoreCase('Account')) {
                if (accountFields.containsKey(objectField)) {
                    Object fieldValue = acc.get(objectField);
                    
                    // Map nested objects based on JSON_Field__c
                    if (jsonField.startsWith('BillAddr')) {
                        if (jsonField.endsWith('CountrySubDivisionCode')) {
                            billAddr.CountrySubDivisionCode = (String) fieldValue;
                        } else if (jsonField.endsWith('City')) {
                            billAddr.City = (String) fieldValue;
                        } else if (jsonField.endsWith('PostalCode')) {
                            billAddr.PostalCode = (String) fieldValue;
                        } else if (jsonField.endsWith('Line1')) {
                            billAddr.Line1 = (String) fieldValue;
                        } else if (jsonField.endsWith('Country')) {
                            billAddr.Country = (String) fieldValue;
                        }
                    } else if (jsonField.startsWith('PrimaryEmailAddr')) {
                        primaryEmail.Address = (String) fieldValue;
                    } else if (jsonField.startsWith('PrimaryPhone')) {
                        primaryPhone.FreeFormNumber = (String) fieldValue;
                    } else if (jsonField.startsWith('WebAddr')) {
                        if((String) fieldValue != null)
                        webAddr.URI = validateURL((String) fieldValue);
                    } else {
                        jsonPayload.put(jsonField, fieldValue);
                    }
                }
            }
        }
        
        // Add nested objects to the JSON payload
        jsonPayload.put('BillAddr', billAddr);
        jsonPayload.put('PrimaryEmailAddr', primaryEmail);
        jsonPayload.put('PrimaryPhone', primaryPhone);
        jsonPayload.put('WebAddr', webAddr);
        
        // Add static fields
        jsonPayload.put('sparse', true);
        
        // Serialize the map into a JSON string
        return JSON.serialize(jsonPayload);
    }
    
    // Nested classes for JSON structure
    public class PrimaryEmailAddr {
        public String Address;
    }
    
    public class WebAddr {
        public String URI;
    }
    
    public class PrimaryPhone {
        public String FreeFormNumber;
    }
    
    public class BillAddr {
        public String CountrySubDivisionCode;
        public String City;
        public String PostalCode;
        public String Line1;
        public String Country;
    }
    public Static String validateURL(String url){
        if (!url.startsWith('https://') && !url.startsWith('http://')) {
            return 'https://'+url;
        }
        return url;
    }
}