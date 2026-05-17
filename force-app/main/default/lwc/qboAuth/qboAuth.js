import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent'; // Import toast module
import getAuthorizationUrl from '@salesforce/apex/QBOAuthService.getAuthorizationUrl';

export default class QboAuth extends LightningElement {
    handleConnect() {
        getAuthorizationUrl()
            .then((url) => {
                // Show success toast
                this.showToast('Success!', 'Redirecting to QuickBooks Authorization URL.', 'success');
                console.log('Redirecting to URL:', url);
                window.location.href = url;
            })
            .catch((error) => {
                // Show error toast
                this.showToast('Error!', 'Failed to retrieve QuickBooks Authorization URL.', 'error');
                console.error('Error redirecting to QuickBooks:', error);
            });
    }

    // Method to display toast notifications
    showToast(title, message, variant) {
        const evt = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant, // success, error, warning, info
        });
        this.dispatchEvent(evt);
    }
}