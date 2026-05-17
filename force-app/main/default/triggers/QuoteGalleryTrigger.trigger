trigger QuoteGalleryTrigger on Quote (before insert) {
    QuoteGalleryHandler.setGallery(Trigger.new);
}