"""python -m unittest discover -s server -v  (loopback TCP only)."""

import asyncio
import json
import ssl
import struct
import unittest
from types import SimpleNamespace
from unittest.mock import patch

from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed, InvalidStatus

if __package__:
    from . import rooms
else:
    import rooms


LIST = {"op": "list", "v": 6}
HOST = {
    "op": "host", "v": 6, "name": "Ник", "map": "random", "scale": 9,
    "team": 2, "limit": 2, "bots": 14, "public": True, "beacon": False,
}


def packet(target, body=b"\x00\xff", channel=0, mode=2):
    return struct.pack("<iBB", target, channel, mode) + body


async def receive(ws):
    async with asyncio.timeout(5):
        return await ws.recv()


async def request(ws, command):
    await ws.send(json.dumps(command, ensure_ascii=False))
    return json.loads(await receive(ws))


class DirectoryTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.server = await rooms.listener("127.0.0.1", 0)
        port = self.server.sockets[0].getsockname()[1]
        self.url = f"ws://127.0.0.1:{port}"

    async def asyncTearDown(self):
        self.server.close()
        async with asyncio.timeout(5):
            await self.server.wait_closed()

    async def dial(self, path="/", **kwargs):
        return await connect(
            self.url + path, proxy=None, max_size=8 * 1024**2, ping_interval=None,
            open_timeout=5, close_timeout=1, **kwargs,
        )

    async def host(self, ws=None, **changes):
        if ws is None:
            ws = await self.dial()
        reply = await request(ws, HOST | changes)
        self.assertEqual(reply, {"op": "ready", "id": 1, "code": reply["code"]})
        self.assertRegex(reply["code"], r"^[A-HJ-NP-Z2-9]{8}$")
        return ws, reply["code"]

    async def join(self, host, code, number=2, ws=None):
        if ws is None:
            ws = await self.dial()
        reply = await request(ws, {"op": "join", "v": 6, "code": code})
        self.assertEqual(reply, {"op": "ready", "id": number, "code": code})
        self.assertEqual(json.loads(await receive(host)), {"op": "up", "id": number})
        return ws

    async def closed(self, ws, status=1000):
        with self.assertRaises(ConnectionClosed):
            await receive(ws)
        self.assertEqual(ws.close_code, status)

    async def test_handshake(self):
        for path, headers, status in [
            ("/other", {}, 404), ("/?key=value", {}, 404),
            ("/", {"Origin": "https://example.invalid"}, 403), ("/", {"Origin": "null"}, 403),
        ]:
            with self.assertRaises(InvalidStatus) as exc:
                await self.dial(path, additional_headers=headers)
            self.assertEqual(exc.exception.response.status_code, status)
        for headers in ({}, {"Origin": ""}):
            ws = await self.dial(additional_headers=headers)
            self.assertNotIn("Sec-WebSocket-Extensions", ws.response.headers)
            self.assertEqual(await request(ws, LIST), {"op": "rooms", "rooms": []})

    async def test_bind_policy(self):
        with self.assertRaises(ValueError):
            rooms.listener("0.0.0.0", 28743)
        with patch.object(rooms, "serve") as serve:
            context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            rooms.listener("0.0.0.0", 28743, context)
            self.assertIs(serve.call_args.kwargs["ssl"], context)

    async def test_terrain_in_listing(self):
        host = await self.dial()
        await request(host, dict(HOST, v=8, map="whirlpool"))
        listing = await request(await self.dial(), dict(LIST, v=8))
        self.assertEqual([row["map"] for row in listing["rooms"]], ["whirlpool"])

    async def test_directory_visibility_and_reuse(self):
        browse = await self.dial()
        self.assertEqual(await request(browse, LIST), {"op": "rooms", "rooms": []})
        private, secret = await self.host(public=False)
        visible, code = await self.host(map="unknown", beacon=True, extra="discard")
        self.assertNotEqual(code, secret)
        listed = {
            "name": "Ник", "map": "custom", "scale": 9, "team": 2, "limit": 2,
            "bots": 14, "players": 1, "code": code, "beacon": True,
        }
        self.assertEqual(await request(browse, LIST), {"op": "rooms", "rooms": [listed]})
        await self.join(private, secret, ws=browse)
        guest = await self.dial()
        await request(guest, LIST)
        await self.join(visible, code, ws=guest)
        observer = await self.dial()
        self.assertEqual((await request(observer, LIST))["rooms"], [listed | {"players": 2}])
        await private.close()
        await self.closed(browse)
        self.assertEqual(await request(observer, {"op": "join", "code": secret, "v": 6}),
                         {"op": "error", "reason": "closed"})
        await self.host(ws=observer)

    async def test_lock_leave_rejoin_kick_and_host_exit(self):
        host, code = await self.host()
        guest = await self.join(host, code)
        other = await self.dial()
        join = {"op": "join", "code": code, "v": 6}
        self.assertEqual(await request(other, join), {"op": "error", "reason": "full"})
        for locked in (True, False):
            await host.send(json.dumps({"op": "lock", "value": locked}))
            await host.send(packet(2))  # Ordering barrier, independent of timing.
            self.assertEqual(await receive(guest), packet(1))
            self.assertEqual(len((await request(other, LIST))["rooms"]), 0 if locked else 1)
            if locked:
                self.assertEqual(await request(other, join), {"op": "error", "reason": "closed"})
        await guest.close()
        self.assertEqual(json.loads(await receive(host)), {"op": "down", "id": 2})
        await self.join(host, code, 3, other)
        await host.send(packet(2, b"stale"))
        await host.send(packet(3))
        self.assertEqual(await receive(other), packet(1))
        await host.send('{"op":"kick","id":3}')
        await self.closed(other)
        self.assertEqual(json.loads(await receive(host)), {"op": "down", "id": 3})
        last = await self.join(host, code, 4)
        await host.close()
        await self.closed(last)

    async def test_versions_share_a_port_but_never_a_room(self):
        legacy, old_code = await self.host()
        modern = await self.dial()
        reply = await request(modern, HOST | {"v": 7})
        new_code = reply["code"]
        self.assertNotEqual(old_code, new_code)
        self.assertEqual(reply, {"op": "ready", "id": 1, "code": new_code, "v": 7})
        current = await self.dial()
        newest = (await request(current, HOST | {"v": 8}))["code"]
        browser = await self.dial()
        relief = await self.dial()
        versions = {6: old_code, 7: new_code, 8: newest, 9: (await request(relief, HOST | {"v": 9}))["code"]}
        for version, visible in versions.items():
            result = await request(browser, {"op": "list", "v": version})
            self.assertEqual(result["op"], "rooms")
            self.assertEqual([room["code"] for room in result["rooms"]], [visible])
            self.assertEqual(result["rooms"][0]["players"], 1)
            if version >= 7:
                self.assertEqual(result["v"], version)
            else:
                self.assertNotIn("v", result)
            for hidden in versions.values():
                if hidden != visible:
                    join = {"op": "join", "v": version, "code": hidden}
                    self.assertEqual(await request(browser, join), {"op": "error", "reason": "version"})

        latest_guest = await self.dial()
        result = await request(latest_guest, {"op": "join", "v": 8, "code": newest})
        self.assertEqual(result, {"op": "ready", "id": 2, "code": newest, "v": 8})
        self.assertEqual(json.loads(await receive(current)), {"op": "up", "id": 2})
        await latest_guest.send(packet(1, b"placing"))
        self.assertEqual(await receive(current), packet(2, b"placing"))

        # An incompatible join neither consumes a seat nor allocates an ID.
        old_guest = await self.join(legacy, old_code, ws=browser)
        new_guest = await self.dial()
        result = await request(new_guest, {"op": "join", "v": 7, "code": new_code})
        self.assertEqual(result, {"op": "ready", "id": 2, "code": new_code, "v": 7})
        self.assertEqual(json.loads(await receive(modern)), {"op": "up", "id": 2})
        await old_guest.send(packet(1, b"legacy"))
        await new_guest.send(packet(1, b"modern"))
        self.assertEqual(await receive(legacy), packet(2, b"legacy"))
        self.assertEqual(await receive(modern), packet(2, b"modern"))

        hidden = await self.dial()
        code = (await request(hidden, HOST | {"v": 7, "public": False}))["code"]
        direct = await self.dial()
        self.assertEqual(await request(direct, {"op": "join", "code": code, "v": 6}),
                         {"op": "error", "reason": "version"})
        self.assertEqual((await request(direct, {"op": "join", "code": code, "v": 7}))["id"], 2)

    async def test_protocols_share_the_capacity_limit(self):
        for _ in range(4):
            await self.host()
            modern = await self.dial()
            self.assertEqual((await request(modern, HOST | {"v": 7}))["op"], "ready")
        browser = await self.dial()
        for version in [6, 7]:
            self.assertEqual(len((await request(browser, {"op": "list", "v": version}))["rooms"]), 4)
            self.assertEqual(await request(browser, HOST | {"v": version}), {"op": "error", "reason": "busy"})

    async def test_invalid_versions(self):
        ws = await self.dial()
        for command in ({"op": "list"}, HOST | {"v": 5}, {"op": "join", "v": 6.0},
                        LIST | {"v": 10}, LIST | {"v": True}, LIST | {"v": "7"}, LIST | {"v": []}):
            self.assertEqual(await request(ws, command), {"op": "error", "reason": "version"})

    async def test_metadata(self):
        ws = await self.dial()
        for change in (
            {"name": ""}, {"name": " "}, {"name": "a\nb"}, {"name": "a" * 17},
            {"map": "m" * 41}, {"map": []}, {"limit": 1}, {"limit": 17}, {"bots": -1},
            {"scale": 2}, {"scale": 1}, {"scale": 3}, {"scale": True}, {"team": 3},
            {"team": 2, "bots": 0}, {"bots": 1.0}, {"public": 1}, {"beacon": 0},
        ):
            self.assertEqual(await request(ws, HOST | change), {"op": "error", "reason": "invalid"})
        self.assertEqual(await request(ws, {"op": "join", "v": 6, "code": "abcdefgh"}),
                         {"op": "error", "reason": "invalid"})
        self.assertEqual((await request(ws, LIST))["rooms"], [])
        for scale, seats in [(1, 4), (3, 12), (6, 16), (9, 16)]:
            await self.host(scale=scale, limit=seats, team=0, bots=0, name="а" * 16)

    async def test_room_limit(self):
        hosts = [await self.host() for _ in range(8)]
        self.assertEqual(len({code for _, code in hosts}), 8)
        ws = await self.dial()
        self.assertEqual(await request(ws, HOST), {"op": "error", "reason": "busy"})
        self.assertEqual(len((await request(ws, LIST))["rooms"]), 8)
        await self.join(*hosts[0], ws=ws)

    async def test_socket_limit(self):
        opened = await asyncio.gather(*(self.dial() for _ in range(64)))
        with self.assertRaises(InvalidStatus) as exc:
            await self.dial()
        self.assertEqual(exc.exception.response.status_code, 503)
        self.assertEqual(json.loads(exc.exception.response.body), {"op": "error", "reason": "busy"})
        self.assertEqual((await request(opened[0], LIST))["rooms"], [])

    async def test_opaque_routing_stays_in_room(self):
        left, a = await self.host(limit=3, bots=0, team=1)
        right, b = await self.host()
        one = await self.join(left, a)
        two = await self.join(left, a, 3)
        other = await self.join(right, b)
        for mode in range(3):
            payload = bytes(range(256)) + b"\x00\xff"
            await two.send(packet(1, payload, 1, mode))
            self.assertEqual(await receive(left), packet(3, payload, 1, mode))
            await left.send(packet(2, payload, 0, mode))
            self.assertEqual(await receive(one), packet(1, payload, 0, mode))
        await other.send(packet(1, b"other"))
        self.assertEqual(await receive(right), packet(2, b"other"))
        await right.send(packet(2, b"right"))
        self.assertEqual(await receive(other), packet(1, b"right"))
        await left.send(packet(3, b"left"))
        self.assertEqual(await receive(two), packet(1, b"left"))

    async def test_invalid_guest_never_reaches_other_peers(self):
        host, code = await self.host(limit=3, team=0, bots=0)
        good = await self.join(host, code)
        for number, invalid in enumerate((
            b"", packet(1, b""), packet(2), packet(-1), packet(0), packet(1, mode=3),
            packet(1, channel=2), '{"op":"kick","id":2}', '{"op":"lock","value":true}',
        ), 3):
            bad = await self.join(host, code, number)
            await bad.send(invalid)
            self.assertEqual(json.loads(await receive(bad)), {"op": "error", "reason": "invalid"})
            await self.closed(bad, 1008)
            self.assertEqual(json.loads(await receive(host)), {"op": "down", "id": number})
        await host.send(packet(2, b"ok"))
        self.assertEqual(await receive(good), packet(1, b"ok"))

    async def test_unregistered_packets_and_bad_controls(self):
        for invalid in (packet(1), "[", "null", "a" * 4097, "я" * 2049, "[" * 1500 + "]" * 1500):
            ws = await self.dial()
            await ws.send(invalid)
            self.assertEqual(json.loads(await receive(ws)), {"op": "error", "reason": "invalid"})
            await self.closed(ws, 1008)
        for invalid in (packet(0), packet(1), packet(9), '{"op":"lock","value":1}'):
            host, code = await self.host()
            guest = await self.join(host, code)
            await host.send(invalid)
            self.assertEqual(json.loads(await receive(host)), {"op": "error", "reason": "invalid"})
            await self.closed(host, 1008)
            await self.closed(guest)

    async def test_exact_packet_limits_and_oversized_messages(self):
        host, code = await self.host()
        guest = await self.join(host, code)
        small = b"a" * (32 * 1024 - 6)
        await guest.send(packet(1, small))
        self.assertEqual(await receive(host), packet(2, small))
        snapshot = b"b" * (8 * 1024**2 - 6)
        await host.send(packet(2, snapshot))
        self.assertEqual(await receive(guest), packet(1, snapshot))
        await guest.send([packet(1, small), b"+"])
        await self.closed(guest, 1009)
        self.assertEqual(json.loads(await receive(host)), {"op": "down", "id": 2})
        guest = await self.join(host, code, 3)
        await host.send(packet(3, snapshot) + b"+")
        await self.closed(host, 1009)
        await self.closed(guest)

    async def test_full_voice_burst_in_sixteen_player_room(self):
        # Freeze only the relay's rate buckets. The event loop and TCP stay live.
        asyncio.get_running_loop().set_debug(False)
        clock = SimpleNamespace(monotonic=lambda: 1.0)
        self.enterContext(patch.object(rooms, "time", clock))
        async with asyncio.timeout(20):
            host, code = await self.host(limit=16, bots=0, team=0)
            guests = [await self.join(host, code, n) for n in range(2, 17)]
            audio = b"\xff" * 180
            for n, guest in enumerate(guests, 2):
                frame = packet(1, audio, 1, 0)
                for _ in range(51):
                    await guest.send(frame)
                await guest.send(packet(1, b"command"))
                for _ in range(50):
                    self.assertEqual(await host.recv(), packet(n, audio, 1, 0))
                self.assertEqual(await host.recv(), packet(n, b"command"))

            # Simulate the host forwarding all speakers to every other seat.
            for _ in range(50):
                for n in range(2, 17):
                    for _ in range(15):
                        await host.send(packet(n, audio, 1, 0))
            for guest in guests:
                for _ in range(750):
                    self.assertEqual(await guest.recv(), frame)

    async def test_stalled_receiver_does_not_delay_another_guest(self):
        host, code = await self.host(limit=3, bots=0, team=0)
        slow = await self.join(host, code)
        good = await self.join(host, code, 3)
        original = rooms.ServerConnection.send
        blocked = asyncio.Event()

        async def delay(ws, message):
            if message == packet(1, b"stall"):
                blocked.set()
                await asyncio.Event().wait()
            await original(ws, message)

        with patch.object(rooms.ServerConnection, "send", delay), patch.object(rooms, "SEND_TIMEOUT", 0.2):
            await host.send(packet(2, b"stall"))
            await asyncio.wait_for(blocked.wait(), 2)
            await host.send(packet(3))
            self.assertEqual(await receive(good), packet(1))
            self.assertEqual(json.loads(await receive(host)), {"op": "down", "id": 2})
            await self.closed(slow, 1006)
            await good.send(packet(1))
            self.assertEqual(await receive(host), packet(3))

    async def test_backlog_and_control_budget(self):
        host, code = await self.host()
        guest = await self.join(host, code)
        with patch.object(rooms, "QUEUE_BYTES", 128):
            await host.send(packet(2, b"z" * 128))
            self.assertEqual(json.loads(await receive(guest)), {"op": "error", "reason": "busy"})
            await self.closed(guest, 1008)
            self.assertEqual(json.loads(await receive(host)), {"op": "down", "id": 2})
        with patch.object(rooms, "time", SimpleNamespace(monotonic=lambda: 1.0)):
            ws = await self.dial()
            for _ in range(24):
                self.assertEqual((await request(ws, LIST))["op"], "rooms")
            self.assertEqual(await request(ws, LIST), {"op": "error", "reason": "busy"})
            await self.closed(ws, 1008)

    async def test_idle_directory_expires(self):
        with patch.object(rooms, "FIRST_TIMEOUT", 0.1):
            await self.closed(await self.dial())
        with patch.object(rooms, "DIRECTORY_TIMEOUT", 0.1):
            ws = await self.dial()
            self.assertEqual((await request(ws, LIST))["op"], "rooms")
            await self.closed(ws)


if __name__ == "__main__":
    unittest.main()
