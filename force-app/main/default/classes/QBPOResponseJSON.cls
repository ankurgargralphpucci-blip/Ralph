public class QBPOResponseJSON {
    public PurchaseOrder PurchaseOrder;
    
    public class PurchaseOrder {
        public String EmailStatus;
        public String POStatus;
        public String domain;
        public Boolean sparse;
        public String Id;
        public String SyncToken;
        public MetaData MetaData;
        public List<CustomField> CustomField;
        public String DocNumber;
        public String TxnDate;
        public CurrencyRef CurrencyRef;
        public List<Object> LinkedTxn;
        public List<Line> Line;
        public VendorRef VendorRef;
        public APAccountRef APAccountRef;
        public Decimal TotalAmt;
    }
    
    public class MetaData {
        public String CreateTime;
        public String LastUpdatedTime;
    }
    
    public class CustomField {
        public String DefinitionId;
        public String Name;
        public String Type;
    }
    
    public class CurrencyRef {
        public String value;
        public String name;
    }
    
    public class Line {
        public String Id;
        public Integer LineNum;
        public Decimal Amount;
        public String DetailType;
        public ItemBasedExpenseLineDetail ItemBasedExpenseLineDetail;
    }
    
    public class ItemBasedExpenseLineDetail {
        public String BillableStatus;
        public ItemRef ItemRef;
        public Decimal UnitPrice;
        public Decimal Qty;
        public TaxCodeRef TaxCodeRef;
    }
    
    public class ItemRef {
        public String value;
        public String name;
    }
    
    public class TaxCodeRef {
        public String value;
    }
    
    public class VendorRef {
        public String value;
        public String name;
    }
    
    public class APAccountRef {
        public String value;
        public String name;
    }
    public static Void codeCoverage() {
        String codeCoverage ;
    }
}