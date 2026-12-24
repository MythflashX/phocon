"""Measure the receiver's share of input latency.

Sends button presses to a running receiver over WebSocket, exactly as the
phone does, and timestamps each one when it appears on the Linux input
device. The result is the time spent in: local TCP, the websockets library,
validation, uinput and the kernel. It does not include the phone or Wi-Fi;
see the receiver's "last network round-trip" log line for those.

Usage (receiver running, no phone connected):
    python scripts/measure_latency.py [--count 200] [--url ws://127.0.0.1:8770]
"""

import argparse
import asyncio
import json
import statistics
import time

from evdev import InputDevice, ecodes, list_devices
from websockets.asyncio.client import connect

from phocon_receiver.gamepad import DEVICE_NAME


def find_gamepad() -> InputDevice:
    for path in list_devices():
        device = InputDevice(path)
        if device.name == DEVICE_NAME:
            return device
        device.close()
    raise SystemExit("Phocon Virtual Gamepad not found: is the receiver running?")


async def wait_for_key(device: InputDevice, value: int) -> float:
    """Wait for the next BTN_A event with `value`; return its kernel timestamp."""
    async for event in device.async_read_loop():
        if event.type == ecodes.EV_KEY and event.code == ecodes.BTN_A:
            if event.value == value:
                return event.timestamp()
    raise RuntimeError("device closed")


async def measure(url: str, count: int) -> list[float]:
    device = find_gamepad()
    samples = []
    async with connect(url) as client:
        welcome = json.loads(await client.recv())
        if welcome.get("type") != "welcome":
            raise SystemExit(f"unexpected first message: {welcome}")
        for i in range(count):
            pressed = i % 2 == 0
            waiter = asyncio.create_task(wait_for_key(device, int(pressed)))
            await asyncio.sleep(0)  # let the waiter start reading
            sent = time.time()  # evdev timestamps use the same wall clock
            await client.send(
                json.dumps({"type": "button", "name": "a", "pressed": pressed})
            )
            arrived = await asyncio.wait_for(waiter, timeout=2)
            samples.append((arrived - sent) * 1000)
            await asyncio.sleep(0.01)
    return samples


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--url", default="ws://127.0.0.1:8770")
    parser.add_argument("--count", type=int, default=200)
    args = parser.parse_args()
    samples = sorted(asyncio.run(measure(args.url, args.count)))
    p95 = samples[int(len(samples) * 0.95) - 1]
    print(f"{len(samples)} events, receiver path latency in ms:")
    print(
        f"  min {samples[0]:.3f}  median {statistics.median(samples):.3f}"
        f"  p95 {p95:.3f}  max {samples[-1]:.3f}"
    )


if __name__ == "__main__":
    main()
