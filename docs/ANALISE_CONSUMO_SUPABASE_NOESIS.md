# Análise Completa de Consumo Supabase — Noesis (Log Ingestion, Egress, Conexões & Banco)

**Data da análise:** 2026-12-13  
**Versão de referência:** `v1.0.10+11`  
**Objetivo:** Manter todas as funcionalidades do Noesis 100% operacionais dentro dos limites do **plano gratuito do Supabase** (Log Ingestion 1 GB, Egress 5 GB, Conexões Realtime simultâneas 200, DB 500 MB).

---

## 1. Tamanho Atual do Banco (Storage está folgado)

O armazenamento em disco está muito abaixo do limite de 500 MB (total somado < 1,5 MB):

| Tabela | Linhas aprox. | Tamanho total |
| :--- | ---: | ---: |
| `profiles` | 7 | 328 kB |
| `crm_presence` | 325 | 208 kB |
| `noesis_roadmaps` | 1 | 112 kB |
| `noesis_insight_ledger` | 84 | 96 kB |
| `noesis_quizzes` | 1 | 64 kB |
| `noesis_study_groups` | 1 | 64 kB |
| `crm_audit_logs` | 28 | 64 kB |
| `noesis_platform_config` | 1 | 64 kB |
| `noesis_calendar_events` | 0 | 48 kB |
| `noesis_study_notebooks` | 2 | 48 kB |
| `noesis_sessions` | 9 | 48 kB |
| `noesis_crm_notices` | 3 | 32 kB |
| `noesis_flashcard_decks` | 0 | 24 kB |
| `noesis_documents` | 0 | 24 kB |

**Conclusão de Storage:** O gargalo **não é tamanho de banco**, e sim **frequência de requisições (Log Ingestion)**, **payloads repetidos (Egress)** e **conexões WebSocket (Realtime)**.

---

## 2. Consumo por Módulo / Ferramenta do Noesis

### A. Tracker, Calendário, Flashcards, Cadernos & Notificações (`SupabaseService` + `NotificationsService`)
- **Histórico em `pg_stat_statements` (antes da `v1.0.10`):**
  - `noesis_sessions`: **3.943.260** chamadas
  - `noesis_calendar_events`: **3.929.439** chamadas
  - `noesis_flashcard_decks`: **3.897.909** chamadas
  - `noesis_study_notebooks`: **3.897.877** chamadas
  - `realtime.list_changes`: **1.711.739** chamadas
- **Como funciona agora (`v1.0.10`):**
  - Cache compartilhado em memória (`_sharedCacheTtl = 3 min`) para `getStudySessions`, `getCalendarEvents`, `getFlashcardDecks` e `getNotebooks`, invalidado no `signOut()`.
  - `studySessionsStream()` e `calendarEventsStream()` usam `Stream.multi` local + atualizações otimistas (sem `.stream(primaryKey: ['id'])`, zerando `realtime.list_changes`).
  - `NotificationsService.refresh()` removido da troca de abas (`lib/main.dart`) e protegido com *cooldown* de 2 minutos.
- **Risco residual (Egress médio quando escalar):**
  - `getFlashcardDecks()` e `getNotebooks()` fazem `.select()` trazendo o JSON completo de todos os cartões e notas. Se um usuário tiver milhares de cartões, cada carga inicial trará um payload maior.
  - **Otimização futura recomendada (sem perder função):** manter cache local persistente (`local_store`) e buscar apenas registros com `updated_at > lastSync`.

### B. Aster CRM & Telemetria (`NoesisCrmService`)
- **Histórico em `pg_stat_statements`:**
  - `crm_record_presence_ping`: **31.886** chamadas (`26.532` + `5.354`)
  - `noesis_insight_ledger`: **5.733** chamadas
  - `noesis_crm_notices`: **5.718** chamadas
  - `noesis_platform_config`: **5.664** chamadas
- **Como funciona agora (`v1.0.10`):**
  - Heartbeat reduzido de `30s` para **`15 min`** (e sem ping na troca de aba); fallback completo de config/avisos/loja apenas a cada **`30 min`**.
  - `_subscribeLedgerRealtime()` agora usa `PostgresChangeFilter` por `user_id` (antes recebia eventos de toda a tabela).
