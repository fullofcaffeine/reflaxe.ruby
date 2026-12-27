package views.boards;

import models.Board;
import rails.I18n;
import rails.action_view.HtmlNode;

using rails.active_support.Durations;

@:railsTemplate("boards/index")
class IndexView {
	public static function render(boards:Array<Board>):HtmlNode {
		return <main>
			<for ${board in boards}>
				<cache key=${board}>
					<h2>${board.title}</h2>
					<ul>
						<for ${card in board.cards.toArray()}>
							<partial template=${CardView} locals=${{card: card}} />
						</for>
					</ul>
				</cache>
			</for>
			<cache key=${["summary", I18n.locale]} expiresIn=${10.minutes()}>
				<p>${boards.length} boards</p>
			</cache>
		</main>;
	}
}
