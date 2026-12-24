package models;

enum abstract InvoiceStatus(String) {
	var Draft = "draft";
	var Sent = "sent";
	var Paid = "paid";
}
