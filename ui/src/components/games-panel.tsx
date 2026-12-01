import { Bomb, Crosshair, Gamepad2, Heart, Radio, Shield, Swords, Wallet } from "lucide-react";
import { bombAlert, gameModeLabels, type GameSession } from "@/lib/game-simulation";

export function GamesPanel({
  session,
  machineName,
  now,
}: {
  session: GameSession;
  machineName: string;
  now: number;
}) {
  const { mode, telemetry: data } = session;
  const bomb = session.bomb;
  const exploding = bomb?.status === "exploded" && mode === "live" && now - bomb.detonatesAt < 1600;
  const age =
    session.receivedAt === undefined
      ? null
      : Math.max(0, Math.floor((now - session.receivedAt) / 1000));
  const hasMatch = data.map !== undefined || data.ct !== undefined || data.tr !== undefined;
  const stats = [
    ["Abates", data.player?.kills],
    ["Mortes", data.player?.deaths],
    ["Assistências", data.player?.assists],
  ] as const;
  return (
    <section className="games-panel" data-state={mode} aria-label="Counter-Strike 2">
      <header className="games-heading">
        <div className="game-identity">
          <Crosshair />
          <h2>
            Counter-Strike <span>2</span>
          </h2>
        </div>
        <span className="game-status" role="status">
          <span className="status-dot" />
          {gameModeLabels[mode]}
        </span>
      </header>
      {mode === "stale" && (
        <div className="game-notice">
          <Radio size={14} />
          Dados desatualizados ·{" "}
          {age === null ? "Nenhuma atualização recebida" : `Última atualização há ${age} s`}
        </div>
      )}
      {hasMatch ? (
        <>
          <div className="game-match-meta">
            <span>{data.map ?? "Mapa não recebido"}</span>
            <span>
              {mode === "ended"
                ? "Resumo da última partida"
                : data.round === undefined
                  ? "Round não recebido"
                  : `Round ${data.round}`}
            </span>
            <span className="game-phase" key={data.phase}>
              {data.phase ?? "Fase não recebida"}
            </span>
          </div>
          <div className="game-match-layout">
            <div
              className="game-scoreboard"
              data-bomb={bomb !== undefined}
              aria-label={`Placar CT ${data.ct ?? "não recebido"} × ${data.tr ?? "não recebido"} TR`}
            >
              <div className="game-side" data-side="CT">
                <div className="game-side-label">
                  <Shield />
                  CT<span>Contraterroristas</span>
                </div>
                <strong key={data.ct}>{data.ct ?? "—"}</strong>
              </div>
              {bomb ? (
                <div
                  className="game-bomb"
                  data-alert={bombAlert(bomb.remainingSeconds)}
                  data-status={bomb.status}
                  data-paused={mode !== "live"}
                  aria-label={`Bomba: ${bomb.status === "exploded" ? "explodiu" : `${bomb.remainingSeconds} segundos${mode !== "live" ? ", última leitura" : ""}`}`}
                >
                  <Bomb className="game-bomb-icon" aria-hidden="true" />
                  <strong className="game-bomb-time">
                    00:{String(bomb.remainingSeconds).padStart(2, "0")}
                  </strong>
                  <span className="game-bomb-label" role="status">
                    {bomb.status === "exploded"
                      ? "Bomba explodiu"
                      : mode !== "live"
                        ? "Última leitura"
                        : "Bomba plantada"}
                  </span>
                  {exploding && (
                    <svg
                      key={bomb.plantedAt}
                      className="game-bomb-explosion"
                      viewBox="0 0 200 200"
                      aria-hidden="true"
                    >
                      <circle className="bomb-shockwave" cx="100" cy="100" r="35" />
                      <path
                        className="bomb-burst"
                        d="M100 35 111 76 146 51 127 88 169 100 128 111 147 149 110 125 100 166 89 125 52 149 74 111 32 100 74 89 53 51 89 76Z"
                      />
                      <path
                        className="bomb-sparks"
                        d="M100 12v18 M100 170v18 M12 100h18 M170 100h18 M37 37l13 13 M150 150l13 13 M37 163l13-13 M150 50l13-13"
                      />
                    </svg>
                  )}
                </div>
              ) : (
                <span className="game-score-divider">×</span>
              )}
              <div className="game-side" data-side="TR">
                <div className="game-side-label">
                  <Swords />
                  TR<span>Terroristas</span>
                </div>
                <strong key={data.tr}>{data.tr ?? "—"}</strong>
              </div>
            </div>
            <div className="game-player">
              <h3>
                <Crosshair size={14} />
                Jogador local
              </h3>
              <dl className="game-kda">
                {stats.map(([label, value]) => (
                  <div key={label}>
                    <dt>{label}</dt>
                    <dd>{value ?? "—"}</dd>
                  </div>
                ))}
              </dl>
              <dl className="game-details">
                <div>
                  <dt>
                    <Heart size={13} />
                    Vida
                  </dt>
                  <dd>{data.player?.health ?? "—"}</dd>
                </div>
                <div>
                  <dt>
                    <Shield size={13} />
                    Colete
                  </dt>
                  <dd>{data.player?.armor ?? "—"}</dd>
                </div>
                <div>
                  <dt>
                    <Wallet size={13} />
                    Dinheiro
                  </dt>
                  <dd>
                    {data.player?.money === undefined
                      ? "—"
                      : `$ ${data.player.money.toLocaleString("pt-BR")}`}
                  </dd>
                </div>
              </dl>
            </div>
          </div>
          <div className="game-round-history">
            <div className="game-history-heading">
              <h3>Rounds observados</h3>
              <span>
                <i data-side="CT" />
                CT
                <i data-side="TR" />
                TR
                <i />
                Sem dados
              </span>
            </div>
            <ol aria-label="Resultados dos rounds">
              {(data.rounds ?? []).map((winner, index) => (
                <li
                  key={index}
                  data-side={winner ?? "unknown"}
                  title={`Round ${index + 1}: ${winner ?? "sem dados"}`}
                  aria-label={`Round ${index + 1}: ${winner ?? "sem dados"}`}
                >
                  <small>{String(index + 1).padStart(2, "0")}</small>
                  <b>{winner ?? "—"}</b>
                </li>
              ))}
              {mode !== "ended" && data.round !== undefined && (
                <li className="game-current-round" aria-label={`Round ${data.round} atual`}>
                  <small>{String(data.round).padStart(2, "0")}</small>
                  <Crosshair size={14} />
                </li>
              )}
            </ol>
            {!data.rounds?.length && <p>Histórico ainda não recebido.</p>}
          </div>
        </>
      ) : (
        <div className="game-waiting">
          <Gamepad2 />
          <h3>
            {mode === "waiting"
              ? "Aguardando CS2"
              : mode === "ended"
                ? "Partida encerrada"
                : "Sem dados de partida"}
          </h3>
          <p>{machineName}</p>
          <span>
            {data.player
              ? "Jogador no menu · aguardando mapa e placar."
              : mode === "waiting"
                ? "Esperando os primeiros dados da partida."
                : "Nenhum mapa ou placar foi recebido."}
          </span>
          {data.player && (
            <dl className="game-kda">
              {stats.map(([label, value]) => (
                <div key={label}>
                  <dt>{label}</dt>
                  <dd>{value ?? "—"}</dd>
                </div>
              ))}
            </dl>
          )}
        </div>
      )}
      <div className="game-source">
        <span>{machineName}</span>
        <span>CS2 GSI · Prévia simulada</span>
      </div>
    </section>
  );
}
