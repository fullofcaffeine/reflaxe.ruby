package reports;

import models.Customer;
import models.Invoice;
import models.InvoiceStatus;
import rails.active_record.Group;
import rails.active_record.Order;
import rails.active_record.Projection;

/** Totals over one and two models. `runtime.rb` runs them against a database. **/
class RevenueReport {
	/**
		The customers by revenue. A customer without an invoice has a count and a
		sum of 0, and no largest or latest invoice.
	**/
	public static function byCustomer() {
		return Projection.group(Customer.leftJoins(Customer.a.invoices).order(Order.many([
			Order.joined(Customer.a.invoices, Invoice.f.totalCents.sum().desc()),
			Customer.f.name.asc()
		])), [Customer.f.id, Customer.f.name], {
			customer: Customer.f.name,
			invoices: Invoice.f.id.count(),
			revenue: Invoice.f.totalCents.sum(),
			average: Invoice.f.totalCents.average(),
			largest: Invoice.f.totalCents.maximum(),
			latest: Invoice.f.issuedOn.maximum()
		});
	}

	/** One query for the totals of a filter. The average and the dates are nullable: the filter can match nothing. **/
	public static function totals(region:String) {
		return Projection.aggregate(Invoice.where({region: region}).order(Invoice.f.id.asc()), {
			invoices: Invoice.f.id.count(),
			customers: Invoice.f.customerId.countDistinct(),
			revenue: Invoice.f.totalCents.sum(),
			tax: Invoice.f.taxRate.sum(),
			average: Invoice.f.totalCents.average(),
			first: Invoice.f.issuedOn.minimum(),
			lastPaid: Invoice.f.paidAt.maximum()
		});
	}

	/** One own column groups own Int columns. PostgreSQL gives such an average as a decimal. **/
	public static function byCustomerId() {
		return Projection.group(Invoice.order(Invoice.f.customerId.asc()), Invoice.f.customerId, {
			revenue: Invoice.f.totalCents.sum(),
			average: Invoice.f.totalCents.average()
		});
	}

	/** Rails gives the average of an integer column as a decimal on each database. **/
	public static function averageCents(region:String):Null<Float> {
		return Invoice.where({region: region}).average(Invoice.f.totalCents);
	}

	public static function newestInvoice() {
		return Projection.aggregate(Invoice, {day: Invoice.f.issuedOn.maximum()});
	}

	/** Group keys that a Haxe map cannot hold: a Bool, a date, and a nullable text. **/
	public static function byDispute() {
		return Projection.group(Invoice.order(Invoice.f.disputed.asc()), Invoice.f.disputed, {
			disputed: Invoice.f.disputed,
			invoices: Invoice.f.id.count()
		});
	}

	public static function byDay() {
		return Projection.group(Invoice.order(Invoice.f.issuedOn.asc()), Invoice.f.issuedOn, {
			day: Invoice.f.issuedOn,
			tax: Invoice.f.taxRate.average()
		});
	}

	public static function byRegion() {
		return Projection.group(Invoice.order(Invoice.f.region.asc()), Invoice.f.region, {
			region: Invoice.f.region,
			invoices: Invoice.f.id.count()
		});
	}

	/** Group by a joined column and an own column. **/
	public static function byCustomerAndStatus() {
		return Projection.group(Invoice.joins(Invoice.a.customer)
			.order(Order.many([Order.joined(Invoice.a.customer, Customer.f.name.asc()), Invoice.f.status.asc()])),
			[Customer.f.name, Invoice.f.status], {
				customer: Customer.f.name,
				status: Invoice.f.status,
				revenue: Invoice.f.totalCents.sum()
			});
	}

	/** The key of the map is the enum abstract, so a `switch` over it is exhaustive. **/
	public static function countByStatus():Map<InvoiceStatus, Int> {
		return Group.count(Invoice, Invoice.f.status);
	}

	public static function countByCustomer() {
		return Group.count(Invoice.joins(Invoice.a.customer), Customer.f.name);
	}

	public static function averageTax():Null<Float> {
		return Invoice.average(Invoice.f.taxRate);
	}

	public static function taxTotal(region:String):Float {
		return Invoice.sum(Invoice.f.taxRate) + Invoice.where({region: region}).sum(Invoice.f.taxRate);
	}
}
