package test_haxe;

import jobs.CountCardsJob;
import mailers.BoardMailer;
import models.Board;
import models.Card;
import models.Cover;
import models.Step;
import rails.action_controller.Status;
import rails.active_record.TooManyRecords;
import rails.active_support.RailsTime;
import rails.test.ActionMailerAssert.*;
import rails.test.ActiveJobAssert.*;
import rails.test.Assert.*;
import rails.test.Factories.*;
import rails.test.FactoryTrait;
import rails.test.MailDeliveries;
import rails.test.Request.*;
import rails.test.RequestTestCase;
import rails.test.TimeTravel.*;
import ruby.Date;
import ruby.Time;
import shared.BoardKeys;

using rails.active_support.Durations;

// The checks of both test files. Each helper is used on the right behaviour of the
// app and, in `assertRaises`, on a wrong one: a helper that cannot fail is
// worthless. `Failure` is the class that the test framework raises.
class HelperChecks extends RequestTestCase {
	static function factories():Void {
		var before = Card.count();
		equal("From Ruby", build(Card).title);
		var draft:Card = build(Card, {title: "Draft", assignedTo: "Sam"});
		equal(false, draft.persisted());
		equal("Sam", draft.assignedTo);
		var saved:Card = create(Card, {title: "Saved", label: "Urgent"});
		equal(true, saved.persisted());
		equal("Saved", saved.title);
		equal("Urgent", saved.label);
		var assigned = FactoryTrait.of(Card, "assigned");
		equal("Lee", build(Card, assigned, {}).assignedTo);
		var cards:Array<Card> = createList(Card, 2, assigned, {title: "Batch"});
		equal(2, cards.length);
		notEqual(cards[0].id, cards[1].id);
		equal("Batch", cards[0].title);
		equal("Lee", cards[1].assignedTo);
		equal("Sam", create(Card, assigned, {assignedTo: "Sam"}).assignedTo);
		equal(1, createList(Card, 1).length);
		equal(before + 5, Card.count());
	}

	static function membership<Failure>(failure:Class<Failure>):Void {
		var card = Card.create({title: "One"});
		Card.create({title: "Two", state: Done});
		includes(Card.where({state: Open}), card);
		includes(Card.order(Card.f.id.asc()).pluck(Card.f.state), Done);
		notIncludes(["One", "Two"], "Three");
		assertIncludes("One, Two", "Two");
		assertRaises(failure, () -> includes(Card.where({state: Done}), card));
		assertRaises(failure, () -> notIncludes(Card.order(Card.f.id.asc()).pluck(Card.f.state), Done));
	}

	static function flashSessionAndCookies<Failure>(failure:Class<Failure>):Void {
		post("/boards", {params: params(Board, {title: "Plan"})});
		equal("Board created", flash.notice());
		equal("The board is empty", flash.get(BoardKeys.warning));
		nilValue(flash.alert());
		var board = Board.order(Board.f.id.asc()).last();
		equal(board.id, session().get(BoardKeys.lastBoardId));
		equal("Plan", cookies().get(BoardKeys.lastTitle));
		includes(session().get(BoardKeys.recentTitles), "Plan");
		assertRaises(failure, () -> equal("Board deleted", flash.notice()));
		assertRaises(failure, () -> nilValue(flash.get(BoardKeys.warning)));
		assertRaises(failure, () -> equal("Plan B", cookies().get(BoardKeys.lastTitle)));
		assertRaises(failure, () -> equal(0, session().get(BoardKeys.lastBoardId)));

		patch("/boards/" + board.id, {params: params(Board, {title: "Plan B"})});
		equal("Board changed", flash.alert());
		nilValue(session().get(BoardKeys.recentTitles));
		// A deleted cookie is an empty text.
		equal("", cookies().get(BoardKeys.lastTitle));
	}

