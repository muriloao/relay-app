import { createFileRoute } from "@tanstack/react-router";
import { useEffect, useRef, useState } from "react";
import {
  Activity,
  Bomb,
  ArrowDown,
  ArrowUp,
  Check,
  ChevronLeft,
  ChevronRight,
  Cpu,
  FlaskConical,
  Gamepad2,
  LayoutGrid,
  Headphones,
  Link2,
  LockKeyhole,
  Menu,
  Monitor,
  Moon,
  Music2,
  Network,
  Pause,
  Play,
  Plus,
  Power,
  QrCode,
  Radio,
  RotateCw,
  Settings2,
  ShieldCheck,
  SkipBack,
  SkipForward,
  SlidersHorizontal,
  Volume2,
  VolumeX,
  Wifi,
  X,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogTitle } from "@/components/ui/dialog";
import { Sheet, SheetContent, SheetDescription, SheetTitle } from "@/components/ui/sheet";
import { Slider } from "@/components/ui/slider";
import {
  initialMachines,
  needsConfirmation,
  statusAfterPower,
  statusLabels,
  validIp,
  type Machine,
  type MachineStatus,
  type PowerAction,
} from "@/lib/remote-simulation";
import album from "@/assets/coast-album.png.asset.json";
import { GamesPanel } from "@/components/games-panel";
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue,
} from "@/components/ui/select";
import {
  advanceRound,
  advanceBombClock,
  changeGameMode,
  gameModeLabels,
  menuTelemetry,
  plantBomb,
  waitingSession,
  type GameMode,
  type GameSession,
} from "@/lib/game-simulation";
import { StreamDeck } from "@/components/stream-deck";
import { createInitialDeck, type DeckShortcut } from "@/lib/deck-simulation";

