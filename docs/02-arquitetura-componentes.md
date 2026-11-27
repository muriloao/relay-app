# 02 — Arquitetura de Componentes

## Visão Estrutural
O sistema é dividido em três camadas principais que operam exclusivamente na rede local (**Wi-Fi/LAN**), sem dependência de serviços em nuvem ou descoberta automática:

1. **App Mobile/Tablet (Flutter):** Cliente visual e de controle em orientação paisagem na mão do usuário.
2. **Camada de Wake-on-LAN (Rede Local / UDP):** Canal independente para acordar a máquina quando o agente ainda está offline.
3. **Agente Desktop (Go):** Daemon em segundo plano iniciado **junto com a sessão do usuário** no **Windows** e no **macOS**, acompanhado de uma **CLI** para controle e pareamento via terminal, expondo na **mesma porta** uma **API LAN via WebSocket** e uma **API Admin via HTTP** isoladas por interface/origem.

### Diagrama de Componentes

    +-----------------------------------+
    |        App Mobile (Flutter)       |
    |  - Paisagem + Swipe (2 telas)     |
    |  - Drawer de Máquinas & QR Code   |
    |  - Controles (Mídia & Energia)    |
    |  - Emissor Wake-on-LAN (UDP)      |
    +-----------------+-----------------+
                      |
           +----------+----------+
           | (1) Máquina Offline | (2) Máquina Online (LAN / WebSocket + Token)
           v                     v
    [ Pacote Mágico WoL ]   +-------------------------------------------+
           |                |     Agente Desktop (Go — Mesma Porta)     |
           +--------------->|                                           |
                            |  +-------------------------------------+  |
                            |  |  Interface LAN (WebSocket)          |  |
                            |  |  - Stream CPU, RAM, Rede & Mídia    |  |
                            |  |  - Comandos de Mídia & Energia      |  |
                            |  +------------------+------------------+  |
                            |                     |                     |
                            |  +------------------v------------------+  |
                            |  |      Núcleo / Core do Agente        |  |
                            |  |  - Coletor de Métricas              |  |
                            |  |  - Adapters SO (Windows / macOS)    |  |
                            |  |  - Gestão de Tokens & Pareamento    |  |
                            |  +------------------+------------------+  |
                            |                     |                     |
                            |  +------------------v------------------+  |
                            |  |  Interface Admin (HTTP / Localhost) |  |
                            |  |  - Status & geração de QR Code      |  |
                            |  |  - Tokens & configurações locais    |  |
                            |  |  - [Futuro] Hotkeys & Frontend     |  |
                            |  +------------------+------------------+  |
                            +---------------------|---------------------+
                                                  |
                                +-----------------+-----------------+
                                |                                   |
                                v                                   v
                       [ CLI no Terminal ]               [ Futuro Frontend ]
                       - Parear (QR Code)                - Web ou Desktop
                       - Status / Controle               - Gestão & Hotkeys

---

## 1. App Mobile / Tablet (Flutter)
Responsável pela experiência de painel de controle em paisagem, persistência local dos perfis de máquinas e comunicação direta via WebSocket na LAN. O app segue **Clean Architecture**, organizado por funcionalidade e com dependências apontando para o domínio.

### Arquitetura Interna do App

Cada funcionalidade relevante é organizada em camadas próprias, mantendo responsabilidades específicas:

```text
app/lib/
├── app/                         # Raiz visual e tema
├── core/
│   └── di/                      # Composição e registro de dependências
├── router/                      # Rotas declarativas do app
└── features/
    ├── agent/
    │   ├── domain/              # Snapshot e contrato AgentGateway
    │   └── data/                # Data source WebSocket do daemon Go
    ├── machines/
    │   ├── domain/              # Entidade, contrato e casos de uso
    │   ├── data/                # Repositório, Hive e armazenamento seguro
    │   └── presentation/        # Páginas, Cubit e estado
    ├── pairing/
        ├── domain/              # Payload validado do QR
        └── presentation/        # Scanner e revisão do pareamento
    └── system_health/
        ├── domain/              # Informações e saúde da máquina
        ├── data/                # Modelo do evento system_info_update
        └── presentation/        # Resumo do sistema e armazenamento
```

**Regras de dependência:**

- `domain` contém entidades, contratos de repositório e casos de uso; não importa Flutter, plugins ou implementações de dados.
- `data` implementa os contratos do domínio e contém modelos de serialização, data sources e integrações externas.
- `presentation` contém páginas, estados e Cubits; chama casos de uso e observa contratos, sem acessar Hive, armazenamento seguro ou sockets diretamente.
- A composição (`app/` e `core/di/`) instancia as implementações e as injeta por interfaces. Regras de negócio permanecem independentes de detalhes de armazenamento e comunicação.
- Novas funcionalidades devem seguir `features/<funcionalidade>/{domain,data,presentation}/`, adicionando somente as camadas necessárias para aquele caso.

### Bibliotecas e Responsabilidades

