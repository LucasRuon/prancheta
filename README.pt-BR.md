[English](README.md) | **Português**

<div align="center">

<img src="docs/images/pt-br/icone.png" width="128" alt="Ícone da Prancheta">

# Prancheta

**Tudo o que você copia fica guardado, a um atalho de distância.**

Um gerenciador de área de transferência para macOS, feito em Swift e SwiftUI.<br>
Leve, rápido e privado: seu histórico nunca sai do seu Mac.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple)
![Apple Silicon e Intel](https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-ff8a2a)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Versão 1.6.1](https://img.shields.io/badge/vers%C3%A3o-1.6.1-blue)

**[Site](https://lucasruon.github.io/prancheta/)** · **[Baixar](https://github.com/LucasRuon/prancheta/releases/latest)**

</div>

<br>

<img src="docs/images/pt-br/barra.png" alt="A barra da Prancheta aberta sobre a tela, com cards de textos, links, imagens e uma senha escondida">

## Por que a Prancheta

O macOS só lembra da **última** coisa que você copiou. A Prancheta lembra de **tudo**: o link de ontem, aquele trecho de código, o print da semana passada, a resposta pronta que você manda todo dia. Aperte <kbd>⇧</kbd><kbd>⌘</kbd><kbd>V</kbd> em qualquer app, escolha o item e ele é colado onde você está.

## Recursos

### 📋 Histórico de tudo
- **Textos, links, imagens e arquivos**, cada um num card com a cor e o ícone do app de onde veio
- **Prévia de links** com título e imagem no card. Com <kbd>Espaço</kbd>, você pode ler páginas, ver imagens e PDFs ou dar play em vídeos compatíveis sem sair da barra
- **Imagens do iPhone e iPad** pela Área de Transferência Universal
- **Formatação preservada**: cola com negrito, cores e fontes, ou sem formatação com <kbd>⇧</kbd><kbd>↩</kbd>

### 🔎 Busca que encontra
- **Dentro das imagens**: o texto dos prints é lido no próprio Mac (OCR) e aparece na busca
- **Filtros**: `app:slack`, `tipo:imagem`, `data:hoje`, `"frase exata"`, com sugestões enquanto você digita. As chaves em inglês (`type:image`, `date:today`) também funcionam, em qualquer idioma do app
- **Rápida de verdade**: entre 20 e 40 ms por letra digitada, mesmo com 15 mil itens no histórico

### 🔐 Privada por padrão
- **Histórico local**: o banco fica no seu Mac. Você controla os acessos à internet das prévias de links e do aviso de atualização
- **Histórico cifrado**: o conteúdo guardado é cifrado (AES-256) com uma chave nas Chaves do macOS; outro programa que copiar o banco não consegue ler
- **Dados sensíveis** (senhas, chaves de API, cartões, CPF e CNPJ, inclusive o alfanumérico) aparecem escondidos, podem se apagar sozinhos ou nem ser salvos
- **Ignora gerenciadores de senha** e os apps que você escolher
- **Some do compartilhamento de tela** de fábrica (dá para mostrar, se você quiser)
- **Limpa links de rastreio** (`utm_*`, `fbclid`, `gclid`…) e desembrulha links do Facebook, Instagram e Google

### 🗂 Organizada do seu jeito
- **Favoritos e pinboards** coloridos, com arrastar e soltar
- **Renomear e editar** qualquer item
- **Seleção múltipla**: <kbd>⌘</kbd>+clique soma ou tira um card, <kbd>⇧</kbd>+clique ou <kbd>⇧</kbd><kbd>←</kbd><kbd>→</kbd> seleciona um trecho, <kbd>⌘</kbd><kbd>A</kbd> seleciona tudo. Cole, copie, arraste, favorite, fixe ou exclua todos de uma vez; os textos saem na ordem em que você escolheu, um por linha
- **Pilha**: copie várias coisas e cole uma por vez, na ordem, com <kbd>⌘</kbd><kbd>V</kbd>
- **Pré-visualização** em tamanho grande com <kbd>Espaço</kbd>
- **Arrastar para outros apps**: links viram links, textos levam a formatação, imagens e arquivos soltam como arquivo (com o nome que você deu)

### 🔗 Integra com o Mac
- **Atalhos e Siri**: ações prontas no app Atalhos (e no Spotlight): *Obter Itens Recentes*, *Buscar na Prancheta* (com os mesmos filtros `app:`, `tipo:`, `data:`), *Copiar Item*, *Salvar Texto* e *Abrir o Histórico*. Cada item devolve texto, tipo, app de origem e data, e as imagens saem como PNG
- **Menu Serviços**: selecione um texto em qualquer app e escolha **Serviços → Salvar na Prancheta** para guardar no histórico sem mexer no que está copiado

### 💾 Leve no disco
- **Imagens em HEIC**: uns 80% menores que PNG, sem perda visível
- **Limite de espaço** e tempo de retenção configuráveis (favoritos e pinboards nunca são apagados)
- **Backup** em `.zip` para exportar e importar o histórico

## Atalhos

| Atalho | O que faz |
|---|---|
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>V</kbd> | Abre e fecha a barra (em qualquer app) |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>C</kbd> | Abre e fecha a Pilha |
| <kbd>←</kbd> <kbd>→</kbd> | Escolhe o item |
| <kbd>↩</kbd> | Cola no app em que você está |
| <kbd>⇧</kbd><kbd>↩</kbd> | Cola sem formatação |
| <kbd>⌘</kbd><kbd>1</kbd> … <kbd>⌘</kbd><kbd>9</kbd> | Cola direto um dos 9 primeiros itens |
| <kbd>Espaço</kbd> | Pré-visualização |
| <kbd>⌘</kbd><kbd>C</kbd> | Só copia, sem colar |
| <kbd>⇧</kbd><kbd>←</kbd> <kbd>⇧</kbd><kbd>→</kbd> | Estica a seleção para vários itens |
| <kbd>⌘</kbd><kbd>A</kbd> | Seleciona todos os itens da tela |
| <kbd>⌘</kbd><kbd>E</kbd> / <kbd>⌘</kbd><kbd>R</kbd> | Edita / renomeia |
| <kbd>⌫</kbd> | Exclui o item |
| <kbd>⌘</kbd><kbd>←</kbd> <kbd>⌘</kbd><kbd>→</kbd> | Troca de pinboard |
| <kbd>⌘</kbd><kbd>N</kbd> | Novo item de texto |
| <kbd>⌘</kbd><kbd>,</kbd> | Configurações |

Todos os atalhos podem ser mudados em **Configurações → Atalhos**.

## Instalação

### Pelo Terminal (recomendado)

Cole no Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | bash
```

Na primeira instalação, o [script](install.sh) baixa a última versão, confere o hash do arquivo e a assinatura da Prancheta, instala em **Aplicativos** e abre o app.

Para atualizar, repita o mesmo comando. Se a versão em **Aplicativos** for igual ou mais recente, o script avisa e encerra sem baixar o `.dmg` nem fechar o app. Se houver uma atualização, ele baixa e verifica o pacote, fecha a Prancheta, substitui a cópia instalada e abre o app de novo.

> Para forçar a instalação de uma versão específica, mesmo que seja igual ou anterior à instalada, use `curl -fsSL https://raw.githubusercontent.com/LucasRuon/prancheta/main/install.sh | PRANCHETA_VERSION=1.6.1 bash`.

### Pelo `.dmg`

1. Baixe o arquivo **`Prancheta-1.6.1.dmg`** na página de [Releases](../../releases)
2. Abra o `.dmg` e arraste a **Prancheta** para a pasta **Aplicativos**
3. Abra a Prancheta. A tela de boas-vindas guia o resto

<img src="docs/images/pt-br/boas-vindas.png" width="520" alt="Tela de boas-vindas: abrir com o atalho, permitir colar direto e abrir ao iniciar o Mac">

### Na primeira abertura

**Instalou pelo `.dmg`? O macOS pode bloquear o app.** A Prancheta ainda não passa pela notarização da Apple (que exige a conta paga de desenvolvedor), então na primeira vez o macOS avisa que não pode verificar o app. Quem instala pelo Terminal não vê esse aviso. Para liberar:

1. Tente abrir a Prancheta uma vez e feche o aviso
2. Vá em **Ajustes do Sistema → Privacidade e Segurança**
3. Role até o aviso sobre a Prancheta e clique em **Abrir Mesmo Assim**

> Prefere o Terminal? `xattr -dr com.apple.quarantine /Applications/Prancheta.app` faz o mesmo.

Os mesmos passos estão no site: <https://lucasruon.github.io/prancheta/>.

**Permissão de Acessibilidade.** Para colar direto no app em que você está, a Prancheta simula o <kbd>⌘</kbd><kbd>V</kbd>, e o macOS pede permissão para isso. Sem ela, o app funciona normalmente, mas só copia o item (você cola com <kbd>⌘</kbd><kbd>V</kbd>).

> **A permissão já está ligada e o app pede de novo?** O macOS amarra a permissão ao arquivo do app. Em versões assinadas sem certificado (ad-hoc), cada versão nova é "outro app": a chave em Ajustes continua ligada, mas vale para a versão antiga. A Prancheta reconhece isso, explica e, em **Corrigir e Permitir**, apaga a entrada antiga e pede a permissão de novo. As próximas releases são assinadas sempre com o mesmo certificado, e a permissão passa a se manter entre versões (a primeira atualização para essa assinatura ainda pede uma vez).

> **Escolha "Substituir".** Se o macOS perguntar o que fazer porque já existe uma Prancheta em Aplicativos, escolha **Substituir** (com a Prancheta fechada). **Manter ambos** deixa duas cópias, e as duas disputam a área de transferência e o atalho. Se isso acontecer, a Prancheta avisa ao abrir e mostra onde está a outra cópia. Ela também avisa se for aberta de dentro do `.dmg`, sem arrastar para Aplicativos.

### Atualizando

Quando sai uma versão nova, a Prancheta avisa no menu da barra (**Baixar a Versão X…**). Também dá para conferir em **Configurações → Geral → Verificar Agora**. Para atualizar, saia da Prancheta (ícone na barra de menus → **Sair da Prancheta**), abra o `.dmg` novo e arraste para Aplicativos escolhendo **Substituir**. O histórico e as configurações continuam.

> **Na primeira atualização para a versão com assinatura fixa, o macOS pede acesso às Chaves uma última vez.** O histórico é cifrado com uma chave guardada nas Chaves, e o macOS confirma quando um app que ele ainda não conhece quer lê-la. Digite a senha do Mac e escolha **Permitir Sempre**. Daí em diante, as versões novas são assinadas sempre com o mesmo certificado, o macOS as reconhece como o mesmo app e não pergunta mais (o mesmo vale para a permissão de Acessibilidade).

## Privacidade

<img src="docs/images/pt-br/privacidade.png" width="420" align="right" alt="Configurações de privacidade">

- O histórico fica em `~/Library/Application Support/Prancheta`. O conteúdo de cada item (texto, nome, imagem, formatação, prévia do link e texto lido por OCR) é **cifrado com AES-256**, com uma chave que fica nas Chaves do macOS (item "Prancheta: chave do histórico"). Ficam abertos só os dados para ordenar e filtrar: data, tipo, app de origem, favorito e nomes dos pinboards
- **Não apague a chave nas Chaves**: sem ela, o histórico não pode ser lido. Se ela sumir, a Prancheta avisa e oferece começar um histórico novo (o antigo vai para o Lixo)
- A primeira abertura depois de atualizar para a versão com criptografia cifra o histórico que já existia (alguns segundos com 16 mil itens) e compacta o banco, para não sobrar o texto antigo no arquivo. Cópias feitas antes disso (Time Machine, por exemplo) continuam em texto puro
- O backup exportado (Configurações → Geral → Backup → Exportar Histórico…) **não** é cifrado: guarde-o em lugar seguro
- **Não volte para uma versão anterior** à criptografia: ela abre o banco, mas mostra e cola o conteúdo cifrado (`enc1:…`) em vez do texto. Nada se perde, e voltar para a versão nova resolve
- **Gerar Visualizações de Links** busca título e imagem ao copiar ou exibir um card. Desligar essa opção em Configurações → Privacidade também desativa a prévia interativa
- **Prévia interativa de links** é uma escolha separada. Na primeira prévia elegível, escolha **Ativar prévia interativa** ou **Só título e imagem**. Dá para alterar a escolha em Privacidade. Quando ativada, a página e recursos de terceiros podem receber uma visita ao abrir a prévia ou parar por meio segundo em outro link. A sessão é temporária e não usa o login do navegador
- A prévia interativa usa HTTPS na porta padrão. Links identificados como sensíveis, locais ou de uso único ficam de fora. Se um site exigir login ou impedir a exibição, use **Abrir no Navegador** para acessar o endereço original. Ao trocar de item ou fechar a prévia, a reprodução para
- O **aviso de versão nova** consulta o GitHub uma vez por dia e pode ser desligado em Configurações → Geral
- O OCR das imagens usa o Vision da Apple, **no próprio Mac**
- Para apagar tudo: saia do app e apague a pasta acima

<br clear="right">

## Perguntas frequentes

### Existe versão para Windows ou Linux?

Não. A Prancheta é só para macOS 14 ou mais novo; não há versão para Windows nem para Linux. Ela depende de recursos do macOS (AppKit, Acessibilidade, Vision e Chaves), então uma versão para outro sistema seria outro produto.

### Meu histórico sai do meu Mac?

Não. O histórico fica num banco local, cifrado com uma chave nas suas Chaves. A Prancheta só acessa a internet para as prévias de links e para a consulta diária de atualização, e você pode desligar as duas nas Configurações.

### Posso usar a Prancheta em inglês e em português?

Sim. Os filtros da busca aceitam chaves em inglês e em português (`type:image` e `tipo:imagem` fazem a mesma coisa), em qualquer idioma do app.

## Para desenvolvedores

Leia o [guia de contribuição](CONTRIBUTING.md) para as regras de idioma e verificações de desenvolvimento.

**Requisitos:** Xcode 26 ou mais novo (Swift 6.2), macOS 14+.

```bash
git clone https://github.com/LucasRuon/prancheta.git
cd prancheta
open Prancheta.xcodeproj        # e ⌘R no Xcode
```

| Comando | O que faz |
|---|---|
| `./Tests/run.sh` | Roda os testes da lógica (detector de dados sensíveis, limpeza de links, filtros da busca, criptografia, segurança de links e backups) |
| `zsh Tools/LinkPreview/run.zsh --test` | Testa a prévia interativa com dados em memória. Sem `--test`, abre a barra de exemplos para [verificação no Mac](Tools/LinkPreview/RESULTS.md) |
| `./scripts/build-dmg.sh` | Compila em Release e gera `dist/Prancheta-<versão>.dmg` |
| `./scripts/create-certificate.sh` | Cria, uma vez, o certificado autoassinado "Prancheta Code Signing" que o `build-dmg.sh` usa para assinar sempre com a mesma identidade (mantém a permissão de Acessibilidade entre versões) |
| `swift Tools/make-icon.swift <pasta>` | Redesenha o ícone do app |
| `swift Tools/make-dmg-background.swift <pasta>` | Redesenha o fundo da janela do `.dmg` (o `build-dmg.sh` já faz isso) |
| `python3 Tools/generate-test-history.py <saida.zip> [quantidade]` | Gera um backup falso com muitos itens, para testar desempenho |
| `python3 Tools/demo-history.py <saida.zip> <imagem.heic> <previa-link.heic>` | Gera um backup de demonstração com exemplos neutros, para as imagens do README |
| `python3 Tools/paste-to-prancheta.py <saida.zip>` | Converte o histórico do app Paste (Setapp) num backup da Prancheta |

**Guarde uma cópia do certificado.** A chave privada do "Prancheta Code Signing" (criada por `scripts/create-certificate.sh`) existe só no chaveiro deste Mac, e é ela que faz cada versão nova ser reconhecida como o mesmo app. Para guardar: abra o **Acesso às Chaves**, vá em **Início de Sessão → Meus Certificados**, clique com o botão direito em **Prancheta Code Signing → Exportar…**, escolha o formato `.p12`, defina uma senha e guarde o arquivo fora do Mac (num gerenciador de senhas, por exemplo). Para assinar em outro Mac, abra o `.p12` lá e importe no chaveiro de início de sessão. Nunca coloque esse arquivo no repositório. Se a chave se perder, um certificado novo vira "outro app" para o macOS: quem atualizar refaz uma vez a permissão de Acessibilidade e o acesso às Chaves.

**As releases saem no merge.** O `.github/workflows/release.yml` roda os testes e gera o `.dmg` em todo pull request, e falha quando o pull request muda o que vai no `.dmg` mantendo uma versão que já tem release (suba `MARKETING_VERSION` e `CURRENT_PROJECT_VERSION`, ou ponha o label `no-release` quando o conteúdo do `.dmg` não muda). Quando um merge na `main` traz uma versão sem release, o workflow gera o `.dmg` assinado com o "Prancheta Code Signing" e publica a release, com as notas tiradas da seção `## Release notes` de cada pull request mesclado (veja o [CONTRIBUTING.md](CONTRIBUTING.md#releases)). O certificado chega ao workflow pelos segredos do repositório `PRANCHETA_SIGNING_P12` (o `.p12` exportado, em base64) e `PRANCHETA_SIGNING_P12_PASSWORD`.

O app também tem alguns modos de linha de comando, úteis para manutenção:

```bash
Prancheta --importar backup.zip                      # importa um backup
```

Os modos que **leem** o histórico só existem em builds de desenvolvimento (Debug, ou Release com `DEV_TOOLS`). No app publicado, qualquer programa poderia rodá-los e levar o histórico decifrado. Use sempre com um banco de teste em `PRANCHETA_STORE_DIR` (ele ganha uma chave própria nas Chaves):

```bash
xcodebuild -project Prancheta.xcodeproj -scheme Prancheta -configuration Release \
    -derivedDataPath build.noindex/devtools CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS=\$(inherited) DEV_TOOLS" build
P=build.noindex/devtools/Build/Products/Release/Prancheta.app/Contents/MacOS/Prancheta
PRANCHETA_STORE_DIR=<pasta> $P --exportar backup.zip [--com-sensiveis]   # exporta o histórico
PRANCHETA_STORE_DIR=<pasta> $P --medir-desempenho                        # mede busca e desenho da barra
PRANCHETA_STORE_DIR=<pasta> $P --cifrar-historico                        # cifra um banco antigo e sai
PRANCHETA_STORE_DIR=<pasta> $P --capturar-telas <saída>                  # imagens do README
```

<details>
<summary><b>Como o código está organizado</b></summary>

```
Prancheta/
├── App/        início do app, barra de menus e linha de comando
├── Models/     banco (SwiftData): itens, pinboards e migração
├── Services/   captura, colar, atalhos, OCR, prévia de links, backup,
│               detector de dados sensíveis, limpeza de links, busca
├── Shelf/      a barra: cards, pré-visualização e edição
├── Stack/      a Pilha
├── Intents/    ações do app Atalhos e da Siri
├── Settings/   janela de configurações
└── Welcome/    tela de boas-vindas
Tests/          testes da lógica pura
Tools/          ícone, histórico de teste e de demonstração
scripts/        geração do .dmg
```

</details>

<details>
<summary><b>Por dentro, para quem está aprendendo</b></summary>

- O macOS não avisa quando algo é copiado: a cada meio segundo o app olha o `changeCount` da área de transferência
- A barra é um `NSPanel` que recebe o teclado **sem ativar o app**; por isso o app em que você estava continua na frente e o <kbd>⌘</kbd><kbd>V</kbd> simulado cai no lugar certo
- O atalho global usa a API Carbon `RegisterEventHotKey`, que não pede permissão
- A busca usa um índice já sem acentos e procura com `memmem`: com 15 mil itens, cada letra leva de 20 a 40 ms (antes eram até 600 ms)

</details>

---

<div align="center">
<sub>Feito com Swift, SwiftUI e SwiftData por <a href="https://github.com/LucasRuon">Lucas Ruon</a>.</sub>
</div>
