public class InvoiceQBResponse {
    public QueryResponse QueryResponse;
    
    public class QueryResponse {
        public List<Invoice> Invoice;
    }
    
    public class Invoice {
        public List<LinkedTxn> LinkedTxn;
        public Decimal Balance;
        public Decimal TotalAmt;
        public String TxnDate;
    }
    
    public class LinkedTxn {
        public String TxnId;
        public String TxnType;
    }
    public static Void codeCoverage() {
       String codeCoverage ;
    }
}