import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../src/index.js", import.meta.url), "utf8");
const executable = source
  .replace(/^import \{ DurableObject \} from "cloudflare:workers";\s*/m, "")
  .replace("export default {", "const worker = {")
  .replaceAll("export class ", "class ") +
  "\nreturn { MafiaRoom, RoomDirectory, worker };";

class DurableObjectStub {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
  }
}
const { MafiaRoom } = new Function("DurableObject", executable)(DurableObjectStub);

function makeRoom(players, phase = "night") {
  const stored = new Map();
  const sockets = [];
  const directoryState = new Map();
  const directory = {
    upsertRoom: async room => directoryState.set(room.code, room),
    removeRoom: async code => directoryState.delete(code),
    listRooms: async () => [...directoryState.values()]
  };
  const ctx = {
    storage: {
      get: async key => stored.get(key),
      put: async (key, value) => stored.set(key, structuredClone(value)),
      setAlarm: async time => { ctx.alarmTime = time; },
      deleteAll: async () => stored.clear()
    },
    getWebSockets: () => sockets,
    acceptWebSocket: socket => sockets.push(socket)
  };
  const env = {
    DIRECTORY: {
      idFromName: () => "directory",
      get: () => directory
    }
  };
  const game = new MafiaRoom(ctx, env);
  const room = {
    code: "ABC234",
    creatorUid: players[0]?.uid,
    status: phase === "waiting" ? "waiting" : "playing",
    phase,
    round: 1,
    createdAt: 1,
    lastActivity: Date.now(),
    players,
    actions: {},
    votes: {},
    mafiaVotes: {},
    mafiaChat: [{ id: "chat1", playerId: "m1", nickname: "M", text: "secret" }],
    investigationResults: {},
    nightKilledIds: [],
    lastEvent: null,
    winner: null
  };
  stored.set("room", structuredClone(room));
  return { game, ctx, room, stored, sockets, directoryState };
}

const player = (uid, role, connected = true) => ({
  uid, nickname: uid, role, alive: true, connected, left: false
});

test("a disconnected player immediately loses pending actions and votes", async () => {
  const { game, stored } = makeRoom([
    player("m1", "mafia"),
    player("d1", "doctor"),
    player("x1", "detective"),
    player("c1", "citizen")
  ], "voting");
  const room = await game.load();
  room.actions.d1 = { type: "doctor", targetId: "c1" };
  room.mafiaVotes.m1 = "c1";
  room.votes.d1 = "m1";
  await game.save(room);
  await game.handleDisconnect("d1");
  const after = await stored.get("room");
  assert.equal(after.players.find(p => p.uid === "d1").connected, false);
  assert.equal(typeof after.players.find(p => p.uid === "d1").disconnectedAt, "number");
  assert.equal(after.actions.d1, undefined);
  assert.equal(after.mafiaVotes.d1, undefined);
  assert.equal(after.votes.d1, undefined);
});

test("a disconnected doctor does not block night resolution or keep stale protection", async () => {
  const { game, stored } = makeRoom([
    player("m1", "mafia"),
    player("d1", "doctor", false),
    player("x1", "detective"),
    player("c1", "citizen"),
    player("c2", "citizen")
  ]);
  const room = await game.load();
  room.players.find(p => p.uid === "d1").disconnectedAt = Date.now();
  room.mafiaVotes.m1 = "c1";
  room.actions.d1 = { type: "doctor", targetId: "c1" };
  room.actions.x1 = { type: "detective", targetId: "m1" };
  await game.save(room);
  await game.handleDisconnect("d1");
  const after = await stored.get("room");
  assert.equal(after.players.find(p => p.uid === "c1").alive, false);
  assert.equal(after.phase, "discussion");
  assert.equal(after.players.find(p => p.uid === "d1").alive, true);
});

test("mafia chat is visible only to mafia during the night", async () => {
  const { game, room } = makeRoom([
    player("m1", "mafia"),
    player("c1", "citizen")
  ]);
  assert.deepEqual(game.stateFor(room, "c1").mafiaChat, undefined);
  room.phase = "discussion";
  assert.deepEqual(game.stateFor(room, "m1").mafiaChat, []);
  room.phase = "night";
  assert.equal(game.stateFor(room, "m1").mafiaChat.length, 1);
});

test("30-second alarm permanently removes a disconnected last mafia and awards citizens", async () => {
  const originalNow = Date.now;
  try {
    Date.now = () => 100_000;
    const { game, stored, ctx } = makeRoom([
      player("m1", "mafia", false),
      player("d1", "doctor"),
      player("x1", "detective"),
      player("c1", "citizen")
    ], "discussion");
    const room = await game.load();
    room.players[0].disconnectedAt = 69_000;
    room.lastActivity = 99_000;
    await game.save(room, false);
    await game.alarm();
    const after = await stored.get("room");
    assert.equal(after.players[0].left, true);
    assert.equal(after.players[0].alive, false);
    assert.equal(after.phase, "finished");
    assert.equal(after.winner, "citizens");
    assert.equal(ctx.alarmTime, after.lastActivity + 6 * 60 * 60 * 1000);
  } finally {
    Date.now = originalNow;
  }
});

test("a citizen leaving cannot be counted as a citizen killed at night for mafia victory", async () => {
  const { game, stored } = makeRoom([
    player("m1", "mafia"),
    player("d1", "doctor"),
    player("x1", "detective"),
    { ...player("c1", "citizen", false), alive: false, left: true }
  ]);
  const room = await game.load();
  room.nightKilledIds = ["d1", "x1"];
  await game.resolveNight(room);
  const after = await stored.get("room");
  assert.notEqual(after.winner, "mafia");
});

test("a public vote tie eliminates nobody", async () => {
  const { game, stored } = makeRoom([
    player("m1", "mafia"),
    player("d1", "doctor"),
    player("x1", "detective"),
    player("c1", "citizen"),
    player("c2", "citizen")
  ], "voting");
  const room = await game.load();
  room.votes = { m1: "c1", d1: "c2", x1: "c1", c1: "c2", c2: "c1" };
  await game.save(room);
  await game.maybeResolveVote(room);
  const after = await stored.get("room");
  assert.equal(after.players.every(p => p.alive), true);
  assert.equal(after.lastEvent.type, "vote_tie");
  assert.equal(after.phase, "night");
});

test("the game cannot start while a player is still inside the reconnect grace period", async () => {
  const { game } = makeRoom([
    player("m1", "mafia"),
    player("d1", "doctor", false),
    player("x1", "detective"),
    player("c1", "citizen"),
    player("c2", "citizen")
  ], "waiting");
  const result = await game.command("m1", { action: "start" });
  assert.equal(result.success, false);
  assert.match(result.error, /انتهاء مهلة 30 ثانية/);
});
