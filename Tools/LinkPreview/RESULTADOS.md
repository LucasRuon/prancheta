# Prévia de links no painel real

O executável de teste usa a mesma [prévia interativa](../../.design/previa-interativa-de-links.md#fatias) do app, com sete itens em memória, chave descartável e preferências próprias. Não inicia o monitor da área de transferência. A escolha entre prévia interativa e estática fica no painel e em Privacidade.

## Como experimentar

No Terminal, na raiz do projeto, rode `zsh Tools/LinkPreview/run.zsh`. Na janela **Prancheta Prévia**, clique em **Abrir barra de teste**. A barra fecha ao perder o foco, mas o botão permite abri-la novamente. Feche a janela principal para encerrar. Para reabrir sem recompilar e ver as mensagens no Terminal, execute `build.noindex/LinkPreview/PranchetaPrevia.app/Contents/MacOS/PranchetaPrevia`.

1. Use **Espaço** no artigo e escolha **Ativar prévia interativa**. Role até um trecho abaixo da primeira tela. Confira a imagem e o PDF com as setas.
2. Passe rápido por dois cards e pare no terceiro. Confira que a página só aparece depois de meio segundo. Use **Só título e imagem** para revogar o acesso e depois reative.
3. Em cada vídeo, verifique se começa parado. Clique em play, pause e retome. Use → durante a reprodução e confirme que o som para e as setas continuam controlando a barra. Repita fechando com Esc.
4. Confira **Abrir no Navegador** em caso de bloqueio. Para testar Enter no app principal, use ⇧⌘V com um editor de texto em primeiro plano. A colagem direta depende da permissão de Acessibilidade do app.

`zsh Tools/LinkPreview/run.zsh --test` testa a lógica sem visitar sites. `zsh Tools/LinkPreview/run.zsh --probe` tenta carregar os sete endereços públicos em sessões separadas e informa o resultado de cada documento. Esse comando de diagnóstico inicia as visitas sem perguntar. O resultado `ready` não comprova reprodução.

## Validação manual de 16/12/2026

Lucas aprovou o visual e confirmou no Mac que conseguiu abrir os sites e reproduzir os exemplos de YouTube, Instagram Reels e TikTok dentro da prévia. A versão do macOS desse teste não foi informada. A confirmação se refere aos exemplos testados.

## Diagnóstico automatizado de 16/12/2026

macOS 27.3, Apple Silicon, Xcode 27.3, alvo mínimo macOS 14. A sessão reportou zero telas. O controle HTML sem rede ficou em 0% e o WebKit informou encerramento do processo de conteúdo em todos os exemplos.

| Exemplo | Consulta HTTP fora do Mac | WebKit sem tela | Teste manual de Lucas |
|---|---|---|---|
| Artigo da MDN | 200, HTML | Processo encerrado | Abertura confirmada |
| Imagem W3C | 200, PNG após redirecionamento | Processo encerrado | Exibição pendente |
| PDF W3C | 200, PDF | Processo encerrado | Leitura pendente |
| MP4 da MDN | 200, vídeo | Processo encerrado | Play e pausa pendentes |
| YouTube, Blender | 200, HTML | Processo encerrado | Reprodução confirmada |
| Instagram Reels, NASA | 200, HTML | Processo encerrado | Reprodução confirmada |
| TikTok, exemplo oficial | 200, HTML | Processo encerrado | Reprodução confirmada |

Os endereços usados estão em [Sample.all](Prototype.swift). A consulta HTTP confirma a resposta do servidor, inclusive quando a resposta é uma página de login.

**Verificado localmente:** compilação, assinatura ad hoc, suíte `Tests/run.sh`, seleção da barra em memória, painel configurado sem foco de teclado, consentimento, espera, cancelamento e revogação antes da carga. O WebKit compilou as regras de conteúdo dos sete exemplos. Os testes conferiram configuração de sessão não persistente, exigência de gesto para mídia e recusa de destinos não autorizados.

## Integração no app

O filtro por exemplos foi substituído por uma política de transporte por sessão. O teste usa um domínio controlado que resolve para loopback, sem visitar sites externos. Também verifica as faixas de IP, a preferência local, a troca de seleção, o cancelamento e os retornos tardios.

**Antes de distribuir:** repetir o roteiro com a integração no macOS 14 e na versão atual. Conferir redirecionamentos e subrecursos no WebKit real, foco após clique, colagem, interrupção da mídia, imagem, PDF, vídeo direto e revogação durante uma carga. A validação manual anterior usou o protótipo, sem esse novo filtro.
