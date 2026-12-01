# Como rodar este pacote fora da Lovable

Este é o código-fonte completo do **Relay**, um protótipo de controle remoto em modo paisagem
(desempenho, energia, mídia, Stream Deck e telemetria simulada de CS2).

## O que está incluído

- `src/` — todo o código da aplicação (rotas, componentes, simulações e testes)
- `public/` — favicon e robots.txt
- Arquivos de configuração: `package.json`, `bun.lock`, `tsconfig.json`, `vite.config.ts`,
  `vitest.config.ts`, `eslint.config.js`, `.prettierrc`, `components.json`
- `AGENTS.md` — regras de arquitetura do projeto
- `roadmap.md` — histórico de entregas

## Como rodar localmente

Você precisa do Node.js 20+ (ou do Bun).

```sh
npm install
npm run dev
```

Ou, com Bun:

```sh
bun install
bun run dev
```

A aplicação sobe em `http://localhost:8080`.

Outros comandos úteis:

```sh
npm run build     # gera a versão de produção em dist/
npm test          # roda os testes (vitest)
npm run lint      # verifica o código
npm run format    # formata com prettier
```

## Sobre a imagem do álbum

O arquivo `src/assets/coast-album.png.asset.json` é um **ponteiro interno da Lovable**: a URL
`/__l5e/assets-v1/...` só funciona dentro do editor. Por isso este pacote traz também o arquivo
real `src/assets/coast-album.png`.

Para usar a imagem fora da Lovable, troque a importação em `src/components/stream-deck.tsx`
ou `src/routes/index.tsx` (onde a capa é usada) de:

```ts
import albumCover from "@/assets/coast-album.png.asset.json";
// ...
const coverUrl = albumCover.url;
```

para:

```ts
import coverUrl from "@/assets/coast-album.png";
```

O resto do código não muda.

## Banco de dados e integrações

O protótipo **não usa banco de dados nem chamadas externas**: todo o estado das máquinas,
atalhos e partidas de CS2 vive em memória no navegador. Nenhuma chave de API é necessária.
