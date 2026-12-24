"""Milestone 13: the pool that hands one gamepad to each player.

These use a fake pad, so they run anywhere; test_gamepad.py checks that the
real devices are separate, and test_receiver_process.py drives two at once.
"""

import pytest

from phocon_receiver.gamepad import (
    DEFAULT_PLAYERS,
    MAX_PLAYERS,
    GamepadPool,
    GamepadUnavailable,
)


class FakePad:
    def __init__(self, player):
        self.player = player
        self.name = f"pad {player}"
        self.released = 0
        self.closed = False

    def release_all(self):
        self.released += 1

    def close(self):
        self.closed = True


def pool(players=DEFAULT_PLAYERS):
    return GamepadPool(players, factory=FakePad)


def test_no_pads_exist_until_somebody_plays():
    """A game started before anyone connects must not see idle controllers."""
    assert pool()._pads == {}


def test_players_are_numbered_from_one_in_order():
    p = pool(3)
    assert [p.claim()[0] for _ in range(3)] == [1, 2, 3]
    assert p.claim() is None  # the fourth phone is turned away


def test_a_freed_slot_is_handed_out_again_with_the_same_pad():
    p = pool(2)
    player, pad = p.claim()
    p.release(player)
    again, same_pad = p.claim()
    assert (again, same_pad) == (1, pad)
    # Released, but not destroyed: the game keeps the device it knows.
    assert pad.released == 1
    assert pad.closed is False


def test_releasing_a_slot_releases_that_pad_only():
    p = pool(2)
    _, one = p.claim()
    two_player, two = p.claim()
    p.release(two_player)
    assert (one.released, two.released) == (0, 1)


def test_the_lowest_free_slot_wins_so_player_one_stays_player_one():
    p = pool(4)
    p.claim()  # 1
    p.claim()  # 2
    p.claim()  # 3
    p.release(2)
    assert p.claim()[0] == 2


def test_in_use_counts_only_the_phones_playing():
    p = pool(4)
    p.claim()
    p.claim()
    assert (p.in_use, len(p._pads)) == (2, 2)
    p.release(1)
    assert p.in_use == 1


def test_a_pad_the_kernel_refuses_leaves_the_slot_free():
    """A failed claim must not burn the slot: the next phone may succeed."""
    attempts = []

    def refuse_once(player):
        attempts.append(player)
        if len(attempts) == 1:
            raise GamepadUnavailable("not today")
        return FakePad(player)

    p = GamepadPool(2, factory=refuse_once)
    with pytest.raises(GamepadUnavailable):
        p.claim()
    assert p.in_use == 0
    assert p.claim()[0] == 1


def test_close_closes_every_pad_that_was_created():
    p = pool(3)
    _, one = p.claim()
    _, two = p.claim()
    p.close()
    assert (one.closed, two.closed) == (True, True)
    assert (p.in_use, p._pads) == (0, {})


@pytest.mark.parametrize("players", [0, -1, MAX_PLAYERS + 1])
def test_an_impossible_player_count_is_refused(players):
    with pytest.raises(ValueError):
        GamepadPool(players, factory=FakePad)
