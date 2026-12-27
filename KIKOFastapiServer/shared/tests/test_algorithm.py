from datetime import datetime, timedelta, timezone

import pytest

from maia_srs.algorithm import MIN_EASE, Rating, SrsState, preview_intervals, schedule

NOW = datetime(2026, 12, 7, 12, 0, tzinfo=timezone.utc)
DAY = 86_400


def review_sequence(*ratings: Rating) -> SrsState:
    state = SrsState()
    for rating in ratings:
        state = schedule(state, rating, NOW).state
    return state


class TestNewCard:
    @pytest.mark.parametrize(
        ("rating", "days"),
        [(Rating.HARD, 0.5), (Rating.GOOD, 1), (Rating.EASY, 4)],
    )
    def test_first_successful_review(self, rating: Rating, days: float) -> None:
        result = schedule(SrsState(), rating, NOW)

        assert result.state.repetitions == 1
        assert result.state.interval_days == days
        assert result.due_at == NOW + timedelta(days=days)

    def test_failing_new_card_is_not_a_lapse(self) -> None:
        result = schedule(SrsState(), Rating.AGAIN, NOW)

        assert result.due_at == NOW + timedelta(minutes=10)
        assert result.state.lapses == 0
        assert result.state.ease_factor == 2.5


class TestLearnedCard:
    def test_good_intervals_grow_by_ease(self) -> None:
        intervals = []
        state = SrsState()
        for _ in range(4):
            state = schedule(state, Rating.GOOD, NOW).state
            intervals.append(state.interval_days)

        assert intervals == [1, 6, 15, 38]  # 6 * 2.5 = 15, 15 * 2.5 = 37.5 -> 38

    def test_forgetting_resets_progress_and_lowers_ease(self) -> None:
        learned = review_sequence(Rating.GOOD, Rating.GOOD, Rating.GOOD)

        result = schedule(learned, Rating.AGAIN, NOW)

        assert result.state.repetitions == 0
        assert result.state.interval_days == 0
        assert result.state.lapses == 1
        assert result.state.ease_factor == pytest.approx(2.3)
        assert result.due_at == NOW + timedelta(minutes=10)

    def test_hard_and_easy_adjust_ease(self) -> None:
        assert review_sequence(Rating.HARD).ease_factor == pytest.approx(2.35)
        assert review_sequence(Rating.EASY).ease_factor == pytest.approx(2.65)
        assert review_sequence(Rating.GOOD).ease_factor == pytest.approx(2.5)

    def test_ease_never_drops_below_minimum(self) -> None:
        state = review_sequence(*([Rating.GOOD, Rating.AGAIN] * 20))

        assert state.ease_factor == MIN_EASE

    def test_interval_is_capped(self) -> None:
        state = SrsState(repetitions=10, interval_days=30_000, ease_factor=5.0)

        result = schedule(state, Rating.EASY, NOW)

        assert result.state.interval_days == 36_500


class TestPreview:
    @pytest.mark.parametrize(
        "state",
        [
            SrsState(),
            SrsState(repetitions=1, interval_days=1),
            SrsState(repetitions=5, interval_days=40, ease_factor=1.3),
            SrsState(repetitions=3, interval_days=0.5, ease_factor=2.5),
        ],
    )
    def test_buttons_are_strictly_increasing(self, state: SrsState) -> None:
        preview = preview_intervals(state)

        assert preview[Rating.AGAIN] == 600
        assert preview[Rating.AGAIN] < preview[Rating.HARD] < preview[Rating.GOOD] < preview[Rating.EASY]

    def test_preview_matches_schedule(self) -> None:
        state = review_sequence(Rating.GOOD, Rating.GOOD)
        preview = preview_intervals(state)

        for rating in Rating:
            due_at = schedule(state, rating, NOW).due_at
            assert (due_at - NOW).total_seconds() == preview[rating]

    def test_second_review_preview(self) -> None:
        preview = preview_intervals(review_sequence(Rating.GOOD))

        assert (preview[Rating.HARD], preview[Rating.GOOD], preview[Rating.EASY]) == (3 * DAY, 6 * DAY, 8 * DAY)
