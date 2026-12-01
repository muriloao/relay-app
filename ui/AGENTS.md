<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.

## What Lovable manages

Rules outside this block are the project's own. Change the pieces below in
Lovable, not by hand. With the [Lovable MCP](https://mcp.lovable.dev)
connected, `send_message` asks Lovable to do it; otherwise ask the user to
use the editor.

- **Database.** Do not add or edit `supabase/migrations/` or `drizzle/`.
  Ask Lovable to change the schema.
- **Generated files.** Do not edit a file whose header says it is automatically
  generated.
- **AI gateway.** Keep model calls on Lovable's gateway, and keep
  `LOVABLE_API_KEY` out of browser code.
- **Connectors.** Lovable provides native connectors. `list_connectors` shows
  which are enabled; `add_connector` only returns the dashboard link. When a
  connector is enabled, calls go through the connector gateway and need
  `LOVABLE_API_KEY`. When Lovable does not provide one, users can bring their
  own key and store it in Secrets.
- **Secrets.** Lovable manages them. Do not put secret values in the repo.
<!-- LOVABLE:END -->

## Application rules
- Keep the remote-control prototype browser-only with in-memory simulation state; it must not send real power commands or imply an actual LAN connection.
- Keep machine state and power transitions in the shared simulation module so confirmation rules can be tested independently of presentation.
- Keep all control views inside the home route with shared machine selection and sequential horizontal touch navigation; they belong to the same control session.
- Define visual roles and responsive layouts in the global design system and expose action styles through Button variants for consistent touch targets.
- Scope landscape command-focused chrome to the active deck view through its data attribute; other control views retain their existing layout.
- Keep shortcut configuration per machine in home-session memory and shortcut validation/simulation in a browser-safe shared module; never execute configured PC commands, launch apps, or open URLs from this prototype.

- Keep optional CS2 telemetry and demo transitions in a browser-safe shared simulation module, with separate in-memory sessions per machine; stale and ended views retain received values without claiming a real GSI connection.
- Keep bomb deadlines, alert thresholds and detonation transitions in the shared game simulation; advance every machine session with the home clock so tab changes cannot reset timers, while interrupted telemetry cannot fabricate explosions.
