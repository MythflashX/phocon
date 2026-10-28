"""Server tests: real WebSocket connections, with a fake gamepad that records calls.

The fake lets these tests run anywhere, without /dev/uinput.
"""

import asyncio
import json

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

from phocon_receiver.protocol import MAX_MESSAGE_BYTES
from phocon_receiver.server import make_handler


class FakeGamepad:
    def __init__(self):
        self.calls = []

    def set_button(self, name, pressed):
        self.calls.append((name, pressed))

    def release_all(self):
        self.calls.append("release_all")


async def run_session(gamepad, session):
    """Start a server on a free port, run `session(client)`, stop the server."""
    async with serve(
        make_handler(gamepad), "127.0.0.1", 0, max_size=MAX_MESSAGE_BYTES
    ) as server:
        port = server.sockets[0].getsockname()[1]
        async with connect(f"ws://127.0.0.1:{port}") as client:
            result = await session(client)
        # Give the server's handler a moment to run its cleanup.
        await asyncio.sleep(0.1)
    return result


def press(name, pressed):
    return json.dumps({"type": "button", "name": name, "pressed": pressed})


def test_press_and_release_reach_the_gamepad():
    pad = FakeGamepad()

    async def session(client):
        await client.send(press("a", True))
        await client.send(press("a", False))

    asyncio.run(run_session(pad, session))
    assert pad.calls == [("a", True), ("a", False), "release_all"]


def test_disconnect_releases_held_buttons():
    pad = FakeGamepad()

    async def session(client):
        await client.send(press("left", True))  # never released by the client

    asyncio.run(run_session(pad, session))
    assert pad.calls == [("left", True), "release_all"]


def test_invalid_message_gets_error_reply_and_connection_survives():
    pad = FakeGamepad()

    async def session(client):
        await client.send("not json")
        reply = json.loads(await asyncio.wait_for(client.recv(), timeout=2))
        await client.send(press("b", True))
        return reply

    reply = asyncio.run(run_session(pad, session))
    assert reply == {"type": "error", "message": "message is not valid JSON"}
    assert pad.calls == [("b", True), "release_all"]


def test_oversized_frame_closes_connection_with_1009():
    pad = FakeGamepad()

    async def session(client):
        await client.send("x" * (MAX_MESSAGE_BYTES + 1))
        try:
            await asyncio.wait_for(client.recv(), timeout=2)
        except ConnectionClosed as exc:
            return exc.rcvd.code

    assert asyncio.run(run_session(pad, session)) == 1009
    assert pad.calls == ["release_all"]
