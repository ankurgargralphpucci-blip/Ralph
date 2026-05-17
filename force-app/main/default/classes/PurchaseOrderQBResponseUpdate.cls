public class PurchaseOrderQBResponseUpdate {
    public QueryResponse QueryResponse;
    
    public class QueryResponse {
        public List<PurchaseOrder> PurchaseOrder;
    }
    
    public class PurchaseOrder {
        public String EmailStatus;
        public String POStatus;
        public String domain;
        public Boolean sparse;
        public String Id;
        public String SyncToken;
    }
    public static Void codeCoverage() {
       String codeCoverage ;
    }
}