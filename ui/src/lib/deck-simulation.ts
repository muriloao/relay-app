export type ShortcutKind = "keyboard" | "app" | "url";
export type ShortcutIcon = "keyboard" | "browser" | "folder" | "camera" | "mic" | "code";
export type ShortcutTone = "mint" | "blue" | "amber";
export interface DeckShortcut {
  id: string;
  name: string;
  kind: ShortcutKind;
  target: string;
  icon: ShortcutIcon;
  tone: ShortcutTone;
}
export const shortcutKindLabels: Record<ShortcutKind, string> = {
  keyboard: "Combinação de teclas",
  app: "Abrir aplicativo",
  url: "Abrir site",
};
export function createInitialDeck(): DeckShortcut[] {
  return [
    {
      id: "browser",
      name: "Navegador",
      kind: "app",
      target: "Google Chrome",
      icon: "browser",
      tone: "blue",
    },
    {
      id: "files",
      name: "Meus arquivos",
      kind: "keyboard",
      target: "Win + E",
      icon: "folder",
      tone: "amber",
    },
    {
      id: "capture",
      name: "Captura de tela",
      kind: "keyboard",
      target: "Win + Shift + S",
      icon: "camera",
      tone: "mint",
    },
    {
      id: "mic",
      name: "Silenciar microfone",
      kind: "keyboard",
      target: "Ctrl + Shift + M",
      icon: "mic",
      tone: "blue",
    },
    {
      id: "code",
      name: "VS Code",
      kind: "app",
      target: "Visual Studio Code",
      icon: "code",
      tone: "mint",
    },
    {
      id: "site",
      name: "YouTube",
      kind: "url",
      target: "https://www.youtube.com",
      icon: "browser",
      tone: "amber",
    },
    {
      id: "copy",
      name: "Copiar",
      kind: "keyboard",
      target: "Ctrl + C",
      icon: "keyboard",
      tone: "mint",
    },
    {
      id: "paste",
      name: "Colar",
      kind: "keyboard",
      target: "Ctrl + V",
      icon: "keyboard",
      tone: "blue",
    },
  ];
}
export function shortcutError(shortcut: Pick<DeckShortcut, "name" | "kind" | "target">): string {
  if (!shortcut.name.trim() || !shortcut.target.trim())
    return "Preencha o nome e a ação do atalho.";
  if (shortcut.kind === "url") {
    try {
      const url = new URL(shortcut.target);
      if (url.protocol !== "https:" && url.protocol !== "http:")
        return "Informe um site com http:// ou https://.";
    } catch {
      return "Informe um site com http:// ou https://.";
    }
  }
  return "";
}
export function saveShortcut(shortcuts: DeckShortcut[], shortcut: DeckShortcut): DeckShortcut[] {
  const saved = { ...shortcut, name: shortcut.name.trim(), target: shortcut.target.trim() };
  return shortcuts.some((item) => item.id === saved.id)
    ? shortcuts.map((item) => (item.id === saved.id ? saved : item))
    : [...shortcuts, saved];
}
export function simulateShortcut(shortcut: DeckShortcut): string {
  return `Simulação: ${shortcut.name} · ${shortcut.target}`;
}
