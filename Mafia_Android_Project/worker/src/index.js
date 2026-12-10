import { DurableObject } from "cloudflare:workers";

const MAX_PLAYERS = 12;
const MIN_PLAYERS = 4;
const ROOM_LIFETIME = 6 * 60 * 60 * 1000;
const DISCONNECT_GRACE_MS = 30 * 1000;
const PROJECT_ID = "mafia-71e1f";

function response(data, status = 200) {
  return Response.json(data, {
    status,
    headers: {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "Authorization, Content-Type",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS"
    }
  });
}

function randomCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  return [...bytes].map(b => chars[b % chars.length]).join("");
}

function decodePart(value) {
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized + "=".repeat((4 - normalized.length % 4) % 4);
  return Uint8Array.from(atob(padded), c => c.charCodeAt(0));
}

function decodeJwt(value) {
  return JSON.parse(new TextDecoder().decode(decodePart(value)));
}

let cachedKeys = null;
let keysExpiry = 0;

async function getFirebaseKeys() {
  if (cachedKeys && Date.now() < keysExpiry) return cachedKeys;

  const res = await fetch(
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"
  );

  if (!res.ok) throw new Error("تعذر التحقق من Firebase");

  const data = await res.json();
  cachedKeys = data.keys;
  keysExpiry = Date.now() + 3600000;

  return cachedKeys;
}

async function verifyUser(request) {
  const auth = request.headers.get("Authorization") || "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";

  if (!token) throw new Error("يجب تسجيل الدخول أولاً");

  if (token.length > 8192) throw new Error("رمز الدخول غير صالح");

  const parts = token.split(".");
  if (parts.length !== 3) throw new Error("رمز الدخول غير صالح");

  const header = decodeJwt(parts[0]);
  const claims = decodeJwt(parts[1]);

  if (header.alg !== "RS256" || !header.kid) {
    throw new Error("رمز الدخول غير صالح");
  }

  const keys = await getFirebaseKeys();
  const keyData = keys.find(k => k.kid === header.kid);

  if (!keyData) throw new Error("مفتاح التحقق غير معروف");

  const key = await crypto.subtle.importKey(
    "jwk",
    keyData,
    {
      name: "RSASSA-PKCS1-v1_5",
      hash: "SHA-256"
    },
    false,
    ["verify"]
  );

  const valid = await crypto.subtle.verify(
    "RSASSA-PKCS1-v1_5",
    key,
    decodePart(parts[2]),
    new TextEncoder().encode(parts[0] + "." + parts[1])
  );

  const now = Math.floor(Date.now() / 1000);

  if (
    !valid ||
    claims.aud !== PROJECT_ID ||
    claims.iss !== `https://securetoken.google.com/${PROJECT_ID}` ||
    typeof claims.sub !== "string" ||
    claims.sub.length > 128 ||
    !Number.isFinite(claims.exp) ||
    claims.exp <= now ||
    !Number.isFinite(claims.iat) ||
    claims.iat > now + 60 ||
    !Number.isFinite(claims.auth_time) ||
    claims.auth_time > now + 60
  ) {
    throw new Error("انتهت صلاحية تسجيل الدخول أو أن الرمز غير صالح");
  }

  return claims.sub;
}

function validNickname(name) {
  return typeof name === "string" &&
    name.trim().length >= 2 &&
    name.trim().length <= 20;
}

