export type GameMode = "waiting" | "live" | "stale" | "ended";
export type Side = "CT" | "TR";
export interface GameTelemetry {
  map?: string;
  ct?: number;
  tr?: number;
  round?: number;
  phase?: string;
  player?: {
    kills?: number;
    deaths?: number;
    assists?: number;
    health?: number;
    armor?: number;
    money?: number;
  };
  rounds?: (Side | null)[];
}
export interface GameSession {
  mode: GameMode;
  telemetry: GameTelemetry;
  receivedAt?: number;
  bomb?: BombState;
}
export interface BombState {
  plantedAt: number;
  detonatesAt: number;
  remainingSeconds: number;
  status: "planted" | "exploded";
}
export const BOMB_DURATION_SECONDS = 40;
export function bombAlert(seconds: number): "normal" | "blue" | "red" {
  if (seconds <= 5) return "red";
  if (seconds <= 10) return "blue";
  return "normal";
}
export function plantBomb(session: GameSession, now: number): GameSession {
  if (session.mode !== "live" || session.telemetry.round === undefined || session.bomb)
    return session;
  return {
    ...session,
    receivedAt: now,
    bomb: {
      plantedAt: now,
      detonatesAt: now + BOMB_DURATION_SECONDS * 1000,
      remainingSeconds: BOMB_DURATION_SECONDS,
      status: "planted",
    },
  };
}
export function advanceBombClock(session: GameSession, now: number): GameSession {
  const bomb = session.bomb;
  // Interrupted or ended telemetry must not invent a detonation.
  if (session.mode !== "live" || !bomb || bomb.status !== "planted") return session;
  const remainingSeconds = Math.max(0, Math.ceil((bomb.detonatesAt - now) / 1000));
  if (remainingSeconds === bomb.remainingSeconds) return session;
  return {
    ...session,
    bomb: { ...bomb, remainingSeconds, status: remainingSeconds === 0 ? "exploded" : "planted" },
  };
}
export const gameModeLabels: Record<GameMode, string> = {
  waiting: "Aguardando CS2",
  live: "Partida ao vivo",
  stale: "Telemetria interrompida",
  ended: "Partida encerrada",
};
export function liveExample(): GameTelemetry {
  return {
    map: "Mirage",
    ct: 7,
    tr: 5,
    round: 13,
    phase: "Em andamento",
    player: { kills: 14, deaths: 9, assists: 3, health: 86, armor: 100, money: 3450 },
    rounds: [null, null, null, null, "CT", "TR", "CT", "CT", "TR", "TR", "CT", "CT"],
  };
}
export function waitingSession(): GameSession {
  return { mode: "waiting", telemetry: {} };
}
export function changeGameMode(session: GameSession, mode: GameMode, now: number): GameSession {
  if (mode === "waiting") return waitingSession();
  if (mode === "live") return { mode, telemetry: liveExample(), receivedAt: now };
  // An interruption never invents or changes a previously received value.
  if (mode === "stale") return { ...session, mode };
  if (session.mode === "waiting") return { ...session, mode };
  return { ...session, mode, telemetry: { ...session.telemetry, phase: "Encerrada" } };
}
export function menuTelemetry(now: number): GameSession {
  return {
    mode: "waiting",
    telemetry: { player: { kills: 14, deaths: 9, assists: 3 } },
    receivedAt: now,
  };
}
export function advanceRound(session: GameSession, winner: Side, now: number): GameSession {
  const { telemetry } = session;
  if (session.mode !== "live" || telemetry.round === undefined) return session;
  const score = winner === "CT" ? telemetry.ct : telemetry.tr;
  if (score === undefined) return session;
  return {
    mode: "live",
    receivedAt: now,
    telemetry: {
      ...telemetry,
      [winner === "CT" ? "ct" : "tr"]: score + 1,
      round: telemetry.round + 1,
      phase: "Preparação",
      rounds: [...(telemetry.rounds ?? []), winner],
    },
  };
}
