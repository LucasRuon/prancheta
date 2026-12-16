# Prévia interativa de links na Prancheta

| | |
|---|---|
| **Status** | Escopo confirmado por Lucas Ruon, responsável pelo produto, em 16/12/2026 nesta descoberta. |
| **Pronto para planejar?** | 0 fatias claras para implementação. O protótipo já existe; falta validar o isolamento de rede e o foco da barra. |
| **Bloqueia o lançamento** | Faltam os testes de privacidade, atalhos, interrupção da mídia, vídeo direto, imagem e PDF. |
| **Revisão** | Em 16/12/2026, Lucas aprovou o visual e confirmou a abertura de sites e a reprodução dos exemplos de YouTube, Reels e TikTok. [Resultados do protótipo](../Tools/LinkPreview/RESULTADOS.md). |

**Como ler.** O resumo e o fluxo explicam a experiência. Cada fatia registra o que precisa ser demonstrado no Mac antes de fechar a especificação.

## Resumo

Hoje, Espaço mostra o endereço e, quando disponíveis, título e imagem. A proposta é conferir o conteúdo do link sem sair do histórico.

1. A pessoa decide uma vez se quer carregar páginas completas na prévia.
2. Espaço abre o link público selecionado. As setas permitem passar pelos demais sem carregar cada página no caminho.
3. Dá para rolar o conteúdo e iniciar um vídeo compatível com um clique. O navegador continua disponível quando o site impede a leitura ou a reprodução.

**O que custa caro errar:** visitar um endereço privado ou de uso único pode expor dados ou consumir o link. Fechar a janela depois não desfaz a visita.

## Contexto e problema

**Produto em uso.** A versão 1.4.3 para macOS já tem histórico, prévia grande e a ação “Abrir no Navegador”. Em `Prancheta/Shelf/PreviewController.swift`, a prévia de links mostra dados estáticos. Uma capa não permite ler o trecho de um artigo nem conferir uma cena do vídeo.

**O que falta.** Hoje, quem quer confirmar o conteúdo precisa abrir o destino fora do painel. A ação de `Prancheta/Shelf/PanelController.swift` abre o endereço e fecha a barra. Lucas quer continuar escolhendo o que colar no mesmo lugar.

**O que já existe.** `Prancheta/Services/LinkPreviewService.swift` busca título e imagem para os cards. A busca pode começar na captura ou na exibição do card. A nova experiência reaproveita esses dados durante a espera e em caso de falha. O carregamento completo tem autorização própria.

## Como saberemos que funcionou

| O que observar | Meta antes do lançamento | Como medir |
|---|---|---|
| Conferir conteúdo sem trocar de app | Ler um trecho abaixo da primeira tela e reproduzir pelo menos um vídeo público sem abrir o navegador | Partir de um editor, usar a barra, conferir os dois exemplos e colar o link escolhido de volta no editor. |
| Cobertura real de vídeo | Resultado registrado para as quatro fontes, inclusive restrições | Testar um exemplo público de cada fonte em sessão nova. Anotar versão do macOS, reprodução ou impedimento e resultado da saída para o navegador. |
| Controle da visita | Nenhuma carga interativa antes da escolha, em endereço recusado ou em card percorrido em menos de 0,5 s | Distinguir acessos da página dos metadados em um teste com destinos controlados e cards com metadados já salvos. |
| Controle do som e do foco | Nenhum início sem comando, áudio residual ou fechamento da barra ao clicar em play | Reproduzir, trocar de item, voltar, fechar a prévia e fechar a barra em rodadas separadas. Conferir as setas e a colagem depois do clique. |

## Escopo

**Dentro**

- Itens reconhecidos como um link web individual. Páginas, imagens e PDFs públicos exibíveis no painel.
- Vídeo direto (`MP4`), YouTube, Instagram Reels e TikTok como casos de avaliação. A compatibilidade é verificada por fonte e por exemplo.
- Escolha inicial, controle em Privacidade e saída explícita para o navegador.

**Fora**

