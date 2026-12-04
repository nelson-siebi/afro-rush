#!/usr/bin/env python3
"""
LUZOR Online Relay Server v1 (Nelsius Studio)
Ultra-lightweight pure-stdlib asyncio WebSocket + HTTP /health server (~15 MB RAM).
Designed for a 2 GB shared VPS with strict memory & room limits, zero pip dependencies.
"""

import asyncio
import base64
import hashlib
import json
import os
import random
import signal
import string
import struct
import time
from typing import Dict, Optional, Set, Tuple

HOST = os.environ.get("LUZOR_HOST", "0.0.0.0")
PORT = int(os.environ.get("LUZOR_PORT", "8765"))
MAX_ROOMS = int(os.environ.get("LUZOR_MAX_ROOMS", "32"))
MAX_PLAYERS_PER_ROOM = 6
ROOM_IDLE_TIMEOUT_SEC = 180.0
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


class ClientConn:
    def __init__(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        self.reader = reader
        self.writer = writer
        self.room_code: Optional[str] = None
        self.peer_id: int = 0
        self.alive: bool = True
        self.send_lock = asyncio.Lock()

    async def send_json(self, payload: dict) -> None:
        if not self.alive:
            return
        raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        frame = encode_ws_frame(raw, opcode=0x1)
        try:
            async with self.send_lock:
                self.writer.write(frame)
                await self.writer.drain()
        except Exception:
            self.alive = False

    def close(self) -> None:
        self.alive = False
        try:
            self.writer.close()
        except Exception:
            pass


class Room:
    def __init__(self, code: str, is_public: bool, host_conn: ClientConn, host_info: dict, config: dict) -> None:
        self.code = code
        self.is_public = is_public
        self.host_peer_id = 1
        self.next_peer_id = 2
        self.state = "LOBBY"  # "LOBBY" | "RACING"
        self.created_at = time.monotonic()
        self.last_active = time.monotonic()
        self.conns: Dict[int, ClientConn] = {1: host_conn}
        self.players: Dict[int, dict] = {
            1: {
                "name": str(host_info.get("name", "Hôte"))[:20],
                "car_id": str(host_info.get("car_id", "kora_swift")),
                "color": host_info.get("color", [0.86, 0.14, 0.16]),
                "ready": False,
                "slot": 0,
            }
        }
        self.config: dict = {
            "track_id": str(config.get("track_id", "douala_port")),
            "time_of_day": str(config.get("time_of_day", "DAY")),
            "laps": int(config.get("laps", 3)),
            "powerups": bool(config.get("powerups", True)),
            "ai_count": int(config.get("ai_count", 2)),
            "ai_diff": str(config.get("ai_diff", "NORMAL")),
            "step": "LOBBY",
        }

    def free_slot(self) -> int:
        used: Set[int] = {int(p.get("slot", 0)) for p in self.players.values()}
        for s in range(MAX_PLAYERS_PER_ROOM):
            if s not in used:
                return s
        return len(self.players)

    def public_summary(self) -> dict:
        host_name = self.players.get(self.host_peer_id, {}).get("name", "Hôte")
        return {
            "code": self.code,
            "host_name": host_name,
            "track_id": self.config["track_id"],
            "players": len(self.players),
            "max_players": MAX_PLAYERS_PER_ROOM,
            "state": self.state,
        }

    def lobby_payload(self) -> dict:
        return {
            "type": "LOBBY_UPDATE",
            "code": self.code,
            "host_peer_id": self.host_peer_id,
            "players": {str(k): v for k, v in self.players.items()},
            "config": self.config,
        }


ROOMS: Dict[str, Room] = {}


def gen_room_code() -> str:
    alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    for _ in range(32):
        code = "".join(random.choice(alphabet) for _ in range(5))
        if code not in ROOMS:
            return code
    return "".join(random.choice(string.ascii_uppercase) for _ in range(6))


def encode_ws_frame(payload: bytes, opcode: int = 0x1) -> bytes:
    header = bytearray([0x80 | opcode])
    n = len(payload)
    if n < 126:
        header.append(n)
    elif n < 65536:
        header.append(126)
        header.extend(struct.pack("!H", n))
    else:
        header.append(127)
        header.extend(struct.pack("!Q", n))
    return bytes(header) + payload


async def read_ws_frame(reader: asyncio.StreamReader) -> Tuple[int, bytes]:
    b1, b2 = await reader.readexactly(2)
    opcode = b1 & 0x0F
    masked = (b2 & 0x80) != 0
    length = b2 & 0x7F
    if length == 126:
        length = struct.unpack("!H", await reader.readexactly(2))[0]
    elif length == 127:
        length = struct.unpack("!Q", await reader.readexactly(8))[0]
    if length > 65536:
        raise ValueError("Frame too large")
    mask_key = await reader.readexactly(4) if masked else b""
    data = bytearray(await reader.readexactly(length))
    if masked:
        for i in range(length):
            data[i] ^= mask_key[i & 3]
    return opcode, bytes(data)


async def broadcast_room(room: Room, payload: dict, exclude_peer: int = 0) -> None:
    room.last_active = time.monotonic()
    tasks = [
        conn.send_json(payload)
        for pid, conn in list(room.conns.items())
        if pid != exclude_peer and conn.alive
    ]
    if tasks:
        await asyncio.gather(*tasks, return_exceptions=True)


async def remove_client_from_room(conn: ClientConn, reason: str = "Déconnecté") -> None:
    code = conn.room_code
    pid = conn.peer_id
    conn.room_code = None
    conn.peer_id = 0
    if not code or code not in ROOMS:
        return
    room = ROOMS[code]
    pinfo = room.players.pop(pid, None)
    room.conns.pop(pid, None)
    if pid == room.host_peer_id or not room.conns:
        await broadcast_room(room, {"type": "HOST_DISCONNECTED", "reason": "L'hôte a quitté la partie."})
        for c in list(room.conns.values()):
            c.room_code = None
            c.peer_id = 0
        ROOMS.pop(code, None)
        return
    pname = str(pinfo.get("name", "Pilote")) if pinfo else "Pilote"
    await broadcast_room(room, {"type": "PLAYER_LEFT", "peer_id": pid, "name": pname, "reason": reason})
    await broadcast_room(room, room.lobby_payload())


async def handle_ws_message(conn: ClientConn, msg: dict) -> None:
    mtype = str(msg.get("type", ""))
    if mtype == "PING":
        await conn.send_json({"type": "PONG", "t_client": msg.get("t_client", 0), "t_server": int(time.monotonic() * 1000)})
        return

    if mtype == "LIST_ROOMS":
        pub = [r.public_summary() for r in ROOMS.values() if r.is_public and r.state == "LOBBY"]
        await conn.send_json({"type": "ROOMS_LIST", "rooms": pub})
        return

    if mtype == "CREATE_ROOM":
        await remove_client_from_room(conn)
        if len(ROOMS) >= MAX_ROOMS:
            await conn.send_json({"type": "ERROR", "reason": "Serveur complet (32 salons actifs). Réessayez dans un instant."})
            return
        code = gen_room_code()
        is_pub = bool(msg.get("is_public", True))
        room = Room(code, is_pub, conn, msg.get("player", {}), msg.get("config", {}))
        ROOMS[code] = room
        conn.room_code = code
        conn.peer_id = 1
        await conn.send_json({"type": "JOINED", "code": code, "peer_id": 1, "is_host": True})
        await conn.send_json(room.lobby_payload())
        return

    if mtype == "JOIN_ROOM":
        await remove_client_from_room(conn)
        code = str(msg.get("code", "")).strip().upper()
        room = ROOMS.get(code)
        if not room:
            await conn.send_json({"type": "ERROR", "reason": f"Salon '{code}' introuvable ou fermé."})
            return
        if room.state != "LOBBY":
            await conn.send_json({"type": "ERROR", "reason": "La course a déjà démarré dans ce salon."})
            return
        if len(room.players) >= MAX_PLAYERS_PER_ROOM:
            await conn.send_json({"type": "ERROR", "reason": "Salon complet (6/6 joueurs)."})
            return
        pid = room.next_peer_id
        room.next_peer_id += 1
        p_raw = msg.get("player", {})
        room.players[pid] = {
            "name": str(p_raw.get("name", f"Pilote {pid}"))[:20],
            "car_id": str(p_raw.get("car_id", "kora_swift")),
            "color": p_raw.get("color", [0.12, 0.44, 0.92]),
            "ready": False,
            "slot": room.free_slot(),
        }
        room.conns[pid] = conn
        conn.room_code = code
        conn.peer_id = pid
        await conn.send_json({"type": "JOINED", "code": code, "peer_id": pid, "is_host": False})
        await broadcast_room(room, room.lobby_payload())
        return

    if not conn.room_code or conn.room_code not in ROOMS:
        return
    room = ROOMS[conn.room_code]

    if mtype == "LEAVE_ROOM":
        await remove_client_from_room(conn, "A quitté le salon")
        return

    if mtype == "UPDATE_CAR":
        if conn.peer_id in room.players:
            room.players[conn.peer_id]["car_id"] = str(msg.get("car_id", "kora_swift"))
            room.players[conn.peer_id]["color"] = msg.get("color", [0.86, 0.14, 0.16])
            if "ready" in msg:
                room.players[conn.peer_id]["ready"] = bool(msg["ready"])
            await broadcast_room(room, room.lobby_payload())
        return

    if mtype == "SET_READY":
        if conn.peer_id in room.players:
            room.players[conn.peer_id]["ready"] = bool(msg.get("ready", True))
            await broadcast_room(room, room.lobby_payload())
        return

    if mtype == "HOST_STEP" and conn.peer_id == room.host_peer_id:
        step = str(msg.get("step", "LOBBY"))
        room.config["step"] = step
        if step == "VEHICLES":
            for p in room.players.values():
                p["ready"] = False
        await broadcast_room(room, room.lobby_payload())
        return

    if mtype == "HOST_CONFIG" and conn.peer_id == room.host_peer_id:
        cfg = msg.get("config", {})
        for k in ("track_id", "time_of_day", "laps", "powerups", "ai_count", "ai_diff"):
            if k in cfg:
                room.config[k] = cfg[k]
        await broadcast_room(room, room.lobby_payload())
        return

    if mtype == "START_RACE" and conn.peer_id == room.host_peer_id:
        room.state = "RACING"
        await broadcast_room(room, {"type": "RACE_LAUNCH", "t_server": int(time.monotonic() * 1000)})
        return

    if mtype == "CAR_STATE":
        msg["peer_id"] = conn.peer_id
        msg["t_server"] = int(time.monotonic() * 1000)
        await broadcast_room(room, msg, exclude_peer=conn.peer_id)
        return

    if mtype in ("WEAPON", "STICKER"):
        msg["peer_id"] = conn.peer_id
        await broadcast_room(room, msg, exclude_peer=conn.peer_id)


async def handle_client(reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
    conn = ClientConn(reader, writer)
    try:
        raw_req = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), timeout=10.0)
        lines = raw_req.decode("utf-8", errors="replace").split("\r\n")
        req_line = lines[0] if lines else ""
        headers = {}
        for ln in lines[1:]:
            if ":" in ln:
                k, v = ln.split(":", 1)
                headers[k.strip().lower()] = v.strip()

        ws_key = headers.get("sec-websocket-key")
        if not ws_key:
            # Plain HTTP /health endpoint for VPS monitoring
            total_players = sum(len(r.players) for r in ROOMS.values())
            body = json.dumps({"ok": True, "game": "LUZOR", "rooms": len(ROOMS), "players": total_players}).encode("utf-8")
            resp = (
                "HTTP/1.1 200 OK\r\n"
                "Content-Type: application/json\r\n"
                f"Content-Length: {len(body)}\r\n"
                "Connection: close\r\n\r\n"
            ).encode("utf-8") + body
            writer.write(resp)
            await writer.drain()
            return

        accept = base64.b64encode(hashlib.sha1((ws_key + WS_GUID).encode("utf-8")).digest()).decode("ascii")
        handshake = (
            "HTTP/1.1 101 Switching Protocols\r\n"
            "Upgrade: websocket\r\n"
            "Connection: Upgrade\r\n"
            f"Sec-WebSocket-Accept: {accept}\r\n\r\n"
        ).encode("utf-8")
        writer.write(handshake)
        await writer.drain()

        while conn.alive:
            opcode, data = await read_ws_frame(reader)
            if opcode == 0x8:  # Close
                break
            elif opcode == 0x9:  # Ping
                async with conn.send_lock:
                    writer.write(encode_ws_frame(data, opcode=0xA))
                    await writer.drain()
            elif opcode == 0x1:  # Text JSON
                try:
                    parsed = json.loads(data.decode("utf-8"))
                    if isinstance(parsed, dict):
                        await handle_ws_message(conn, parsed)
                except Exception:
                    pass
    except Exception:
        pass
    finally:
        await remove_client_from_room(conn)
        conn.close()


async def cleanup_loop() -> None:
    while True:
        await asyncio.sleep(30.0)
        now = time.monotonic()
        stale = [c for c, r in ROOMS.items() if not r.conns or (now - r.last_active > ROOM_IDLE_TIMEOUT_SEC)]
        for c in stale:
            ROOMS.pop(c, None)


async def main() -> None:
    server = await asyncio.start_server(handle_client, HOST, PORT)
    print(f"[LUZOR Relay v1] Listening on ws://{HOST}:{PORT} (MaxRooms={MAX_ROOMS}, Pure Python stdlib)", flush=True)
    cleanup_task = asyncio.create_task(cleanup_loop())
    try:
        async with server:
            await server.serve_forever()
    finally:
        cleanup_task.cancel()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n[LUZOR Relay v1] Stopped.")
