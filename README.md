<!-- Guia de instalação, atualização e recuperação do m-config em um Mac novo. -->
# m-config · dotfiles para macOS

Configure um Mac novo com seus aplicativos, ferramentas de desenvolvimento e preferências do macOS. O instalador mostra o que pode fazer e pede confirmação para cada etapa opcional. Você pode começar com poucos ajustes e voltar quando precisar de outros.

## Instalar em um Mac novo

**1. Abra o Terminal.** Pressione **⌘ Espaço**, digite **Terminal** e pressione Enter. Use sua conta normal. O instalador pede a senha de administrador quando uma etapa precisa dela.

**2. Baixe o repositório e veja a prévia.**

```sh
git clone https://github.com/m-software-engineering/dotfiles.git "$HOME/dotfiles"
cd "$HOME/dotfiles"
./install.sh --plan
```

Se o macOS pedir para instalar as **Ferramentas de Linha de Comando do Xcode** ao executar o Git, aceite, espere a instalação terminar e execute os comandos de novo. A prévia lista as etapas e os pacotes de configuração. Ela termina antes de instalar aplicativos ou gravar preferências.

**3. Inicie a instalação guiada.**

```sh
./install.sh
```

Quando aparecer `[y/N]`, digite **y** e pressione Enter para aceitar. Pressione **Enter** para pular uma etapa opcional. Se você quiser manter o visual e o comportamento de um Mac novo, pule os perfis de preferências do macOS e a troca de apps padrão.

## O que aceitar na instalação

| Quando o instalador perguntar sobre… | O que você está aceitando |
| --- | --- |
| **Homebrew e Brewfile** | O Homebrew gerencia apps e ferramentas. O [Brewfile](homebrew/.config/homebrew/Brewfile) inclui Git, Rex, VSCodium, Codex, OpenCode, Chrome, Docker Desktop e outros. Ao aceitar, você autoriza a instalação das dependências que faltam e a confiança na fórmula `anomalyco/tap/opencode-v2` e no cask `anomalyco/tap/hex`. O Homebrew pede a senha quando um app precisa dela. |
| **Oh My Zsh e plugins** | Prepara o shell usado pelo `.zshrc` deste repositório. Essa etapa instala o Oh My Zsh e os plugins que você aceitar. O Stow vincula o `.zshrc` mais adiante, depois que você aprovar a prévia. |
| **Node.js e Rust** | São escolhas separadas. O instalador oferece Node.js LTS com mise e Rust estável com Cargo e ferramentas de desenvolvimento. |
| **GNU Stow** | Cria links na sua pasta pessoal para as configurações do repositório. O instalador oferece o conjunto inteiro do [Stowfile](Stowfile) e mostra os caminhos antes de criar os links. Se já houver um arquivo no destino, leia a prévia antes de autorizar o backup. |
| **Context7, extensões e manutenção do Homebrew** | São etapas separadas. Você pode configurar a chave do Context7, instalar extensões do VSCodium e do Grok Build desktop ou carregar a manutenção diária do Homebrew. |
| **Preferências do macOS e apps padrão** | Cada perfil tem sua própria confirmação. A etapa de apps padrão oferece Safari para a web, Pré‑Visualização para PDFs e Rex para scripts de shell e executáveis Unix abertos pelo Finder. O macOS pode pedir confirmação. |

Se alguma etapa falhar, leia o resumo no fim da instalação. Ele indica o que falhou e como tentar de novo. Para retomar só a instalação dos aplicativos, use o comando do Brewfile no resumo. Para tentar outras etapas, rode `./install.sh` novamente.

### Se o Homebrew falhar

Se o Homebrew acabou de ser instalado e `brew` ainda não aparece no Terminal, siga as instruções de `brew shellenv` que o próprio Homebrew exibiu para o seu Mac.

Se o LibreOffice reportar um SHA-256 diferente do esperado, atualize os metadados do Homebrew e force um novo download com verificação. A instalação só será executada se o download passar na verificação.

```sh
brew update &&
  brew fetch --force --cask libreoffice &&
  brew install --cask libreoffice
```