| De fora | Motivo |
|---|---|
| Login, formulários, navegação entre páginas, downloads e pop-ups | A tarefa termina ao conferir o item. Para continuar, a pessoa abre o original no navegador. |
| Links da rede local, com credencial ou indícios de uso único | A prévia não deve visitar esses destinos. |
| Extração do arquivo de plataformas, contorno de restrições ou reprodução garantida | A reprodução depende do conteúdo oferecido pela fonte ao visitante sem login. |

**Não muda:** copiar e colar usam o item guardado. A prévia de textos, imagens locais e arquivos continua a existente.

## Como funciona

### Visão geral

```mermaid
flowchart TD
    A[Espaço ou Pré-visualização no menu] --> B[Mostrar dados disponíveis do link]
    B --> C{Ajuste geral ligado e link elegível?}
    C -->|Não| S[Prévia estática]
    C -->|Sim| D{Escolha salva?}
    D -->|Só título e imagem| S
    D -->|Pendente| E[Explicar visita e pedir escolha]
    E -->|Só título e imagem| S
    E -->|Ativar| F[Validar seleção e destino antes da carga]
    D -->|Interativa| F
    F -->|Recusado| S
    F -->|Permitido| G[Carregar em sessão temporária]
    G -->|Falha detectável| S
    G -->|Exibível| H[Ler ou clicar em play]
    H -->|Escolha explícita| N[Abrir original no navegador]
    S -->|Escolha explícita em URL web válida| N
```

1. O painel mostra o endereço guardado enquanto decide se pode carregar a página.
2. O cabeçalho da Prancheta mostra o domínio do conteúdo exibido. Se um redirecionamento permitido mudar o domínio, a ação externa identifica o original: “Abrir no Navegador” continua apontando para o link guardado.
3. A barra conserva o teclado. A rolagem e os cliques nos controles de mídia acontecem no painel.

### Ciclo de vida

```mermaid
stateDiagram-v2
    [*] --> Aberta: abrir prévia de link
    state Aberta {
        [*] --> Avaliação
        Avaliação --> Estática: sem permissão ou link inelegível
        Avaliação --> Escolha: preferência pendente
        Escolha --> Estática: só título e imagem ou ajuste geral desligado
        Escolha --> Avaliação: ativar e revalidar
        Avaliação --> Carregando: autorizado e seleção atual
        Carregando --> Exibindo: conteúdo exibível
        Carregando --> Estática: erro, recusa ou revogação
        Exibindo --> Estática: falha detectada ou revogação
        Exibindo --> Reproduzindo: play
        Reproduzindo --> Exibindo: pausa ou fim
        Reproduzindo --> Estática: falha detectada ou revogação
    }
    Aberta --> Espera: trocar de link ou editar endereço e encerrar sessão
    Espera --> Espera: nova troca reinicia a espera
    Espera --> Aberta: 0,5 s no mesmo link
    Espera --> Aberta: revogação cancela espera e força avaliação sem acesso
    Aberta --> [*]: fechar, sair do link ou abrir no navegador
    Espera --> [*]: fechar ou sair do link
```

Durante a espera aparecem os dados locais do novo item. Revogar a permissão encerra a sessão e deixa a prévia estática. Reabrir começa uma sessão nova.

### Modelo de dados

