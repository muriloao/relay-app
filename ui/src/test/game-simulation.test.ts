import { describe, expect, it } from "vitest";
import {
  advanceRound,
  advanceBombClock,
  bombAlert,
  plantBomb,
  changeGameMode,
  liveExample,
  menuTelemetry,
  waitingSession,
} from "@/lib/game-simulation";

describe("CS2 preview telemetry", () => {
  it("uses Mirage, CT 7 × 5 TR and round 13 in progress", () => {
    expect(liveExample()).toMatchObject({
      map: "Mirage",
      ct: 7,
      tr: 5,
      round: 13,
      phase: "Em andamento",
    });
  });
  it("uses the requested local performance of 14 kills, 9 deaths and 3 assists", () => {
    expect(liveExample().player).toMatchObject({ kills: 14, deaths: 9, assists: 3 });
  });
  it("marks rounds before capture as unknown rather than deriving winners from scores", () => {
    expect(liveExample().rounds?.slice(0, 4)).toEqual([null, null, null, null]);
    expect(liveExample().rounds?.slice(4)).toEqual([
      "CT",
      "TR",
      "CT",
      "CT",
      "TR",
      "TR",
      "CT",
      "CT",
    ]);
  });
  it("preserves the last telemetry and receipt time on interruption", () => {
    const live = changeGameMode(waitingSession(), "live", 1000);
    expect(changeGameMode(live, "stale", 2000)).toEqual({ ...live, mode: "stale" });
  });
  it("allows menu player data without inventing map, scores or round", () => {
    const menu = menuTelemetry(1000);
    expect(menu.telemetry.map).toBeUndefined();
    expect(menu.telemetry.ct).toBeUndefined();
    expect(menu.telemetry.tr).toBeUndefined();
    expect(menu.telemetry.round).toBeUndefined();
    expect(menu.telemetry.player?.kills).toBe(14);
    expect(changeGameMode(menu, "live", 2000).telemetry.round).toBe(13);
  });
  it("retains the final received score, player and observed rounds when a match ends", () => {
    const live = advanceRound(changeGameMode(waitingSession(), "live", 1000), "CT", 2000);
    const ended = changeGameMode(live, "ended", 3000);
    expect(ended.telemetry).toMatchObject({ ct: 8, tr: 5, round: 14, phase: "Encerrada" });
    expect(ended.telemetry.player).toEqual(live.telemetry.player);
    expect(ended.telemetry.rounds).toEqual(live.telemetry.rounds);
  });
  it("does not fill missing telemetry on interruption or match end", () => {
    expect(changeGameMode(waitingSession(), "stale", 1000).telemetry).toEqual({});
    expect(changeGameMode(waitingSession(), "ended", 1000).telemetry).toEqual({});
  });
});

describe("simulated bomb timer", () => {
  const planted = () => plantBomb(changeGameMode(waitingSession(), "live", 1000), 1000);
  it("starts a 40-second countdown only in a live round", () => {
    expect(planted().bomb).toMatchObject({
      remainingSeconds: 40,
      detonatesAt: 41000,
      status: "planted",
    });
    expect(plantBomb(waitingSession(), 1000).bomb).toBeUndefined();
  });
  it("turns blue at 10 seconds and stays blue until above 5 seconds", () => {
    expect(bombAlert(11)).toBe("normal");
    expect(bombAlert(10)).toBe("blue");
    expect(bombAlert(6)).toBe("blue");
    expect(advanceBombClock(planted(), 31000).bomb?.remainingSeconds).toBe(10);
  });
  it("turns red at 5 seconds and keeps that warning through the final second", () => {
    expect(bombAlert(5)).toBe("red");
    expect(bombAlert(1)).toBe("red");
    expect(advanceBombClock(planted(), 36000).bomb?.remainingSeconds).toBe(5);
  });
  it("explodes at zero, never early, and never goes negative or explodes twice", () => {
    expect(advanceBombClock(planted(), 40999).bomb).toMatchObject({
      remainingSeconds: 1,
      status: "planted",
    });
    const exploded = advanceBombClock(planted(), 41000);
    expect(exploded.bomb).toMatchObject({ remainingSeconds: 0, status: "exploded" });
    expect(advanceBombClock(exploded, 90000)).toBe(exploded);
  });
  it("retains bomb values without a fabricated explosion when stale or ended", () => {
    const current = advanceBombClock(planted(), 31000);
    for (const mode of ["stale", "ended"] as const) {
      const stopped = changeGameMode(current, mode, 31000);
      expect(advanceBombClock(stopped, 90000).bomb).toEqual(current.bomb);
    }
  });
  it("does not reset an active bomb and clears it for the next round or match", () => {
    const current = planted();
    expect(plantBomb(current, 2000)).toBe(current);
    expect(advanceRound(current, "TR", 2000).bomb).toBeUndefined();
    expect(changeGameMode(current, "waiting", 2000).bomb).toBeUndefined();
    expect(changeGameMode(current, "live", 2000).bomb).toBeUndefined();
  });
  it("keeps machine sessions independent", () => {
    const sessions = { studio: planted(), bedroom: waitingSession() };
    expect(advanceBombClock(sessions.studio, 41000).bomb?.status).toBe("exploded");
    expect(sessions.bedroom.bomb).toBeUndefined();
  });
});