Se o erro continuar, aguarde a correção do cask ou do arquivo publicado. Para instalar só os demais pacotes nesse meio-tempo, rode o comando abaixo na pasta do repositório.

```sh
HOMEBREW_BUNDLE_CASK_SKIP=libreoffice brew bundle --no-upgrade --file Brewfile
```

## Preferências do macOS

| Perfil | O que muda |
| --- | --- |
| [Aparência](scripts/scripts/macos-appearance.sh) | Modo escuro fixo, acento e seleção em vermelho, barras de rolagem ao rolar, Dock com ampliação e efeito **Escala** ao minimizar. O Finder usa a visualização por ícones e exibe extensões, barra de caminho, barra de status e caminho completo no título. Os ícones da mesa ficam ocultos e os widgets continuam visíveis. |
| [Espaço de trabalho](scripts/scripts/macos-workspace.sh) | Finder prefere abas e busca na pasta atual. O aviso de mudança de extensão é desativado e o de esvaziar a Lixeira fica ativo. O Dock se oculta automaticamente e aparece sem atraso. O Organizador Visual (Stage Manager) fica desativado. |
| [Trackpad](scripts/scripts/macos-trackpad.sh) | Configura os gestos, o arraste com três dedos, a rolagem natural, o Force Click e a velocidade do ponteiro. |
| [Digitação](scripts/scripts/macos-typing.sh) | Ativa maiúsculas automáticas e ponto ao pressionar espaço duas vezes. |
| [Documentos e capturas](scripts/scripts/macos-documents.sh) | Prefere salvar documentos novos localmente, evita arquivos `.DS_Store` em volumes de rede e USB e usa PNG com sombras nas capturas. A pasta de destino das capturas volta ao padrão. |

O perfil de Aparência usa os ajustes de animação e arredondamento existentes no macOS. Para conferir um perfil individualmente, rode o script com `--dry-run` na pasta do repositório. Por exemplo, `./scripts/scripts/macos-appearance.sh --dry-run`. Para aplicar o perfil escolhido, execute o mesmo comando sem `--dry-run`.

## Rex

- **Instalação.** O Brewfile instala o Rex para macOS 15 ou posterior pelo tap deste checkout. O cask em `Casks/rex.rb` fixa a versão do download oficial e verifica o SHA-256. O Homebrew clona o histórico Git do tap e lê a versão que já está no commit atual do checkout.
- **Aparência.** O instalador oferece o perfil `macos-rex-appearance.sh` separadamente. Abra ou reabra o Rex após aplicar o perfil. Em **Settings → Themes → Import Theme**, selecione `~/.config/rex/Gruvbox Dark` uma vez. Se você pulou o Stow, o mesmo arquivo fica em `rex/.config/rex/Gruvbox Dark` no checkout. O perfil define FiraCode Nerd Font a 13 pt, altura de linha de 108%, cursor de 700 ms, abas no topo e 8% de transparência. O espaçamento vertical de 11 pt e o desfoque de 25% da escala do Rex aproximam as medidas anteriores. A janela, as abas e a renderização seguem os controles do Rex.
- **Finder.** Ao aceitar a etapa de apps padrão, o instalador cria o **Rex Script Launcher** em `~/Applications`. Abra o Rex uma vez antes de configurar as associações. No primeiro uso do lançador, permita que ele controle o Rex se o macOS pedir. Cada arquivo com permissão de execução abre em uma sessão local na própria pasta. Para desfazer, selecione outro app em **Finder → Obter Informações → Abrir com → Alterar Tudo** para cada tipo.

## Depois de instalar

- **Terminal e Git.** Abra uma janela nova no Rex para carregar as configurações do shell. Confira o nome e o e-mail em [`git/.gitconfig`](git/.gitconfig) antes de fazer seu primeiro commit. O arquivo traz a identidade do autor do repositório e usa Delta para exibir diffs e VSCodium como editor.
- **Safari.** Se você usa iCloud, aguarde seus favoritos sincronizarem antes de importar o arquivo deste repositório. O [guia do Safari](browser/browser/safari/SETUP.md) mostra como importar favoritos e ativar extensões.
- **Papel de parede.** Se você vinculou o pacote `images`, abra **Ajustes do Sistema → Papel de Parede** e escolha uma imagem de `~/images`.
- **Context7.** Se você aceitou essa etapa, a chave digitada com entrada oculta fica nas Chaves do macOS (Keychain). Reabra Codex ou OpenCode para usar a integração. Para trocar a chave, rode o instalador novamente e confirme a substituição.