| Registro | Papel | Mudança | Detalhes |
|---|---|---|---|
| `ClipItem` | Origem do endereço e dos metadados | Nenhuma | [Leitura](#leitura) |
| Preferência local de prévia interativa | Escolha da pessoa neste Mac | Nova, em `UserDefaults` | [Leitura](#leitura) |

### Alternativa mais pesada

O caminho recomendado usa um `WKWebView` temporário para o endereço original, inclusive quando ele aponta para mídia. O custo comum é controlar o foco, o acesso à rede e a interrupção da sessão no painel existente.

Players específicos acrescentariam reconhecimento de URLs, integração e manutenção por plataforma. No YouTube, por exemplo, um player incorporado em app de desktop exige identificação do cliente. O TikTok documenta um player por identificador de publicação. O Instagram admite restrições à incorporação. Essas regras de incorporação não comprovam o comportamento da página original.

**Quando mudar:** se uma fonte indispensável falhar na página original e um teste com o player oficial resolver o caso, comparar o ganho com esse custo. Exigir controle uniforme de todos os players obrigaria a rever o caminho único.

## Decisões-chave

| | Decisão | Fatias |
|---|---|---|
| D1 | Permissão separada | Leitura |
| D2 | Destino público elegível | Leitura, Reprodução |
| D3 | Sessão da seleção atual | Leitura, Reprodução |
| D4 | Teclado da barra | Leitura, Reprodução |
| D5 | Reprodução por escolha | Reprodução |

### D1 — Permissão separada

**Regra.** “Gerar Visualizações de Links” desligado impede novas buscas de metadados e cargas interativas. Ligado, só autoriza a página completa com a escolha adicional “Ativar prévia interativa”.

**Consequência.** A escolha explica que o site e terceiros podem receber acessos ao abrir a prévia ou parar em outro link. A pessoa pode mudar de ideia em Configurações → Privacidade.

### D2 — Destino público elegível

**Regra.** Aplicar `LinkSafety` ao endereço inicial e aos destinos de navegação e redirecionamento antes de acessá-los. Recusar itens marcados como sensíveis. Não abrir aplicativos, solicitar credenciais, conceder permissões de dispositivo ou iniciar downloads pela página.

**Cuidado.** `Prancheta/Services/LinkSafety.swift` examina a URL. Isso não comprova que um domínio resolve para endereço público nem controla todos os recursos internos da página. A validação de isolamento em [Leitura](#leitura) decide se o caminho é viável.

### D3 — Sessão da seleção atual

**Regra.** Uma única sessão não persistente por abertura e seleção. Ao trocar, editar o endereço, excluir, desativar ou fechar, cancelar a espera e encerrar a mídia e a carga imediatamente. Respostas atrasadas não podem aparecer, inclusive ao voltar ao mesmo item.

**Cuidado.** `PreviewController` reaproveita a janela e pode apenas ocultá-la. A sessão termina ao pedir o fechamento, antes de acabar a animação.

### D4 — Teclado da barra

**Regra.** O painel permite ler e operar os controles de mídia sem assumir o teclado. Setas, Esc, Espaço e Enter mantêm o comportamento da barra, inclusive Espaço como texto quando a busca já tem conteúdo.

**Consequência.** Enter continua colando o item. “Abrir no Navegador” usa o endereço guardado, nunca um destino escolhido pela página.

### D5 — Reprodução por escolha

**Regra.** Carregar ou reencontrar um vídeo não dá play. Só um gesto da pessoa inicia a reprodução. Sem execução em segundo plano.

**Consequência.** Se o site impedir o vídeo, a pessoa ainda consegue abrir o original. A Prancheta não abre o navegador sozinha.

## Em aberto

| Item | Situação e responsável | Bloqueia | Onde |
|---|---|---|---|
| Foco e isolamento de rede no painel real | Protótipo pela engenharia macOS | Especificação de Leitura e Reprodução | [Leitura](#leitura) |
| Controles de mídia e cobertura por fonte | Teste pela engenharia macOS, com avaliação de Lucas | Especificação de Reprodução e lançamento conjunto | [Reprodução](#reprodução) |

## Fatias

| Fatia | Entrega | Status |
|---|---|---|
| [Leitura](#leitura) | Escolha de privacidade e leitura no painel atual | spike |
| [Reprodução](#reprodução) | Vídeos compatíveis e saída para o navegador | bloqueada por Leitura |

**Ordem:** Leitura → Reprodução. Validar nessa ordem e lançar juntas, após avaliar as quatro fontes.

**Já resolvido pelo código existente:** a seleção em `ShelfView` atualiza a prévia. `PanelController` trata atalhos e já abre o original pelo menu. `ClipItem` fornece o endereço.

### Leitura

> **Entrega:** consultar um link público sem fechar a barra.
> **Status:** spike · **Aplica:** D1 (Permissão separada), D2 (Destino público elegível), D3 (Sessão da seleção atual), D4 (Teclado da barra) · **Depende de:** nada · **Telas:** Pré-visualização e Configurações → Privacidade.

**Comportamento**

| Situação | Resultado no painel |
|---|---|
| Ajuste geral desligado, item sensível ou destino recusado | Sem pergunta nem carga interativa. Manter apenas a apresentação local aplicável ao item. |
| Primeiro link elegível sem escolha salva | Oferecer “Ativar prévia interativa” e “Só título e imagem”. Fechar sem responder mantém a escolha pendente. |
| Ativação ou abertura direta com permissão | Revalidar o item e carregar de imediato. Mostrar a prévia existente durante a carga, mesmo que só haja o endereço. |
| Troca ou edição do endereço com a prévia aberta | Interromper a sessão anterior. Aguardar 0,5 s de seleção estável antes de avaliar o novo link. Descartar resultados do endereço anterior, inclusive título e imagem que chegarem após a edição. |
| Página, imagem ou PDF exibível | Permitir rolagem. Recusar tentativas de abrir outra página pelo conteúdo. |
| Sem rede, demora excessiva, tipo não exibível ou redirecionamento recusado | Voltar aos dados disponíveis e indicar a indisponibilidade. Reabrir permite nova tentativa. |
| Login ou bloqueio desenhado pelo próprio site | Não solicitar login na Prancheta. Manter “Abrir no Navegador” visível mesmo se o site responder com uma página aparentemente válida. |

**Contrato.** A barra fornece o item e avisa sobre troca e fechamento. O painel só apresenta conteúdo interativo da abertura atual, com o mesmo identificador e endereço. A ação externa entrega o link original à barra e encerra a prévia. A página não recebe acesso ao restante do histórico. Não há endpoint próprio.

**Metadados.** `LinkPreviewService` hoje encontra o item apenas pelo `uuid` ao concluir uma busca. Como `PanelController` permite editar o endereço sem trocar esse identificador, a gravação também precisa conferir se o item ainda é um link com a URL consultada.

**Dados.** A preferência por instalação tem três estados: ausente significa escolha pendente; estática ou interativa são escolhas explícitas. Desligar o ajuste geral suspende a escolha sem apagá-la. A sessão web usa armazenamento em memória e não grava página, cookies ou progresso no `ClipItem`.

**Fluxo**

```mermaid
sequenceDiagram
    participant B as Barra
    participant P as Prévia
    participant W as Sessão web
    B->>P: Abrir ou trocar seleção
    P->>P: Encerrar sessão anterior e aplicar espera se houve troca
    alt Seleção cancelada durante a espera
        P-->>B: Descartar tentativa
    else Falta escolha ou acesso recusado
        P-->>B: Escolha ou dados locais, sem abrir página
    else Seleção atual e acesso autorizado
        P->>W: Carregar endereço elegível
        alt Destino seguinte recusado ou falha
            P->>W: Interromper
            P-->>B: Manter prévia estática
        else Troca, edição, fechamento ou revogação
            B->>P: Invalidar abertura
            P->>W: Encerrar e ignorar retornos tardios
        else Conteúdo exibível da abertura atual
            W-->>P: Apresentar conteúdo
        end
    end
```

**Em aberto — defaults assumidos.** Limite inicial de 10 s para a resposta principal, seguindo o tempo de espera dos metadados. Não limitar a duração da leitura ou da reprodução.

**Spike.** Usar o painel não ativável real no macOS 14 e na versão atual suportada. Conferir rolagem de artigo, imagem e PDF, clique no painel, setas, Esc e colagem de volta ao editor. `PanelController` fecha a barra ao perder o foco; se isso ocorrer, resolver a interação entre janelas antes da especificação.

Com destinos controlados, verificar requisição inicial, redirecionamento, subrecurso local e domínio que resolve para rede privada. Conferir também a revogação durante a carga e a sequência rápida A → B → A. Encerrar com uma tabela de acessos observados e resultados de foco. Se não for possível conter os acessos privados, manter a prévia estática e rever o isolamento antes de liberar páginas arbitrárias.

### Reprodução

> **Entrega:** dar play em vídeos compatíveis e reconhecer quando é preciso abrir o navegador.
> **Status:** bloqueada por Leitura · **Aplica:** D2 (Destino público elegível), D3 (Sessão da seleção atual), D4 (Teclado da barra), D5 (Reprodução por escolha) · **Depende de:** Leitura · **Telas:** Pré-visualização.

**Comportamento**

| Situação | Resultado no painel |
|---|---|
| Vídeo disponível | Exibir controles do conteúdo, com a reprodução parada até o clique. |
| Play e pausa | Permitir conferir o trecho sem fechar a barra. O teclado continua disponível para escolher outro item. |
| Troca, revogação ou fechamento durante o vídeo | Interromper o som e a imagem de imediato. Ao voltar, não retomar sozinho. |
| Falha de carga detectável | Exibir dados locais e “Abrir no Navegador”. |
| Player mostra erro, restrição ou pedido de login dentro da página | Manter a saída no cabeçalho. Não depender de interpretar o texto ou a interface da plataforma. |

**Contrato.** A mídia pertence à mesma sessão de Leitura. Uma resposta web bem-sucedida não comprova reprodução. Só registrar como compatível o exemplo em que o usuário de fato conseguiu dar play, pausar e sair.

**Spike.** Testar, sem conta conectada, um `MP4` direto e uma página pública de cada serviço: YouTube, Instagram Reels e TikTok. Em cada caso, verificar início manual, pausa, foco, troca, fechamento e abertura do original. Incluir um caso restrito para avaliar a saída.

Encerrar com o resultado por exemplo e sistema testado. Se apenas parte das fontes funcionar, documentar o limite e manter a saída para o navegador. Se nenhuma reproduzir ou o som continuar ao fechar, rever o caminho de mídia antes de lançar.

## Migração

A preferência começa ausente tanto em instalações novas como nas atualizadas. Não converter o valor atual de `linkPreviews` em consentimento. Itens antigos ficam disponíveis sob as mesmas regras, sem varredura nem carga de páginas em lote.

Não há alteração de esquema SwiftData ou do formato de backup. Versões anteriores continuam mostrando a prévia estática. Na entrega, atualizar o texto de Privacidade e o README para distinguir busca de metadados de visita à página completa.

## Referências

- [README da Prancheta](../README.md#privacidade) — comportamento publicado, atalhos e acesso à internet.
- Apple, consultada em 16/12/2026: [WKWebView](https://developer.apple.com/documentation/webkit/wkwebview), [armazenamento não persistente](https://developer.apple.com/documentation/webkit/wkwebsitedatastore/nonpersistent%28%29), [controle da navegação](https://developer.apple.com/documentation/webkit/wknavigationdelegate) e [tipo exibível](https://developer.apple.com/documentation/webkit/wknavigationresponse/canshowmimetype) — base para a sessão de leitura. O controle de navegação por si só não comprova isolamento de rede.
- Apple, consultada em 16/12/2026: [gesto para iniciar mídia](https://developer.apple.com/documentation/webkit/wkwebviewconfiguration/mediatypesrequiringuseractionforplayback) e [pausa de toda a mídia](https://developer.apple.com/documentation/webkit/wkwebview/pauseallmediaplayback%28completionhandler%3A%29) — controles a avaliar no painel.
- YouTube, consultado em 16/12/2026: [identificação em apps de desktop](https://developers.google.com/youtube/terms/required-minimum-functionality) e [erros do player incorporado](https://developers.google.com/youtube/iframe_api_reference#onError) — condições da alternativa específica.
- [TikTok Embed Player](https://developers.tiktok.com/doc/embed-player) e [Instagram oEmbed](https://developers.facebook.com/docs/instagram-platform/oembed/), consultados em 16/12/2026 — alternativas de incorporação e suas restrições.