	// A form with `fields_for` sends the same params.
	static function nestedAttributes<Failure>(failure:Class<Failure>):Void {
		post("/boards", {
			params: params(Board, {
				title: "Plan",
				cardsAttributes: [{title: "One"}, {state: Done}, {title: "Three", state: "open"}],
				coverAttributes: {color: "red"}
			})
		});
		nilValue(flash.get(BoardKeys.warning));
		var board = Board.order(Board.f.id.asc()).last();
		equal("red", board.cover.color);
		var cards = Card.where({boardId: board.id}).order(Card.f.id.asc());
		equal(["One", null, "Three"], cards.pluck(Card.f.title));
		equal([CardState.Open, CardState.Done, CardState.Open], cards.pluck(Card.f.state));

		var first = cards.first();
		patch("/boards/" + board.id, {
			params: params(Board, {
				cardsAttributes: [{id: first.id, _destroy: true}, {title: "Four"}]
			})
		});
		equal([null, "Three", "Four"], Card.where({boardId: board.id}).order(Card.f.id.asc()).pluck(Card.f.title));
		// The update action does not permit `state`, so the value of the test does not arrive.
		patch("/boards/" + board.id, {params: params(Board, {cardsAttributes: [{title: "Five", state: Done}]})});
		assertRaises(failure, () -> equal(CardState.Done, Card.order(Card.f.id.asc()).last().state));
	}

	// `create` and `update` take the records of an association, also from code.
	static function nestedWrites<Failure>(failure:Class<Failure>):Void {
		var board = Board.create({
			title: "Plan",
			cardsAttributes: [{title: "One", assignedTo: "Ada"}, {title: "Two", state: Done}],
			coverAttributes: {color: "red"}
		});
		var cards = Card.where({boardId: board.id}).order(Card.f.id.asc());
		equal(["One", "Two"], cards.pluck(Card.f.title));
		equal(["Ada", null], cards.pluck(Card.f.assignedTo));
		equal([CardState.Open, CardState.Done], cards.pluck(Card.f.state));

		// `withoutColor` ignores a cover without a color, so the cover keeps its color.
		truthy(board.update({cardsAttributes: [{id: cards.first().id, _destroy: true}], coverAttributes: {color: ""}}));
		equal(["Two"], Card.where({boardId: board.id}).pluck(Card.f.title));
		equal("red", Board.find(board.id).cover.color);

		// Rows from a value: Ruby gives the keys their Rails names.
		var names = ["Three", "Four"];
		var changes = {title: "Plan B", cardsAttributes: [for (name in names) {title: name, assignedTo: name}]};
		truthy(Board.find(board.id).update(changes));
		equal(["Two", "Three", "Four"], Card.where({boardId: board.id}).order(Card.f.id.asc()).pluck(Card.f.title));
		equal("Four", Card.order(Card.f.id.asc()).last().assignedTo);
		equal("Plan B", Board.find(board.id).title);
		assertRaises(failure, () -> equal("blue", Board.find(board.id).cover.color));
	}

	// The records of an association can have nested attributes too.
	static function deeperWrites<Failure>(failure:Class<Failure>):Void {
		var titles = (board:Board) -> Step.whereAssociationIn(Step.a.card, Card.where({boardId: board.id})).order(Step.f.id.asc()).pluck(Step.f.title);
		var board = Board.create({
			title: "Plan",
			cardsAttributes: [
				{title: "One", stepsAttributes: [{title: "Draw", doneBy: "Ada"}, {title: "Build"}]}
			]
		});
		equal(["Draw", "Build"], titles(board));
		equal("Ada", Step.findBy({title: "Draw"}).doneBy);

		// Rows from values: Ruby gives the keys of both levels their Rails names.
		var steps = [for (name in ["Test", "Ship"]) {title: name, doneBy: name}];
		var rows = [
			for (name in ["Two", "Three"])
				{title: name, assignedTo: name, stepsAttributes: steps}
		];
		truthy(board.update({cardsAttributes: rows}));
		equal(["Draw", "Build", "Test", "Ship", "Test", "Ship"], titles(board));
		equal("Ship", Step.order(Step.f.id.asc()).last().doneBy);
		equal(["title", "doneBy"], Reflect.fields(steps[0]));

		var card = Card.where({boardId: board.id}).order(Card.f.id.asc()).first();
		var draw = Step.findBy({title: "Draw"});
		truthy(board.update({cardsAttributes: [{id: card.id, stepsAttributes: [{id: draw.id, _destroy: true}]}]}));
		equal("Build", titles(board)[0]);

		// The form and the permit list have the same names.
		get("/boards/" + board.id + "/edit");
		assertSelect("input[name='board[cards_attributes][0][steps_attributes][0][title]'][value='Build']");
		post("/boards", {params: params(Board, {title: "Sent", cardsAttributes: [{title: "Four", stepsAttributes: [{title: "Pack"}]}]})});
		equal(["Pack"], titles(Board.order(Board.f.id.asc()).last()));
		assertRaises(failure, () -> equal([], titles(board)));
	}

