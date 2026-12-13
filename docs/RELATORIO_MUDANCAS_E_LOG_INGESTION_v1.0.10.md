# Relatório Técnico: Mudanças (v1.0.7 → v1.0.10) e Análise de Log Ingestion & Egress (Supabase)

**Projeto:** Noesis (`zAstergun/Noesis`)  
**Data:** 2026-12-13  
**Versão atual publicada:** `1.0.10+11` (atualização obrigatória ativa para `< 1.0.10`)  
**Releases publicadas nesta sessão:** `v1.0.7`, `v1.0.8`, `v1.0.9`, `v1.0.10`

---

## 1. Resumo das Mudanças por Versão

### v1.0.7+8 — Checkpoints no Cronômetro com Separação por Tópicos (`lib/features/tracker/tracker_screen.dart`)
- **Modelo estruturado (`_StudyCheckpoint` e `_EditableCheckpointSegment`):** substituiu a antiga `List<String> _laps`. Cada checkpoint guarda `elapsedSeconds`, `splitSeconds`, `recordedAt`, `subject` e `topic` opcional.
- **Cálculo de tempo parcial (*split*):** `_recordLap()` calcula a diferença desde o checkpoint anterior, ignora cliques com cronômetro em `00:00:00` e bloqueia cliques duplicados no mesmo segundo.
- **Lista interativa no card do cronômetro:** o badge `{count} checkpoint(s)` expande/recolhe a lista abaixo da barra de progresso, mostrando `#N`, tempo acumulado, `+split`, campo clicável para editar tópico (`_editCheckpointTopic`) e botão de remover (`_removeCheckpoint`, recalculando o *split* seguinte).
- **Modal de conclusão (`_openAddSessionModal` com `fromTimer: true`):** permite alternar entre **"Por checkpoints (N)"** (gerando blocos editáveis com tópico, disciplina e minutos, incluindo o trecho final até a conclusão) e **"Sessão única"**. As anotações livres (`_notesController`) não são mais sobrescritas.
- **Persistência local do rascunho:** `_restoreTimerDraft()` e `_saveTimerDraft()` salvam/restauram o estado do cronômetro e checkpoints via `saved_exams_store_*` (`noesis_tracker_timer_draft_v1`).

### v1.0.8+9 — Nomeação Temática na Divisão de Baralhos por IA (`lib/core/gemini_service.dart`)
- **Filtro de códigos opacos (`_isOpaqueDeckCode` / `_sanitizeDeckBaseTitle`):** detecta e descarta códigos internos como `Basic-ae351`, `Cloze-...`, hashes/UUIDs e extensões de arquivo (`.apkg`, `.csv`, etc.).
- **Inferência pelo conteúdo real dos cartões (`_inferTopicLabelFromCards`):** analisa tags válidas e os termos mais frequentes de frente + verso (removendo HTML e *cloze* `{{c1::...}}`) para gerar títulos temáticos fiéis ao conteúdo.
- **Prompt e amostragem (`splitFlashcardsIntoDecks`):** amostra até 120 cartões distribuídos por todo o baralho (em vez de apenas os 120 primeiros), serializa snippets com `jsonEncode` e proíbe códigos internos ou títulos genéricos no prompt. Se a IA ou o fallback offline (`_autonomousSplitFlashcards`) gerar título opaco, aplica o tema inferido dos cartões.

### v1.0.9+10 — Persistência da Chave de IA na Conta (`lib/core/gemini_service.dart`, `lib/features/settings/settings_screen.dart`, `lib/main.dart`)
- **`GeminiService.saveSettings()` e `GeminiService.loadSavedSettings()`:** persistem `provider`, `model`, `api_key` e `base_url` localmente (`noesis_ai_settings_v1`) e na conta autenticada do usuário no Supabase (`userMetadata['noesis_ai_settings']`).
- **Restauração automática:** `loadSavedSettings()` é chamado em `main()` após `Supabase.initialize(...)` e em `_loadWeeklyGoalAndSessions()` ao carregar a sessão do usuário.
- **Configurações:** `_saveAiSettings`, `_onSelectModel`, `_testAiConnection` e `_checkAndSyncOperationalModels` passaram a chamar `GeminiService.saveSettings(...)`.

### v1.0.10+11 — Auto-Update com App Aberto, Economia de Cotas e Atualização Obrigatória
- **Detecção automática de atualização sem reiniciar (`lib/core/desktop_updater_service.dart`, `lib/main.dart`):**
  - `DesktopUpdaterService.startPeriodicChecks()` verifica a cada 10 minutos e `didChangeAppLifecycleState(AppLifecycleState.resumed)` verifica ao focar a janela (com *cooldown* de 2 minutos).
  - Usa `If-None-Match` (ETag) na API de releases do GitHub (`releases/latest`), reutilizando `_cachedGithubJson` em respostas `304 Not Modified` (sem gastar cota de API do GitHub e com **0 chamadas ao Supabase**).
- **Otimização de Log Ingestion & Egress (detalhada na Seção 2).**
- **Bloqueio de versões anteriores (`< 1.0.10`):** `public.noesis_platform_config.version_control` configurado com `latest_version: "1.0.10"`, `min_supported_version: "1.0.10"` e `force_update: true`. O `DesktopUpdateModal` (`lib/widgets/desktop_update_dialog.dart`) abre com `barrierDismissible: false` e `PopScope(canPop: false)`.

---

## 2. Análise do Consumo de Log Ingestion & Egress (Supabase)

### 2.1 Diagnóstico Real no Banco (`pg_stat_statements` e `public.crm_presence`)
Ao investigar o consumo de **0.78 / 1 GB de Log Ingestion**, os dados reais do Postgres (`pg_stat_statements`) mostraram que o maior responsável **não** era o heartbeat do CRM, e sim as leituras repetidas em cascata de 4 tabelas + Realtime:

