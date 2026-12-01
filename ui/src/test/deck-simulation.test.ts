import { describe, expect, it } from "vitest";
import {
  createInitialDeck,
  saveShortcut,
  shortcutError,
  simulateShortcut,
  type DeckShortcut,
} from "@/lib/deck-simulation";

describe("custom PC shortcut simulation", () => {
  const shortcut: DeckShortcut = {
    id: "custom",
    name: "Meu atalho",
    kind: "keyboard",
    target: "Ctrl + Alt + K",
    icon: "keyboard",
    tone: "mint",
  };
  it("adds a personalized shortcut with its configured key combination", () => {
    expect(saveShortcut([], shortcut)).toEqual([shortcut]);
  });
  it("edits an existing shortcut without duplicating it", () => {
    expect(saveShortcut([shortcut], { ...shortcut, target: "Ctrl + J" })).toEqual([
      { ...shortcut, target: "Ctrl + J" },
    ]);
  });
  it("simulates the configured action without running a PC command", () => {
    expect(simulateShortcut(shortcut)).toBe("Simulação: Meu atalho · Ctrl + Alt + K");
  });
  it("keeps independently created machine decks separate", () => {
    const first = createInitialDeck();
    const second = createInitialDeck();
    expect(saveShortcut(first, shortcut)).toHaveLength(second.length + 1);
    expect(second.some((item) => item.id === "custom")).toBe(false);
  });
  it("rejects missing shortcut actions", () => {
    expect(shortcutError({ ...shortcut, target: " " })).not.toBe("");
  });
  it("rejects executable URL schemes", () => {
    expect(shortcutError({ ...shortcut, kind: "url", target: "javascript:alert(1)" })).not.toBe("");
    expect(shortcutError({ ...shortcut, kind: "url", target: "https://example.com" })).toBe("");
  });
});
