public class QBEstimateJSON {
    public Double TotalAmt;
    public String SyncToken;
    public String sparse;
    Public String DocNumber;
    Public String PrivateNote;
    public String Id;
    public List<CustomField> CustomField; 
    public BillEmail BillEmail;
    public CustomerMemo CustomerMemo;
    public ShipAddr ShipAddr;
    public String PrintStatus;
    public String EmailStatus;
    public BillAddr BillAddr;
    public List<Line> Line;
    public CustomerRef CustomerRef;
    public TxnTaxDetail TxnTaxDetail;
    public boolean ApplyTaxAfterDiscount;
   public class BillEmail {
        public String Address;
    }
    
    public class CustomerMemo {
        public String value;
    }
    
    public class ShipAddr {
        public String City;
        public String Line1;
        public String Line2;
        public String PostalCode;
        public String CountrySubDivisionCode;
        public String Id;
    }
    
    public class BillAddr {
        public String City;	    
        public String Line1;
        public String Line2;
        public String PostalCode;	   
        public String CountrySubDivisionCode;	   
        public String Id;
    }
    
    public class Line {
        public String Description;	   
        public String DetailType;	   
        public SalesItemLineDetail SalesItemLineDetail;
        public DiscountLineDetail DiscountLineDetail;
        public Integer LineNum;
        public Decimal Amount;
        public String Id;
    }
    
     public class SalesItemLineDetail {
        public TaxCodeRef TaxCodeRef;
        public Integer Qty;
        public Decimal UnitPrice;
        public ItemRef ItemRef;
    }
    
    public class DiscountLineDetail {
        public Boolean PercentBased;
        public Decimal DiscountPercent;
    }
    
    public class TaxCodeRef {
        public String value;
    }
    
    public class ItemRef {
        public String name;
        public String value;
    }
    
    public class CustomerRef {
        public String name;	
        public String value;
    }
    
   public class TxnTaxDetail {
        public TxnTaxCodeRef TxnTaxCodeRef;
        public Decimal TotalTax;
        public List<TaxLine> TaxLine;
    }
    
    public class TxnTaxCodeRef {
        public String value;
    }

    public class TaxLine {
        public Decimal Amount;
        public String DetailType;
        public TaxLineDetail TaxLineDetail;
    }

    public class TaxLineDetail {
        public TaxRateRef TaxRateRef;
        public Boolean PercentBased;
        public decimal TaxPercent;
        public Decimal NetAmountTaxable;
    }

    public class TaxRateRef {
        public String value;
    }
    
    public class CustomField {
        public String DefinitionId;
        public String Name;
        public String Type;
        public String StringValue;
    }
    public static Void codeCoverage() {
       String codeCoverage ;
    }

}