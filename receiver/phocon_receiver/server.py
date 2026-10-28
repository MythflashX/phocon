"""Milestone 1: a minimal WebSocket server that receives and acknowledges messages."""

import asyncio
import logging

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

log = logging.getLogger("phocon")

DEFAULT_HOST = "0.0.0.0"
DEFAULT_PORT = 8765


async def handle_client(connection: ServerConnection) -> None:
    """Runs once per connected phone, for as long as the connection stays open."""
    peer = connection.remote_address
    log.info("client connected: %s", peer)
    try:
        async for message in connection:
            log.info("received from %s: %r", peer, message)
            await connection.send(f"ack: {message}")
    except ConnectionClosed:
        pass
    finally:
        log.info("client disconnected: %s", peer)


async def run_server(host: str = DEFAULT_HOST, port: int = DEFAULT_PORT) -> None:
    async with serve(handle_client, host, port) as server:
        log.info("listening on ws://%s:%d", host, port)
        await server.serve_forever()


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    try:
        asyncio.run(run_server())
    except KeyboardInterrupt:
        log.info("stopped")


if __name__ == "__main__":
    main()