function shuffle(items) {
  const result = [...items];

  for (let i = result.length - 1; i > 0; i--) {
    const bytes = crypto.getRandomValues(new Uint32Array(1));
    const j = bytes[0] % (i + 1);
    [result[i], result[j]] = [result[j], result[i]];
  }

  return result;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Headers": "Authorization, Content-Type",
          "Access-Control-Allow-Methods": "GET, POST, OPTIONS"
        }
      });
    }

    if (url.pathname === "/" && request.method === "GET") {
      return response({ name: "MAFIA", status: "online" });
    }

    let uid;

    try {
      uid = await verifyUser(request);
    } catch (error) {
      return response({ error: error.message }, 401);
    }

    try {
      const directory = env.DIRECTORY.get(
        env.DIRECTORY.idFromName("main-directory")
      );

      if (url.pathname === "/api/rooms" && request.method === "GET") {
        return response(await directory.listRooms());
      }

      if (url.pathname === "/api/rooms/create" && request.method === "POST") {
        const body = await request.json();

        if (!validNickname(body.nickname)) {
          return response({ error: "الاسم يجب أن يكون بين حرفين و20 حرفاً." }, 400);
        }

        for (let i = 0; i < 5; i++) {
          const code = randomCode();
          const room = env.GAME.get(env.GAME.idFromName(code));

          const result = await room.createRoom({
            code,
            uid,
            nickname: body.nickname.trim()
          });

          if (result.success) return response(result);
        }

        return response({ error: "تعذر إنشاء الغرفة، حاول مجدداً." }, 503);
      }

      if (url.pathname === "/api/rooms/join" && request.method === "POST") {
        const body = await request.json();
        const code = String(body.code || "").trim().toUpperCase();

        if (!/^[A-Z0-9]{6}$/.test(code) || !validNickname(body.nickname)) {
          return response({ error: "رمز الغرفة أو الاسم غير صالح." }, 400);
        }

        const room = env.GAME.get(env.GAME.idFromName(code));

        const result = await room.joinRoom({
          uid,
          nickname: body.nickname.trim()
        });

        return response(result, result.success ? 200 : 400);
      }

      const match = url.pathname.match(
        /^\/api\/rooms\/([A-Z0-9]{6})(?:\/(ws|action))?$/i
      );

      if (!match) return response({ error: "المسار غير موجود." }, 404);

      const code = match[1].toUpperCase();
      const endpoint = match[2] || "";
      const room = env.GAME.get(env.GAME.idFromName(code));

      if (endpoint === "ws") {
        if (request.headers.get("Upgrade") !== "websocket") {
          return response({ error: "يلزم اتصال WebSocket." }, 426);
        }

        const headers = new Headers(request.headers);
        headers.set("x-player-uid", uid);

        // Clone the original upgrade request so Cloudflare preserves its WebSocket metadata.
        const forwarded = new Request(request, { headers });

        return await room.fetch(forwarded);
      }

      if (endpoint === "action" && request.method === "POST") {
        const body = await request.json();
        const result = await room.command(uid, body);

        return response(result, result.success ? 200 : 400);
      }

      if (!endpoint && request.method === "GET") {
        const state = await room.getStateFor(uid);
        return response(state, state.error ? 404 : 200);
      }

      return response({ error: "الطلب غير صالح." }, 404);

    } catch (error) {
      return response({ error: error.message || "حدث خطأ في الخادم." }, 500);
    }
  }
};