	// `limit` is 3. Rails refuses the whole request, and no record is written.
	static function nestedLimit<Failure>(failure:Class<Failure>):Void {
		var before = [Board.count(), Card.count()];
		post("/boards", {
			params: params(Board, {title: "Full", cardsAttributes: [{title: "1"}, {title: "2"}, {title: "3"}, {title: "4"}]})
		});
		assertResponse(Status.internalServerError);
		assertRaises(TooManyRecords, () -> Board.create({cardsAttributes: [{title: "1"}, {title: "2"}, {title: "3"}, {title: "4"}]}));
		equal(before, [Board.count(), Card.count()]);
		post("/boards", {params: params(Board, {title: "Full", cardsAttributes: [{title: "1"}, {title: "2"}, {title: "3"}]})});
		equal(before[1] + 3, Card.count());
		assertRaises(failure, () -> equal(before[1], Card.count()));
	}

	// The form has the input names that `update` permits. The browser would send the same params.
	// `Missing` is the failure of `assert_select`, which is a method of Rails in both frameworks.
	static function nestedForm<Failure, Missing>(failure:Class<Failure>, missing:Class<Missing>):Void {
		var board = Board.create({title: "Plan"});
		var card = Card.create({title: "One", boardId: board.id});
		Cover.create({color: "red", boardId: board.id});
		get("/boards/" + board.id + "/edit");
		assertSelect("input[name='board[title]'][value='Plan']");
		assertSelect("input[name='board[cards_attributes][0][title]'][value='One']");
		assertSelect("input[type='hidden'][name='board[cards_attributes][0][id]'][value='" + card.id + "']");
		assertSelect("input[type='checkbox'][name='board[cards_attributes][0][_destroy]']");
		assertSelect("input[name='board[cards_attributes][1][title]'][placeholder='New card']");
		assertSelect("input[name='board[cover_attributes][color]'][value='red']");
		assertRaises(missing, () -> assertSelect("input[name='board[cards][title]']"));

		// `allBlank` leaves out the empty inputs of the new card, and `updateOnly` keeps the cover.
		var cover = board.cover.id;
		patch("/boards/" + board.id, {
			params: params(Board, {
				cardsAttributes: [{id: card.id, title: "One more"}, {title: ""}],
				coverAttributes: {color: "blue"}
			})
		});
		equal(["One more"], Card.where({boardId: board.id}).pluck(Card.f.title));
		equal("blue", Cover.find(cover).color);
		assertRaises(failure, () -> equal(2, Card.where({boardId: board.id}).count()));
	}

