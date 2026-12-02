<!-- Explica como instalar, atualizar e recuperar a configuração de um Mac com o m-config. -->
# m-config · dotfiles para macOS

O m-config configura um Mac pelo Terminal. Ele oferece os aplicativos do Brewfile, conecta arquivos de configuração com GNU Stow e pede confirmação para cada grupo de preferências. Você pode configurar todo o ambiente ou escolher só as partes que usa.

## Instalar

Abra o Terminal como seu usuário normal. Se o Mac pedir os Xcode Command Line Tools ao clonar o repositório, aceite a instalação e repita o comando.

```sh
git clone https://github.com/m-software-engineering/dotfiles.git "$HOME/dotfiles"
cd "$HOME/dotfiles"
./install.sh --plan
./install.sh
```

`--plan` mostra as etapas sem gravar preferências, baixar pacotes ou solicitar credenciais. Na instalação guiada, pressione Enter para pular uma etapa opcional. O resumo identifica o que falhou e como tentar de novo. O código do instalador e os arquivos aplicados vêm do mesmo checkout. Para executar a versão de outro checkout compatível, veja `./install.sh --help`.

O antigo instalador em `bash-scripts` foi incorporado aqui. Se você já usa estes dotfiles, entre **no checkout apontado pelos seus links atuais** e atualize a partir dele. Confira o destino com `ls -l ~/.zshrc ~/.gitconfig`.

```sh
cd "$HOME/dotfiles"
git pull --ff-only
./install.sh --plan
./install.sh
```

## Aplicativos e runtimes

O [Brewfile](homebrew/.config/homebrew/Brewfile) é a lista atual. Para conferir o que ele seleciona para o seu Mac:

```sh
brew bundle list --file Brewfile
```