export const Route = createFileRoute("/")({
  head: () => ({
    meta: [
      { title: "Relay — Controle do seu desktop" },
      {
        name: "description",
        content:
          "Seu computador, ao alcance da mão. Protótipo de energia, métricas, mídia, atalhos personalizados e telemetria simulada de CS2.",
      },
      { property: "og:title", content: "Relay — Controle do seu desktop" },
      {
        property: "og:description",
        content:
          "Relay: protótipo de controle do computador com energia, mídia, Stream Deck personalizável e painel de CS2.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: Index,
});

const powerActions = [
  { id: "shutdown" as const, label: "Desligar", icon: Power },
  { id: "sleep" as const, label: "Suspender", icon: Moon },
  { id: "lock" as const, label: "Bloquear", icon: LockKeyhole },
  { id: "restart" as const, label: "Reiniciar", icon: RotateCw },
];
const tracks = [
  { title: "A Walk", artist: "Tycho", album: "Dive", length: 316 },
  { title: "Coastal", artist: "Ólafur Arnalds", album: "Some Kind of Peace", length: 248 },
  { title: "Weightless", artist: "Marconi Union", album: "Ambient Transmissions", length: 489 },
];
function Status({ status }: { status: MachineStatus }) {
  return (
    <span className={`status-badge status-${status}`}>
      <span className="status-dot" />
      {statusLabels[status]}
    </span>
  );
}
function timeLabel(s: number) {
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
}
function Sparkline({ kind, tick }: { kind: "cpu" | "ram" | "network"; tick: number }) {
  const points = Array.from({ length: 55 }, (_, i) => {
    const base = kind === "ram" ? 29 : kind === "network" ? 38 : 32;
    const wave =
      kind === "ram"
        ? Math.sin(i * 0.26 + tick * 0.04) * 2.2 + Math.sin(i * 2)
        : Math.sin(i * 0.7 + tick * 0.15) * 6 + Math.sin(i * 2.3 + 2) * 4 + Math.cos(i * 0.18) * 5;
    return `${(i / 54) * 360},${base + wave}`;
  }).join(" ");
  return (
    <svg
      className={`chart chart-${kind}`}
      viewBox="0 0 360 60"
      preserveAspectRatio="none"
      aria-label={`Histórico de ${kind}`}
      role="img"
    >
      <path className="chart-grid" d="M0 20 H360 M0 40 H360" />
      <polygon className="chart-area" points={`0,60 ${points} 360,60`} />
      <polyline className="chart-line" points={points} />
    </svg>
  );
}

function Index() {
  const [machines, setMachines] = useState<Machine[]>(initialMachines);
  const [selectedId, setSelectedId] = useState("studio");
  const machine = machines.find((m) => m.id === selectedId) ?? initialMachines[0];
  const [page, setPage] = useState(0);
  const [decks, setDecks] = useState<Record<string, DeckShortcut[]>>(() =>
    Object.fromEntries(initialMachines.map((item) => [item.id, createInitialDeck()])),
  );
  const [gameSessions, setGameSessions] = useState<Record<string, GameSession>>({});
  const [gameNow, setGameNow] = useState(0);
  const gameSession = gameSessions[selectedId] ?? waitingSession();
  function updateGameSession(update: (session: GameSession) => GameSession) {
    setGameSessions((current) => ({
      ...current,
      [selectedId]: update(current[selectedId] ?? waitingSession()),
    }));
    setGameNow(Date.now());
  }
  useEffect(() => {
    setGameNow(Date.now());
    const timer = setInterval(() => {
      const now = Date.now();
      setGameNow(now);
      setGameSessions((current) => {
        let changed = false;
        const entries = Object.entries(current).map(([id, session]) => {
          const next = advanceBombClock(session, now);
          if (next !== session) changed = true;
          return [id, next] as const;
        });
        return changed ? Object.fromEntries(entries) : current;
      });
    }, 250);
    return () => clearInterval(timer);
  }, []);
  const [drawer, setDrawer] = useState(false);
  const [modal, setModal] = useState<"pair" | "settings" | null>(null);
  const [confirmation, setConfirmation] = useState<PowerAction | null>(null);
  const [ip, setIp] = useState("");
  const [name, setName] = useState("PC do quarto");
  const [formError, setFormError] = useState("");
  const [pairStep, setPairStep] = useState(false);
  const [message, setMessage] = useState("");
  const [tick, setTick] = useState(0);
  const [trackIndex, setTrackIndex] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [volume, setVolume] = useState(65);
  const [muted, setMuted] = useState(false);
  const [progress, setProgress] = useState(84);
  const touchStart = useRef<number | null>(null);
  const wakeTimers = useRef<ReturnType<typeof setTimeout>[]>([]);
  const track = tracks[trackIndex] ?? tracks[0];
  const online = machine?.status === "online";

  useEffect(() => {
    const t = setInterval(() => setTick((v) => v + 1), 2200);
    return () => clearInterval(t);
  }, []);
  useEffect(() => {
    if (!message) return;
    const t = setTimeout(() => setMessage(""), 3500);
    return () => clearTimeout(t);
  }, [message]);
  useEffect(() => {
    if (!playing || !online || !track) return;
    const t = setInterval(() => setProgress((v) => (v >= track.length ? 0 : v + 1)), 1000);
    return () => clearInterval(t);
  }, [playing, online, track]);
  useEffect(() => () => wakeTimers.current.forEach(clearTimeout), []);
  if (!machine || !track) return null;

  function updateStatus(status: MachineStatus, id = selectedId) {
    setMachines((ms) => ms.map((m) => (m.id === id ? { ...m, status } : m)));
  }
  function startMachine(id: string) {
    updateStatus("starting", id);
    const timer = setTimeout(() => {
      setMachines((ms) =>
        ms.map((m) => (m.id === id && m.status === "starting" ? { ...m, status: "online" } : m)),
      );
    }, 4000);
    wakeTimers.current.push(timer);
  }
  function executePower(action: PowerAction) {
    updateStatus(statusAfterPower(action));
    if (action === "restart") startMachine(selectedId);
    if (action === "lock") setMessage("Sessão bloqueada no computador.");
    if (action === "sleep") setMessage("Computador suspenso.");
    setConfirmation(null);
  }
  function requestPower(action: PowerAction) {
    if (needsConfirmation(action)) setConfirmation(action);
    else executePower(action);
  }
  function openPair() {
    setDrawer(false);
    setPairStep(false);
    setFormError("");
    setName("PC do quarto");
    setIp("192.168.1.112");
    setModal("pair");
  }
  function saveIp() {
    if (!validIp(ip)) {
      setFormError("Informe um endereço IP válido.");
      return;
    }
    setMachines((ms) => ms.map((m) => (m.id === selectedId ? { ...m, ip } : m)));
    setModal(null);
    setMessage("Endereço IP atualizado.");
  }
  function addMachine() {
    if (!validIp(ip) || !name.trim()) {
      setFormError("Confira o nome e o endereço IP.");
      return;
    }
    const id = `pc-${Date.now()}`;
    setMachines((ms) => [
      ...ms,
      { id, name: name.trim(), ip, mac: "D8:5E:D3:42:18:AD", status: "online" },
    ]);
    setSelectedId(id);
    setModal(null);
    setMessage("Máquina pareada com sucesso.");
  }
  function changeTrack(delta: number) {
    setTrackIndex((i) => (i + delta + tracks.length) % tracks.length);
    setProgress(0);
  }
  const cpu = online ? 23 + (tick % 5) : 0;
  const ram = online ? 42 + (tick % 2) : 0;

  return (
    <div className="app" data-view={page === 2 ? "deck" : page === 3 ? "games" : "control"}>
      <header className="topbar">
        <div className="brand">
          <Link2 className="brand-icon" />
          <span>
            Relay<span className="text-primary">.</span>
          </span>
          <span className="brand-divider" />
          <span className="brand-subtitle">Seu PC, por perto.</span>
        </div>
        <div className="network-label">
          <Wifi size={15} />
          <span className="network-name">Conectado à rede local</span>
          <span className="status-dot text-success" />
        </div>
      </header>
      <main className="app-inner">
        <div className="machine-header">
          <div className="machine-heading">
            <Button
              variant="outline"
              size="icon"
              aria-label="Abrir menu de máquinas"
              title="Máquinas"
              onClick={() => setDrawer(true)}
            >
              <Menu size={18} />
            </Button>
            <div>
              <h1>{machine.name}</h1>
              <div className="machine-subline">
                <Status status={machine.status} />
                <span className="ip">{machine.ip}</span>
              </div>
            </div>
          </div>
          <div className="machine-tools">
            <span className="latency">
              <Activity size={13} />
              {online ? "12 ms" : "—"}
            </span>
            <Button
              variant="ghost"
              size="icon"
              title="Ajustes da máquina"
              aria-label="Ajustes da máquina"
              onClick={() => {
                setIp(machine.ip);
                setFormError("");
                setModal("settings");
              }}
            >
              <Settings2 />
            </Button>
          </div>
        </div>
        <nav className="nav-tabs" aria-label="Telas de controle">
          <Button variant="nav" data-active={page === 0} onClick={() => setPage(0)}>
            <SlidersHorizontal />
            Visão geral<span className="tab-number">01</span>
          </Button>
          <Button variant="nav" data-active={page === 1} onClick={() => setPage(1)}>
            <Headphones />
            Mídia<span className="tab-number">02</span>
          </Button>
          <Button variant="nav" data-active={page === 2} onClick={() => setPage(2)}>
            <LayoutGrid />
            Stream Deck<span className="tab-number">03</span>
          </Button>
          <Button variant="nav" data-active={page === 3} onClick={() => setPage(3)}>
            <Gamepad2 />
            Jogos<span className="tab-number">04</span>
          </Button>
        </nav>
        <div
          className="page-surface"
          onTouchStart={(e) => {
            touchStart.current = e.touches[0]?.clientX ?? null;
          }}
          onTouchEnd={(e) => {
            if ((e.target as HTMLElement).closest('[role="slider"], button, input')) {
              touchStart.current = null;
              return;
            }
            const end = e.changedTouches[0]?.clientX;
            if (
              touchStart.current !== null &&
              end !== undefined &&
              Math.abs(end - touchStart.current) > 55
            ) {
              const direction = end < touchStart.current ? 1 : -1;
              setPage((current) => Math.max(0, Math.min(3, current + direction)));
            }
            touchStart.current = null;
          }}
        >
          {page === 0 ? (
            <>
              {machine.status !== "online" && (
                <div className="notice" role="status">
                  {machine.status === "starting" ? (
                    <>
                      <RotateCw size={16} />
                      Aguardando o computador iniciar…
                    </>
                  ) : machine.status === "error" ? (
                    <>
                      <X size={16} />
                      Não foi possível alcançar o agente. Confira o IP e a rede.
                    </>
                  ) : (
                    <>
                      <Moon size={16} />
                      Computador offline. Pronto para despertar via Wake-on-LAN.
                    </>
                  )}
                </div>
              )}
              <div className="section-label">
                <h2>Desempenho do sistema</h2>
                <span className="live-label">
                  <span className="status-dot" />
                  {online ? "Atualizando em tempo real" : "Aguardando conexão"}
                </span>
              </div>
              <div className={`metrics-grid ${online ? "" : "offline-metrics"}`}>
                <article className="metric-card">
                  <div className="metric-top">
                    <span>CPU</span>
                    <Cpu />
                  </div>
                  <div className="metric-value">
                    {online ? cpu : "—"}
                    <span className="metric-unit">%</span>
                  </div>
                  <div className="metric-detail">Intel Core i7-13700K</div>
                  <Sparkline kind="cpu" tick={online ? tick : 0} />
                  <div className="metric-foot">
                    <span>Últimos 60 segundos</span>
                    <span>{online ? "46 °C" : "— °C"}</span>
                  </div>
                </article>
                <article className="metric-card">
                  <div className="metric-top">
                    <span>Memória RAM</span>
                    <Monitor />
                  </div>
                  <div className="metric-value">
                    {online ? ram : "—"}
                    <span className="metric-unit">%</span>
                  </div>
                  <div className="metric-detail">{online ? "13,4" : "—"} GB de 32 GB em uso</div>
                  <Sparkline kind="ram" tick={online ? tick : 0} />
                  <div className="metric-foot">
                    <span>Últimos 60 segundos</span>
                    <span>DDR5 · 5.600 MHz</span>
                  </div>
                </article>
                <article className="metric-card">
                  <div className="metric-top">
                    <span>Rede</span>
                    <Network />
                  </div>
                  <div className="network-values">
                    <div>
                      <div className="network-value">
                        {online ? "12,8" : "—"} <span>MB/s</span>
                      </div>
                      <div className="network-caption">
                        <ArrowDown size={12} />
                        Download
                      </div>
                    </div>
                    <div>
                      <div className="network-value">
                        {online ? "1,4" : "—"} <span>MB/s</span>
                      </div>
                      <div className="network-caption">
                        <ArrowUp size={12} />
                        Upload
                      </div>
                    </div>
                  </div>
                  <Sparkline kind="network" tick={online ? tick : 0} />
                  <div className="metric-foot">
                    <span>Últimos 60 segundos</span>
                    <span>Ethernet</span>
                  </div>
                </article>
              </div>
              <div className="section-label">
                <h2>Controle de energia</h2>
                <span className="live-label">Ações no computador</span>
              </div>
              <div className="energy-grid">
                <Button
                  variant="wake"
                  disabled={online || machine.status === "starting"}
                  onClick={() => startMachine(selectedId)}
                >
                  <Power />
                  <span>
                    {machine.status === "starting" ? "Inicializando…" : "Ligar computador"}
                  </span>
                  <small>Wake-on-LAN</small>
                </Button>
                {powerActions.map((action) => (
                  <Button
                    key={action.id}
                    variant="control"
                    disabled={!online}
                    onClick={() => requestPower(action.id)}
                  >
                    <action.icon />
                    <span>{action.label}</span>
                  </Button>
                ))}
              </div>
              <div className="energy-note">
                <ShieldCheck size={12} />
                Desligar e reiniciar exigem confirmação.
              </div>
            </>
          ) : page === 1 ? (
            <>
              <div className={`media-layout ${online ? "" : "offline-metrics"}`}>
                <img
                  className="album-art"
                  src={album.url}
                  alt="Capa do álbum: paisagem costeira com falésias"
                />
                <div>
                  <div className="media-source">
                    <Music2 size={15} />
                    Spotify
                    <span className="text-muted-foreground">
                      ·{" "}
                      {online && playing
                        ? "Reproduzindo agora"
                        : online
                          ? "Pausado"
                          : "Computador offline"}
                    </span>
                  </div>
                  <h2 className="media-title">{track.title}</h2>
                  <div className="media-artist">
                    {track.artist} <span className="text-muted-foreground">· {track.album}</span>
                  </div>
                  <div className="media-progress">
                    <Slider
                      aria-label="Posição da música"
                      disabled={!online}
                      min={0}
                      max={track.length}
                      value={[progress]}
                      onValueChange={(v) => setProgress(v[0] ?? 0)}
                    />
                    <div className="media-times">
                      <span>{timeLabel(progress)}</span>
                      <span>{timeLabel(track.length)}</span>
                    </div>
                  </div>
                  <div className="playback">
                    <Button
                      variant="ghost"
                      size="icon"
                      className="skip-button"
                      aria-label="Música anterior"
                      title="Anterior"
                      disabled={!online}
                      onClick={() => changeTrack(-1)}
                    >
                      <SkipBack />
                    </Button>
                    <Button
                      className="play-button"
                      size="icon"
                      aria-label={playing ? "Pausar" : "Reproduzir"}
                      title={playing ? "Pausar" : "Reproduzir"}
                      disabled={!online}
                      onClick={() => setPlaying((p) => !p)}
                    >
                      {playing ? <Pause /> : <Play />}
                    </Button>
                    <Button
                      variant="ghost"
                      size="icon"
                      className="skip-button"
                      aria-label="Próxima música"
                      title="Próxima"
                      disabled={!online}
                      onClick={() => changeTrack(1)}
                    >
                      <SkipForward />
                    </Button>
                  </div>
                  <div className="volume-row">
                    <Button
                      variant="ghost"
                      size="icon"
                      aria-label={muted ? "Ativar som" : "Silenciar"}
                      title={muted ? "Ativar som" : "Silenciar"}
                      disabled={!online}
                      onClick={() => setMuted((m) => !m)}
                    >
                      {muted ? <VolumeX /> : <Volume2 />}
                    </Button>
                    <Slider
                      className="volume-slider"
                      aria-label="Volume"
                      disabled={!online}
                      value={[muted ? 0 : volume]}
                      max={100}
                      onValueChange={(v) => {
                        setVolume(v[0] ?? 0);
                        setMuted(false);
                      }}
                    />
                    <span>{muted ? 0 : volume}%</span>
                  </div>
                </div>
              </div>
              <div className="media-footer">
                <span className="flex items-center gap-2">
                  <Monitor size={12} />
                  Saída de áudio · Alto-falantes (Realtek)
                </span>
                <span>Mídia da máquina ativa</span>
              </div>
            </>
          ) : page === 2 ? (
            <StreamDeck
              key={selectedId}
              shortcuts={decks[selectedId] ?? []}
              onChange={(shortcuts) =>
                setDecks((current) => ({ ...current, [selectedId]: shortcuts }))
              }
              online={online}
              machineName={machine.name}
              notify={setMessage}
            />
          ) : (
            <GamesPanel session={gameSession} machineName={machine.name} now={gameNow} />
          )}
          <div className="connection-strip">
            <span>
              <Radio size={12} className={online ? "connected-icon" : ""} />
              {online ? "Agente conectado" : "Agente desconectado"}
              <span>·</span>v1.2.0
            </span>
            <span>
              <ShieldCheck size={12} />
              Conexão local e segura
            </span>
            <span>
              <Monitor size={12} />
              Windows 11 Pro
            </span>
          </div>
          <div className="page-controls">
            <Button
              variant="ghost"
              size="icon"
              className="page-arrow"
              title="Tela anterior"
              aria-label="Tela anterior"
              disabled={page === 0}
              onClick={() => setPage((current) => Math.max(0, current - 1))}
            >
              <ChevronLeft />
            </Button>
            {[0, 1, 2, 3].map((p) => (
              <Button
                key={p}
                variant="ghost"
                className="page-dot"
                data-active={page === p}
                aria-label={
                  p === 0
                    ? "Ir para visão geral"
                    : p === 1
                      ? "Ir para mídia"
                      : p === 2
                        ? "Ir para Stream Deck"
                        : "Ir para jogos"
                }
                onClick={() => setPage(p)}
              />
            ))}
            <Button
              variant="ghost"
              size="icon"
              className="page-arrow"
              title="Próxima tela"
              aria-label="Próxima tela"
              disabled={page === 3}
              onClick={() => setPage((current) => Math.min(3, current + 1))}
            >
              <ChevronRight />
            </Button>
          </div>
        </div>
        <footer className="app-footer">
          <span className="footer-brand">
            <Link2 size={13} />
            Feito para estar por perto.<span className="text-muted-foreground">·</span>LAN only
          </span>
          {page === 3 ? (
            <div className="game-demo-controls">
              <span className="sim-label">
                <FlaskConical size={12} />
                Demonstração
              </span>
              <Select
                value={gameSession.mode}
                onValueChange={(value) =>
                  updateGameSession((session) =>
                    changeGameMode(session, value as GameMode, Date.now()),
                  )
                }
              >
                <SelectTrigger aria-label="Estado da demonstração CS2">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {(Object.keys(gameModeLabels) as GameMode[]).map((mode) => (
                    <SelectItem key={mode} value={mode}>
                      {gameModeLabels[mode]}
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
              {gameSession.mode === "waiting" && (
                <Button
                  variant="outline"
                  size="sm"
                  onClick={() => updateGameSession(() => menuTelemetry(Date.now()))}
                >
                  Dados do menu
                </Button>
              )}
              {gameSession.mode === "live" && (
                <>
                  <Button
                    variant="outline"
                    size="sm"
                    disabled={gameSession.bomb !== undefined}
                    onClick={() => updateGameSession((session) => plantBomb(session, Date.now()))}
                  >
                    <Bomb size={13} />
                    Plantar bomba
                  </Button>
                  <Button
                    variant="outline"
                    size="sm"
                    onClick={() =>
                      updateGameSession((session) => advanceRound(session, "CT", Date.now()))
                    }
                  >
                    Round CT
                  </Button>
                  <Button
                    variant="outline"
                    size="sm"
                    onClick={() =>
                      updateGameSession((session) => advanceRound(session, "TR", Date.now()))
                    }
                  >
                    Round TR
                  </Button>
                </>
              )}
            </div>
          ) : (
            <div className="simulator">
              <span className="sim-label">
                <FlaskConical size={12} />
                Simulação
              </span>
              <div className="sim-segments">
                {(["online", "offline", "starting"] as const).map((status) => (
                  <Button
                    variant="ghost"
                    className="sim-button"
                    key={status}
                    data-active={machine.status === status}
                    onClick={() => updateStatus(status)}
                  >
                    {statusLabels[status]}
                  </Button>
                ))}
              </div>
            </div>
          )}
        </footer>
      </main>
      <Sheet open={drawer} onOpenChange={setDrawer}>
        <SheetContent side="left">
          <div className="drawer-body">
            <div className="drawer-header">
              <div className="brand mb-7">
                <Link2 className="brand-icon" />
                Relay.
              </div>
              <SheetTitle>Suas máquinas</SheetTitle>
              <SheetDescription className="drawer-description">
                Na sua rede, ao seu alcance.
              </SheetDescription>
            </div>
            <div className="machine-list">
              {machines.map((m) => (
                <Button
                  key={m.id}
                  variant="machine"
                  data-active={m.id === selectedId}
                  onClick={() => {
                    setSelectedId(m.id);
                    setDrawer(false);
                  }}
                >
                  <Monitor size={20} />
                  <span className="machine-entry">
                    <strong>{m.name}</strong>
                    <small>{m.ip}</small>
                    <span className="block mt-2">
                      <Status status={m.status} />
                    </span>
                  </span>
                  {m.id === selectedId && <Check className="text-primary" />}
                </Button>
              ))}
            </div>
            <div className="drawer-bottom">
              <Button variant="outline" className="w-full" onClick={openPair}>
                <Plus />
                Adicionar máquina
              </Button>
              <p className="text-muted-foreground text-center text-[10px] mt-4">
                Conexões apenas na rede local
              </p>
            </div>
          </div>
        </SheetContent>
      </Sheet>
      <Dialog
        open={confirmation !== null}
        onOpenChange={(open) => {
          if (!open) setConfirmation(null);
        }}
      >
        <DialogContent>
          <DialogTitle>
            {confirmation === "shutdown" ? "Desligar computador?" : "Reiniciar computador?"}
          </DialogTitle>
          <DialogDescription>
            {confirmation === "shutdown"
              ? `${machine.name} será desligado. Salve os arquivos abertos antes de continuar.`
              : `${machine.name} será reiniciado e ficará indisponível por alguns instantes.`}
          </DialogDescription>
          <div className="modal-actions">
            <Button variant="outline" onClick={() => setConfirmation(null)}>
              Cancelar
            </Button>
            <Button
              variant={confirmation === "shutdown" ? "destructive" : "default"}
              onClick={() => {
                if (confirmation) executePower(confirmation);
              }}
            >
              <Power />
              {confirmation === "shutdown" ? "Confirmar desligamento" : "Confirmar reinício"}
            </Button>
          </div>
        </DialogContent>
      </Dialog>
      <Dialog
        open={modal !== null}
        onOpenChange={(open) => {
          if (!open) setModal(null);
        }}
      >
        <DialogContent>
          <DialogTitle>
            {modal === "settings"
              ? "Ajustes da máquina"
              : pairStep
                ? "Máquina encontrada"
                : "Adicionar máquina"}
          </DialogTitle>
          <DialogDescription>
            {modal === "settings"
              ? `${machine.name} · ${machine.mac}`
              : pairStep
                ? "Confira as informações recebidas do agente desktop."
                : "Pareamento por QR Code · simulação"}
          </DialogDescription>
          {modal === "pair" && !pairStep ? (
            <>
              <div className="scan-area">
                <div className="scan-frame">
                  <QrCode />
                  <span className="scan-line" />
                </div>
              </div>
              <Button onClick={() => setPairStep(true)}>
                <QrCode />
                Simular leitura do QR Code
              </Button>
            </>
          ) : (
            <form
              className="modal-form"
              onSubmit={(e) => {
                e.preventDefault();
                if (modal === "settings") saveIp();
                else addMachine();
              }}
            >
              {modal === "pair" && (
                <label>
                  Nome da máquina
                  <input value={name} onChange={(e) => setName(e.target.value)} />
                </label>
              )}
              <label>
                Endereço IP
                <input
                  aria-label="Endereço IP"
                  value={ip}
                  onChange={(e) => setIp(e.target.value)}
                  placeholder="192.168.1.104"
                  inputMode="decimal"
                />
              </label>
              {modal === "pair" && (
                <div className="flex justify-between text-xs text-muted-foreground">
                  <span>Porta: 8765</span>
                  <span>MAC: D8:5E:D3:42:18:AD</span>
                </div>
              )}
              {formError && (
                <p className="text-destructive text-xs" role="alert">
                  {formError}
                </p>
              )}
              <div className="modal-actions">
                <Button type="button" variant="outline" onClick={() => setModal(null)}>
                  Cancelar
                </Button>
                <Button type="submit">
                  <Check />
                  {modal === "settings" ? "Salvar alterações" : "Conectar máquina"}
                </Button>
              </div>
            </form>
          )}
        </DialogContent>
      </Dialog>
      {message && (
        <div className="toast-note" role="status">
          {message}
        </div>
      )}
    </div>
  );
}
