"""The Phocon receiver: WebSocket messages in, virtual gamepad events out."""

import argparse
import asyncio
import json
import logging
import signal
import subprocess
import sys

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

from phocon_receiver.gamepad import GamepadUnavailable, VirtualGamepad
from phocon_receiver.protocol import (
    MAX_MESSAGE_BYTES,
    ButtonMessage,
    ProtocolError,
    StickMessage,
    error_message,
    parse_message,
    welcome_message,
)

log = logging.getLogger("phocon")

DEFAULT_HOST = "0.0.0.0"
DEFAULT_PORT = 8765

# A phone that vanishes without closing the connection (Wi-Fi lost, battery
# dead) stops answering pings. After a missed pong the server sends a close
# frame and waits CLOSE_TIMEOUT for the phone to confirm, which a vanished phone
# never does. So its buttons are released at most
# PING_INTERVAL + PING_TIMEOUT + CLOSE_TIMEOUT (5 s) after it disappears.
PING_INTERVAL = 2.0
PING_TIMEOUT = 2.0
CLOSE_TIMEOUT = 1.0

# Close code sent to a second phone while one is connected. RFC 6455 reserves
# 4000-4999 for applications' own meanings, so every client accepts it.
CLOSE_BUSY = 4001


def make_handler(gamepad: VirtualGamepad):
    """Build the per-connection handler, bound to one shared gamepad."""
    active: ServerConnection | None = None  # the one phone allowed to play

    async def handle_client(connection: ServerConnection) -> None:
        nonlocal active
        peer = connection.remote_address
        if active is not None:
            log.warning("refused %s: a controller is already connected", peer)
            await connection.close(CLOSE_BUSY, "another controller is connected")
            return

        active = connection
        log.info("client connected: %s", peer)
        try:
            await connection.send(welcome_message())
            async for raw in connection:
                try:
                    message = parse_message(raw)
                except ProtocolError as exc:
                    log.warning("rejected message from %s: %s", peer, exc)
                    await connection.send(error_message(str(exc)))
                    continue
                match message:
                    case ButtonMessage(name=name, pressed=pressed):
                        log.debug("%s %s", name, "down" if pressed else "up")
                        gamepad.set_button(name, pressed)
                    case StickMessage(name=name, x=x, y=y):
                        log.debug("stick %s %+.2f %+.2f", name, x, y)
                        gamepad.set_stick(name, x, y)
        except ConnectionClosed:
            pass
        finally:
            # Whatever happened, nothing may stay pressed once the phone is gone.
            active = None
            gamepad.release_all()
            log.info("client disconnected: %s (all buttons released)", peer)
            # Round-trip time of the last keepalive ping: the network's share
            # of input latency is roughly half of it.
            if connection.latency:
                log.info("last network round-trip: %.1f ms", connection.latency * 1000)

    return handle_client


# Interface name prefixes of physical networks: Wi-Fi (wl*) and Ethernet (en*,
# eth*). Docker bridges, VPN tunnels and the like are not reachable from a phone.
PHYSICAL_INTERFACES = ("wl", "en", "eth")


def lan_addresses() -> list[tuple[str, str]]:
    """(interface, IPv4 address) pairs a phone on the same network could use.

    Asks iproute2's `ip` for JSON instead of guessing from routes, because VPNs
    commonly capture the default route.
    """
    try:
        output = subprocess.run(
            ["ip", "-j", "-4", "address", "show", "up"],
            capture_output=True,
            text=True,
            timeout=2,
            check=True,
        ).stdout
        interfaces = json.loads(output)
    except (OSError, subprocess.SubprocessError, ValueError):
        return []
    return [
        (iface["ifname"], addr["local"])
        for iface in interfaces
        if iface["ifname"].startswith(PHYSICAL_INTERFACES)
        for addr in iface.get("addr_info", [])
    ]


async def run_server(gamepad: VirtualGamepad, host: str, port: int) -> None:
    loop = asyncio.get_running_loop()
    stop = loop.create_future()

    def request_stop() -> None:
        if not stop.done():
            stop.set_result(None)

    # Ctrl+C (SIGINT) and `kill`/systemd (SIGTERM) both shut down cleanly.
    for sig in (signal.SIGINT, signal.SIGTERM):
        loop.add_signal_handler(sig, request_stop)

    # max_size makes the library close the connection (code 1009) for any
    # message larger than our protocol allows, before we even parse it.
    async with serve(
        make_handler(gamepad),
        host,
        port,
        max_size=MAX_MESSAGE_BYTES,
        ping_interval=PING_INTERVAL,
        ping_timeout=PING_TIMEOUT,
        close_timeout=CLOSE_TIMEOUT,
    ):
        log.info("listening on ws://%s:%d", host, port)
        if host in ("0.0.0.0", ""):
            for interface, address in lan_addresses():
                log.info(
                    "phone can connect to %s port %d (%s)", address, port, interface
                )
        await stop
        log.info("stopping")
    # Leaving `async with` closed every connection, so every handler's
    # `finally` block has already released its buttons.


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        prog="phocon-receiver",
        description="Turn a phone running the Phocon app into a Linux gamepad.",
    )
    parser.add_argument(
        "--host",
        default=DEFAULT_HOST,
        help="address to listen on (default: %(default)s, all interfaces)",
    )
    parser.add_argument(
        "--port", type=int, default=DEFAULT_PORT, help="TCP port (default: %(default)s)"
    )
    parser.add_argument(
        "-v", "--verbose", action="store_true", help="log every button press"
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> None:
    args = parse_args(argv)
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )
    # The websockets library logs every handshake at DEBUG; keep it quieter.
    logging.getLogger("websockets").setLevel(logging.INFO)
    try:
        gamepad = VirtualGamepad()
    except GamepadUnavailable as exc:
        log.error("%s", exc)
        sys.exit(1)
    log.info("created virtual gamepad at %s", gamepad.device_path)
    try:
        asyncio.run(run_server(gamepad, args.host, args.port))
    except OSError as exc:
        # Typically "address already in use": another receiver is running.
        log.error("cannot listen on %s:%d: %s", args.host, args.port, exc)
        sys.exit(1)
    finally:
        gamepad.close()
    log.info("stopped")


if __name__ == "__main__":
    main()
