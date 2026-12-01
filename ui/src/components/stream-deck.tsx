import { useState } from "react";
import {
  AppWindow,
  Camera,
  Check,
  Code2,
  Folder,
  Globe,
  Keyboard,
  Mic,
  Pencil,
  Plus,
  Save,
  Trash2,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import {
  saveShortcut,
  shortcutError,
  shortcutKindLabels,
  simulateShortcut,
  type DeckShortcut,
  type ShortcutIcon,
  type ShortcutKind,
  type ShortcutTone,
} from "@/lib/deck-simulation";

const icons = {
  keyboard: Keyboard,
  browser: Globe,
  folder: Folder,
  camera: Camera,
  mic: Mic,
  code: Code2,
};
const iconLabels: Record<ShortcutIcon, string> = {
  keyboard: "Teclado",
  browser: "Navegador",
  folder: "Pasta",
  camera: "Câmera",
  mic: "Microfone",
  code: "Código",
};
const toneLabels: Record<ShortcutTone, string> = { mint: "Verde", blue: "Azul", amber: "Amarelo" };

export function StreamDeck({
  shortcuts,
  onChange,
  online,
  machineName,
  notify,
}: {
  shortcuts: DeckShortcut[];
  onChange: (shortcuts: DeckShortcut[]) => void;
  online: boolean;
  machineName: string;
  notify: (message: string) => void;
}) {
  const [editing, setEditing] = useState(false);
  const [draft, setDraft] = useState<DeckShortcut | null>(null);
  const [error, setError] = useState("");
  const [lastUsed, setLastUsed] = useState<string | null>(null);
  const existing = shortcuts.some((item) => item.id === draft?.id);
  function openEditor(shortcut?: DeckShortcut) {
    setError("");
    setDraft(
      shortcut ?? {
        id: `shortcut-${crypto.randomUUID()}`,
        name: "",
        kind: "keyboard",
        target: "",
        icon: "keyboard",
        tone: "mint",
      },
    );
  }
  function updateDraft(update: Partial<DeckShortcut>) {
    setDraft((current) => (current ? { ...current, ...update } : null));
    setError("");
  }
  return (
    <section className="deck-section" aria-label="Stream Deck" data-editing={editing}>
      <div className="deck-heading">
        <div>
          <h2>Stream Deck</h2>
          <div className="deck-subtitle">
            <span>{shortcuts.length} atalhos</span>
            <span className="deck-state">
              <span className={`status-dot ${online ? "text-success" : "text-muted-foreground"}`} />
              {online ? "Simulação" : "Computador offline"}
              {editing && <span>· Editando</span>}
            </span>
          </div>
        </div>
        <div className="deck-tools">
          <Button
            variant={editing ? "secondary" : "outline"}
            onClick={() => setEditing((value) => !value)}
            aria-pressed={editing}
          >
            {editing ? <Check /> : <Pencil />}
            {editing ? "Concluir" : "Editar"}
          </Button>
          <Button onClick={() => openEditor()} aria-label="Adicionar atalho">
            <Plus />
            <span className="deck-add-label">Novo atalho</span>
          </Button>
        </div>
      </div>
      <div className="deck-grid">
        {shortcuts.map((shortcut) => {
          const Icon = icons[shortcut.icon];
          return (
            <Button
              key={shortcut.id}
              variant="deck"
              data-tone={shortcut.tone}
              data-used={lastUsed === shortcut.id && !editing}
              disabled={!online && !editing}
              aria-label={editing ? `Editar ${shortcut.name}` : `Acionar ${shortcut.name}`}
              title={editing ? `Editar ${shortcut.name}` : shortcut.target}
              onClick={() => {
                if (editing) openEditor(shortcut);
                else {
                  setLastUsed(shortcut.id);
                  notify(simulateShortcut(shortcut));
                }
              }}
            >
              <span className="deck-tile-symbol">
                <Icon />
              </span>
              <strong>{shortcut.name}</strong>
              <span className="deck-target">{shortcut.target}</span>
              {editing ? (
                <Pencil className="deck-tile-corner" />
              ) : lastUsed === shortcut.id ? (
                <Check className="deck-tile-corner" />
              ) : null}
            </Button>
          );
        })}
        {(editing || shortcuts.length === 0) && (
          <Button
            variant="deck"
            className="deck-empty"
            onClick={() => openEditor()}
            aria-label="Criar atalho"
          >
            <Plus />
            <span>Adicionar atalho</span>
          </Button>
        )}
      </div>
      <Dialog
        open={draft !== null}
        onOpenChange={(open) => {
          if (!open) setDraft(null);
        }}
      >
        <DialogContent className="deck-dialog">
          <DialogTitle>{existing ? "Editar atalho" : "Novo atalho"}</DialogTitle>
          <DialogDescription>{machineName} · Simulação</DialogDescription>
          {draft && (
            <form
              className="modal-form"
              onSubmit={(event) => {
                event.preventDefault();
                const validation = shortcutError(draft);
                if (validation) {
                  setError(validation);
                  return;
                }
                onChange(saveShortcut(shortcuts, draft));
                setDraft(null);
                notify(existing ? "Atalho atualizado." : "Atalho adicionado.");
              }}
            >
              <label>
                Nome do atalho
                <input
                  autoFocus
                  maxLength={40}
                  value={draft.name}
                  onChange={(event) => updateDraft({ name: event.target.value })}
                  placeholder="Ex.: Abrir meu editor"
                />
              </label>
              <div className="deck-field">
                <span id="deck-kind-label">Tipo de ação</span>
                <Select
                  value={draft.kind}
                  onValueChange={(value) =>
                    updateDraft({ kind: value as ShortcutKind, target: "" })
                  }
                >
                  <SelectTrigger aria-labelledby="deck-kind-label">
                    <SelectValue />
                  </SelectTrigger>
                  <SelectContent>
                    {(Object.keys(shortcutKindLabels) as ShortcutKind[]).map((kind) => (
                      <SelectItem key={kind} value={kind}>
                        {kind === "app" ? <AppWindow className="inline mr-2" size={14} /> : null}
                        {shortcutKindLabels[kind]}
                      </SelectItem>
                    ))}
                  </SelectContent>
                </Select>
              </div>
              <label>
                {draft.kind === "keyboard"
                  ? "Combinação de teclas"
                  : draft.kind === "app"
                    ? "Aplicativo ou caminho"
                    : "Endereço do site"}
                <input
                  maxLength={300}
                  value={draft.target}
                  onChange={(event) => updateDraft({ target: event.target.value })}
                  placeholder={
                    draft.kind === "keyboard"
                      ? "Ctrl + Alt + K"
                      : draft.kind === "app"
                        ? "Visual Studio Code"
                        : "https://..."
                  }
                />
              </label>
              <fieldset className="deck-options">
                <legend>Ícone</legend>
                <div className="deck-icon-options">
                  {(Object.keys(icons) as ShortcutIcon[]).map((icon) => {
                    const Icon = icons[icon];
                    return (
                      <Button
                        key={icon}
                        type="button"
                        variant={draft.icon === icon ? "secondary" : "outline"}
                        size="icon"
                        aria-label={iconLabels[icon]}
                        title={iconLabels[icon]}
                        aria-pressed={draft.icon === icon}
                        onClick={() => updateDraft({ icon })}
                      >
                        <Icon />
                      </Button>
                    );
                  })}
                </div>
              </fieldset>
              <fieldset className="deck-options">
                <legend>Cor</legend>
                <div className="deck-color-options">
                  {(Object.keys(toneLabels) as ShortcutTone[]).map((tone) => (
                    <Button
                      key={tone}
                      type="button"
                      variant="outline"
                      size="icon"
                      className="deck-swatch"
                      data-tone={tone}
                      aria-label={toneLabels[tone]}
                      title={toneLabels[tone]}
                      aria-pressed={draft.tone === tone}
                      onClick={() => updateDraft({ tone })}
                    >
                      {draft.tone === tone && <Check />}
                    </Button>
                  ))}
                </div>
              </fieldset>
              {error && (
                <p className="text-destructive text-xs" role="alert">
                  {error}
                </p>
              )}
              <div className="modal-actions deck-modal-actions">
                {existing && (
                  <Button
                    type="button"
                    variant="ghost"
                    size="icon"
                    className="text-destructive"
                    aria-label="Excluir atalho"
                    title="Excluir atalho"
                    onClick={() => {
                      onChange(shortcuts.filter((item) => item.id !== draft.id));
                      setDraft(null);
                      notify("Atalho excluído.");
                    }}
                  >
                    <Trash2 />
                  </Button>
                )}
                <Button type="button" variant="outline" onClick={() => setDraft(null)}>
                  Cancelar
                </Button>
                <Button type="submit">
                  <Save />
                  Salvar atalho
                </Button>
              </div>
            </form>
          )}
        </DialogContent>
      </Dialog>
    </section>
  );
}
