"""In-memory room directory and opaque WebSocket relay for protocols 6, 7, 8 and 9."""

import argparse
import asyncio
import ipaddress
import json
import logging
import secrets
import ssl
import struct
import time
from dataclasses import dataclass, field
from http import HTTPStatus

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed


PROTOCOLS = frozenset((6, 7, 8, 9))
MAX_ROOMS = 8
MAX_CONNECTIONS = 64
CAPACITY = {1: 4, 3: 12, 6: 16, 9: 16}  # prototype/match_rules.gd
MAPS = {
    "classic", "world", "europe", "mediterranean", "japan", "america",
    "wall", "anthill", "islands", "random", "custom",
    "caldera", "delta", "fjords", "passes", "necklace",
    "meander", "crossroads", "rift", "lakes", "whirlpool",
}
ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
HEADER = struct.Struct("<iBB")
MAX_ID = 2**31 - 1
MIB = 1024 * 1024
HOST_BYTES = 8 * MIB
GUEST_BYTES = 32 * 1024
CONTROL_BYTES = 4096
QUEUE_MESSAGES = 2048
QUEUE_BYTES = 10 * MIB
TOTAL_QUEUE_BYTES = 64 * MIB
FIRST_TIMEOUT = 10
DIRECTORY_TIMEOUT = 120
SEND_TIMEOUT = 5

# Even failed handshakes, exception details and debug frames can contain
# addresses, room codes, names or voice. Don't pass them to application logs.
QUIET = logging.Logger("rooms.websocket")
QUIET.disabled = True


def text(op: str, **fields) -> str:
    return json.dumps({"op": op, **fields}, separators=(",", ":"))


def confirmed(op: str, version: int, **fields) -> str:
    """Protocol 6 has a fixed reply shape. New clients check the selected version."""
    if version != 6:
        fields["v"] = version
    return text(op, **fields)


def description(data: dict) -> dict | None:
    name, key = data.get("name"), data.get("map")
    if not isinstance(name, str) or not 1 <= len(name) <= 16:
        return None
    if not name.isprintable() or not name.strip():
        return None
    if not isinstance(key, str) or len(key) > 40:
        return None
    if not all(type(data.get(k)) is int for k in ("scale", "team", "limit", "bots")):
        return None
    if not all(type(data.get(k)) is bool for k in ("beacon", "public")):
        return None
    scale, team, limit, bots = data["scale"], data["team"], data["limit"], data["bots"]
    if limit < 2 or bots < 0 or limit + bots > CAPACITY.get(scale, 0):
        return None
    if team not in (0, 1, 2) or (team == 2 and bots == 0):
        return None
    return {
        "name": name.strip(), "map": key if key in MAPS else "custom",
        "scale": scale, "team": team, "limit": limit, "bots": bots, "beacon": data["beacon"],
    }


class Budget:
    """A short burst is allowed, then credit refills at rate units per second."""

    def __init__(self, rate: int, burst: int | None = None):
        self.rate = rate
        self.credit = self.capacity = burst or rate
        self.updated = time.monotonic()

    def take(self, amount: int = 1) -> bool:
        now = time.monotonic()
        self.credit = min(self.capacity, self.credit + (now - self.updated) * self.rate)
        self.updated = now
        if amount > self.credit:
            return False
        self.credit -= amount
        return True


@dataclass(slots=True)
class Room:
    code: str
    info: dict
    public: bool
    version: int
    locked: bool = False
    next_id: int = 2
    members: dict[int, "Peer"] = field(default_factory=dict)


@dataclass(slots=True)
class Peer:
    ws: ServerConnection
    room: Room | None = None
    id: int = 0
    stopping: bool = False
    error: str | None = None
    outgoing: asyncio.Queue = field(default_factory=lambda: asyncio.Queue(QUEUE_MESSAGES))
    pending: int = 0
    controls: Budget = field(default_factory=lambda: Budget(10, 24))
    messages: Budget = field(default_factory=lambda: Budget(128))
    traffic: Budget = field(default_factory=lambda: Budget(MIB, 2 * MIB))
    voice: Budget = field(default_factory=lambda: Budget(50))


