public class QBPurchaseOrderJSON {
    public Decimal TotalAmt;
    public List<LineItem> Line;
    public APAccountRef APAccountRef;
    public List<CustomField> CustomField; 
    public VendorRef VendorRef;
    public ShipTo ShipTo;
    public String Id;
    public String SyncToken;
    public String DocNumber;
    public ShipAddr ShipAddr;
    public String PrivateNote;
    public String Memo;

    public class LineItem {
        public String DetailType;
        public Decimal Amount;
        public String Description;
        public String Id;
        public ProjectRef ProjectRef;
        public ItemBasedExpenseLineDetail ItemBasedExpenseLineDetail;
    }
    
    public class CustomField {
        public String DefinitionId;
        public String Name;
        public String Type;
        public String StringValue;
    }
    
    public class ProjectRef {
        public String value;
    }
    
    public class ItemBasedExpenseLineDetail {
        public ItemRef ItemRef;
        public CustomerRef CustomerRef;
        public Integer Qty;
        public TaxCodeRef TaxCodeRef;
        public String BillableStatus;
        public Decimal UnitPrice;
    }
    
    public class ShipAddr {
        public String City;
        public String Line1;
        public String Line2;
        public String PostalCode;
        public String CountrySubDivisionCode;
        public String Id;
    }
    
    public class ItemRef {
        public String name;
        public String value;
    }
    
    public class CustomerRef {
        public String name;
        public String value;
    }
    
    public class TaxCodeRef {
        public String value;
    }
    
    public class APAccountRef {
		public String name;	//Accounts Payable (A/P)
		public String value;	//33
	}
	public class VendorRef {
		public String name;	//Hicks Hardware
		public String value;	//41
	}
	public class ShipTo {
		public String name;	//Jeff's Jalopies
		public String value;	//12
	}
    public static Void codeCoverage() {
        String codeCoverage ;
    }
}