public class EstimateQBResponseUpdate {
    public QueryResponse QueryResponse;
    
    public class QueryResponse {
        public List<Estimate> Estimate;
    }
    
    public class Estimate {
        public String Id;
        public String SyncToken;
        public String TxnStatus;
        public List<LinkedTxn> LinkedTxn;
    }
    
     public class LinkedTxn {
        public String TxnId;
        public String TxnType;
    }
    
     public static Void codeCoverage() {
       String codeCoverage ;
    }
}