class Relay:
    """All membership changes run without awaits on the server event loop."""

    def __init__(self):
        self.rooms: dict[str, Room] = {}
        self.pending = 0

    def stop(self, peer: Peer, error: str | None = None):
        if peer.stopping:
            return
        peer.stopping = True
        peer.error = error
        if peer.outgoing.empty():
            peer.outgoing.put_nowait(None)  # Wake a waiting writer.
        room, peer.room = peer.room, None
        if room is None:
            return
        del room.members[peer.id]
        if peer.id == 1:
            del self.rooms[room.code]
            for guest in list(room.members.values()):
                self.stop(guest)
        elif 1 in room.members:
            self.put(room.members[1], text("down", id=peer.id))

    def put(self, peer: Peer, message: str | bytes):
        if peer.stopping:
            return
        size = len(message)  # All server-generated JSON is ASCII.
        if (
            peer.outgoing.full()
            or peer.pending + size > QUEUE_BYTES
            or self.pending + size > TOTAL_QUEUE_BYTES
        ):
            self.stop(peer, "busy")
            return
        peer.pending += size
        self.pending += size
        peer.outgoing.put_nowait(message)

    async def write(self, peer: Peer):
        # One FIFO per recipient keeps ready/up, snapshots and down ordered.
        # A stalled guest never blocks the host's other recipients.
        try:
            while not peer.stopping:
                message = await peer.outgoing.get()
                if peer.stopping:
                    break
                async with asyncio.timeout(SEND_TIMEOUT + len(message) / MIB):
                    await peer.ws.send(message)
                peer.pending -= len(message)
                self.pending -= len(message)
                del message
            if peer.error:
                async with asyncio.timeout(SEND_TIMEOUT):
                    await peer.ws.send(text("error", reason=peer.error))
            await peer.ws.close(1008 if peer.error else 1000)
        except (ConnectionClosed, TimeoutError):
            peer.ws.transport.abort()
        finally:
            self.stop(peer)

    async def handle(self, ws: ServerConnection):
        peer = Peer(ws)
        timeout = FIRST_TIMEOUT
        try:
            async with asyncio.TaskGroup() as group:
                group.create_task(self.write(peer))
                try:
                    while not peer.stopping:
                        if peer.room is None:
                            async with asyncio.timeout(timeout):
                                message = await ws.recv()
                            timeout = DIRECTORY_TIMEOUT
                        else:
                            # A player can be passive for an entire game. Ping
                            # timeouts, not a match timer, detect disconnection.
                            message = await ws.recv()
                        if peer.stopping:
                            break
                        if isinstance(message, str):
                            self.control(peer, message)
                        else:
                            self.forward(peer, message)
                        del message
                except (ConnectionClosed, TimeoutError):
                    pass
                finally:
                    self.stop(peer)
        finally:
            self.pending -= peer.pending

    def control(self, peer: Peer, message: str):
        if not peer.controls.take():
            self.stop(peer, "busy")
            return
        if len(message) > CONTROL_BYTES or len(message.encode()) > CONTROL_BYTES:
            self.stop(peer, "invalid")
            return
        try:
            data = json.loads(message)
        except (ValueError, RecursionError):
            data = None
        if not isinstance(data, dict):
            self.stop(peer, "invalid")
            return
        op = data.get("op")
        if peer.room is not None:
            self.manage(peer, op, data)
            return
        # Lobby errors leave the socket available for another list or join.
        version = data.get("v")
        if type(version) is not int or version not in PROTOCOLS:
            self.put(peer, text("error", reason="version"))
        elif op == "list":
            listing = [
                dict(room.info, code=room.code, players=len(room.members))
                for room in self.rooms.values()
                if room.version == version and room.public and not room.locked
            ]
            self.put(peer, confirmed("rooms", version, rooms=listing))
        elif op == "host":
            self.host(peer, data)
        elif op == "join":
            self.join(peer, data.get("code"), version)
        else:
            self.put(peer, text("error", reason="invalid"))

    def host(self, peer: Peer, data: dict):
        info = description(data)
        if info is None:
            self.put(peer, text("error", reason="invalid"))
            return
        if len(self.rooms) >= MAX_ROOMS:
            self.put(peer, text("error", reason="busy"))
            return
        while True:
            code = "".join(secrets.choice(ALPHABET) for _ in range(8))
            if code not in self.rooms:
                break
        room = Room(code, info, data["public"], data["v"])
        self.rooms[code] = peer.room = room
        room.members[1] = peer
        peer.id = 1
        # websockets 16 enforces this limit on the assembled message, before
        # recv(). Only the eight possible hosts need a large receive buffer.
        peer.ws.protocol.max_message_size = HOST_BYTES
        # Up to 16 speakers x 50 frames x 15 recipients, plus game messages.
        peer.messages = Budget(16_384)
        peer.traffic = Budget(64 * MIB, 16 * HOST_BYTES)
        self.put(peer, confirmed("ready", room.version, id=1, code=code))

    def join(self, peer: Peer, code, version: int):
        if not isinstance(code, str) or len(code) != 8 or any(c not in ALPHABET for c in code):
            self.put(peer, text("error", reason="invalid"))
            return
        room = self.rooms.get(code)
        if room is None or room.locked or room.next_id > MAX_ID:
            self.put(peer, text("error", reason="closed"))
            return
        if room.version != version:
            self.put(peer, text("error", reason="version"))
            return
        if len(room.members) >= room.info["limit"]:
            self.put(peer, text("error", reason="full"))
            return
        peer.id = room.next_id
        room.next_id += 1
        peer.room = room
        room.members[peer.id] = peer
        self.put(peer, confirmed("ready", room.version, id=peer.id, code=code))
        if not peer.stopping:
            self.put(room.members[1], text("up", id=peer.id))

    def manage(self, peer: Peer, op, data: dict):
        room = peer.room
        if peer.id == 1:
            if op == "lock" and type(data.get("value")) is bool:
                room.locked = data["value"]
                return
            target = data.get("id")
            if op == "kick" and type(target) is int and 1 < target < room.next_id:
                if target in room.members:
                    self.stop(room.members[target])
                return
        self.stop(peer, "invalid")

    def forward(self, peer: Peer, message: bytes):
        room = peer.room
        host = peer.id == 1
        if room is None or not HEADER.size < len(message) <= (HOST_BYTES if host else GUEST_BYTES):
            self.stop(peer, "invalid")
            return
        if not peer.messages.take() or not peer.traffic.take(len(message)):
            self.stop(peer, "busy")
            return
        target, channel, mode = HEADER.unpack_from(message)
        valid_target = 1 < target < room.next_id if host else target == 1
        # relay_peer.gd accepts only game (0) and voice (1). Reject a bad
        # channel here, before it can cause the recipient to drop its socket.
        if channel > 1 or mode > 2 or not valid_target:
            self.stop(peer, "invalid")
            return
        if not host and channel == 1 and not peer.voice.take():
            return  # Don't let excess audio consume the reliable game queue.
        # A snapshot may already be in flight when its recipient leaves.
        # IDs are never reused, so it cannot go to a replacement player.
        recipient = room.members.get(target)
        if recipient is not None:
            self.put(recipient, peer.id.to_bytes(4, "little") + memoryview(message)[4:])


