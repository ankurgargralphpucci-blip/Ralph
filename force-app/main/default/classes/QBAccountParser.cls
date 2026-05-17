public class QBAccountParser {
    public QueryResponse QueryResponse{get;set;}
    
    public class QueryResponse{
        public list<Customer> Customer{get;set;}
        public Integer startPosition{get;set;}
        public Integer maxResults{get;set;}
    }
    
    public Customer Customer { get; set; }
    //  public String time { get; set; }
    
    public class Customer {
        public String Id { get; set; }
        public String SyncToken{get;set;}

    }
}