public class QBCreateVendorResponse {
    public Vendor Vendor;
    
    public class Vendor {
        public Decimal Balance;
        public Decimal BillRate;
        public Boolean Vendor1099;
        public CurrencyRef CurrencyRef;
        public Decimal CostRate;
        public String domain;
        public Boolean sparse;
        public String Id;
        public String SyncToken;
        public MetaData MetaData;
        public String CompanyName;
        public String DisplayName;
        public String PrintOnCheckName;
        public Boolean Active;
        public String V4IDPseudonym;
    }
    
    public class CurrencyRef {
        public String value;
        public String name;
    }
    
    public class MetaData {
        public String CreateTime;
        public String LastUpdatedTime;
    }
    public static Void codeCoverage() {
        String codeCoverage ;
    }
}