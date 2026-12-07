<!-- Explica o fluxo interno do m-config e onde mudar, testar ou recuperar cada parte. -->
# Arquitetura do m-config

## Visão geral

O m-config reúne as decisões de configuração de um Mac. O **instalador** pergunta o que você quer aplicar. O **Homebrew** gerencia aplicativos e ferramentas. O **GNU Stow** cria links no seu diretório pessoal, apontando para arquivos que você pode revisar e versionar aqui. As **preferências do macOS** são mudanças no sistema e têm confirmações independentes. Você inicia tudo com `./install.sh`.

```mermaid
flowchart LR
    U["Você no Terminal"] --> I["./install.sh"]
    I --> B["Homebrew instala os pacotes"]
    I --> S["Stow conecta as configurações"]
    I --> M["macOS aplica preferências escolhidas"]
    I --> N["Swift usa APIs nativas"]
    B --> P["Aplicativos e ferramentas"]
    S --> H["Links no seu diretório pessoal"]
    M --> A["Finder, Dock e ajustes do Mac"]
    N --> K["Keychain e apps padrão"]
```

## Fluxo da instalação

A entrada pública resolve seu próprio caminho e executa `installer/m-config-install.sh` com o Bash do macOS. O instalador seleciona esse checkout por padrão. A opção `--dotfiles-dir` permite escolher ou clonar outro checkout e entrega a execução ao instalador da revisão escolhida. A validação usa o Git para aceitar clones e worktrees e recusar subpastas arbitrárias. O modo `--plan` termina antes das etapas que exigem Terminal interativo ou que aplicam mudanças.

```mermaid
flowchart TD
    Start["install.sh"] --> Preview{"Só prévia?"}
    Preview -->|Sim| Plan["Mostra etapas e pacotes"]
    Preview -->|Não| Checks["Valida Terminal, CLT e checkout"]
    Checks --> Brew["Oferece Homebrew, Oh My Zsh e Brewfile"]
    Brew --> Runtime["Oferece Node e Rust"]
    Runtime --> Stow["Mostra plano de links e eventuais conflitos"]
    Stow --> Agents["Oferece Context7 e manutenção"]
    Agents --> Profiles["Oferece preferências e apps padrão"]
    Profiles --> Editors["Oferece extensões e mostra guia do Safari"]
    Editors --> Summary["Resume falhas e informa o status de saída"]
```

| Caminho | Responsabilidade |
| --- | --- |
| `install.sh` | Entrada executável estável para uma versão do checkout |
| `installer/m-config-install.sh` | Fluxo, prompts, pré-requisitos, Homebrew, assistentes, extensões e resumo |
| `installer/lib/runtimes.sh` | Validação e provisionamento opcionais de Node e Rust |
| `installer/lib/stow.sh` | Pacotes permitidos, prévia, lock de aplicação, backup e restauração |
| `installer/lib/macos.sh` | Orquestra os perfis, o refresh compartilhado e as operações AppKit |
| `tools/` e `test/` | Verificação de desenvolvimento e testes com ambientes temporários |
| `Stowfile` | Lista dos diretórios autorizados a criar links no diretório pessoal |

Os passos independentes seguem após uma falha recuperável. Uma instalação com falhas retorna status diferente de zero e mostra o que fazer. Um pré-requisito que impede a execução é informado imediatamente. A confirmação de uma etapa vale somente para a mudança descrita naquele prompt.

## Como os arquivos chegam ao Mac

Cada diretório listado no `Stowfile` é um pacote. O conteúdo dele espelha caminhos relativos ao seu diretório pessoal. Por exemplo, `rex/.config/rex/Gruvbox Dark` vira `~/.config/rex/Gruvbox Dark`. A repetição em `scripts/scripts` e `browser/browser` indica primeiro o pacote e depois o nome do diretório de destino.