| Contexto | Biblioteca / componente | Responsabilidade |
|---|---|---|
| Estado | `flutter_bloc` | Cubits/Blocs e estados de apresentação. |
| Persistência | `hive` e `hive_flutter` | Perfis das máquinas no dispositivo. |
| Credenciais | `flutter_secure_storage` | Token separado do perfil, no armazenamento seguro do sistema. |
| HTTP | `dio` | Cliente compartilhado registrado para endpoints HTTP; ainda não há chamadas HTTP do app ao agente. |
| Navegação | `go_router` | Rotas de máquinas, scanner e revisão do pareamento. |
| Injeção | `get_it` | Composição de data sources, repositórios, casos de uso, gateway, Cubits e roteador. |
| Tempo real | WebSocket (`dart:io`) | Protocolo atualmente utilizado para autenticar e receber eventos do agente. |

**Toolchain do app:** Flutter **3.50.0+** e Dart **3.14.0+**. As restrições de pacotes ficam em `app/pubspec.yaml` e as versões efetivamente resolvidas são registradas em `app/pubspec.lock` (`flutter_bloc` 9.1.2, `hive` 2.2.3, `hive_flutter` 1.1.0, `dio` 5.11.1, `go_router` 18.1.4 e `get_it` 9.3.0).

Perfis criados por versões anteriores em `shared_preferences` são migrados para Hive na primeira inicialização. Essa dependência fica apenas para leitura e migração dos dados antigos.

### Estado Atual do App

- Implementado: leitura e validação do QR, revisão do nome/IP, persistência do perfil, armazenamento seguro do token e tentativa de autenticação WebSocket.
- O estado de conexão é publicado pelo gateway do agente e refletido na interface pelo `MachineCubit`.
- O data source decodifica mensagens de métricas, informações do sistema e mídia; a visão geral exibe desempenho e saúde da máquina, e a aba de mídia apresenta os controles e metadados recebidos.
- Dio está configurado para uso compartilhado, mas não é usado para o protocolo atual: o agente expõe WebSocket para a comunicação do app, e sua API Admin HTTP é local à máquina desktop.

### Subcomponentes Internos
- **Gerenciador de Pareamento e Perfil:**
  - Lê o QR Code exibido no terminal do agente a partir do menu lateral (*Adicionar máquina*) e extrai os 5 campos definidos (**IP**, **porta**, **MAC address**, **token de pareamento** e **nome da máquina**).
  - Permite revisar nome/IP, salva o perfil em Hive e guarda o token no armazenamento seguro do sistema. A conexão autenticada é tentada após a gravação local; falhas de conexão não descartam o perfil.
  - Permite editar o IP salvo pelo menu de máquinas. O perfil é persistido com o mesmo identificador e token; se for a máquina selecionada, o app desconecta e tenta autenticar novamente no endereço atualizado.
- **Módulo Wake-on-LAN (WoL):**
  - Monta e dispara o pacote mágico UDP diretamente para o endereço MAC salvo na mesma rede local, operando de forma totalmente independente do agente desktop.
- **Cliente WebSocket LAN:**
  - Abre e mantém a conexão WebSocket (`ws://`) com a **API LAN** na porta configurada, autenticando com o token pareado.
  - Recebe o fluxo contínuo de métricas (**CPU, RAM, rede** a cada 1 segundo com cliente conectado) e estado de mídia, envia comandos (**play/pause**, **faixa**, **volume**, **desligar**, **bloquear**, **reiniciar**) e gerencia a máquina de estados da tela (*Desligada/Offline*, *Inicializando*, *Online*, *Indisponível/Erro*).
  - Recebe informações de saúde do agente ao conectar e a cada minuto: versão do sistema, arquitetura, tempo ligado, processador, núcleos, RAM total, espaço por volume e sensores opcionais de temperatura/bateria.
- **Camada de Interface (Paisagem + Swipe + Drawer):**
  - Menu lateral com lista de máquinas e botão inferior para adicionar máquina via QR Code.
  - Navegação por swipe entre **Tela 1** (Energia, WoL e Métricas) e **Tela 2** (Controle de Mídia), com confirmação preventiva antes de desligar e reiniciar.

---

## 2. Agente Desktop (Daemon em Go — Windows e macOS)
É o serviço principal iniciado **automaticamente junto com a sessão do usuário** e mantido em execução em segundo plano no **Windows** e no **macOS**. Rodar na sessão do usuário garante acesso às APIs de mídia/áudio da sessão ativa, bloqueio de tela e futura gestão de *hotkeys*.

### Subcomponentes Internos (Núcleo / Core)
- **Coletor de Métricas:**
  - Lê periodicamente uso de **CPU**, consumo de **RAM** e tráfego de **rede** (a cada 1 segundo quando há cliente conectado), agregando todas as interfaces ativas exceto loopback.
  - Envia `metrics_error` com as fontes que falharem; a próxima atualização saudável envia `status: "ok"`. A primeira amostra após reconexão só estabelece a base dos contadores.
