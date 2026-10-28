"""The Phocon receiver: WebSocket messages in, virtual gamepad events out."""

import asyncio
import json
import logging
import sys

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

from phocon_receiver.gamepad import GamepadUnavailable, VirtualGamepad
from phocon_receiver.protocol import MAX_MESSAGE_BYTES, ProtocolError, parse_message

log = logging.getLogger("phocon")

DEFAULT_HOST = "0.0.0.0"
DEFAULT_PORT = 8765


def make_handler(gamepad: VirtualGamepad):
    """Build the per-connection handler, bound to one shared gamepad."""

    async def handle_client(connection: ServerConnection) -> None:
        peer = connection.remote_address
        log.info("client connected: %s", peer)
        try:
            async for raw in connection:
                try:
                    message = parse_message(raw)
                except ProtocolError as exc:
                    log.warning("rejected message from %s: %s", peer, exc)
                    await connection.send(
                        json.dumps({"type": "error", "message": str(exc)})
                    )
                    continue
                log.debug("%s %s", message.name, "down" if message.pressed else "up")
                gamepad.set_button(message.name, message.pressed)
        except ConnectionClosed:
            pass
        finally:
            # Whatever happened, nothing may stay pressed once the phone is gone.
            gamepad.release_all()
            log.info("client disconnected: %s (all buttons released)", peer)

    return handle_client


async def run_server(gamepad: VirtualGamepad, host: str, port: int) -> None:
    # max_size makes the library close the connection (code 1009) for any
    # message larger than our protocol allows, before we even parse it.
    async with serve(
        make_handler(gamepad), host, port, max_size=MAX_MESSAGE_BYTES
    ) as server:
        log.info("listening on ws://%s:%d", host, port)
        await server.serve_forever()


def main() -> None:
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s"
    )
    try:
        gamepad = VirtualGamepad()
    except GamepadUnavailable as exc:
        log.error("%s", exc)
        sys.exit(1)
    log.info("created virtual gamepad at %s", gamepad.device_path)
    try:
        asyncio.run(run_server(gamepad, DEFAULT_HOST, DEFAULT_PORT))
    except KeyboardInterrupt:
        log.info("stopped")
    except OSError as exc:
        # Typically "address already in use": another receiver is running.
        log.error("cannot listen on %s:%d: %s", DEFAULT_HOST, DEFAULT_PORT, exc)
        sys.exit(1)
    finally:
        gamepad.close()


if __name__ == "__main__":
    main()