def handshake(ws: ServerConnection, request):
    if request.path != "/":
        return ws.respond(HTTPStatus.NOT_FOUND, "Not found")
    if len(ws.server.connections) >= MAX_CONNECTIONS:
        return ws.respond(HTTPStatus.SERVICE_UNAVAILABLE, text("error", reason="busy"))
    return None


def listener(bind: str, port: int, tls: ssl.SSLContext | None = None):
    address = ipaddress.ip_address(bind)
    if tls is None and not address.is_loopback:
        raise ValueError("Non-loopback binds require --cert and --key")
    tls_timeouts = {"ssl_handshake_timeout": 5, "ssl_shutdown_timeout": 2} if tls else {}
    return serve(
        Relay().handle, str(address), port, ssl=tls, origins=[None, ""],
        process_request=handshake, compression=None, server_header=None, logger=QUIET,
        max_size=GUEST_BYTES, max_queue=4, write_limit=32 * 1024, backlog=MAX_CONNECTIONS,
        open_timeout=5, ping_interval=20, ping_timeout=20, close_timeout=2, **tls_timeouts,
    )


async def run(bind: str, port: int, tls: ssl.SSLContext | None):
    async with listener(bind, port, tls) as server:
        await server.serve_forever()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=28743)
    parser.add_argument("--cert")
    parser.add_argument("--key")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("Invalid port")
    if bool(args.cert) != bool(args.key):
        parser.error("--cert and --key must be supplied together")
    tls = None
    if args.cert:
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        try:
            tls.load_cert_chain(args.cert, args.key, password=b"")
        except OSError:
            parser.error("Cannot load TLS certificate or key")
    try:
        asyncio.run(run(args.bind, args.port, tls), debug=False)
    except KeyboardInterrupt:
        pass
    except ValueError as exc:
        parser.error(str(exc))
    except OSError:
        parser.error("Cannot open the listener")


if __name__ == "__main__":
    main()