- Grok Build desktop e CLI, Vorssaint, Handy, Fastfetch e VSCodium estão no bundle. Safari é o navegador principal e Chrome fica disponível como secundário.
- LM Studio é selecionado em Apple Silicon. O Brewfile seleciona OpenCode V2 e mantém a CLI Grok Build sob gestão do Homebrew.
- O instalador oferece Node LTS com mise. Para Rust, oferece a toolchain estável, Cargo, Clippy, rustfmt, rust-analyzer e rust-src, preservando a toolchain padrão existente. O Brewfile inclui rustup, CMake e pkgconf. Abra um terminal novo após o Stow e confira com `rustc --version` e `cargo --version`.
- A ativação opcional de ai-memory pode configurar MCP, hooks, skills e serviço do usuário. O instalador só oferece Codex e OpenCode elegíveis e pula configurações ligadas por symlink. Use `type -a ai-memory` para encontrar cópias antigas que estejam à frente no PATH. [Setup do ai-memory](https://github.com/akitaonrails/ai-memory/blob/main/docs/install.md#homebrew-macos-and-linux)
- A manutenção do Homebrew é opcional e pode atualizar fórmulas e casks já instalados além dos registrados no Brewfile. Para ver o que o agendamento executaria, use `~/.config/homebrew/homebrew-maintenance.sh --dry-run`. As execuções reais registram em `~/Library/Logs/m-software-engineering/homebrew-maintenance.log`.

## Preferências e aparência

O instalador pergunta separadamente sobre cada item. Da raiz do checkout, rode o comando com `--dry-run` para inspecionar as operações. Remova a opção para aplicar apenas aquele perfil.

| Comando | O que configura |
| --- | --- |
| `scripts/scripts/macos-appearance.sh --dry-run` | Modo escuro fixo, acento vermelho, seleção `#fb4934`, cantos mais agudos, barras de rolagem, Dock com ampliação 128 e Finder em lista com extensões, caminho e status visíveis |
| `scripts/scripts/macos-workspace.sh --dry-run` | Abas no Finder, pesquisa na pasta atual, avisos de extensão e da Lixeira, comportamento do Dock e Stage Manager desativado |
| `scripts/scripts/macos-trackpad.sh --dry-run` | Gestos, arraste com três dedos, rolagem natural, Force Click e velocidade do ponteiro |
| `scripts/scripts/macos-typing.sh --dry-run` | Maiúsculas automáticas e ponto por espaço duplo |
| `scripts/scripts/macos-documents.sh --dry-run` | Salvamento local de documentos, metadados em volumes externos e capturas PNG |
| `scripts/scripts/macos-window-corners.sh --dry-run` | Somente o ajuste de cantos com `NSConvolutionOverride1 = 4` |
| `scripts/scripts/macos-set-default-apps.sh --dry-run` | Safari para web, Preview para PDF e WezTerm para scripts e executáveis. O macOS pode pedir confirmação ao aplicar. |

O WezTerm usa Gruvbox Dark com opacidade de 92%, desfoque 12 e a barra de abas sempre visível. Zsh, FZF, Delta, Codex CLI, OpenCode V2, Grok Build, VSCodium e Fastfetch usam a paleta nas opções que oferecem. O Grok Build desktop e o VSCodium usam a extensão `jdinhlife.gruvbox`. Os scripts `grok-build-install-extensions.sh` e `vscodium-install-extensions.sh` cuidam da instalação opcional.

O comando antigo `macos-performance-beauty.sh` chama somente o perfil de aparência. Para restaurar uma preferência, guarde o valor com `defaults read <domínio> <chave>` antes de alterá-la. Reaplique o valor anterior ou remova a chave se ela não existia. Para o arredondamento padrão do macOS, use `defaults delete -g NSConvolutionOverride1` e reabra os aplicativos. O papel de parede é oferecido separadamente e usa `images/images/cloud.jpg`.

## Navegadores

Siga o [guia do Safari](browser/browser/safari/SETUP.md) para importar os favoritos e ativar as extensões. A importação e o acesso concedido a extensões são confirmados no próprio Safari.

Para reexportar extensões do Chrome ou abrir suas páginas na Web Store, execute da raiz do checkout:

```sh
DOTFILES_DIR="$PWD" scripts/scripts/browser-export-extensions.sh
DOTFILES_DIR="$PWD" scripts/scripts/browser-install-extensions.sh
```

## Credenciais do Context7

O instalador solicita a chave com entrada oculta e a salva no Keychain com o serviço `com.m-software-engineering.m-config.api-key.context7` e a conta `api-key`. Reinicie Codex e OpenCode para usar a configuração nova. Para trocar a chave, execute o instalador e confirme a substituição.

Se você já tinha `~/.config/m-config/context7.env`, cadastre a chave no Keychain e teste o Context7 antes de remover seu arquivo antigo. O helper é recompilado quando a fonte muda. O macOS pode solicitar nova autorização para o executável atualizado. A chave continua no Keychain durante essa troca.

## Gerenciar um pacote ou recuperar um arquivo

`Stowfile` enumera os pacotes que o instalador conecta ao seu diretório pessoal. Para trabalhar em apenas um:

```sh
stow -n -v --target "$HOME" --ignore='\.DS_Store$' wezterm
stow --target "$HOME" --ignore='\.DS_Store$' wezterm
```

Para desfazer os links de um pacote, revise com `stow -n -D --target "$HOME" wezterm`, depois execute sem `-n`. Isso desfaz os links do pacote. Preferências escritas por `defaults` e aplicativos instalados pelo Homebrew têm seus próprios mecanismos de restauração.

Se o instalador encontrar arquivos conflitantes, ele os lista antes de pedir autorização. Em caso de substituição aprovada, o terminal mostra o diretório exclusivo em `~/.dotfiles-backup/` onde os originais ficam guardados. Se a operação falhar, o instalador restaura os originais quando o destino estiver livre. Quando houver um novo arquivo no lugar, compare as duas versões, desfaça o link apropriado e só então mova o original para um destino livre.

O SSH usa arquivos por host em `~/.ssh/config.d/`. Copie `example.conf` para um arquivo de host e selecione explicitamente a identidade.

## Limpeza opcional

Execute `scripts/scripts/macos-debloat.sh` como usuário normal. O menu mostra a prévia das categorias escolhidas antes de oferecer a aplicação. Use `--dry-run` para sair depois da prévia. A limpeza de desenvolvimento preserva os arquivos de distribuição do Xcode. Antigos backups iOS são opcionais, preservam a cópia mais recente de cada dispositivo e vão para a Lixeira. Esvaziar a Lixeira exige confirmação própria e apaga seu conteúdo existente de forma permanente. Quando selecionada com a limpeza de backups, essa etapa acontece antes de enviar os backups à Lixeira.

## Desenvolver e verificar

```sh
brew bundle --file tools/Brewfile
make check
```

O mesmo comando roda na [CI](.github/workflows/ci.yml). Para exercitar store, leitura e rotação de uma chave fictícia, rode `make check-keychain` em uma sessão de verificação. O teste cria e remove um chaveiro descartável. Para revisar o desenho interno, consulte [ARCHITECTURE.md](ARCHITECTURE.md).
