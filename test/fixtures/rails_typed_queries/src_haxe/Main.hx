import migrations.CreateBilling;
import reports.InvoiceReport;
import reports.RevenueReport;

/** Typed queries over more than one model: the entry point keeps the reports in the compile. **/
class Main {
	static final createBilling:Class<CreateBilling> = null;

	static function main():Void {
		Sys.println(InvoiceReport == null || RevenueReport == null);
	}
}