export class MafiaRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.queue = Promise.resolve();
  }

  exclusive(operation) {
    const result = this.queue.then(operation);
    this.queue = result.catch(() => {});
    return result;
  }

  async load() {
    return await this.ctx.storage.get("room");
  }

  async save(room, updateActivity = true) {
    if (updateActivity) room.lastActivity = Date.now();
    await this.ctx.storage.put("room", room);

    const deadlines = room.players
      .filter(p => p.alive && !p.left && Number.isFinite(p.disconnectedAt))
      .map(p => p.disconnectedAt + DISCONNECT_GRACE_MS);
    deadlines.push(room.lastActivity + ROOM_LIFETIME);
    await this.ctx.storage.setAlarm(Math.min(...deadlines));

    const directory = this.env.DIRECTORY.get(
      this.env.DIRECTORY.idFromName("main-directory")
    );

    await directory.upsertRoom({
      code: room.code,
      status: room.status,
      playerCount: room.players.filter(p => p.alive && !p.left).length,
      createdAt: room.createdAt
    });
  }

  async createRoom(data) {
    return this.exclusive(async () => {
      if (await this.load()) {
        return { success: false, error: "رمز الغرفة مستخدم." };
      }

      const room = {
        code: data.code,
        creatorUid: data.uid,
        status: "waiting",
        phase: "waiting",
        round: 0,
        createdAt: Date.now(),
        lastActivity: Date.now(),
        players: [{
          uid: data.uid,
          nickname: data.nickname,
          role: null,
          alive: true,
          connected: false,
          left: false
        }],
        actions: {},
        votes: {},
        mafiaVotes: {},
        mafiaChat: [],
        investigationResults: {},
        nightKilledIds: [],
        lastEvent: null,
        winner: null
      };

      await this.save(room);

      return {
        success: true,
        code: room.code,
        playerId: data.uid,
        state: this.stateFor(room, data.uid)
      };
    });
  }

  async joinRoom(data) {
    return this.exclusive(async () => {
      const room = await this.load();

      if (!room) return { success: false, error: "الغرفة غير موجودة." };

      const existing = room.players.find(p => p.uid === data.uid);

      if (existing) {
        if (!existing.alive || existing.left) {
          return { success: false, error: "تم إخراجك من اللعبة." };
        }

        existing.connected = false;
        await this.save(room);
        await this.broadcast(room);

        return {
          success: true,
          playerId: data.uid,
          state: this.stateFor(room, data.uid)
        };
      }

      if (room.phase !== "waiting") {
        return { success: false, error: "اللعبة بدأت بالفعل." };
      }

      const activePlayerCount = room.players.filter(
        p => p.alive && !p.left
      ).length;

      if (activePlayerCount >= MAX_PLAYERS) {
        return { success: false, error: "الغرفة ممتلئة." };
      }

      if (room.players.some(
        p => p.alive && !p.left &&
          p.nickname.toLowerCase() === data.nickname.toLowerCase()
      )) {
        return { success: false, error: "الاسم مستخدم في الغرفة." };
      }

      room.players.push({
        uid: data.uid,
        nickname: data.nickname,
        role: null,
        alive: true,
        connected: false,
        left: false
      });

      await this.save(room);
      await this.broadcast(room);

      return {
        success: true,
        playerId: data.uid,
        state: this.stateFor(room, data.uid)
      };
    });
  }

  stateFor(room, uid) {
    const player = room.players.find(p => p.uid === uid);

    if (!player || !player.alive || player.left) {
      return { error: "لا يمكنك مشاهدة هذه الغرفة." };
    }

    const state = {
      code: room.code,
      status: room.status,
      phase: room.phase,
      round: room.round,
      players: room.players.filter(p => p.alive && !p.left).map(p => ({
        id: p.uid,
        nickname: p.nickname,
        connected: p.connected
      })),
      me: {
        id: player.uid,
        nickname: player.nickname,
        role: player.role
      },
      lastEvent: room.lastEvent,
      winner: room.winner
    };

    if (player.role === "mafia") {
      state.mafiaMembers = room.players
        .filter(p => p.alive && !p.left && p.role === "mafia")
        .map(p => ({ id: p.uid, nickname: p.nickname }));

      state.mafiaChat = room.phase === "night" ? room.mafiaChat : [];
    }

    if (player.role === "detective") {
      state.investigationResult =
        room.investigationResults[player.uid] || null;
    }

    return state;
  }

  async getStateFor(uid) {
    const room = await this.load();
    if (!room) return { error: "الغرفة غير موجودة." };
    return this.stateFor(room, uid);
  }
  
  async fetch(request) {
    const url = new URL(request.url);

    if (!url.pathname.endsWith("/ws")) {
      return new Response("Not found", { status: 404 });
    }

    if (request.headers.get("Upgrade") !== "websocket") {
      return new Response("WebSocket required", { status: 426 });
    }

    const uid = request.headers.get("x-player-uid");
    const room = await this.load();
    const player = room?.players.find(
      p => p.uid === uid && p.alive && !p.left
    );

    if (!player) {
      return new Response("Not allowed", { status: 403 });
    }

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];

    server.serializeAttachment({ uid });
    this.ctx.acceptWebSocket(server);

    await this.exclusive(async () => {
      const current = await this.load();
      const member = current?.players.find(
        p => p.uid === uid && p.alive && !p.left
      );

      if (member) {
        member.connected = true;
        delete member.disconnectedAt;
        await this.save(current);
        await this.broadcast(current);
      }
    });

    server.send(JSON.stringify({
      type: "state",
      state: await this.getStateFor(uid)
    }));

    return new Response(null, {
      status: 101,
      webSocket: client
    });
  }

  async webSocketMessage(socket, message) {
    const info = socket.deserializeAttachment();
    if (!info?.uid) return;

    let data;

    try {
      data = JSON.parse(
        typeof message === "string"
          ? message
          : new TextDecoder().decode(message)
      );
    } catch {
      return;
    }

    if (data.type === "chat") {
      await this.exclusive(async () => {
        const room = await this.load();

        const player = room?.players.find(
          p => p.uid === info.uid && p.alive && !p.left && p.connected
        );

        if (!player || player.role !== "mafia" || room.phase !== "night") {
          return;
        }

        const text = String(data.text || "").trim().slice(0, 300);
        if (!text) return;

        const message = {
          id: crypto.randomUUID(),
          playerId: player.uid,
          nickname: player.nickname,
          text,
          time: Date.now()
        };

        room.mafiaChat.push(message);
        room.mafiaChat = room.mafiaChat.slice(-50);

        await this.save(room);

        for (const ws of this.ctx.getWebSockets()) {
          const recipientInfo = ws.deserializeAttachment();
          const recipient = room.players.find(
            p => p.uid === recipientInfo?.uid
          );

          if (recipient?.alive && !recipient.left &&
              recipient.connected && recipient.role === "mafia") {
            this.send(ws, { type: "chat", message });
          }
        }
      });

      return;
    }

    if (data.type === "action") {
      await this.command(info.uid, data);
    }
  }

  send(socket, data) {
    try {
      socket.send(JSON.stringify(data));
    } catch {}
  }

  async broadcast(room) {
    for (const socket of this.ctx.getWebSockets()) {
      const info = socket.deserializeAttachment();
      const state = this.stateFor(room, info?.uid);

      if (state.error) {
        try {
          socket.close(4001, "Eliminated");
        } catch {}
        continue;
      }

      this.send(socket, { type: "state", state });
    }
  }

  async command(uid, data) {
    return this.exclusive(async () => {
      const room = await this.load();

      if (!room) {
        return { success: false, error: "الغرفة غير موجودة." };
      }

      const player = room.players.find(
        p => p.uid === uid && p.alive && !p.left && p.connected
      );

      if (!player) {
        return {
          success: false,
          error: "أنت لست لاعباً نشطاً في الغرفة."
        };
      }

      const action = data.action;

      if (action === "start") {
        if (room.phase !== "waiting") {
          return { success: false, error: "اللعبة بدأت بالفعل." };
        }

        const reconnectPending = room.players.some(
          p => p.alive && !p.left && !p.connected
        );

        if (reconnectPending) {
          return {
            success: false,
            error: "انتظر عودة اللاعبين المنقطعين أو انتهاء مهلة 30 ثانية."
          };
        }

        const active = room.players.filter(
          p => p.alive && !p.left && p.connected
        );

        if (active.length < MIN_PLAYERS || active.length > MAX_PLAYERS) {
          return {
            success: false,
            error: "يجب أن يكون عدد اللاعبين بين 4 و12."
          };
        }

        room.players = active;
        this.assignRoles(room);
        room.round = 1;
        room.phase = "night";
        room.status = "playing";
        room.lastEvent = { type: "game_started" };

        await this.save(room);
        await this.maybeResolveNight(room);
        await this.broadcast(await this.load());

        return { success: true };
      }

      if (action === "end_discussion") {
        if (room.phase !== "discussion") {
          return { success: false, error: "النقاش غير مفتوح الآن." };
        }

        room.phase = "voting";
        room.votes = {};
        room.lastEvent = { type: "voting_started" };

        await this.save(room);
        await this.broadcast(room);

        return { success: true };
      }

      if (action === "mafia_vote") {
        if (room.phase !== "night" || player.role !== "mafia") {
          return { success: false, error: "هذا القرار غير متاح لك." };
        }

        const target = room.players.find(
          p => p.uid === data.targetId &&
            p.alive &&
            p.role !== "mafia"
        );

        if (!target) {
          return { success: false, error: "الهدف غير صالح." };
        }

        if (room.mafiaVotes[uid]) {
          return room.mafiaVotes[uid] === target.uid
            ? { success: true }
            : { success: false, error: "تم تسجيل تصويتك بالفعل." };
        }

        room.mafiaVotes[uid] = target.uid;

        await this.save(room);
        await this.maybeResolveNight(room);
        await this.broadcast(await this.load());

        return { success: true };
      }

      if (action === "doctor") {
        if (room.phase !== "night" || player.role !== "doctor") {
          return { success: false, error: "هذا القرار غير متاح لك." };
        }

        const target = room.players.find(
          p => p.uid === data.targetId && p.alive
        );

        if (!target) {
          return { success: false, error: "الهدف غير صالح." };
        }

        if (room.actions[uid]) {
          return room.actions[uid].targetId === target.uid
            ? { success: true }
            : { success: false, error: "تم تسجيل قرارك بالفعل." };
        }

        room.actions[uid] = {
          type: "doctor",
          targetId: target.uid
        };

        await this.save(room);
        await this.maybeResolveNight(room);
        await this.broadcast(await this.load());

        return { success: true };
      }

      if (action === "detective") {
        if (room.phase !== "night" || player.role !== "detective") {
          return { success: false, error: "هذا القرار غير متاح لك." };
        }

        const target = room.players.find(
          p => p.uid === data.targetId &&
            p.alive &&
            p.uid !== uid
        );

        if (!target) {
          return { success: false, error: "الهدف غير صالح." };
        }

        if (room.actions[uid]) {
          return room.actions[uid].targetId === target.uid
            ? { success: true }
            : { success: false, error: "تم تسجيل قرارك بالفعل." };
        }

        room.actions[uid] = {
          type: "detective",
          targetId: target.uid
        };

        await this.save(room);
        await this.maybeResolveNight(room);
        await this.broadcast(await this.load());

        return { success: true };
      }

      if (action === "vote") {
        if (room.phase !== "voting") {
          return { success: false, error: "التصويت غير مفتوح." };
        }

        const target = room.players.find(
          p => p.uid === data.targetId && p.alive
        );

        if (!target) {
          return { success: false, error: "الهدف غير صالح." };
        }

        if (room.votes[uid]) {
          return room.votes[uid] === target.uid
            ? { success: true }
            : { success: false, error: "تم تسجيل تصويتك بالفعل." };
        }

        room.votes[uid] = target.uid;

        await this.save(room);
        await this.maybeResolveVote(room);
        await this.broadcast(await this.load());

        return { success: true };
      }

      return { success: false, error: "أمر غير معروف." };
    });
  }

  assignRoles(room) {
    const roles = [];

    if (room.players.length <= 6) {
      roles.push("mafia", "doctor", "detective");
    } else {
      roles.push(
        "mafia",
        "mafia",
        "doctor",
        "doctor",
        "detective"
      );
    }

    while (roles.length < room.players.length) {
      roles.push("citizen");
    }

    const shuffledRoles = shuffle(roles);

    room.players.forEach((player, index) => {
      player.role = shuffledRoles[index];
    });

    room.actions = {};
    room.votes = {};
    room.mafiaVotes = {};
    room.mafiaChat = [];
    room.investigationResults = {};
    room.nightKilledIds = [];
  }

  async maybeResolveNight(room) {
    if (room.phase !== "night") return;

    const active = room.players.filter(
      p => p.alive && !p.left && p.connected
    );

    const mafia = active.filter(p => p.role === "mafia");
    const doctors = active.filter(p => p.role === "doctor");
    const detectives = active.filter(p => p.role === "detective");

    if (mafia.some(p => !room.mafiaVotes[p.uid])) return;
    if (doctors.some(p => !room.actions[p.uid])) return;
    if (detectives.some(p => !room.actions[p.uid])) return;

    await this.resolveNight(room);
  }

  async resolveNight(room) {
    const mafia = room.players.filter(
      p => p.alive && !p.left && p.connected && p.role === "mafia"
    );

    const tally = {};

    for (const member of mafia) {
      const target = room.mafiaVotes[member.uid];
      if (target) tally[target] = (tally[target] || 0) + 1;
    }

    let victimId = null;
    const entries = Object.entries(tally);

    if (entries.length) {
      const highest = Math.max(
        ...entries.map(([, count]) => count)
      );

      const leaders = entries.filter(
        ([, count]) => count === highest
      );

      if (leaders.length === 1) {
        victimId = leaders[0][0];
      }
    }

    const protectedIds = new Set(
      room.players
        .filter(p => p.alive && !p.left && p.connected && p.role === "doctor")
        .map(p => room.actions[p.uid]?.targetId)
        .filter(Boolean)
    );

    let killed = null;

    if (victimId && !protectedIds.has(victimId)) {
      killed = room.players.find(
        p => p.uid === victimId && p.alive
      );

      if (killed) {
        killed.alive = false;
        killed.connected = false;
        room.nightKilledIds.push(killed.uid);
      }
    }

    for (const detective of room.players.filter(
      p => p.alive && !p.left && p.connected && p.role === "detective"
    )) {
      const targetId = room.actions[detective.uid]?.targetId;
      const target = room.players.find(p => p.uid === targetId);

      if (target) {
        room.investigationResults[detective.uid] = {
          targetId,
          nickname: target.nickname,
          isMafia: target.role === "mafia",
          round: room.round
        };
      }
    }

    room.lastEvent = killed
      ? { type: "night_kill", nickname: killed.nickname }
      : { type: "no_kill" };

    room.actions = {};
    room.mafiaVotes = {};

    const detective = room.players.find(
      p => p.role === "detective" && !p.left
    );

    const doctors = room.players.filter(
      p => p.role === "doctor" && !p.left
    );

    // A citizen who leaves is no longer a required survivor, but leaving
    // must never count as a citizen killed by the mafia.
    const citizens = room.players.filter(
      p => p.role === "citizen"
    );

    const mafiaWin =
      (!detective || room.nightKilledIds.includes(detective.uid)) &&
      doctors.every(p => room.nightKilledIds.includes(p.uid)) &&
      citizens.some(p => room.nightKilledIds.includes(p.uid));

    if (mafiaWin) {
      room.phase = "finished";
      room.status = "finished";
      room.winner = "mafia";
      room.lastEvent = {
        type: "game_finished",
        winner: "mafia"
      };
    } else if (
      !room.players.some(p => p.alive && p.role === "mafia")
    ) {
      room.phase = "finished";
      room.status = "finished";
      room.winner = "citizens";
      room.lastEvent = {
        type: "game_finished",
        winner: "citizens"
      };
    } else {
      room.phase = "discussion";
    }

    await this.save(room);

    if (killed) this.closePlayerSockets(killed.uid);
  }

  async maybeResolveVote(room) {
    if (room.phase !== "voting") return;

    const voters = room.players.filter(
      p => p.alive && !p.left && p.connected
    );

    if (voters.some(p => !room.votes[p.uid])) return;

    const tally = {};

    for (const voter of voters) {
      const target = room.votes[voter.uid];
      if (target) tally[target] = (tally[target] || 0) + 1;
    }

    const entries = Object.entries(tally);
    let eliminated = null;

    if (entries.length) {
      const highest = Math.max(
        ...entries.map(([, count]) => count)
      );

      const leaders = entries.filter(
        ([, count]) => count === highest
      );

      if (leaders.length === 1) {
        eliminated = room.players.find(
          p => p.uid === leaders[0][0] && p.alive
        );
      }
    }

    if (eliminated) {
      eliminated.alive = false;
      eliminated.connected = false;

      room.lastEvent = {
        type: "player_eliminated",
        nickname: eliminated.nickname
      };

      this.closePlayerSockets(eliminated.uid);
    } else {
      room.lastEvent = { type: "vote_tie" };
    }

    room.votes = {};

    if (!room.players.some(p => p.alive && p.role === "mafia")) {
      room.phase = "finished";
      room.status = "finished";
      room.winner = "citizens";
      room.lastEvent = {
        type: "game_finished",
        winner: "citizens"
      };
    } else {
      room.round++;
      room.phase = "night";
      room.actions = {};
      room.mafiaVotes = {};
      room.mafiaChat = [];
    }

    await this.save(room);

    if (room.phase === "night") {
      await this.maybeResolveNight(room);
    }
  }

  closePlayerSockets(uid) {
    for (const socket of this.ctx.getWebSockets()) {
      const info = socket.deserializeAttachment();

      if (info?.uid === uid) {
        try {
          socket.close(4001, "Eliminated");
        } catch {}
      }
    }
  }

  async handleDisconnect(uid) {
    await this.exclusive(async () => {
      const room = await this.load();
      if (!room) return;

      const player = room.players.find(
        p => p.uid === uid && p.alive && !p.left
      );

      if (!player) return;

      // A player may briefly have overlapping sockets during reconnect.
      const stillConnected = this.ctx.getWebSockets().some(ws => {
        const attachment = ws.deserializeAttachment();
        return attachment?.uid === uid && ws.readyState === WebSocket.OPEN;
      });
      if (stillConnected) return;

      player.connected = false;
      if (!Number.isFinite(player.disconnectedAt)) {
        player.disconnectedAt = Date.now();
      }

      // A disconnected player must not leave a pending night action or vote behind.
      delete room.actions[uid];
      delete room.mafiaVotes[uid];
      delete room.votes[uid];

      await this.save(room);

      if (room.phase === "night") {
        await this.maybeResolveNight(room);
      } else if (room.phase === "voting") {
        await this.maybeResolveVote(room);
      }

      await this.broadcast(await this.load());
    });
  }

  async webSocketClose(socket) {
    const info = socket.deserializeAttachment();
    if (info?.uid) await this.handleDisconnect(info.uid);
  }

  async webSocketError(socket) {
    const info = socket.deserializeAttachment();
    if (info?.uid) await this.handleDisconnect(info.uid);
  }

  async alarm() {
    await this.exclusive(async () => {
      const room = await this.load();
      if (!room) return;

      const now = Date.now();

      if (now - room.lastActivity >= ROOM_LIFETIME) {
        const directory = this.env.DIRECTORY.get(
          this.env.DIRECTORY.idFromName("main-directory")
        );

        await directory.removeRoom(room.code);

        for (const socket of this.ctx.getWebSockets()) {
          try {
            socket.close(1000, "Room expired");
          } catch {}
        }

        await this.ctx.storage.deleteAll();
        return;
      }

      const departed = room.players.filter(
        p => p.alive &&
          !p.left &&
          !p.connected &&
          Number.isFinite(p.disconnectedAt) &&
          now - p.disconnectedAt >= DISCONNECT_GRACE_MS
      );

      for (const player of departed) {
        player.alive = false;
        player.connected = false;
        player.left = true;
        delete room.actions[player.uid];
        delete room.mafiaVotes[player.uid];
        delete room.votes[player.uid];
        this.closePlayerSockets(player.uid);
      }

      if (departed.length && room.phase !== "waiting" && room.phase !== "finished") {
        const activeMafia = room.players.some(
          p => p.alive && !p.left && p.role === "mafia"
        );

        if (!activeMafia) {
          room.phase = "finished";
          room.status = "finished";
          room.winner = "citizens";
          room.lastEvent = { type: "game_finished", winner: "citizens" };
        } else if (room.phase === "night") {
          await this.maybeResolveNight(room);
        } else if (room.phase === "voting") {
          await this.maybeResolveVote(room);
        }
      }

      await this.save(room, false);
      await this.broadcast(await this.load());
    });
  }
}

export class RoomDirectory extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.queue = Promise.resolve();
  }

  exclusive(operation) {
    const result = this.queue.then(operation);
    this.queue = result.catch(() => {});
    return result;
  }

  async upsertRoom(data) {
    return this.exclusive(async () => {
      const rooms = await this.ctx.storage.get("rooms") || {};

      rooms[data.code] = data;

      await this.ctx.storage.put("rooms", rooms);

      return { success: true };
    });
  }

  async removeRoom(code) {
    return this.exclusive(async () => {
      const rooms = await this.ctx.storage.get("rooms") || {};

      delete rooms[code];

      await this.ctx.storage.put("rooms", rooms);

      return { success: true };
    });
  }

  async listRooms() {
    const rooms = await this.ctx.storage.get("rooms") || {};

    return Object.values(rooms)
      .filter(room =>
        room.status === "waiting" ||
        room.status === "playing"
      )
      .sort((a, b) => b.createdAt - a.createdAt);
  }
}