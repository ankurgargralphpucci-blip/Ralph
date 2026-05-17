public class QBItemResponseJSON {
    public QueryResponse QueryResponse;
 //   public String time;
    
    public class QueryResponse {
        public List<Item> Item;
        public Integer startPosition;
        public Integer maxResults;
    }
    
    public class Item {
        public String Name;
        public Boolean Active;
        public String FullyQualifiedName;
        public Boolean Taxable;
        public Decimal UnitPrice;
        public String Type;
        public IncomeAccountRef IncomeAccountRef;
        public Decimal PurchaseCost;
        public ExpenseAccountRef ExpenseAccountRef;
        public Boolean TrackQtyOnHand;
        public String domain;
        public Boolean sparse;
        public String Id;
        public String SyncToken;
        public MetaData MetaData;
    }
    
    public class IncomeAccountRef {
        public String value;
        public String name;
    }
    
    public class ExpenseAccountRef {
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