- **Risco residual (Conexões Realtime simultâneas):**
  - Cada cliente conectado abre **3 canais Realtime** (`noesis-platform-config-live`, `noesis-crm-notices-live`, `noesis-insight-ledger-live-$uid`). No plano gratuito (limite de 200 conexões simultâneas), isso limita a ~65 usuários simultâneos se cada canal contar ou ~200 conexões WebSocket no mesmo socket.
  - **Otimização futura recomendada:** manter `fetchRemoteConfig()` e `fetchNotices()` apenas na abertura do app (sem canal Realtime permanente), deixando Realtime apenas no ledger se precisar de crédito instantâneo de pontos.

### C. Outros Apps Conectados ao Mesmo Projeto Supabase (Fora do Repositório Noesis)
O `pg_stat_statements` mostra tráfego relevante vindo de outros apps no mesmo projeto:
- `crm_get_presence_summary`: **14.635** chamadas (`12.274` + `2.361`) — painel do Aster CRM fazendo polling de presença.
- `crm_get_users_directory`: **5.274** chamadas (`3.681` + `1.593`).
- `crm_get_ecosystem_metrics`: **2.745** chamadas.
- `studioos_history` / `studioos_projects`: **~260 mil** chamadas acumuladas.
- `soul_fighter`: **114 sessões** registradas em `crm_presence`.

**Impacto:** Mesmo com o Noesis 100% otimizado na `v1.0.10`, se o painel do **CRM** ou o **Soul Fighter** continuarem com polling curto (ex.: atualizando resumo de presença a cada poucos segundos), eles continuarão consumindo Log Ingestion da mesma cota.

### D. Módulos de Baixo Consumo (Já Seguros)
- **Simulados (`SavedExamsRepository`) & Trilhas (`RoadmapsRepository`):** usam cache local + sync pontual (`noesis_quizzes`: 1 linha; `noesis_roadmaps`: 1 linha).
- **Grupos de Estudo (`StudyGroupsService`):** carga sob demanda (`noesis_study_groups`: 1 linha) + RPC pontual de entrada por código.
- **Atualizador Desktop (`DesktopUpdaterService`):** **0 chamadas ao Supabase**; consulta apenas a API de Releases do GitHub usando `If-None-Match` (ETag), onde respostas `304 Not Modified` também não gastam cota do GitHub.
- **IA (Gemini / Provedores externos):** todas as chamadas de geração de conteúdo vão direto para a API do provedor configurado pelo usuário (`apiKey` salva em `userMetadata` + cache local), sem passar por Edge Functions do Supabase.

---

## 3. Plano de Ação Priorizado (Para Não Quebrar a Cota)

| Prioridade | Ação | Impacto no Log Ingestion / Egress | Afeta funcionalidades? |
| :---: | :--- | :--- | :---: |
| **Feito (`v1.0.10`)** | Cache de 3 min + fim do `.stream(primaryKey)` + fim do `refresh()` por aba + heartbeat 15 min + `force_update: true` | **Redução estimada > 95%** assim que os usuários migrarem para `v1.0.10` | Não (tudo continua funcional) |
| **Alta** | Aplicar a mesma revisão no painel **CRM** (`crm_get_presence_summary`) e no **Soul Fighter** | Evita que outros apps do mesmo projeto consumam a cota | Não |
| **Média** | Em `NoesisCrmService`, substituir o heartbeat de 15 min por **1 ping ao abrir/logar** (ou 30 min) | Reduz `crm_record_presence_ping` em mais ~80–90% | Só reduz granularidade de "online nos últimos 15 min" no CRM |
| **Média** | Remover canais Realtime de `noesis_platform_config` e `noesis_crm_notices` (buscar só ao abrir o app) | Reduz conexões Realtime e tráfego WebSocket | Avisos/config novos passam a valer ao reabrir o app |
| **Baixa (Escala)** | Sync incremental por `updated_at` para `noesis_flashcard_decks` e `noesis_study_notebooks` | Reduz Egress quando houver milhares de cartões/notas | Não |