- **Informações e Saúde do Sistema:**
  - Envia `system_info_update` ao autenticar e a cada minuto, com estado (`ok`, `partial` ou `error`) e falhas por fonte. Temperatura e bateria são campos opcionais; armazenamento mostra o volume raiz no macOS e os volumes locais acessíveis no Windows.
- **Controlador de Mídia (Adapters por Plataforma):**
  - Isola a integração com o SO para comandos (`play_pause`, `next`, `previous`, `set_volume`, `toggle_mute`) e leitura do estado atual. No Windows usa a sessão GSMTC ativa e Core Audio; no macOS cobre inicialmente Apple Music e Spotify via AppleScript.
  - Publica `media_state` ao autenticar e quando o snapshot muda. `no_media` representa ausência normal de sessão compatível; `unavailable` indica falta de adaptador na plataforma.
- **Controlador de Energia (Adapters por Plataforma):**
  - Implementa **desligar**, **bloquear** e **reiniciar** com APIs nativas no Windows e automação do System Events no macOS. Suspensão não está implementada nesta etapa.
  - O agente envia `command_ack` somente depois que a chamada ao sistema retorna sucesso; em caso de falha de execução/permissão, envia `command_error`. O ACK confirma que o sistema aceitou o pedido, não que a transição já terminou.
  - “Ligar” não é comando do daemon: com o agente offline, o app envia WoL diretamente à máquina usando o MAC do perfil. No macOS, WoL para ligar de um desligamento completo não é garantido.
- **Autostart de Sessão (Adapters por Plataforma):**
  - Registra e gerencia a inicialização automática na sessão do usuário no **Windows** e no **macOS**.
- **Gerenciador de Identidade e Pareamento:**
  - Valida tokens de acesso recebidos pela **API LAN** e fornece/gerencia os dados para o fluxo de pareamento via QR Code exibido no terminal.

---

## 3. API LAN (WebSocket) e API Admin (HTTP) na Mesma Porta
O agente escuta em uma única porta configurada e separa o acesso conforme a interface/origem da conexão e o protocolo/rota:

### A. API LAN (WebSocket)
- **Protocolo:** WebSocket (`ws://`) sobre a porta configurada do agente.
- **Acesso:** Disponível na interface de rede local para o app Flutter na mesma rede, exigindo autenticação via **token de pareamento**.
- **Responsabilidades:**
  - Streaming contínuo de métricas (**CPU, RAM, rede** a cada 1 segundo com cliente conectado) e estado de mídia.
  - Em falha de coleta, envia `metrics_error` para o cliente identificar as fontes problemáticas; a coleta recuperada é sinalizada em `metrics_update`.
  - Envio de comandos de mídia e energia com retorno de confirmação/erro. Para energia, o ACK significa aceitação pelo SO; `command_error` reporta rejeições e erros de permissão.
  - Verificação de disponibilidade do agente após um disparo de WoL.

### B. API Admin (HTTP — Interface Localhost)
- **Protocolo:** HTTP na **mesma porta**, restrito a conexões originadas em `127.0.0.1` / `localhost` (interface loopback).
- **Acesso:** Bloqueado para clientes externos/LAN na camada de rede/interface e/ou middleware de origem local.
- **Responsabilidades no MVP:**
  - Consultar o estado atual do daemon e informações da máquina (nome, IP ativo, porta, MAC address).
  - Solicitar a geração/consulta de dados de pareamento para renderizar o **QR Code no terminal**.
  - Consultar ou revogar tokens pareados.
- **Evolução Pós-MVP:**
  - Atenderá diretamente um **frontend Web** ou **frontend Desktop** para gestão de configurações, monitoramento local e cadastro de *hotkeys* sem alterar o núcleo do agente.

---

## 4. CLI de Operação e Pareamento (Terminal)
Utilitário de linha de comando (compatível com **Windows** e **macOS**) que conversa com a **API Admin (HTTP em `localhost`)** para tarefas administrativas e pareamento:
- **Pareamento via QR Code:** Solicita os dados de conexão/pareamento à API Admin e desenha o **QR Code diretamente no terminal** contendo **IP**, **porta**, **MAC address**, **token de pareamento** e **nome da máquina**.
- **Operação e diagnóstico:** Permite verificar o status do daemon iniciado com a sessão ou acionar comandos administrativos locais sem deixar um terminal preso como processo obrigatório após o pareamento.

---

## 5. Camada de Wake-on-LAN (WoL)
- Fluxo direto entre o **app Flutter** e a interface de rede da máquina na mesma rede local.
- O app dispara o pacote mágico UDP utilizando o **MAC address** salvo via QR Code e monitora a abertura/resposta do **WebSocket da API LAN** para transicionar o estado de *Inicializando* para *Online*.
- O daemon não pode receber um comando de ligar enquanto está offline. No Windows, WoL depende de suporte e configuração de BIOS/UEFI e adaptador de rede. No macOS, o despertar de repouso depende do modelo/configuração; não prometer inicialização a partir do desligamento completo.