```mermaid
flowchart TD
    Manifest["Stowfile"] --> Dry["Stow: prévia"]
    Dry --> Approval{"O usuário aprovou o plano?"}
    Approval -->|Não| Keep["Mantém os arquivos atuais"]
    Approval -->|Sim| Lock["Obtém lock e confere a mesma prévia"]
    Lock --> Conflicts{"Há arquivos conflitantes?"}
    Conflicts -->|Sim| Backup["Guarda originais em backup único"]
    Conflicts -->|Não| Apply["Aplica os links com GNU Stow"]
    Backup --> Apply
    Backup -->|Falha| Restore["Restaura destinos livres e informa os caminhos restantes"]
    Apply -->|Falha após backup| Restore
    Apply -->|Sucesso| Ready["Configurações disponíveis pelo link"]
```

| Pacote | Conteúdo e destino |
| --- | --- |
| `browser` | Favoritos e guia do Safari, listas de extensões do Chrome em `~/browser` |
| `codex`, `opencode` | Configurações e instruções dos agentes, com Context7 apontando para o launcher comum |
| `fastfetch`, `rex`, `zsh` | Terminal, paleta, prompt e informações do sistema |
| `git`, `ssh` | Configuração do Git, ignore global em `~/.config/git/ignore`, e SSH com arquivos por host |
| `grok-build`, `vscodium` | Preferências do editor, tema e listas de extensões |
| `homebrew` | Brewfile, comando de manutenção e plist do LaunchAgent |
| `images` | Imagens em `~/images` para uso manual, incluindo os papéis de parede. |
| `scripts` | Wrappers Bash, biblioteca de preferências e os comandos Swift |

A raiz contém um link `Brewfile` para o manifesto do pacote `homebrew`. Isso permite usar `brew bundle` da raiz com a mesma fonte que o instalador lê. `Casks/rex.rb` fornece o cask do Rex pelo próprio checkout usado como tap. `tools/Brewfile` contém somente as dependências dos testes. `Casks/`, `installer/`, `tools/`, `test/` e `.github/` ficam no checkout.

## Swift e Bash

Bash coordena comandos que já existem, como `brew`, `stow`, `defaults`, `mise`, `rustup` e `launchctl`. Swift faz o trabalho que depende do macOS ou de decisões estruturadas sobre caminhos e datas.

| Arquivo em `scripts/scripts/` | Papel |
| --- | --- |
| `m-config-keychain.swift` | Guarda, verifica e consulta credenciais pela API Security |
| `macos-set-default-apps.swift` | Instala o lançador do Rex e aplica e verifica associações com AppKit e Uniform Type Identifiers |
| `rex-open-script.applescript` | Encaminha arquivos executáveis do Finder para sessões locais do Rex |
| `macos-rex-appearance.sh` | Aplica as preferências de aparência que o app Rex armazena no macOS |
| `macos-cleanup-files.swift` | Planeja e executa limpeza por categoria, valida caminhos e retém backups |
| `macos-appearance.sh`, `macos-workspace.sh`, `macos-trackpad.sh`, `macos-typing.sh`, `macos-documents.sh` | Contêm as preferências de cada grupo e delegam opções, escrita e saída à biblioteca `lib/macos-defaults.sh` |
| `macos-refresh-ui.sh`, `macos-performance-beauty.sh` | Refresh compartilhado e compatibilidade para o comando antigo de aparência |
| `macos-debloat.sh` | Menu e prévia de manutenção de armazenamento. Chama ferramentas como Homebrew e Time Machine e delega as listas de arquivos ao Swift. |
| `context7-mcp.sh` | Resolve o pacote MCP por Node e chama o helper de credenciais quando o consumidor está pronto |
| `browser-export-extensions.sh`, `browser-install-extensions.sh` | Exportam o inventário de extensões do Chrome e abrem os links aprovados para instalação manual |
| `vscodium-install-extensions.sh`, `grok-build-install-extensions.sh` | Sincronizam as listas dos editores reutilizando a mesma lógica de instalação |

Cada perfil de preferências oferece `--dry-run` e `--no-restart`. Durante a instalação guiada, aparência e workspace aplicam suas preferências com o refresh adiado. O instalador faz um único refresh após os grupos. O comando de limpeza de arquivos resolve caminhos conhecidos sem seguir ancestrais ligados, preserva arquivos de distribuição do Xcode e mantém o backup mais recente de cada dispositivo.