| Origem / Tabela / RPC | Chamadas registradas (`pg_stat_statements`) | Observação |
| :--- | ---: | :--- |
| `set_config(...)` (overhead PostgREST por request) | 16.175.594 | Executado em toda requisição REST/RPC |
| `public.noesis_sessions` (`SELECT ... LIMIT ...`) | **3.943.213** | Buscada junto em `NotificationsService._runRefresh()` |
| `public.noesis_calendar_events` (`SELECT ...`) | **3.929.421** | Buscada junto em `NotificationsService._runRefresh()` |
| `public.noesis_flashcard_decks` (`SELECT ...`) | **3.897.894** | Trazia baralhos + todos os cartões em JSON (**alto Egress**) |
| `public.noesis_study_notebooks` (`SELECT ...`) | **3.897.861** | Trazia cadernos + todas as notas em JSON (**alto Egress**) |
| `realtime.list_changes(...)` | **1.708.453** | Polling interno de `.stream(primaryKey: ['id'])` |
| `public.crm_record_presence_ping` (heartbeat) | **31.846** | Ping de presença do Aster CRM (`26.493` + `5.353`) |

### 2.2 Apps Registrados na Tabela de Presença (`public.crm_presence`)
Todos os apps do ecossistema Aster conectados ao mesmo projeto Supabase compartilham a mesma cota:
- `noesis`: 173 sessões (último ping: `2026-12-13`)
- `crm`: 29 sessões (último ping: `2026-12-13`)
- `soul_fighter`: 114 sessões (último ping: `2026-12-11`)
- `studioos`: 5 sessões (`2026-10-12`)
- `duotools`: 1 sessão (`2026-10-12`)

*(Atenção para outra IA: ao otimizar outros repositórios como `crm` ou `soul_fighter`, aplicar as mesmas regras de proteção de cota, pois todos compartilham o mesmo projeto Supabase.)*

### 2.3 Causas Raiz Encontradas no Código do Noesis
1. **`NotificationsService.refresh()` disparado em toda troca de aba (`lib/main.dart`):** cada clique de aba executava `Future.wait` nas 4 tabelas completas (`noesis_sessions`, `noesis_calendar_events`, `noesis_flashcard_decks`, `noesis_study_notebooks`), multiplicando Log Ingestion e Egress.
2. **`.stream(primaryKey: ['id'])` em `studySessionsStream()` e `calendarEventsStream()` (`lib/core/supabase_service.dart`):** gerava ~1,7M de chamadas `realtime.list_changes` e re-disparava listeners do `NotificationsService`.
3. **Heartbeat a cada 30s + troca de aba (`lib/core/noesis_crm_service.dart`):** `_heartbeatTimer` chamava `crm_record_presence_ping` a cada 30s (120 RPCs/hora por sessão) + 1 RPC a cada troca de aba (`updateRouteForTab`) + fallback a cada 5 min.
4. **Realtime sem filtro no ledger (`_subscribeLedgerRealtime`):** assinava `noesis_insight_ledger` sem `PostgresChangeFilter` por `user_id`.

### 2.4 Correções Aplicadas na `v1.0.10`
- **Cache compartilhado em memória (`SupabaseService`, TTL de 3 minutos):** `getStudySessions`, `getCalendarEvents`, `getFlashcardDecks` e `getNotebooks` retornam do cache dentro do TTL e invalidam no `signOut()` via `invalidateUserDataCaches()`.
- **Remoção do `.stream(primaryKey: ['id'])` pesado:** `studySessionsStream()` e `calendarEventsStream()` agora usam `Stream.multi` local alimentado pelo cache + atualizações otimistas locais.
- **Fim do refresh por troca de aba + cooldown:** removido `NotificationsService.instance.refresh()` do `_activeTabNotifier` em `lib/main.dart` e adicionado *cooldown* mínimo de 2 minutos em `NotificationsService.refresh()`.
- **Heartbeat & Realtime otimizados (`NoesisCrmService`):** heartbeat alterado de 30s para **15 minutos** (fallback de config/avisos a cada 30 min), removido `sendPresencePing()` da troca de aba e adicionado `PostgresChangeFilter` por `user_id` em `_subscribeLedgerRealtime()`.

---

## 3. Regras Permanentes Registradas para Futuras IAs

Registradas em `PROJECT_CONTEXT.md` (Seção 9, item 6) e no Obsidian (`Deploy & Releases.md`):

1. **Proibido polling curto (`Timer.periodic` < 5 min)** contra RPCs, PostgREST ou Edge Functions.
2. **Proibido disparar queries ao trocar de aba, rolar ou focar a janela** sem *cooldown* mínimo (>= 2 min) ou cache local.
3. **Realtime sempre filtrado:** toda assinatura `onPostgresChanges` em dados por usuário deve usar `PostgresChangeFilter` (`user_id = eq.<uid>`).
4. **Economia de Egress:** evitar buscar payloads completos repetidamente (`getFlashcardDecks`, `getNotebooks`, `select('*')`); usar cache compartilhado, `.limit()`, colunas específicas ou ETag (`If-None-Match`).
5. **Checklist obrigatório de release:** toda nova atualização do Noesis exige atualizar versão nos 3 arquivos (`pubspec.yaml`, `lib/core/constants.dart`, `lib/core/noesis_crm_service.dart`), compilar Windows + Android (`flutter build windows --release`, `flutter build apk --release`), empacotar com `scripts/package_releases.ps1`, publicar no GitHub Releases (`gh release create ... --latest`) e atualizar `version_control` no Supabase (`public.noesis_platform_config`) com `release_notes` escritas apenas para o usuário final.
