public class QBAccountResponseJSON {
    public QueryResponse QueryResponse{get;set;}
    public class WebAddr{
        public String URI{get;set;}
    }
    public class QueryResponse{
        public list<Customer> Customer{get;set;}
        public Integer startPosition{get;set;}
        public Integer maxResults{get;set;}
    }
    public class PrimaryPhone{
        public String FreeFormNumber{get;set;}
    }
    public class MetaData{
        public String LastUpdatedTime{get;set;}
        public String CreateTime{get;set;}
    }
    public class Customer{
        public String SyncToken{get;set;}
        public String Id{get;set;}
        public Boolean sparse{get;set;}
        public MetaData MetaData{get;set;}
        public String domain{get;set;}
        public String Title{get;set;}
        public String PreferredDeliveryMethod{get;set;}
        public String FullyQualifiedName{get;set;}
        public String BalanceWithJobs{get;set;}
        public String CompanyName{get;set;}
        public String Balance{get;set;}
        public String DisplayName{get;set;}
        public Boolean BillWithParent{get;set;}
        public String PrintOnCheckName{get;set;}
        public Boolean Job{get;set;}
        public Boolean Active{get;set;}
        public String Notes{get;set;}
        public PrimaryPhone PrimaryPhone{get;set;}
        public BillAddr BillAddr{get;set;}
        public WebAddr WebAddr{get;set;}
        public Boolean Taxable{get;set;}
    }
    
    public class BillAddr{
        public String Country{get;set;}
        public String City{get;set;}
        public String Line1{get;set;}
        public String CountrySubDivisionCode{get;set;}
        public String Id{get;set;}
    }
}