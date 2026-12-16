# Prévia de links checks

Build: `swiftc -swift-version 6 -default-isolation MainActor -parse-as-library -target arm64-apple-macosx14.0 -typecheck Prancheta/*/*.swift`
Run mac: `zsh Tools/LinkPreview/run.zsh --test`
Plan: `.specs/features/previa-links/plan.md`

10 checks in 2 slices · 1 one-way door · 0 open, of which 0 block

## Checks

### S1 - Leitura

**C1** - Aguardar a escolha sem carregar página (AC 1)
Proof: run mac | OK: consentimento pendente

**C2** - Persistir escolha e respeitar ajuste geral (AC 2)
Proof: run mac | OK: preferências e revogação

**C3** - Recusar itens locais, sensíveis e credenciais (AC 3)
Proof: run mac | OK: elegibilidade de links públicos

**C4** - Reiniciar a espera de 500 ms na troca (AC 4)
Proof: run mac | OK: seleção estável por 500 ms

**C5** - Bloquear destinos privados no transporte da sessão (AC 5)
Proof: run mac | OK: isolamento de rede

**C6** - Erro e timeout de 10 s retornam à prévia local (AC 6)
Proof: run mac | OK: falha e tempo limite

**C7** - Não aplicar título e imagem de um endereço anterior (AC 7)
Proof: run mac | OK: metadados do endereço atual

### S2 - Reprodução

**C8** - Sessão de mídia temporária e sem reprodução automática (AC 8)
Proof: run mac | OK: sessão e gesto para mídia

**C9** - Fechar a sessão ao trocar, revogar e sair (AC 9)
Proof: run mac | OK: encerramento da sessão

**C10** - Painel sem foco e seleção da barra preservada (AC 10)
Proof: run mac | OK: barra montada com sete exemplos

## Coverage

| Set (size) | Member -> proof | Unproven |
| --- | --- | --- |
| Escolha (3) | ausente C1 · false C2 · true C2 | - |
| Transporte (3) | URL C3 · IP C5 · falha C6 | - |
| Exemplos na barra e configuração de mídia (7) | artigo C10 · imagem C10 · PDF C10 · MP4 C8 · YouTube C8 · Reels C8 · TikTok C8 | - |
| Encerramento (3) | troca C9 · fechamento C9 · revogação C9 | - |

## Swept

- validation: C3, C5
- failure modes: C6
- idempotency: C2
- authorization: C1, C2
- concurrency: C4, C7, C9
- data lifecycle: C8, C9
- dependency failure: C6
- state transitions: C1, C4, C9
- observability: n/a - nenhuma URL em logs da aplicação

## Handoff

- **Settled mid-build:** none
- **Dispatched:** Verifier na primeira revisão do commit da integração; sem capturas vinculantes.
- **Boundary:** implementação autorizada sobre o protótipo.
- **Abandoned:** none
- **Walked:** Lucas confirmou sites e vídeos sociais no protótipo. A sessão sem monitor exige repetir o roteiro de Tools/LinkPreview/RESULTADOS.md na integração.
