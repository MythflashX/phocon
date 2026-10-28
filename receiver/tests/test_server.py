"""Milestone 1 test: a client can connect, send a message, and get an acknowledgement."""

import asyncio

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve

from phocon_receiver.server import handle_client


def test_server_acknowledges_message():
    async def scenario():
        # Port 0 asks the OS for any free port, so the test never collides.
        async with serve(handle_client, "127.0.0.1", 0) as server:
            port = server.sockets[0].getsockname()[1]
            async with connect(f"ws://127.0.0.1:{port}") as client:
                await client.send("hello")
                reply = await asyncio.wait_for(client.recv(), timeout=2)
        return reply

    assert asyncio.run(scenario()) == "ack: hello"
