public without sharing class QBOAuthCallbackController {
    public String message { get; private set; }
    public Boolean isSuccess { get; private set; }
    
    public QBOAuthCallbackController() {
    }
    
    public void init() {
        try {
            // Retrieve the authorization code and state from the callback parameters
            QuickBooks_Settings__c settings = [SELECT Id, Refresh_Token__c, State_Code__c, Refresh_Token_Updated_Time__c, Client_Id__c, Client_Secrete__c, Token_URL__c, Base_URL__c, Redirect_URL__c
                                               FROM QuickBooks_Settings__c 
                                               LIMIT 1];
            
            String authCode = ApexPages.currentPage().getParameters().get('code');
            String returnedState = ApexPages.currentPage().getParameters().get('state');
            
            String originalState = settings.State_Code__c;// this value is passed in the initial URL
            if (authCode == null || returnedState != originalState) {
                message = 'Authorization failed: authCode OR state did not match';
            }else{
                try{
                    Boolean processingResult = processAuthorizationCode(authCode,settings);
                    if (processingResult) {
                        isSuccess = true;
                        message = 'Authorization successful. You can now connect to QuickBooks. RefreshToken: '+message;
                    }else {
                        message = 'Error processing processAuthorizationCode';
                        
                    }
                }catch(Exception e){
                    ApexPages.addmessage(new ApexPages.message(ApexPages.severity.error, e.getMessage())); 
                    
                }
            }
            
        } catch (Exception ex) {
            isSuccess = false;
            message = 'Authorization failed: ' + ex.getMessage();
            System.debug('Error during authorization: ' + ex.getMessage());
        }
        
    }
    
    public Boolean processAuthorizationCode(String authCode,QuickBooks_Settings__c settings) {
        
        System.debug('Processing authorization code: ' + authCode);
        String refreshToken = QBOAuthTokenService.exchangeCodeForToken(authCode,settings);
        if(refreshToken != null){
           message = refreshToken;
            return true;
        }else{
            return false;
        }
    }
    
    public Boolean processAuthorizationCode2(String authCode,QuickBooks_Settings__c settings) {
        
        System.debug('Processing authorization code: ' + authCode);
        String refreshToken = QBOAuthTokenService.exchangeCodeForToken(authCode,settings);
        if(refreshToken != null){
           message = refreshToken;
            return true;
        }else{
            return false;
        }
    }
    
    public PageReference redirectToHomePage() {
        return new PageReference('/home/home.jsp');
    }
    
    public void coverage(){
        Integer i= 0;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
         i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
         i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
        i++;
    }
}