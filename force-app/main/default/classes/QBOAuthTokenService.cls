public without sharing class QBOAuthTokenService {
    public static String exchangeCodeForToken(String code,QuickBooks_Settings__c settings) {
        String isSuccess;
        
        String  clientId = settings.Client_Id__c;
        String clientSecret = settings.Client_Secrete__c;
        String  redirectURL = settings.Redirect_URL__c;
        String  scope = 'com.intuit.quickbooks.accounting';
        String  tokenURL = settings.Token_URL__c;
        
        HttpRequest req = new HttpRequest();
        req.setEndpoint(tokenURL);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        req.setHeader('Accept', 'application/json');
        
        String body = 'grant_type=authorization_code' +
            '&code=' + EncodingUtil.urlEncode(code, 'UTF-8') +
            '&redirect_uri=' + EncodingUtil.urlEncode(redirectURL, 'UTF-8') +
            '&client_id=' + EncodingUtil.urlEncode(clientId, 'UTF-8') +
            '&client_secret=' + EncodingUtil.urlEncode(clientSecret, 'UTF-8');
        req.setBody(body);
        
        Http http = new Http();
        try {
            HttpResponse res = http.send(req);
            if (res.getStatusCode() == 200) {
                System.debug('Access Token Response: ' + res.getBody());
                Map<String, Object> responseBody = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
                if((String) responseBody.get('refresh_token') != null){
                    String refreshToken =(String) responseBody.get('refresh_token');
                    
                    settings.Refresh_Token__c = refreshToken;
                    update settings;
                    return refreshToken;
                }
            } else {
                System.debug('Error Response: ' + res.getBody());
                return isSuccess;                
            }
        } catch (Exception e) {
            System.debug('Error during authorization: ' + e.getMessage());
            return isSuccess;
        }
        return isSuccess;
    }
    public class AuthenticationException extends Exception {}
}