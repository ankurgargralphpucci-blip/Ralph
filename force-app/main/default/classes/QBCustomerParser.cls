public class QBCustomerParser {
    
    
    public PrimaryEmailAddr PrimaryEmailAddr;
    public String FullyQualifiedName;
    public String DisplayName;
    public String Suffix;
    public String Title;
    public String MiddleName;
    public String Notes;
    public String FamilyName;
    public PrimaryPhone PrimaryPhone;
    public String CompanyName;
    public BillAddr BillAddr;
    public String GivenName;
    public String Active;
    public WebAddr WebAddr;
  /*  Public String Id;
    Public boolean Sparse;
    Public Integer SyncToken; */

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
    
    public static Void codeCoverage() {
       String codeCoverage ;
    }
}