## Credenciais e manutenção

```mermaid
sequenceDiagram
    participant U as Usuário
    participant I as Instalador
    participant H as Helper Swift
    participant K as Keychain
    participant A as Codex ou OpenCode
    participant M as Context7 MCP
    U->>I: Digita a chave em prompt oculto
    I->>H: Envia a chave por stdin
    H->>K: Armazena item do Context7
    A->>H: Launcher resolve pacote e pede a chave
    H->>K: Consulta o item
    H->>M: Executa consumidor com a chave no ambiente dele
```

A chave fica no Keychain. As configurações dos agentes apontam para o launcher, e o helper troca seu processo pelo servidor com a variável necessária. Um checksum ao lado do executável identifica a fonte compilada. A recompilação usa um arquivo temporário, que só substitui o helper após o compilador terminar com sucesso. A autorização do Keychain pode precisar de confirmação depois de uma mudança de executável.

O LaunchAgent opcional executa `homebrew-maintenance.sh` no horário do plist. O script usa um lock de sistema por descritor, que é liberado quando termina. O arquivo de lock pode permanecer no disco sem significar que a rotina está ativa. A prévia imprime as ações sem criar o log, obter o lock ou chamar o Homebrew.

## Como verificar uma mudança

```mermaid
flowchart LR
    Change["Mudança no checkout"] --> Check["make check"]
    Check --> Shell["Sintaxe por arquivo, formato e ShellCheck"]
    Check --> Swift["Typecheck Swift e validação do plist"]
    Check --> Bats["Bats: mocks e integração com Git e Stow"]
    Check --> CI["Mesmo comando no GitHub Actions"]
    CI --> Key["Keychain descartável"]
```

- Para adicionar uma configuração, edite o pacote correspondente. Rode a prévia do Stow e os testes antes de aplicar.
- Para mudar uma preferência, altere só o perfil responsável e atualize a fixture dos comandos quando a alteração for intencional.
- Para mexer no instalador, cubra uma execução limpa, a repetição, a recusa e a falha recuperável. A integração cria um diretório pessoal temporário com espaços.
- Para testar o efeito visual, use um usuário de teste com sessão gráfica. A CI verifica comandos, compilação e caminhos que não alteram o desktop de um usuário real.

As configurações OpenCode `opencode/.config/opencode/opencode.json` e `opencode/.config/opencode/cli.json` preservam JSON estrito para os consumidores. A primeira contém integrações e opções compartilhadas do agente. A segunda define tema e aparência da CLI. Os demais arquivos de texto que aceitam comentários começam com uma linha que explica seu propósito. Imagens binárias e o link do Brewfile têm o propósito registrado nesta página.


| Arquivo sem sintaxe de comentário | Propósito |
| --- | --- |
| `Brewfile` | Link de conveniência para o manifesto de aplicativos na raiz |
| `opencode/.config/opencode/opencode.json` | Opções gerais do OpenCode e integração com o launcher do Context7 |
| `opencode/.config/opencode/cli.json` | Aparência escura e tema da CLI OpenCode V2 |
| `images/images/cloud.jpg` | Papel de parede disponível para escolha manual |
| `images/images/character-design-sheet.jpg` | Referência visual de design de personagem disponível em `~/images` |
| `images/images/gabriel-machado-tarsila-do-amaral.png` | Retrato ilustrado disponível para escolha manual |
| `images/images/m-software-engineering-logo.png` | Logo principal disponível para uso local |
| `images/images/m-software-engineering-logo-secondary.png` | Variação do logo principal |
| `images/images/modern-architecture-5120x5120-21287.jpg` | Alternativa de papel de parede de arquitetura |
| `images/images/silver-wolf-level-3840x2160-26448.png` | Alternativa de papel de parede Silver Wolf |
| `images/images/takanashi-hoshino-7680x4320-25273.jpg` | Alternativa de papel de parede Takanashi Hoshino |
| `images/images/the-shorekeeper-8k-7680x4320-26296.jpg` | Alternativa de papel de parede The Shorekeeper |
