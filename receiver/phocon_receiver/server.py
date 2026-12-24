"""The Phocon receiver: WebSocket messages in, virtual gamepad events out."""

import argparse
import asyncio
import hmac
import json
import logging
import signal
import subprocess
import sys

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

from phocon_receiver.gamepad import (
    DEFAULT_PLAYERS,
    MAX_PLAYERS,
    GamepadPool,
    GamepadUnavailable,
)
from phocon_receiver.link import pairing_url, qr_lines
from phocon_receiver.pairing import grouped, load_or_create
from phocon_receiver.protocol import (
    MAX_MESSAGE_BYTES,
    PROTOCOL_VERSION,
    ButtonMessage,
    HelloMessage,
    ProtocolError,
    StickMessage,
    error_message,
    parse_message,
    welcome_message,
)

log = logging.getLogger("phocon")

DEFAULT_HOST = "0.0.0.0"
# 8770, not the 8765 this started on: 8765 is a popular choice and was
# already taken on one of the machines Phocon runs on. The app's defaultPort
# must match, and test_default_port_matches_the_app checks that it does.
DEFAULT_PORT = 8770

# A phone that vanishes without closing the connection (Wi-Fi lost, battery
# dead) stops answering pings. After a missed pong the server sends a close
# frame and waits CLOSE_TIMEOUT for the phone to confirm, which a vanished phone
# never does. So its buttons are released at most
# PING_INTERVAL + PING_TIMEOUT + CLOSE_TIMEOUT (5 s) after it disappears.
PING_INTERVAL = 2.0
PING_TIMEOUT = 2.0
CLOSE_TIMEOUT = 1.0

# Close codes sent to a phone we turn away. RFC 6455 reserves 4000-4999 for
# applications' own meanings, so every client accepts them.
CLOSE_BUSY = 4001
CLOSE_UNAUTHORIZED = 4002

# How long a phone has to introduce itself before it is dropped.
HELLO_TIMEOUT = 5.0

# A pause after a wrong code. Guessing six digits over a fresh connection
# each time is already slow; this makes it hopeless without affecting anyone
# who types their own code correctly.
WRONG_CODE_DELAY = 1.0


class Unauthorized(Exception):
    """The phone did not prove it knows the pairing code."""


async def authenticate(connection: ServerConnection, code: str | None) -> None:
    """Read the phone's hello and check it, or raise.

    Nothing else is read from the connection until this returns.
    """
    message = parse_message(await connection.recv())
    if not isinstance(message, HelloMessage):
        raise ProtocolError("the first message must be a hello")
    if message.protocol != PROTOCOL_VERSION:
        raise ProtocolError(
            f"this receiver speaks protocol {PROTOCOL_VERSION}, "
            f"the app speaks {message.protocol}. Update one of them."
        )
    if code is None:
        return  # started with --no-pairing: every phone is welcome
    # compare_digest, not ==: a plain comparison stops at the first wrong
    # character, and the time it takes leaks how much of a guess was right.
    if not hmac.compare_digest(message.code, code):
        raise Unauthorized("wrong pairing code")


def make_handler(pool: GamepadPool, code: str | None):
    """Build the per-connection handler, bound to one shared pool of pads."""

    async def handle_client(connection: ServerConnection) -> None:
        peer = connection.remote_address

        # Pairing comes before everything else, so a stranger who cannot
        # answer never occupies a controller slot.
        try:
            async with asyncio.timeout(HELLO_TIMEOUT):
                await authenticate(connection, code)
        except TimeoutError:
            log.warning("dropped %s: no hello within %.0f s", peer, HELLO_TIMEOUT)
            await connection.close(CLOSE_UNAUTHORIZED, "no pairing message")
            return
        except ConnectionClosed:
            return  # it went away while we waited; nothing to report
        except ProtocolError as exc:
            log.warning("rejected %s: %s", peer, exc)
            await connection.send(error_message(str(exc)))
            await connection.close(CLOSE_UNAUTHORIZED, "pairing failed")
            return
        except Unauthorized as exc:
            log.warning("rejected %s: %s", peer, exc)
            await asyncio.sleep(WRONG_CODE_DELAY)
            await connection.send(error_message(str(exc)))
            await connection.close(CLOSE_UNAUTHORIZED, "wrong pairing code")
            return

        # One free slot, or none left. Nothing is awaited between looking and
        # taking, so two phones arriving together cannot be given the same pad.
        try:
            claimed = pool.claim()
        except GamepadUnavailable as exc:
            log.error("refused %s: %s", peer, exc)
            await connection.send(error_message("the PC could not add a gamepad"))
            await connection.close(CLOSE_BUSY, "no gamepad available")
            return
        if claimed is None:
            log.warning(
                "refused %s: all %d controller slots are in use", peer, pool.players
            )
            await connection.close(
                CLOSE_BUSY, f"all {pool.players} controller slots are in use"
            )
            return
        player, gamepad = claimed

        log.info("player %d connected: %s (%s)", player, peer, gamepad.name)
        try:
            await connection.send(welcome_message(gamepad.name, player))
            async for raw in connection:
                try:
                    message = parse_message(raw)
                except ProtocolError as exc:
                    log.warning("rejected message from %s: %s", peer, exc)
                    await connection.send(error_message(str(exc)))
                    continue
                match message:
                    case ButtonMessage(name=name, pressed=pressed):
                        state = "down" if pressed else "up"
                        log.debug("p%d %s %s", player, name, state)
                        gamepad.set_button(name, pressed)
                    case StickMessage(name=name, x=x, y=y):
                        log.debug("p%d stick %s %+.2f %+.2f", player, name, x, y)
                        gamepad.set_stick(name, x, y)
        except ConnectionClosed:
            pass
        finally:
            # Whatever happened, nothing may stay pressed once the phone is
            # gone, and the slot goes back so the next phone can have it.
            pool.release(player)
            log.info("player %d disconnected: %s (all buttons released)", player, peer)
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


