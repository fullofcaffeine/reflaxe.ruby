package reports;

import models.Customer;
import models.Invoice;
import models.Rep;
import rails.active_record.Association;
import rails.active_record.Order;
import rails.active_record.Projection;
import rails.active_record.QueryPart;
import rails.active_record.StaleObjectError;

/** The queries of an invoice list. `runtime.rb` runs them against a database. **/
class InvoiceReport {
	/** A filter and a sort on the joined customer. `includes` loads it for the page. **/
	public static function page(term:String):Array<String> {
		return [
			for (invoice in Invoice.joins(Invoice.a.customer)
				.includes(Invoice.a.customer)
				.where({customer: {name: term}})
				.order(Order.many([
					Order.joined(Invoice.a.customer, Customer.f.name.desc()),
					Invoice.f.issuedOn.asc(),
					Invoice.f.number.lower().asc(),
					Invoice.f.id.asc()
				])))
				invoice.customer.name + " " + invoice.number
		];
	}

	/** Columns of three models. `leftJoins` keeps an invoice without a sales person, so `rep` is nullable. **/
	public static function rows() {
		return Projection.pluck(Invoice.joins(Invoice.a.customer).leftJoins(Invoice.a.rep).order(Invoice.f.id.asc()), {
			customer: Customer.f.name,
			number: Invoice.f.number,
			status: Invoice.f.status,
			paidAt: Invoice.f.paidAt,
			rep: Rep.f.name,
			archived: Customer.f.archived
		});
	}

	/** A path of two associations. **/
	public static function repsOf(customer:String) {
		return Projection.pluck(Customer.joins(Association.nested(Customer.a.invoices, Invoice.a.rep)).where({name: customer}), {
			number: Invoice.f.number,
			rep: Rep.f.name
		});
	}

	/** One subquery and no join, so a customer with two invoices is there once. **/
	public static function customersIn(region:String):Array<String> {
		return Customer.whereAssociationIn(Customer.a.invoices, Invoice.where({region: region})).order(Customer.f.name.asc()).pluck(Customer.f.name);
	}

	/** A subquery with a scope of the other model, on one model and on a relation. **/
	public static function openFor(archived:Bool):Int {
		return Invoice.open().whereAssociationIn(Invoice.a.customer, Customer.where({archived: archived})).count();
	}

	/** A nullable column has the same comparisons and orders as another column. **/
	public static function paidSince(time:ruby.Time):Array<String> {
		return Invoice.whereGte(Invoice.f.paidAt, time)
			.whereExpr(Invoice.f.region.lower().eq("eu"))
			.order(Invoice.f.paidAt.desc())
			.pluck(Invoice.f.number);
	}

	/** Reads `customer` without a preload, which `strictLoading` refuses. **/
	public static function lazyCustomer():String {
		return Invoice.strictLoading().first().customer.name;
	}

	/** The size of the list that a page is a part of. **/
	public static function pageAndTotal():Array<Int> {
		var page = Invoice.open().order(Invoice.f.issuedOn.desc()).limit(1);
		return [
			page.toArray().length,
			page.unscope(QueryPart.limit).unscope(QueryPart.order).count()
		];
	}

	/** `or` and `and` read from the left: an amount in the range, or a disputed invoice. **/
	public static function review(least:Int, most:Int, region:String):Array<String> {
		return Invoice.whereExpr(Invoice.f.totalCents.gte(least)
			.and(Invoice.f.totalCents.lte(most))
			.or(Invoice.f.region.lower().eq(region).and(Invoice.f.disputed.eq(true))))
			.order(Invoice.f.number.asc())
			.pluck(Invoice.f.number);
	}

	/** The same filter without the order and the page, and a query that keeps only its filter. **/
	public static function withoutPage():Array<Int> {
		var page = Invoice.open().order(Invoice.f.issuedOn.desc()).limit(1);
		return [
			page.except([QueryPart.order, QueryPart.limit]).count(),
			page.only([QueryPart.where]).count()
		];
	}

	/** Two requests changed the same invoice: the second one saves nothing. **/
	public static function rename(invoice:Invoice, number:String):String {
		return try {
			invoice.update({number: number});
			"saved";
		} catch (conflict:StaleObjectError) {
			"stale " + conflict.attemptedAction();
		}
	}
}
