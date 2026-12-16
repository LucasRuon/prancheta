# Prévia interativa de links

**Approved**: 2026-12-16 - user: "ótimo, pode eguir com a implementação."

## Problem

Quem consulta o histórico precisa sair da barra para ler uma página ou conferir um vídeo. Lucas aprovou o protótipo no Mac, inclusive a reprodução em YouTube, Reels e TikTok. A meta é usar Espaço no item real e continuar escolhendo o que colar.

## Shape

Manter a barra e o painel não ativável. As regras ficam em serviços Swift usados tanto pelo app quanto pelo executável de teste em memória.

1. `PreviewController` (exists) recebe o item e a transição de abertura, troca ou fechamento.
2. `InteractiveLinkPreview` (new) decide com `LinkSafety` (exists) e `AppSettings` (exists) se pode iniciar uma sessão.
3. `PreviewNetwork` (new) limita a sessão WebKit a destinos públicos; a falha conserva os dados locais.
4. `PreviewView` (exists) apresenta o conteúdo e a saída externa pelo endereço guardado.

```mermaid
flowchart LR
  A[PreviewController] -->|1 Seleção| B[InteractiveLinkPreview]
  B -->|2 Validação| E[LinkSafety]
  B -->|2 Preferências| F[AppSettings]
  B -->|3 Autorizado| C[PreviewNetwork]
  B -->|4 Dados locais| D[PreviewView]
  C --> D
```

**Changes underneath**

| Front | What changes |
| --- | --- |
| domain | A prévia de links inclui uma visita opcional ao destino. |
| stored data | Uma preferência adicional, sem migrar o histórico. |
| readers | Painel e Privacidade compartilham a escolha. |

```mermaid
erDiagram
    ClipItem
    UserDefaults
```

New: `interactiveLinkPreview` em UserDefaults (door 1). A escolha não pertence ao item.

```mermaid
stateDiagram-v2
    [*] --> Local
    Local --> Escolha: elegível e sem escolha
    Escolha --> Local: só título e imagem
    Escolha --> Carga: ativar
    Local --> Carga: autorizado
    Carga --> Exibindo: sucesso
    Carga --> Local: falha
    Exibindo --> Local: trocar ou revogar
    Local --> [*]: fechar
    Exibindo --> [*]: fechar
    Carga --> [*]: fechar
```

## Surface

None - não há API externa nova.

## Landing

| One-way door | Literal shape | Alternative rejected |
| --- | --- | --- |
| 1. Escolha | `interactiveLinkPreview`: ausente, false ou true | Reutilizar a autorização de metadados ampliaria o consentimento anterior. |

## Criteria

### S1: Leitura no painel (P1)

Conferir destinos públicos no histórico.

**Acceptance Criteria**

1. WHEN a pessoa abre um link elegível sem escolha THEN a prévia SHALL aguardar a escolha entre Ativar prévia interativa e Só título e imagem.
2. WHEN a pessoa escolhe no painel ou em Privacidade THEN o app SHALL guardar a escolha no Mac sem autorizar visitas se o ajuste geral estiver desligado.
3. IF o item é sensível, local ou contém credencial THEN o painel SHALL iniciar zero visitas interativas.
4. WHEN a pessoa troca de item THEN a prévia SHALL aguardar 500 ms de estabilidade e descartar respostas do item anterior.
5. WHEN há uma visita interativa THEN o transporte SHALL restringir conexões a IPs públicos, inclusive para recursos da página.
6. IF há erro, download, conteúdo incompatível ou espera superior a 10 s THEN a prévia SHALL mostrar dados locais e a opção Abrir no Navegador para o endereço guardado.
7. WHEN o endereço é editado durante a busca THEN os metadados antigos SHALL ser descartados.

### S2: Reprodução no painel (P1)

Reproduzir conteúdo compatível sem transferir o foco do teclado.

**Acceptance Criteria**

8. WHEN o painel carrega mídia THEN a sessão SHALL ser não persistente e exigir gesto para todos os tipos de mídia.
9. WHEN a pessoa fecha, troca ou revoga a autorização THEN a prévia SHALL encerrar a sessão anterior sem aguardar a animação.
10. WHEN a pessoa usa Espaço em um item compatível THEN a barra SHALL conservar as setas e a ação de colar o endereço original.

## Out of scope

| Excluded | Why |
| --- | --- |
| Login, navegação entre páginas e garantia por plataforma | O navegador é a saída para conteúdo restrito. |

## Assumptions

| Assumption | Chosen default | Rationale | Confirmed? |
| --- | --- | --- | --- |
| Transporte | HTTPS na porta padrão, tentar HTTPS em links HTTP | Evita abrir exceção à política de transporte do Mac. | n |

**Open questions:** none - escopo aprovado no desenho e protótipo. A validação gráfica da integração condiciona o lançamento.

## Differences from the source

None - preserva o painel aprovado.

## Sources

- [Desenho](../../../.design/previa-interativa-de-links.md) - binding - regras e experiência.
- [Protótipo](../../../Tools/LinkPreview/RESULTADOS.md) - binding - interação aprovada.
