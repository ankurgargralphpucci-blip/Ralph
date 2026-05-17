public with sharing class QBOAuthService {
    @AuraEnabled(cacheable=true)
    
    public static String getAuthorizationUrl() {
        QuickBooks_Settings__c settings = QuickBooks_Settings__c.getInstance();
        if (settings == null) {
            throw new AuthenticationException('QuickBooks_Settings__c custom setting is not configured.');
        }
        
        String  clientId = settings.Client_Id__c;
        String  redirectURL = settings.Redirect_URL__c;
        String  scope = 'com.intuit.quickbooks.accounting';
        String  authURL = settings.Auth_URL__c;
        String state = settings.State_Code__c; // Generate a unique state value for security
        return authURL +
            '?client_id=' + EncodingUtil.urlEncode(clientId, 'UTF-8') +
            '&redirect_uri=' + EncodingUtil.urlEncode(redirectURL, 'UTF-8') +
            '&response_type=code' +
            '&scope=' + EncodingUtil.urlEncode(scope, 'UTF-8') +
            '&state=' + EncodingUtil.urlEncode(state, 'UTF-8');
    }
    
    public PageReference redirectToAuthorizationUrl() {
        String url = getAuthorizationUrl();
        PageReference pageRef = new PageReference(url);
        pageRef.setRedirect(true);
        return pageRef;
    }
    public class AuthenticationException extends Exception {
        
    }
}