public class QBVendorResponseJSON {
    public QueryResponse QueryResponse{get;set;}

    public class CurrencyRef {
        public String value;
        public String name;
    }
    
    public class MetaData {
        public String CreateTime;
        public String LastUpdatedTime;
    }
    
    public class Vendor {
        public Decimal Balance;
        public Boolean Vendor1099;
        public CurrencyRef CurrencyRef;
        public String domain;
        public Boolean sparse;
        public String Id;
        public String SyncToken;
        public MetaData MetaData;
        public String DisplayName;
        public String PrintOnCheckName;
        public Boolean Active;
        public String V4IDPseudonym;
    }
    
    public class QueryResponse {
        public List<Vendor> Vendor;
        public Integer startPosition;
        public Integer maxResults;
    }
}