	static function jobs<Failure>(failure:Class<Failure>):Void {
		var board = Board.create({title: "Plan"});
		assertEnqueuedJobs(1, CountCardsJob, () -> CountCardsJob.performLater(board.id));
		assertEnqueuedJobs(0, CountCardsJob, () -> Board.create({title: "Other"}));
		var twice = 2;
		assertEnqueuedJobs(twice, CountCardsJob, () -> {
			CountCardsJob.performLater(board.id);
			CountCardsJob.performLater(board.id);
		});
		equal("Plan", Board.find(board.id).title);
		performEnqueuedJobs(() -> CountCardsJob.performLater(board.id));
		equal("Plan (0)", Board.find(board.id).title);
		assertRaises(failure, () -> assertEnqueuedJobs(1, CountCardsJob, () -> Board.create({title: "Other"})));
		assertRaises(failure, () -> assertEnqueuedJobs(0, CountCardsJob, () -> CountCardsJob.performLater(board.id)));
		// Another job does not count.
		assertRaises(failure, () -> assertEnqueuedJobs(1, CountCardsJob, () -> BoardMailer.withParams({title: "Mail"}).created().deliverLater()));
	}

	/** `Unsent` is the failure of `assert_emails`, which is a method of Rails in both frameworks. **/
	static function mails<Failure, Unsent>(failure:Class<Failure>, unsent:Class<Unsent>):Void {
		var before = MailDeliveries.all().length;
		assertEnqueuedEmails(1, () -> BoardMailer.withParams({title: "Queued"}).created().deliverLater());
		equal(before, MailDeliveries.all().length);
		assertEmails(1, () -> BoardMailer.withParams({title: "Sent"}).created().deliverLater());
		equal("Sent", MailDeliveries.all().pop().subject());
		assertEmails(0, () -> Board.create({title: "Quiet"}));
		assertRaises(failure, () -> assertEnqueuedEmails(1, () -> Board.create({title: "Quiet"})));
		assertRaises(failure, () -> assertEnqueuedEmails(0, () -> BoardMailer.withParams({title: "Loud"}).created().deliverLater()));
		assertRaises(unsent, () -> assertEmails(1, () -> Board.create({title: "Quiet"})));
	}

	// `setup` proves that no test keeps the changed time of the one before it.
	static function realTime():Void {
		truthy(RailsTime.current().year() < 2040);
	}

	static function travelsAndStays<Failure>(failure:Class<Failure>):Void {
		travelTo(Time.utc(2041, 2, 3, 4, 5, 6));
		equal("2041-02-03T04:05:06Z", RailsTime.current().toIso8601());
		equal("2041-02-03T04:05:06Z", Board.create({title: "Late"}).createdAt.toIso8601());
		assertRaises(failure, () -> equal(2026, RailsTime.current().year()));
		travel(2.days());
		equal("2041-02-05T04:05:06Z", RailsTime.current().toIso8601());
		travel((-1).hours());
		equal("2041-02-05T03:05:06Z", RailsTime.current().toIso8601());
		travelBack(() -> truthy(RailsTime.current().year() < 2040));
		equal(2041, RailsTime.current().year());
		travelBack();
		truthy(RailsTime.current().year() < 2040);
		travelTo(new Date(2042, 3, 4));
	}

	static function travelsInABlock<Failure>(failure:Class<Failure>):Void {
		travelTo(new Date(2043, 3, 4), () -> equal("2043-03-04T00:00:00Z", RailsTime.current().toIso8601()));
		truthy(RailsTime.current().year() < 2040);
		travelTo(20.years().fromNow(), () -> truthy(RailsTime.current().year() > 2040));
		travel(1.weeks().plus(20.years()), () -> assertRaises(failure, () -> truthy(RailsTime.current().year() < 2040)));
		truthy(RailsTime.current().year() < 2040);
		var body = () -> equal(2044, RailsTime.current().year());
		travelTo(Time.utc(2044, 1, 1), body);
		// Rails removes the fraction of the second, so a time that still runs is not equal.
		freezeTime(() -> equal(RailsTime.current().toIso8601(6), RailsTime.current().toIso8601().split("Z")[0] + ".000000Z"));
		freezeTime();
		var now = RailsTime.current().toIso8601(6);
		equal(now, RailsTime.current().toIso8601(6));
		travel(50.years());
	}
}