def reachable_addresses(host: str) -> list[str]:
    """Addresses a phone could use, best first.

    Listening on every interface means asking the machine which of them a
    phone can actually reach; listening on one means that one.
    """
    if host not in ("0.0.0.0", ""):
        return [host]
    return [address for _, address in lan_addresses()]


def show_invitation(address: str, port: int, code: str | None) -> None:
    """Print how to connect: in words, and as a QR code for the app to scan.

    The QR goes to stdout rather than through the logger: it is a picture,
    and timestamping each of its nineteen rows would wreck it.
    """
    url = pairing_url(address, port, code)
    log.info("phone can connect to %s port %d", address, port)
    try:
        lines = qr_lines(url)
    except Exception as exc:  # a QR is a convenience, never a reason to fail
        log.warning("cannot draw the pairing QR code: %s", exc)
        return
    print(f"\n  Scan this in the Phocon app  ({url})\n", flush=True)
    for line in lines:
        print("  " + line, flush=True)
    print(flush=True)


async def run_server(pool: GamepadPool, host: str, port: int, code: str | None) -> None:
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
        make_handler(pool, code),
        host,
        port,
        max_size=MAX_MESSAGE_BYTES,
        ping_interval=PING_INTERVAL,
        ping_timeout=PING_TIMEOUT,
        close_timeout=CLOSE_TIMEOUT,
    ):
        log.info("listening on ws://%s:%d", host, port)
        for address in reachable_addresses(host):
            show_invitation(address, port, code)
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
        "--players",
        type=int,
        default=DEFAULT_PLAYERS,
        metavar="N",
        help=(
            f"how many phones may play at once, 1-{MAX_PLAYERS} "
            "(default: %(default)s). Each gets its own gamepad."
        ),
    )
    parser.add_argument(
        "-v", "--verbose", action="store_true", help="log every button press"
    )
    pairing = parser.add_mutually_exclusive_group()
    pairing.add_argument(
        "--code",
        help="use this pairing code for this run instead of the saved one",
    )
    pairing.add_argument(
        "--new-code",
        action="store_true",
        help="replace the saved pairing code with a fresh one",
    )
    pairing.add_argument(
        "--no-pairing",
        action="store_true",
        help="accept any phone on the network, with no code (unsafe)",
    )
    return parser.parse_args(argv)


def pairing_code(args: argparse.Namespace) -> str | None:
    """The code this run requires, or None when pairing is switched off."""
    if args.no_pairing:
        log.warning(
            "pairing is off: any device on this network can play. "
            "Drop --no-pairing to require a code."
        )
        return None
    if args.code:
        return args.code
    return load_or_create(renew=args.new_code)


def main(argv: list[str] | None = None) -> None:
    args = parse_args(argv)
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )
    # The websockets library logs every handshake at DEBUG; keep it quieter.
    logging.getLogger("websockets").setLevel(logging.INFO)
    try:
        pool = GamepadPool(args.players)
    except ValueError as exc:
        log.error("%s", exc)
        sys.exit(1)
    # Player 1's pad is built now rather than on demand, so a permissions
    # problem is reported at startup instead of when the first phone connects.
    try:
        first = pool.pad(1)
    except GamepadUnavailable as exc:
        log.error("%s", exc)
        sys.exit(1)
    log.info("created virtual gamepad at %s (%s)", first.device_path, first.name)
    if pool.players > 1:
        log.info(
            "up to %d players; each phone that connects gets its own gamepad",
            pool.players,
        )
    try:
        code = pairing_code(args)
    except OSError as exc:
        log.error("cannot read or write the pairing code: %s", exc)
        pool.close()
        sys.exit(1)
    if code is not None:
        log.info("pairing code: %s  (type it into the app once)", grouped(code))
    try:
        asyncio.run(run_server(pool, args.host, args.port, code))
    except OSError as exc:
        # Typically "address already in use": another receiver is running.
        log.error("cannot listen on %s:%d: %s", args.host, args.port, exc)
        sys.exit(1)
    finally:
        pool.close()
    log.info("stopped")


if __name__ == "__main__":
    main()
