import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import WebSocket from "ws";

const baseUrl = (process.env.MAFIA_WORKER_URL || "https://mafia-game.mafia-game.workers.dev").replace(/\/$/, "");
const configPath = new URL("../../android/app/google-services.json", import.meta.url);
const firebaseConfig = JSON.parse(await readFile(configPath, "utf8"));
const apiKey = firebaseConfig.client[0].api_key[0].current_key;

async function createAnonymousUser(index) {
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${apiKey}`,
    {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ returnSecureToken: true })
    }
  );
  const data = await response.json();
  if (!response.ok) throw new Error(`Firebase test account ${index} failed: ${JSON.stringify(data)}`);
  return { uid: data.localId, token: data.idToken, nickname: `Bot${String(index).padStart(2, "0")}` };
}

async function request(path, player, method = "GET", body) {
  const response = await fetch(baseUrl + path, {
    method,
    headers: {
      authorization: `Bearer ${player.token}`,
      ...(body ? { "content-type": "application/json" } : {})
    },
    ...(body ? { body: JSON.stringify(body) } : {})
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(`${method} ${path} returned ${response.status}: ${JSON.stringify(data)}`);
  return data;
}

async function connect(player, code) {
  const socket = new WebSocket(
    baseUrl.replace(/^https:/, "wss:") + `/api/rooms/${code}/ws`,
    { headers: { authorization: `Bearer ${player.token}` } }
  );
  socket.on("message", () => {});
  await new Promise((resolve, reject) => {
    const timeout = setTimeout(() => reject(new Error("WebSocket connection timed out")), 15000);
    socket.once("open", () => { clearTimeout(timeout); resolve(); });
    socket.once("error", error => { clearTimeout(timeout); reject(error); });
  });
  return socket;
}

async function readAnyState(code, players) {
  let lastError;
  for (const player of players) {
    try {
      return await request(`/api/rooms/${code}`, player);
    } catch (error) {
      lastError = error;
    }
  }
  throw lastError || new Error("No connected test player could read the room");
}

async function waitForPhase(code, players, phases, timeoutMs = 15000) {
  const end = Date.now() + timeoutMs;
  let latest;
  while (Date.now() < end) {
    latest = await readAnyState(code, players);
    if (phases.includes(latest.phase)) return latest;
    await new Promise(resolve => setTimeout(resolve, 200));
  }
  throw new Error(`Room ${code} did not reach ${phases.join("/")} (last phase: ${latest?.phase})`);
}

function balancedTieTargetCount(playerCount) {
  for (let count = 2; count <= Math.min(4, playerCount); count++) {
    if (playerCount % count !== 1) return count;
  }
  throw new Error("Cannot construct a tied vote");
}

async function runMatch(allPlayers, playerCount, expectedRoles) {
  const players = allPlayers.slice(0, playerCount);
  const created = await request("/api/rooms/create", players[0], "POST", { nickname: players[0].nickname });
  const code = created.code;
  assert.match(code, /^[A-Z0-9]{6}$/);

  for (const player of players.slice(1)) {
    await request("/api/rooms/join", player, "POST", { code, nickname: player.nickname });
  }

  const sockets = await Promise.all(players.map(player => connect(player, code)));
  try {
    await request(`/api/rooms/${code}/action`, players[0], "POST", { action: "start" });
    let state = await waitForPhase(code, players, ["night"]);
    const roles = new Map();

    for (const player of players) {
      const privateState = await request(`/api/rooms/${code}`, player);
      roles.set(player.uid, privateState.me.role);
    }

    const counts = Object.fromEntries(["mafia", "doctor", "detective", "citizen"].map(role => [
      role, [...roles.values()].filter(value => value === role).length
    ]));
    assert.deepEqual(counts, expectedRoles, `Unexpected role distribution in ${playerCount}-player room`);

    let completedRounds = 0;
    while (state.phase !== "finished" && completedRounds < 8) {
      assert.equal(state.phase, "night", "The game should return to night after each tied vote");
      const aliveIds = state.players.map(player => player.id);
      const aliveMafia = aliveIds.filter(uid => roles.get(uid) === "mafia");
      const aliveDoctors = aliveIds.filter(uid => roles.get(uid) === "doctor");
      const aliveDetective = aliveIds.find(uid => roles.get(uid) === "detective");
      const aliveCitizen = aliveIds.find(uid => roles.get(uid) === "citizen");

      const victimId = aliveDetective || aliveDoctors[0] || aliveCitizen;
      assert.ok(victimId, "A required non-mafia night target should remain");
      const mafiaPlayer = players.find(player => player.uid === aliveMafia[0]);
      assert.ok(mafiaPlayer, "At least one mafia should remain until the mafia victory condition");

      for (const mafiaId of aliveMafia) {
        const mafiaPlayerForAction = players.find(player => player.uid === mafiaId);
        await request(`/api/rooms/${code}/action`, mafiaPlayerForAction, "POST", {
          action: "mafia_vote", targetId: victimId
        });
      }

      for (const doctorId of aliveDoctors) {
        const doctor = players.find(player => player.uid === doctorId);
        await request(`/api/rooms/${code}/action`, doctor, "POST", {
          action: "doctor", targetId: aliveMafia[0]
        });
      }

      if (aliveDetective) {
        const detective = players.find(player => player.uid === aliveDetective);
        const investigationTarget = aliveIds.find(uid => uid !== aliveDetective);
        await request(`/api/rooms/${code}/action`, detective, "POST", {
          action: "detective", targetId: investigationTarget
        });
      }

      state = await waitForPhase(code, players, ["discussion", "finished"]);
      if (state.phase === "finished") break;

      const discussionStarter = players.find(player =>
        state.players.some(alive => alive.id === player.uid)
      );
      await request(`/api/rooms/${code}/action`, discussionStarter, "POST", {
        action: "end_discussion"
      });

      state = await waitForPhase(code, players, ["voting"]);
      const voters = state.players.map(player => player.id);
      const targetCount = balancedTieTargetCount(voters.length);
      for (let i = 0; i < voters.length; i++) {
        const voter = players.find(player => player.uid === voters[i]);
        await request(`/api/rooms/${code}/action`, voter, "POST", {
          action: "vote",
          targetId: voters[i % targetCount]
        });
      }

      state = await waitForPhase(code, players, ["night", "finished"]);
      completedRounds++;
    }

    assert.equal(state.phase, "finished", `The ${playerCount}-player match did not finish`);
    assert.equal(state.winner, "mafia", `The ${playerCount}-player match ended with the wrong winner`);
    console.log(`PASS: ${playerCount} real connected players completed ${completedRounds} rounds; winner=${state.winner}; room=${code}`);
  } finally {
    for (const socket of sockets) {
      try { socket.close(); } catch {}
    }
  }
}

const players = [];
for (let i = 1; i <= 12; i++) players.push(await createAnonymousUser(i));

await runMatch(players, 6, {
  mafia: 1, doctor: 1, detective: 1, citizen: 3
});
await runMatch(players, 12, {
  mafia: 2, doctor: 2, detective: 1, citizen: 7
});