## Atualizar ou recuperar arquivos

Entre na pasta que seus links atuais apontam. Se tiver dúvida sobre o caminho, confira com `ls -l ~/.zshrc ~/.gitconfig`. Para quem usou o caminho deste guia:

```sh
cd "$HOME/dotfiles"
git pull --ff-only
./install.sh --plan
```

As atualizações dos arquivos vinculados chegam pelos próprios links. Execute `./install.sh` novamente quando quiser instalar novos pacotes ou reaplicar preferências.

**Se um arquivo foi substituído**, procure o caminho do backup na saída do instalador ou em `~/.dotfiles-backup/`. Confira o original e o arquivo atual. Desfaça o link do pacote correspondente antes de mover o original de volta para um destino livre.

<details>
<summary>Escolher ou desfazer os links de um pacote</summary>

Na pasta do repositório, com o GNU Stow instalado, use `-n` para visualizar. Este exemplo usa o pacote `rex`.

```sh
stow -n -v --target "$HOME" --ignore='\.DS_Store$' --ignore='\._[^/]+$' rex
stow -n -D --target "$HOME" --ignore='\.DS_Store$' --ignore='\._[^/]+$' rex
```

O primeiro comando mostra os links que seriam criados. O segundo mostra quais links seriam removidos. Execute a operação escolhida sem `-n` para aplicá-la. As preferências do macOS e os apps do Homebrew são gerenciados separadamente. Para recuperar uma preferência alterada por um perfil, registre o valor anterior com `defaults read <domínio> <chave>` antes de aplicar o perfil. Na restauração, reaplique o valor anterior ou remova a chave se ela estava ausente.

</details>

<details>
<summary>Outros ajustes e manutenção</summary>

- **Homebrew.** Para listar o bundle com o Homebrew instalado, rode `brew bundle list --file Brewfile` na pasta do repositório. O pacote `homebrew` do Stow inclui o arquivo de agendamento em `~/Library/LaunchAgents`. O instalador pede confirmação antes de carregá-lo na sessão atual. A manutenção pode atualizar fórmulas e apps além dos registrados no Brewfile. Use `~/.config/homebrew/homebrew-maintenance.sh --dry-run` para ver as ações. O log fica em `~/Library/Logs/m-software-engineering/homebrew-maintenance.log`.
- **Chrome.** Na pasta do repositório, use `DOTFILES_DIR="$PWD" scripts/scripts/browser-export-extensions.sh` para exportar o inventário ou `DOTFILES_DIR="$PWD" scripts/scripts/browser-install-extensions.sh` para abrir as páginas na Chrome Web Store.
- **SSH.** Use `~/.ssh/config.d/example.conf` como modelo para criar um arquivo `.conf` por host e escolher a identidade.
- **Context7 em instalações antigas.** Se você usava `~/.config/m-config/context7.env`, cadastre a chave no Keychain e teste a integração antes de remover esse arquivo.
- **Limpeza de armazenamento.** Rode `./scripts/scripts/macos-debloat.sh --dry-run` para ver as categorias e a prévia. A execução sem `--dry-run` pede confirmação antes de aplicar. Backups antigos de iOS vão para a Lixeira e a cópia mais recente de cada dispositivo é mantida. Esvaziar a Lixeira exige confirmação própria e apaga permanentemente o conteúdo que já estava nela.

</details>

## Para quem desenvolve o m-config

```sh
brew bundle --file tools/Brewfile
make check
```

A [integração contínua](.github/workflows/ci.yml) executa as mesmas verificações. `make check-keychain` testa o armazenamento, a leitura e a troca de uma chave fictícia em um chaveiro descartável. Consulte a [arquitetura](ARCHITECTURE.md) para entender o instalador, o Stow e os testes.
