# Relay — código-fonte completo

Pacote gerado em 2026-11-25 a partir do projeto no Lovable.

## O que tem aqui

- `src/` — todo o app (React + TanStack Start + Tailwind v4), incluindo os testes em `src/test/`
- `public/` — favicon e robots.txt
- `package.json`, `bun.lock`, `tsconfig.json`, `vite.config.ts`, `vitest.config.ts`, `eslint.config.js`, `.prettierrc` — configuração
- `AGENTS.md` — regras do projeto
- `src/assets/coast-album.png` — a imagem do álbum de mídia em PNG real

## Rodar localmente

Precisa do Node.js 20+ (ou Bun).

```sh
npm install     # ou: bun install
npm run dev     # abre em http://localhost:8080
npm run test    # roda os testes
npm run build   # build de produção
```

## Sobre a imagem do álbum

O app importa `src/assets/coast-album.png.asset.json`, um ponteiro que o Lovable
resolve para a imagem hospedada na plataforma. Fora do Lovable esse caminho
(`/__l5e/...`) não existe, então a imagem não aparece.

Para usar o PNG real que está no pacote, troque a linha 51 de
`src/routes/index.tsx`:

```ts
// de:
import album from "@/assets/coast-album.png.asset.json";
// para:
import album from "@/assets/coast-album.png";
```

E use `album` direto no `src` da tag de imagem, sem `album.url`.

## Banco de dados

Este app não usa banco de dados: todo o estado (máquinas, energia, métricas,
pareamento) é simulado em memória, em `src/lib/remote-simulation.ts`. Não há
dados para exportar.
