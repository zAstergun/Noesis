import 'dart:async';
import 'dart:convert';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants.dart';
import '../../core/gemini_service.dart';
import '../../core/localization/noesis_l10n.dart';
import '../../core/localization/noesis_locale_service.dart';
import '../../core/shop_service.dart';
import '../../core/supabase_service.dart';
import '../../core/theme.dart';
import '../../main.dart' show RootScreen;
import '../../widgets/insight_icon.dart';
import '../../widgets/weekly_goal_dialog.dart';
import '../flashcards/models/flashcard_model.dart';
import '../notebooks/models/notebook_model.dart';
import '../quizzes/data/saved_exams_repository.dart';
import '../quizzes/data/saved_exams_store_stub.dart'
    if (dart.library.io) '../quizzes/data/saved_exams_store_io.dart'
    if (dart.library.js_interop) '../quizzes/data/saved_exams_store_web.dart' as local_store;
import '../roadmaps/data/roadmaps_repository.dart';
import '../roadmaps/models/roadmap_model.dart';
import 'dashboard_analytics.dart';

class _StudyCheckpoint {
  const _StudyCheckpoint({
    required this.elapsedSeconds,
    required this.splitSeconds,
    required this.recordedAt,
    this.topic = '',
    this.subject,
  });

  final int elapsedSeconds;
  final int splitSeconds;
  final DateTime recordedAt;
  final String topic;
  final String? subject;

  _StudyCheckpoint copyWith({
    int? elapsedSeconds,
    int? splitSeconds,
    DateTime? recordedAt,
    String? topic,
    String? subject,
  }) {
    return _StudyCheckpoint(
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      splitSeconds: splitSeconds ?? this.splitSeconds,
      recordedAt: recordedAt ?? this.recordedAt,
      topic: topic ?? this.topic,
      subject: subject ?? this.subject,
    );
  }

  Map<String, dynamic> toJson() => {
        'elapsedSeconds': elapsedSeconds,
        'splitSeconds': splitSeconds,
        'recordedAt': recordedAt.toIso8601String(),
        'topic': topic,
        if (subject != null) 'subject': subject,
      };

  factory _StudyCheckpoint.fromJson(Map<String, dynamic> json) {
    return _StudyCheckpoint(
      elapsedSeconds: (json['elapsedSeconds'] as num?)?.toInt() ?? 0,
      splitSeconds: (json['splitSeconds'] as num?)?.toInt() ?? 0,
      recordedAt: DateTime.tryParse((json['recordedAt'] ?? '').toString()) ?? DateTime.now(),
      topic: (json['topic'] ?? '').toString(),
      subject: json['subject']?.toString(),
    );
  }
}

class _EditableCheckpointSegment {
  _EditableCheckpointSegment({
    required this.startSeconds,
    required this.endSeconds,
    required this.splitSeconds,
    required String subject,
    required String topic,
    required int durationMinutes,
  })  : subjectController = TextEditingController(text: subject),
        topicController = TextEditingController(text: topic),
        durationController = TextEditingController(text: durationMinutes.toString());

  final int startSeconds;
  final int endSeconds;
  final int splitSeconds;
  final TextEditingController subjectController;
  final TextEditingController topicController;
  final TextEditingController durationController;

  void dispose() {
    subjectController.dispose();
    topicController.dispose();
    durationController.dispose();
  }
}

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key});

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> with WidgetsBindingObserver {
  static const String _timerDraftStorageKey = 'noesis_tracker_timer_draft_v1';

  // ─── Estado do Cronômetro / Sessão Ativa ───
  Timer? _timer;
  int _secondsElapsed = 0;
  int _baseSecondsElapsed = 0;
  DateTime? _timerStartedAt;
  late final ValueNotifier<int> _secondsNotifier;
  late final ValueNotifier<bool> _isTimerRunningNotifier;
  late final ValueNotifier<String> _activeSubjectNotifier;
  late final ValueNotifier<int> _sessionGoalMinutesNotifier;
  final List<_StudyCheckpoint> _checkpoints = [];
  bool _showCheckpointsList = true;
  bool _isTimerRunning = false;
  String _activeSubject = NoesisL10n.tr('Geral');
  int _sessionGoalMinutes = 90;

  // ─── Streams e Snapshot Integrado do Ecossistema ───
  late final Stream<List<Map<String, dynamic>>> _sessionsStream;
  final ValueNotifier<DashboardEcosystemSnapshot> _ecosystemNotifier =
      ValueNotifier<DashboardEcosystemSnapshot>(const DashboardEcosystemSnapshot());
  final ValueNotifier<int?> _distributionDaysWindow = ValueNotifier<int?>(30);
  final ValueNotifier<String?> _hoveredDayLabel = ValueNotifier<String?>(null);
  bool _scheduledReviewThisSession = false;
  String? _lastInsightMessage;

  // ─── Controllers do Modal de Nova Sessão ───
  final _subjectController = TextEditingController();
  final _topicController = TextEditingController();
  final _durationController = TextEditingController();
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _secondsNotifier = ValueNotifier<int>(_secondsElapsed);
    _isTimerRunningNotifier = ValueNotifier<bool>(_isTimerRunning);
    _activeSubjectNotifier = ValueNotifier<String>(_activeSubject);
    _sessionGoalMinutesNotifier = ValueNotifier<int>(_sessionGoalMinutes);

    _sessionsStream = SupabaseService.studySessionsStream().distinct((prev, next) {
      if (prev.length != next.length) return false;
      for (int i = 0; i < prev.length; i++) {
        if (!mapEquals(prev[i], next[i])) return false;
      }
      return true;
    });

    RootScreen.activeTabListenable?.addListener(_onRootTabChanged);
    _restoreTimerDraft();
    _refreshEcosystemAndSubject();
  }

  void _onRootTabChanged() {
    if (RootScreen.activeTabListenable?.value == 0) {
      _refreshEcosystemAndSubject();
    }
  }

  Future<void> _refreshEcosystemAndSubject() async {
    try {
      final results = await Future.wait<dynamic>([
        SavedExamsRepository.loadAll(),
        SupabaseService.getFlashcardDecks(),
        SupabaseService.getNotebooks(),
        RoadmapsRepository.loadAll(),
        SupabaseService.getCalendarEvents(),
        SupabaseService.getStudySessions(limit: 200),
        SupabaseService.loadWeeklyGoalMinutes(),
      ]);

      if (!mounted) return;
      final snapshot = DashboardEcosystemSnapshot(
        savedExams: results[0] as List<SavedExamAttempt>,
        decks: results[1] as List<FlashcardDeck>,
        notebooks: results[2] as List<StudyNotebook>,
        roadmaps: results[3] as List<StudyRoadmap>,
        calendarEvents: results[4] as List<Map<String, dynamic>>,
      );
      final sessions = results[5] as List<Map<String, dynamic>>;

      _ecosystemNotifier.value = snapshot;

      final subjects = DashboardAnalytics.collectAllUserSubjects(
        sessions: sessions,
        ecosystem: snapshot,
      );
      if (subjects.isNotEmpty &&
          (_activeSubject == NoesisL10n.tr('Geral', null, 'br') ||
              _activeSubject == NoesisL10n.tr('Geral') ||
              !subjects.contains(_activeSubject))) {
        _activeSubject = subjects.first;
        _activeSubjectNotifier.value = _activeSubject;
      }
    } catch (e) {
      debugPrint('Erro ao carregar panorama integrado do Dashboard: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTimerFromClock();
    }
  }

  void _syncTimerFromClock() {
    if (!_isTimerRunning || _timerStartedAt == null) return;
    final elapsed = _baseSecondsElapsed + DateTime.now().difference(_timerStartedAt!).inSeconds;
    if (elapsed != _secondsElapsed) {
      _secondsElapsed = elapsed;
      _secondsNotifier.value = _secondsElapsed;
    }
  }

  Future<void> _restoreTimerDraft() async {
    try {
      final raw = await local_store.readSavedExamsRaw(_timerDraftStorageKey);
      if (raw == null || raw.trim().isEmpty || !mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      final baseSeconds = (decoded['baseSecondsElapsed'] as num?)?.toInt() ?? 0;
      final startedAtStr = decoded['timerStartedAt']?.toString();
      final startedAt = startedAtStr != null ? DateTime.tryParse(startedAtStr) : null;
      final wasRunning = decoded['isTimerRunning'] == true && startedAt != null;
      final savedSubject = decoded['activeSubject']?.toString().trim();
      final savedGoal = (decoded['sessionGoalMinutes'] as num?)?.toInt();
      final rawCheckpoints = decoded['checkpoints'] as List<dynamic>? ?? const [];
      final restoredCheckpoints = rawCheckpoints
          .whereType<Map>()
          .map((e) => _StudyCheckpoint.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      if (!mounted) return;
      setState(() {
        _baseSecondsElapsed = baseSeconds;
        _timerStartedAt = startedAt;
        _isTimerRunning = wasRunning;
        _isTimerRunningNotifier.value = wasRunning;
        if (savedSubject != null && savedSubject.isNotEmpty) {
          _activeSubject = savedSubject;
          _activeSubjectNotifier.value = savedSubject;
        }
        if (savedGoal != null && savedGoal > 0) {
          _sessionGoalMinutes = savedGoal;
          _sessionGoalMinutesNotifier.value = savedGoal;
        }
        _checkpoints
          ..clear()
          ..addAll(restoredCheckpoints);
        if (wasRunning) {
          _secondsElapsed =
              _baseSecondsElapsed + DateTime.now().difference(startedAt).inSeconds.clamp(0, 86400 * 7);
        } else {
          _secondsElapsed = _baseSecondsElapsed;
        }
        _secondsNotifier.value = _secondsElapsed;
      });

      if (wasRunning) {
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          _syncTimerFromClock();
        });
      }
    } catch (e) {
      debugPrint('Erro ao restaurar rascunho do cronômetro: $e');
    }
  }

  Future<void> _saveTimerDraft() async {
    try {
      final payload = jsonEncode({
        'baseSecondsElapsed': _baseSecondsElapsed,
        'timerStartedAt': _timerStartedAt?.toIso8601String(),
        'isTimerRunning': _isTimerRunning,
        'activeSubject': _activeSubject,
        'sessionGoalMinutes': _sessionGoalMinutes,
        'checkpoints': _checkpoints.map((c) => c.toJson()).toList(),
      });
      await local_store.writeSavedExamsRaw(_timerDraftStorageKey, payload);
    } catch (e) {
      debugPrint('Erro ao salvar rascunho do cronômetro: $e');
    }
  }

  void _startTimer() {
    _baseSecondsElapsed = _secondsElapsed;
    _timerStartedAt = DateTime.now();
    _isTimerRunning = true;
    _isTimerRunningNotifier.value = true;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _syncTimerFromClock();
    });
    _saveTimerDraft();
  }

  void _pauseTimer() {
    _syncTimerFromClock();
    _baseSecondsElapsed = _secondsElapsed;
    _timerStartedAt = null;
    _timer?.cancel();
    _isTimerRunning = false;
    _isTimerRunningNotifier.value = false;
    _saveTimerDraft();
  }

  void _resetTimer() {
    _timer?.cancel();
    _timerStartedAt = null;
    _baseSecondsElapsed = 0;
    _secondsElapsed = 0;
    _secondsNotifier.value = 0;
    _isTimerRunning = false;
    _isTimerRunningNotifier.value = false;
    setState(() {
      _checkpoints.clear();
    });
    _saveTimerDraft();
  }

  void _recordLap() {
    _syncTimerFromClock();
    if (_secondsElapsed <= 0) return;
    if (_checkpoints.isNotEmpty && _secondsElapsed <= _checkpoints.last.elapsedSeconds) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AsterTheme.primary(context),
          content: Text(context.tr('Aguarde ao menos 1 segundo para marcar outro checkpoint.')),
        ),
      );
      return;
    }

    final prevElapsed = _checkpoints.isEmpty ? 0 : _checkpoints.last.elapsedSeconds;
    final splitSeconds = _secondsElapsed - prevElapsed;
    final checkpoint = _StudyCheckpoint(
      elapsedSeconds: _secondsElapsed,
      splitSeconds: splitSeconds,
      recordedAt: DateTime.now(),
      subject: _activeSubject,
    );

    setState(() {
      _checkpoints.add(checkpoint);
      _showCheckpointsList = true;
    });
    _saveTimerDraft();

    final formatted = _formatClock(_secondsElapsed);
    final splitFormatted = _formatSplitShort(splitSeconds);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AsterTheme.primary(context),
        content: Text(
          context.tr(
            'Checkpoint #{num} registrado em {formatted} (+{split}).',
            {
              'num': '${_checkpoints.length}',
              'formatted': formatted,
              'split': splitFormatted,
            },
          ),
        ),
      ),
    );
  }

  void _removeCheckpoint(int index) {
    if (index < 0 || index >= _checkpoints.length) return;
    setState(() {
      _checkpoints.removeAt(index);
      if (index < _checkpoints.length) {
        final prevElapsed = index == 0 ? 0 : _checkpoints[index - 1].elapsedSeconds;
        final next = _checkpoints[index];
        _checkpoints[index] = next.copyWith(
          splitSeconds: (next.elapsedSeconds - prevElapsed).clamp(0, 86400 * 7),
        );
      }
    });
    _saveTimerDraft();
  }

  Future<void> _editCheckpointTopic(int index) async {
    if (index < 0 || index >= _checkpoints.length) return;
    final cp = _checkpoints[index];
    final controller = TextEditingController(text: cp.topic);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? AsterConstants.surfaceCardDark : AsterConstants.surfaceCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AsterConstants.radiusLarge)),
          title: Text(
            ctx.tr('Tópico do Checkpoint #{num}', {'num': '${index + 1}'}),
            style: GoogleFonts.manrope(
              fontWeight: FontWeight.w800,
              color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: ctx.tr('O que você estudou neste bloco?'),
              hintText: ctx.tr('Ex.: Derivadas, Artigo 5º, Phrasal Verbs...'),
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(ctx.tr('Cancelar')),
            ),
            SoftClayPillButton(
              text: ctx.tr('Salvar'),
              onPressed: () => Navigator.of(ctx).pop(controller.text),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result == null || !mounted) return;
    setState(() {
      _checkpoints[index] = cp.copyWith(topic: result.trim());
    });
    _saveTimerDraft();
  }

  String _formatClock(int seconds) =>
      '${_formatHours(seconds)}:${_formatMinutes(seconds)}:${_formatSecs(seconds)}';

  String _formatSplitShort(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) return '${h}h ${m}m';
    if (s == 0) return '${m}m';
    return '${m}m ${s}s';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    RootScreen.activeTabListenable?.removeListener(_onRootTabChanged);
    _timer?.cancel();
    _secondsNotifier.dispose();
    _isTimerRunningNotifier.dispose();
    _activeSubjectNotifier.dispose();
    _sessionGoalMinutesNotifier.dispose();
    _ecosystemNotifier.dispose();
    _distributionDaysWindow.dispose();
    _hoveredDayLabel.dispose();
    _subjectController.dispose();
    _topicController.dispose();
    _durationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String _formatHours(int seconds) => (seconds ~/ 3600).toString().padLeft(2, '0');
  String _formatMinutes(int seconds) => ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
  String _formatSecs(int seconds) => (seconds % 60).toString().padLeft(2, '0');

  Future<void> _openSubjectPicker(List<Map<String, dynamic>> sessions) async {
    final subjects = DashboardAnalytics.collectAllUserSubjects(
      sessions: sessions,
      ecosystem: _ecosystemNotifier.value,
    );
    final customController = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? AsterConstants.surfaceCardDark : AsterConstants.surfaceCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AsterConstants.radiusLarge)),
          title: Text(
            ctx.tr('Disciplina da Sessão'),
            style: GoogleFonts.manrope(
              fontWeight: FontWeight.w800,
              color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
            ),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: subjects.map((subj) {
                    final selected = subj == _activeSubject;
                    return SoftClayChoiceChip(
                      label: subj,
                      selected: selected,
                      compact: true,
                      onTap: () {
                        _activeSubject = subj;
                        _activeSubjectNotifier.value = subj;
                        _saveTimerDraft();
                        Navigator.of(ctx).pop();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: customController,
                  decoration: InputDecoration(
                    labelText: ctx.tr('Ou digite outra disciplina'),
                    hintText: ctx.tr('Ex.: Cálculo II, Direito Constitucional...'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(ctx.tr('Cancelar')),
            ),
            SoftClayPillButton(
              text: ctx.tr('Aplicar'),
              onPressed: () {
                final custom = customController.text.trim();
                if (custom.isNotEmpty) {
                  _activeSubject = custom;
                  _activeSubjectNotifier.value = custom;
                  _saveTimerDraft();
                }
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    );
    customController.dispose();
  }

  Future<void> _openSessionGoalPicker() async {
    const options = [25, 45, 60, 90, 120, 180];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? AsterConstants.surfaceCardDark : AsterConstants.surfaceCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AsterConstants.radiusLarge)),
          title: Text(
            ctx.tr('Meta da Sessão Atual'),
            style: GoogleFonts.manrope(
              fontWeight: FontWeight.w800,
              color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
            ),
          ),
          content: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.map((mins) {
              final selected = _sessionGoalMinutes == mins;
              return SoftClayChoiceChip(
                label: DashboardAnalytics.formatCompactDuration(mins),
                selected: selected,
                compact: true,
                onTap: () {
                  _sessionGoalMinutes = mins;
                  _sessionGoalMinutesNotifier.value = mins;
                  _saveTimerDraft();
                  Navigator.of(ctx).pop();
                },
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Future<void> _openAddSessionModal({
    int? defaultDurationMinutes,
    List<String> suggestedSubjects = const [],
    bool fromTimer = false,
  }) async {
    if (fromTimer) {
      _syncTimerFromClock();
    }
    if (defaultDurationMinutes != null) {
      _durationController.text = defaultDurationMinutes.toString();
    } else if (_durationController.text.trim().isEmpty) {
      _durationController.text = _sessionGoalMinutes.toString();
    }
    _subjectController.text = _activeSubject;

    final segments = <_EditableCheckpointSegment>[];
    if (fromTimer && _checkpoints.isNotEmpty) {
      var prevElapsed = 0;
      for (final cp in _checkpoints) {
        final split = (cp.elapsedSeconds - prevElapsed).clamp(0, 86400 * 7);
        final mins = split > 0 ? (split / 60).round().clamp(1, 9999) : 1;
        segments.add(
          _EditableCheckpointSegment(
            startSeconds: prevElapsed,
            endSeconds: cp.elapsedSeconds,
            splitSeconds: split,
            subject: (cp.subject != null && cp.subject!.trim().isNotEmpty)
                ? cp.subject!.trim()
                : _activeSubject,
            topic: cp.topic,
            durationMinutes: mins,
          ),
        );
        prevElapsed = cp.elapsedSeconds;
      }
      if (_secondsElapsed > prevElapsed) {
        final trailingSplit = _secondsElapsed - prevElapsed;
        final trailingMins = (trailingSplit / 60).round().clamp(1, 9999);
        segments.add(
          _EditableCheckpointSegment(
            startSeconds: prevElapsed,
            endSeconds: _secondsElapsed,
            splitSeconds: trailingSplit,
            subject: _activeSubject,
            topic: '',
            durationMinutes: trailingMins,
          ),
        );
      }
    }

    var splitByCheckpoints = segments.isNotEmpty;
    String? modalError;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              backgroundColor: isDark ? AsterConstants.surfaceCardDark : AsterConstants.surfaceCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AsterConstants.radiusLarge),
              ),
              title: Text(
                ctx.tr('Registrar Sessão de Estudo'),
                style: GoogleFonts.manrope(
                  fontWeight: FontWeight.w800,
                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                ),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (segments.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                            borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                                  onTap: () => setModalState(() {
                                    splitByCheckpoints = true;
                                    modalError = null;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: splitByCheckpoints
                                          ? AsterTheme.primary(ctx)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      ctx.tr('Por checkpoints ({count})', {'count': '${segments.length}'}),
                                      style: GoogleFonts.manrope(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: splitByCheckpoints
                                            ? AsterTheme.onPrimary(ctx)
                                            : (isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                                  onTap: () => setModalState(() {
                                    splitByCheckpoints = false;
                                    modalError = null;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: !splitByCheckpoints
                                          ? AsterTheme.primary(ctx)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      ctx.tr('Sessão única'),
                                      style: GoogleFonts.manrope(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: !splitByCheckpoints
                                            ? AsterTheme.onPrimary(ctx)
                                            : (isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (splitByCheckpoints) ...[
                        for (int i = 0; i < segments.length; i++) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                              borderRadius: BorderRadius.circular(AsterConstants.radiusMedium),
                              border: Border.all(
                                color: AsterTheme.primary(ctx).withValues(alpha: 0.16),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AsterTheme.primary(ctx).withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                                      ),
                                      child: Text(
                                        ctx.tr('Bloco #{num}', {'num': '${i + 1}'}),
                                        style: GoogleFonts.manrope(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AsterTheme.primary(ctx),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${_formatClock(segments[i].startSeconds)} → ${_formatClock(segments[i].endSeconds)} (+${_formatSplitShort(segments[i].splitSeconds)})',
                                        style: GoogleFonts.manrope(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (segments.length > 1)
                                      IconButton(
                                        tooltip: ctx.tr('Remover bloco'),
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                        icon: Icon(
                                          Icons.close_rounded,
                                          size: 16,
                                          color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                                        ),
                                        onPressed: () {
                                          setModalState(() {
                                            final removed = segments.removeAt(i);
                                            removed.dispose();
                                            modalError = null;
                                          });
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: segments[i].topicController,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: ctx.tr('Tópico estudado'),
                                    hintText: ctx.tr('Ex.: Lista de exercícios, Capítulo 4...'),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: segments[i].subjectController,
                                        decoration: InputDecoration(
                                          isDense: true,
                                          labelText: ctx.tr('Disciplina'),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 1,
                                      child: TextField(
                                        controller: segments[i].durationController,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          isDense: true,
                                          labelText: ctx.tr('Minutos'),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ] else ...[
                        if (suggestedSubjects.isNotEmpty) ...[
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: suggestedSubjects.take(6).map((subj) {
                              final selected = _subjectController.text.trim() == subj;
                              return SoftClayChoiceChip(
                                label: subj,
                                selected: selected,
                                compact: true,
                                onTap: () {
                                  setModalState(() {
                                    _subjectController.text = subj;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: _subjectController,
                          decoration: InputDecoration(
                            labelText: ctx.tr('Disciplina (ex: Matemática, Cloud, Idiomas)'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _topicController,
                          decoration: InputDecoration(
                            labelText: ctx.tr('Tópico estudado'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _durationController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: ctx.tr('Duração em Minutos (ex: 60)'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [25, 45, 60, 90, 120].map((m) {
                            final selected = _durationController.text.trim() == m.toString();
                            return SoftClayChoiceChip(
                              label: DashboardAnalytics.formatCompactDuration(m),
                              selected: selected,
                              compact: true,
                              onTap: () {
                                setModalState(() {
                                  _durationController.text = m.toString();
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _notesController,
                        maxLines: 3,
                        decoration: InputDecoration(labelText: ctx.tr('Anotações e Insights')),
                      ),
                      if (modalError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          modalError!,
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.redAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    ctx.tr('Cancelar'),
                    style: GoogleFonts.manrope(
                      color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                    ),
                  ),
                ),
                SoftClayPillButton(
                  text: ctx.tr('Salvar Sessão'),
                  onPressed: () {
                    final notes =
                        _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null;

                    if (splitByCheckpoints) {
                      final parsedBlocks = <({String subject, String topic, int duration})>[];
                      for (int i = 0; i < segments.length; i++) {
                        final subj = segments[i].subjectController.text.trim();
                        final top = segments[i].topicController.text.trim();
                        final dur = int.tryParse(segments[i].durationController.text.trim()) ?? 0;
                        if (subj.isEmpty || top.isEmpty || dur <= 0) {
                          setModalState(() {
                            modalError = ctx.tr(
                              'Preencha disciplina, tópico e duração válida no Bloco #{num}.',
                              {'num': '${i + 1}'},
                            );
                          });
                          return;
                        }
                        parsedBlocks.add((subject: subj, topic: top, duration: dur));
                      }

                      Navigator.pop(ctx);
                      _activeSubject = parsedBlocks.last.subject;
                      _activeSubjectNotifier.value = parsedBlocks.last.subject;
                      _subjectController.clear();
                      _topicController.clear();
                      _durationController.clear();
                      _notesController.clear();
                      _resetTimer();

                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: AsterConstants.menta,
                            content: Text(
                              NoesisL10n.tr(
                                '{count} blocos de estudo registrados e métricas atualizadas!',
                                {'count': '${parsedBlocks.length}'},
                              ),
                            ),
                          ),
                        );
                      }

                      final now = DateTime.now();
                      Future.wait([
                        for (int i = 0; i < parsedBlocks.length; i++)
                          SupabaseService.addStudySession(
                            subject: parsedBlocks[i].subject,
                            topic: parsedBlocks[i].topic,
                            durationMinutes: parsedBlocks[i].duration,
                            studyDate: now,
                            notes: i == 0 ? notes : null,
                          ),
                      ]).then((_) {
                        _refreshEcosystemAndSubject();
                      }).catchError((e) {
                        debugPrint('Erro ao sincronizar blocos de estudo: $e');
                      });
                      return;
                    }

                    final subject = _subjectController.text.trim();
                    final topic = _topicController.text.trim();
                    final duration = int.tryParse(_durationController.text.trim()) ?? 0;

                    if (subject.isEmpty || topic.isEmpty || duration <= 0) {
                      setModalState(() {
                        modalError = ctx.tr('Preencha disciplina, tópico e duração maior que zero.');
                      });
                      return;
                    }

                    Navigator.pop(ctx);
                    _activeSubject = subject;
                    _activeSubjectNotifier.value = subject;
                    _subjectController.clear();
                    _topicController.clear();
                    _durationController.clear();
                    _notesController.clear();
                    if (fromTimer) {
                      _resetTimer();
                    }

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AsterConstants.menta,
                          content: Text(
                            NoesisL10n.tr('Sessão registrada e métricas atualizadas!'),
                          ),
                        ),
                      );
                    }

                    SupabaseService.addStudySession(
                      subject: subject,
                      topic: topic,
                      durationMinutes: duration,
                      studyDate: DateTime.now(),
                      notes: notes,
                    ).then((_) {
                      _refreshEcosystemAndSubject();
                    }).catchError((e) {
                      debugPrint('Erro ao sincronizar sessão de estudo: $e');
                    });
                  },
                ),
              ],
            );
          },
        );
      },
    );

    for (final seg in segments) {
      seg.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 28.0 : 16.0,
        vertical: 12.0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── Linha 1: Timer Hero & Horas Estudadas (últimos 7 dias reais) ───
          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _buildLoweredTimerHeroCard(isDark)),
                const SizedBox(width: 20),
                Expanded(flex: 2, child: _buildLoweredHoursStatsCard(isDark)),
              ],
            )
          else ...[
            _buildLoweredTimerHeroCard(isDark),
            const SizedBox(height: 16),
            _buildLoweredHoursStatsCard(isDark),
          ],

          const SizedBox(height: 18),

          // ─── Linha 2: Panorama Integrado (Meta Semanal, Simulados, Flashcards/Cadernos, Trilhas/Agenda) ───
          _buildEcosystemOverviewStrip(isDesktop, isDark),

          const SizedBox(height: 18),

          // ─── Linha 3: Distribuição & Consistência Funcional (182 dias) ───
          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: _buildLoweredDistributionCard(isDark)),
                const SizedBox(width: 20),
                Expanded(flex: 3, child: _buildLoweredHeatmapCard(isDark)),
              ],
            )
          else ...[
            _buildLoweredDistributionCard(isDark),
            const SizedBox(height: 16),
            _buildLoweredHeatmapCard(isDark),
          ],

          const SizedBox(height: 18),

          // ─── Linha 4: Sessões Recentes & Insight Funcional do Agente ───
          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _buildLoweredRecentSessionsCard(isDark)),
                const SizedBox(width: 20),
                Expanded(flex: 2, child: _buildLoweredAgentInsightCard(isDark)),
              ],
            )
          else ...[
            _buildLoweredRecentSessionsCard(isDark),
            const SizedBox(height: 16),
            _buildLoweredAgentInsightCard(isDark),
          ],

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildLoweredTimerHeroCard(bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const [];
        return _buildTimerHeroCard(sessions, isDark);
      },
    );
  }

  Widget _buildLoweredHoursStatsCard(bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const [];
        final stats = DashboardAnalytics.computeLast7DaysStats(sessions);
        return _buildHoursStatsCard(stats, isDark);
      },
    );
  }

  Widget _buildLoweredDistributionCard(bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const [];
        return ValueListenableBuilder<int?>(
          valueListenable: _distributionDaysWindow,
          builder: (context, daysWindow, _) {
            final distribution = DashboardAnalytics.computeSubjectDistribution(
              sessions,
              daysWindow: daysWindow,
            );
            return _buildDistributionCard(distribution, daysWindow, isDark);
          },
        );
      },
    );
  }

  Widget _buildLoweredHeatmapCard(bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const [];
        return ListenableBuilder(
          listenable: Listenable.merge([
            _ecosystemNotifier,
            ShopService.instance.streakProtectorsNotifier,
            ShopService.instance.transactionsNotifier,
            SupabaseService.consistencyRevisionNotifier,
            SupabaseService.isVipNotifier,
          ]),
          builder: (context, _) {
            final ecosystem = _ecosystemNotifier.value;
            final consistency = DashboardAnalytics.computeConsistencyStats(
              sessions,
              exams: ecosystem.savedExams,
              decks: ecosystem.decks,
              notebooks: ecosystem.notebooks,
              roadmaps: ecosystem.roadmaps,
              calendarEvents: ecosystem.calendarEvents,
              transactions: ShopService.instance.transactionsNotifier.value,
              recordedActivityCounts: SupabaseService.recordedConsistencyCountsByDay,
              protectedDates: ShopService.instance.protectedStreakDates,
            );
            return _buildHeatmapCard(consistency, isDark);
          },
        );
      },
    );
  }

  Widget _buildLoweredRecentSessionsCard(bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const [];
        final subjects = DashboardAnalytics.collectAllUserSubjects(
          sessions: sessions,
          ecosystem: _ecosystemNotifier.value,
        );
        return _buildRecentSessionsCard(sessions, subjects, isDark);
      },
    );
  }

  Widget _buildLoweredAgentInsightCard(bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, snapshot) {
        final sessions = snapshot.data ?? const [];
        return ValueListenableBuilder<DashboardEcosystemSnapshot>(
          valueListenable: _ecosystemNotifier,
          builder: (context, ecosystem, _) {
            return ValueListenableBuilder<int>(
              valueListenable: SupabaseService.weeklyGoalMinutesNotifier,
              builder: (context, weeklyGoalMinutes, _) {
                final consistency = DashboardAnalytics.computeConsistencyStats(
                  sessions,
                  exams: ecosystem.savedExams,
                  protectedDates: ShopService.instance.protectedStreakDates,
                );
                final currentWeekMinutes =
                    SupabaseService.computeCurrentWeekStudiedMinutes(sessions);
                final insight = DashboardAnalytics.buildInsight(
                  ecosystem,
                  sessions: sessions,
                  consistency: consistency,
                  weeklyGoalMinutes: weeklyGoalMinutes,
                  currentWeekMinutes: currentWeekMinutes,
                );
                if (_lastInsightMessage != insight.message) {
                  _lastInsightMessage = insight.message;
                  _scheduledReviewThisSession = false;
                }
                return _buildAgentInsightCard(
                  insight: insight,
                  ecosystem: ecosystem,
                  consistency: consistency,
                  weeklyGoalMinutes: weeklyGoalMinutes,
                  currentWeekMinutes: currentWeekMinutes,
                  isDark: isDark,
                );
              },
            );
          },
        );
      },
    );
  }

  // ─── Panorama Integrado com todos os novos recursos ───
  Widget _buildEcosystemOverviewStrip(bool isDesktop, bool isDark) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _sessionsStream,
      builder: (context, sessionSnap) {
        final sessions = sessionSnap.data ?? const [];
        final weekStudied = SupabaseService.computeCurrentWeekStudiedMinutes(sessions);
        final dayStudied = SupabaseService.computeTodayStudiedMinutes(sessions);

        return ListenableBuilder(
          listenable: Listenable.merge([
            SupabaseService.weeklyGoalMinutesNotifier,
            SupabaseService.dailyGoalMinutesNotifier,
            _ecosystemNotifier,
          ]),
          builder: (context, _) {
            final goalMinutes = SupabaseService.weeklyGoalMinutesNotifier.value;
            final dailyGoalMinutes = SupabaseService.dailyGoalMinutesNotifier.value;
            final hasWeeklyGoal = goalMinutes > 0;
            final hasDailyGoal = dailyGoalMinutes > 0;
            final ecosystem = _ecosystemNotifier.value;
            final goalPct = hasWeeklyGoal
                ? ((weekStudied / goalMinutes) * 100).round().clamp(0, 999)
                : 0;
            final dailySafe = hasDailyGoal ? dailyGoalMinutes : 1;
            final dailyProgress = (dayStudied / dailySafe).clamp(0.0, 1.0);
            final dailyPct = hasDailyGoal ? ((dayStudied / dailySafe) * 100).round().clamp(0, 999) : 0;
            final dailyReached = hasDailyGoal && dayStudied >= dailySafe;
            final avgExam = ecosystem.averageExamScore;
            final upcoming = ecosystem.upcomingEvents();

            final tiles = [
              _EcosystemTileData(
                key: const Key('dashboard_kpi_weekly_goal'),
                title: context.tr('Meta Semanal'),
                value: hasWeeklyGoal
                    ? '${SupabaseService.formatGoalDuration(weekStudied)} / ${SupabaseService.formatGoalDuration(goalMinutes)}'
                    : context.tr(
                        '{duration} na sem.',
                        {'duration': SupabaseService.formatGoalDuration(weekStudied)},
                      ),
                subtitle: hasWeeklyGoal
                    ? context.tr(
                        '{pct}% concluído · clique p/ editar',
                        {'pct': '$goalPct'},
                      )
                    : context.tr('Sem meta fixa · clique p/ definir'),
                icon: Icons.track_changes_rounded,
                color: AsterConstants.menta,
                onTap: () => showWeeklyGoalEditorDialog(
                  context,
                  currentWeekStudiedMinutes: weekStudied,
                  currentDayStudiedMinutes: dayStudied,
                ),
              ),
              _EcosystemTileData(
                key: const Key('dashboard_kpi_exams'),
                title: context.tr('Simulados'),
                value: ecosystem.examsCount == 1
                    ? context.tr('{count} feito', {'count': '${ecosystem.examsCount}'})
                    : context.tr('{count} feitos', {'count': '${ecosystem.examsCount}'}),
                subtitle: avgExam != null
                    ? context.tr('Média {avg}% de acerto', {'avg': '${avgExam.round()}'})
                    : context.tr('Crie um simulado com IA'),
                icon: Icons.assignment_turned_in_rounded,
                color: AsterTheme.primary(context),
                onTap: () => RootScreen.switchTab(1),
              ),
              _EcosystemTileData(
                key: const Key('dashboard_kpi_cards_notebooks'),
                title: context.tr('Flashcards & Cadernos'),
                value: context.tr(
                  '{count} p/ revisar',
                  {'count': '${ecosystem.cardsNeedingReview}'},
                ),
                subtitle: context.tr(
                  '{notebooks} cadernos · {notes} notas',
                  {
                    'notebooks': '${ecosystem.notebooksCount}',
                    'notes': '${ecosystem.notesCount}',
                  },
                ),
                icon: Icons.style_rounded,
                color: AsterConstants.ambar,
                onTap: () => RootScreen.switchTab(2),
              ),
              _EcosystemTileData(
                key: const Key('dashboard_kpi_roadmaps_calendar'),
                title: context.tr('Trilhas & Agenda'),
                value: context.tr(
                  '{pct}% das trilhas',
                  {'pct': '${ecosystem.overallRoadmapProgressPct}'},
                ),
                subtitle: context.tr(
                  '{roadmaps} trilha(s) · {events} evento(s) próx.',
                  {
                    'roadmaps': '${ecosystem.roadmapsCount}',
                    'events': '${upcoming.length}',
                  },
                ),
                icon: Icons.route_rounded,
                color: AsterConstants.coral,
                onTap: () => RootScreen.switchTab(8),
              ),
            ];

            final dailyGoalBanner = SoftClayCard.list(
              padding: EdgeInsets.zero,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('dashboard_kpi_daily_goal'),
                  borderRadius: BorderRadius.circular(AsterConstants.radiusLarge),
                  onTap: () => showDailyGoalEditorDialog(
                    context,
                    currentWeekStudiedMinutes: weekStudied,
                    currentDayStudiedMinutes: dayStudied,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isDesktop ? 18 : 14,
                      vertical: 12,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompactBanner = constraints.maxWidth < 460;
                        final editChip = Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AsterTheme.primary(context).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit_rounded, size: 12, color: AsterTheme.primary(context)),
                              const SizedBox(width: 4),
                              Text(
                                hasDailyGoal
                                    ? context.tr('Editar Diária')
                                    : context.tr('Definir Diária'),
                                style: GoogleFonts.manrope(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AsterTheme.primary(context),
                                ),
                              ),
                            ],
                          ),
                        );
                        final pctBadge = Text(
                          hasDailyGoal
                              ? context.tr('{pct}% hoje', {'pct': '$dailyPct'})
                              : context.tr('Modo livre'),
                          style: GoogleFonts.manrope(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: !hasDailyGoal
                                ? (isDark
                                    ? AsterConstants.textMutedDark
                                    : AsterConstants.textMuted)
                                : (dailyReached
                                    ? AsterConstants.menta
                                    : AsterTheme.primary(context)),
                          ),
                        );

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AsterTheme.primary(context).withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.today_rounded,
                                size: 17,
                                color: AsterTheme.primary(context),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          hasDailyGoal
                                              ? context.tr(
                                                  'Meta Diária · {studied} / {goal}',
                                                  {
                                                    'studied': SupabaseService.formatGoalDuration(dayStudied),
                                                    'goal': SupabaseService.formatGoalDuration(dailyGoalMinutes),
                                                  },
                                                )
                                              : context.tr(
                                                  'Meta Diária · {studied} hoje',
                                                  {
                                                    'studied': SupabaseService.formatGoalDuration(dayStudied),
                                                  },
                                                ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.manrope(
                                            fontSize: isCompactBanner ? 12.5 : 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                                          ),
                                        ),
                                      ),
                                      if (!isCompactBanner) ...[
                                        const SizedBox(width: 8),
                                        pctBadge,
                                      ],
                                    ],
                                  ),
                                  if (isCompactBanner) ...[
                                    const SizedBox(height: 5),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        pctBadge,
                                        editChip,
                                      ],
                                    ),
                                  ],
                                  if (hasDailyGoal) ...[
                                    const SizedBox(height: 6),
                                    LinearProgressIndicator(
                                      value: dailyProgress,
                                      minHeight: 5,
                                      borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                                      backgroundColor: AsterTheme.surfaceInset(context),
                                      valueColor: AlwaysStoppedAnimation(
                                        dailyReached
                                            ? AsterConstants.menta
                                            : AsterTheme.primary(context),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (!isCompactBanner) ...[
                              const SizedBox(width: 12),
                              editChip,
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isDesktop)
                  Row(
                    children: [
                      for (int i = 0; i < tiles.length; i++) ...[
                        Expanded(child: _buildEcosystemKpiCard(tiles[i], isDark)),
                        if (i < tiles.length - 1) const SizedBox(width: 14),
                      ],
                    ],
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 320 ? 2 : 1;
                      const spacing = 10.0;
                      final cardWidth = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: tiles.map((tile) {
                          return SizedBox(
                            width: cardWidth,
                            child: _buildEcosystemKpiCard(tile, isDark),
                          );
                        }).toList(),
                      );
                    },
                  ),
                const SizedBox(height: 12),
                dailyGoalBanner,
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildEcosystemKpiCard(_EcosystemTileData data, bool isDark) {
    return SoftClayCard.list(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: data.key,
          onTap: data.onTap,
          borderRadius: BorderRadius.circular(AsterConstants.radiusLarge),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: data.color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(data.icon, size: 19, color: data.color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        data.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                        ),
                      ),
                      Text(
                        data.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Widget: Timer Hero Card (Funcional com Laps, Matérias Reais e Meta Editável) ───
  Widget _buildTimerHeroCard(List<Map<String, dynamic>> sessions, bool isDark) {
    final subjects = DashboardAnalytics.collectAllUserSubjects(
      sessions: sessions,
      ecosystem: _ecosystemNotifier.value,
    );

    return SoftClayCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: _isTimerRunningNotifier,
                builder: (context, isRunning, _) {
                  return Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isRunning ? AsterConstants.menta : AsterConstants.ambar,
                      shape: BoxShape.circle,
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              Text(
                context.tr('SESSÃO EM ANDAMENTO'),
                style: GoogleFonts.manrope(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                ),
              ),
              const Spacer(),
              if (_checkpoints.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                  onTap: () => setState(() => _showCheckpointsList = !_showCheckpointsList),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AsterTheme.primary(context).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _checkpoints.length == 1
                              ? context.tr('{count} checkpoint', {'count': '${_checkpoints.length}'})
                              : context.tr('{count} checkpoints', {'count': '${_checkpoints.length}'}),
                          style: GoogleFonts.manrope(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AsterTheme.primary(context),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _showCheckpointsList ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          size: 14,
                          color: AsterTheme.primary(context),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final isCompactTimer = constraints.maxWidth < 430;
              final timerClock = ValueListenableBuilder<int>(
                valueListenable: _secondsNotifier,
                builder: (context, seconds, _) {
                  final fontSize = isCompactTimer ? 40.0 : 52.0;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${_formatHours(seconds)}:${_formatMinutes(seconds)}',
                        style: GoogleFonts.manrope(
                          fontSize: fontSize,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.5,
                          color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                        ),
                      ),
                      Text(
                        ':${_formatSecs(seconds)}',
                        style: GoogleFonts.manrope(
                          fontSize: fontSize,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.5,
                          color: AsterTheme.primary(context).withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  );
                },
              );

              final timerControls = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: [
                  // Botão Checkpoint / Volta
                  ValueListenableBuilder<int>(
                    valueListenable: _secondsNotifier,
                    builder: (context, seconds, _) {
                      final canMark = seconds > 0;
                      return Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                          borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                        ),
                        child: IconButton(
                          tooltip: canMark
                              ? context.tr('Marcar checkpoint na sessão')
                              : context.tr('Inicie o cronômetro para marcar um checkpoint'),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.flag_outlined,
                            size: 19,
                            color: (isDark ? AsterConstants.textLight : AsterConstants.textDark)
                                .withValues(alpha: canMark ? 1.0 : 0.35),
                          ),
                          onPressed: canMark ? _recordLap : null,
                        ),
                      );
                    },
                  ),

                  // Botão Zerar
                  ValueListenableBuilder<int>(
                    valueListenable: _secondsNotifier,
                    builder: (context, seconds, _) {
                      if (seconds == 0 && _checkpoints.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                          borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                        ),
                        child: IconButton(
                          tooltip: context.tr('Reiniciar cronômetro'),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 19,
                            color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                          ),
                          onPressed: _resetTimer,
                        ),
                      );
                    },
                  ),

                  // Botão Play / Pausar
                  ValueListenableBuilder<bool>(
                    valueListenable: _isTimerRunningNotifier,
                    builder: (context, isRunning, _) {
                      final primaryCol = AsterTheme.primary(context);
                      final onPrimaryCol = AsterTheme.onPrimary(context);
                      return Container(
                        decoration: BoxDecoration(
                          color: primaryCol,
                          borderRadius: const BorderRadius.all(Radius.circular(AsterConstants.radiusPill)),
                          boxShadow: AsterTheme.primaryShadow(context, primaryCol),
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                            onTap: isRunning ? _pauseTimer : _startTimer,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isCompactTimer ? 16 : 20,
                                vertical: 11,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                    color: onPrimaryCol,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isRunning ? context.tr('Pausar') : context.tr('Iniciar'),
                                    style: GoogleFonts.manrope(
                                      color: onPrimaryCol,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),

                  // Botão Concluir & Salvar
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AsterTheme.secondary(context).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.check_rounded, size: 20, color: AsterTheme.secondary(context)),
                      tooltip: context.tr('Concluir & Registrar no Diário'),
                      onPressed: () {
                        final mins = (_secondsElapsed / 60).ceil();
                        _openAddSessionModal(
                          defaultDurationMinutes: mins > 0 ? mins : _sessionGoalMinutes,
                          suggestedSubjects: subjects,
                          fromTimer: true,
                        );
                      },
                    ),
                  ),
                ],
              );

              if (isCompactTimer) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: timerClock),
                    const SizedBox(height: 12),
                    Center(child: timerControls),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  timerClock,
                  const Spacer(),
                  timerControls,
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ValueListenableBuilder<String>(
                valueListenable: _activeSubjectNotifier,
                builder: (context, activeSubject, _) {
                  return SoftClayTag(
                    label: activeSubject == NoesisL10n.tr('Geral', null, 'br') ? context.tr('Geral') : activeSubject,
                    color: AsterTheme.primary(context),
                    onTap: () => _openSubjectPicker(sessions),
                  );
                },
              ),
              ValueListenableBuilder<int>(
                valueListenable: _sessionGoalMinutesNotifier,
                builder: (context, goalMins, _) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                    onTap: _openSessionGoalPicker,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.tr(
                              'Meta da sessão: {duration}',
                              {'duration': DashboardAnalytics.formatCompactDuration(goalMins)},
                            ),
                            style: GoogleFonts.manrope(
                              fontSize: 12,
                              color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.edit_rounded,
                            size: 12,
                            color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          ValueListenableBuilder<int>(
            valueListenable: _secondsNotifier,
            builder: (context, seconds, _) {
              return ValueListenableBuilder<int>(
                valueListenable: _sessionGoalMinutesNotifier,
                builder: (context, goalMins, _) {
                  final safeGoalSeconds = goalMins > 0 ? goalMins * 60 : 1;
                  return LinearProgressIndicator(
                    value: (seconds / safeGoalSeconds).clamp(0.0, 1.0),
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                    backgroundColor: AsterTheme.surfaceInset(context),
                    valueColor: AlwaysStoppedAnimation(AsterTheme.primary(context)),
                  );
                },
              );
            },
          ),
          if (_checkpoints.isNotEmpty && _showCheckpointsList) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                borderRadius: BorderRadius.circular(AsterConstants.radiusMedium),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < _checkpoints.length; i++)
                    Padding(
                      padding: EdgeInsets.only(bottom: i == _checkpoints.length - 1 ? 0 : 6),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AsterTheme.primary(context).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                            ),
                            child: Text(
                              '#${i + 1}',
                              style: GoogleFonts.manrope(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: AsterTheme.primary(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formatClock(_checkpoints[i].elapsedSeconds),
                            style: GoogleFonts.manrope(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '+${_formatSplitShort(_checkpoints[i].splitSeconds)}',
                            style: GoogleFonts.manrope(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AsterTheme.secondary(context),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _editCheckpointTopic(i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                child: Text(
                                  _checkpoints[i].topic.isNotEmpty
                                      ? _checkpoints[i].topic
                                      : context.tr('Adicionar tópico...'),
                                  style: GoogleFonts.manrope(
                                    fontSize: 11.5,
                                    fontWeight: _checkpoints[i].topic.isNotEmpty
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: _checkpoints[i].topic.isNotEmpty
                                        ? (isDark ? AsterConstants.textLight : AsterConstants.textDark)
                                        : (isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: context.tr('Remover checkpoint'),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                            icon: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                            ),
                            onPressed: () => _removeCheckpoint(i),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── Widget: Horas Estudadas nos Últimos 7 Dias (Real) ───
  Widget _buildHoursStatsCard(DashboardSevenDaysStats stats, bool isDark) {
    final totalFormatted = DashboardAnalytics.formatReadableDuration(stats.totalMinutes);

    return SoftClayCard.list(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                context.tr('Horas estudadas'),
                style: GoogleFonts.manrope(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                ),
              ),
              Text(
                context.tr('últimos 7 dias'),
                style: GoogleFonts.manrope(
                  fontSize: 11,
                  color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                totalFormatted,
                style: GoogleFonts.manrope(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  stats.deltaLabel,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: stats.deltaPositive ? AsterConstants.menta : AsterConstants.coral,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          SizedBox(
            height: 72,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: stats.bars.map((bar) {
                return Tooltip(
                  message:
                      '${bar.fullDayLabel}: ${DashboardAnalytics.formatReadableDuration(bar.minutes)}',
                  child: _buildMiniBar(
                    bar.dayLetter,
                    bar.fraction,
                    isHighlight: bar.isToday,
                    hasActivity: bar.minutes > 0,
                    isDark: isDark,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBar(
    String day,
    double heightFraction, {
    bool isHighlight = false,
    bool hasActivity = false,
    bool isDark = false,
  }) {
    final primaryCol = AsterTheme.primary(context);
    final barColor = isHighlight
        ? primaryCol
        : hasActivity
            ? primaryCol.withValues(alpha: 0.42)
            : AsterTheme.surfaceInset(context);

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          width: 16,
          height: 44 * heightFraction,
          decoration: BoxDecoration(
            color: barColor,
            borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          day,
          style: GoogleFonts.manrope(
            fontSize: 10,
            fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w600,
            color: isHighlight ? primaryCol : AsterTheme.textMuted(context),
          ),
        ),
      ],
    );
  }

  // ─── Widget: Distribuição por Disciplina (Real + Filtro de Período) ───
  Widget _buildDistributionCard(
    Map<String, int> subjectMinutes,
    int? daysWindow,
    bool isDark,
  ) {
    final colors = [
      AsterTheme.accent(context, 0),
      AsterTheme.accent(context, 1),
      AsterTheme.accent(context, 2),
      AsterTheme.accent(context, 3),
      AsterTheme.primary(context),
    ];

    return SoftClayCard.list(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Distribuição'),
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                    ),
                  ),
                  Text(
                    context.tr('por disciplina'),
                    style: GoogleFonts.manrope(
                      fontSize: 11.5,
                      color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                  borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildWindowToggleChip(context.tr('7d'), 7, daysWindow == 7, isDark),
                    _buildWindowToggleChip(context.tr('30d'), 30, daysWindow == 30, isDark),
                    _buildWindowToggleChip(context.tr('Tudo'), null, daysWindow == null, isDark),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (subjectMinutes.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                borderRadius: BorderRadius.circular(AsterConstants.radiusMedium),
              ),
              child: Center(
                child: Text(
                  context.tr('Nenhum estudo registrado neste período ainda.'),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.manrope(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                  ),
                ),
              ),
            )
          else
            Row(
              children: [
                SizedBox(
                  width: 110,
                  height: 110,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RepaintBoundary(
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 36,
                            sections: subjectMinutes.entries.toList().asMap().entries.map((item) {
                              final color = colors[item.key % colors.length];
                              final val = item.value.value.toDouble();
                              return PieChartSectionData(
                                color: color,
                                value: val,
                                radius: 14,
                                showTitle: false,
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${subjectMinutes.length}',
                            style: GoogleFonts.manrope(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                            ),
                          ),
                          Text(
                            subjectMinutes.length == 1
                                ? context.tr('área')
                                : context.tr('áreas'),
                            style: GoogleFonts.manrope(
                              fontSize: 10,
                              color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),

                Expanded(
                  child: Column(
                    children: subjectMinutes.entries.toList().asMap().entries.map((item) {
                      final color = colors[item.key % colors.length];
                      final durationStr =
                          DashboardAnalytics.formatCompactDuration(item.value.value);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.value.key,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.manrope(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                                ),
                              ),
                            ),
                            Text(
                              durationStr,
                              style: GoogleFonts.manrope(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildWindowToggleChip(String label, int? value, bool selected, bool isDark) {
    final primaryCol = AsterTheme.primary(context);
    final onPrimaryCol = AsterTheme.onPrimary(context);
    return GestureDetector(
      onTap: () => _distributionDaysWindow.value = value,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? primaryCol : Colors.transparent,
          borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
        ),
        child: Text(
          label,
          style: GoogleFonts.manrope(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: selected ? onPrimaryCol : AsterTheme.textMuted(context),
          ),
        ),
      ),
    );
  }

  // ─── Widget: Consistência · 182 dias (Heatmap Real & Interativo) ───
  Widget _buildHeatmapCard(DashboardConsistencyStats consistency, bool isDark) {
    final streakStr = '${consistency.currentStreakDays}d';
    final bestStr = consistency.bestDayMinutes > 0
        ? DashboardAnalytics.formatCompactDuration(consistency.bestDayMinutes)
        : '0m';
    final mutedCol = isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted;
    final textCol = isDark ? AsterConstants.textLight : AsterConstants.textDark;

    Widget buildStreakStat() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('STREAK ATUAL'),
              style: GoogleFonts.manrope(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: mutedCol,
                letterSpacing: 0.5,
              ),
            ),
            Text(
              streakStr,
              key: const Key('dashboard_streak_value'),
              style: GoogleFonts.manrope(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: textCol,
              ),
            ),
          ],
        );

    Widget buildBestDayStat() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('MELHOR DIA'),
              style: GoogleFonts.manrope(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: mutedCol,
                letterSpacing: 0.5,
              ),
            ),
            Text(
              bestStr,
              key: const Key('dashboard_best_day_value'),
              style: GoogleFonts.manrope(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: textCol,
              ),
            ),
          ],
        );

    final heatmapWidget = ConsistencyHeatmap(
      columns: consistency.levels.length,
      rows: 7,
      levels: consistency.levels,
      datesGrid: consistency.datesGrid,
      minutesGrid: consistency.minutesGrid,
      activitiesGrid: consistency.activitiesGrid,
      protectedGrid: consistency.protectedGrid,
      onDayInspected: (label) {
        _hoveredDayLabel.value = label;
      },
    );

    return SoftClayCard.list(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Consistência'),
                      style: GoogleFonts.manrope(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: textCol,
                      ),
                    ),
                    ValueListenableBuilder<String?>(
                      valueListenable: _hoveredDayLabel,
                      builder: (context, hovered, _) {
                        return Text(
                          hovered ??
                              context.tr(
                                '{count} dia(s) ativo(s) · toque nos blocos',
                                {'count': '${consistency.activeDaysCount}'},
                              ),
                          style: GoogleFonts.manrope(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: hovered != null ? AsterConstants.menta : mutedCol,
                          ),
                        );
                      },
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${context.tr('Menos')} ',
                      style: GoogleFonts.manrope(
                        fontSize: 10,
                        color: mutedCol,
                      ),
                    ),
                    _buildDot(0, isDark: isDark),
                    _buildDot(1, isDark: isDark),
                    _buildDot(2, isDark: isDark),
                    _buildDot(3, isDark: isDark),
                    _buildDot(4, isDark: isDark),
                    Text(
                      ' ${context.tr('Mais')}',
                      style: GoogleFonts.manrope(
                        fontSize: 10,
                        color: mutedCol,
                      ),
                    ),
                    const SizedBox(width: 10),
                    ConsistencySlotRing(
                      filled: true,
                      size: 10,
                      strokeWidth: 1.9,
                      activeColor: AsterTheme.secondary(context),
                    ),
                    Text(
                      ' ${context.tr('Protegido')}',
                      style: GoogleFonts.manrope(
                        fontSize: 10,
                        color: mutedCol,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 500) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heatmapWidget,
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 20,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.start,
                      children: [
                        buildStreakStat(),
                        buildBestDayStat(),
                        _buildConsistencySealsSummary(context, isDark: isDark),
                      ],
                    ),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: heatmapWidget),
                  const SizedBox(width: 24),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      buildStreakStat(),
                      const SizedBox(height: 10),
                      buildBestDayStat(),
                      const SizedBox(height: 12),
                      _buildConsistencySealsSummary(context, isDark: isDark),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConsistencySealsSummary(BuildContext context, {required bool isDark}) {
    final shop = ShopService.instance;
    final seals = shop.streakProtectors;
    final maxSeals = shop.maxStreakProtectors;
    final activeCol = AsterTheme.secondary(context);
    final mutedCol = isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted;

    return Tooltip(
      message: context.tr(
        'Selos de Consistência preservam sua sequência automaticamente. Ganhe +1 grátis a cada 100 questões respondidas ou a cada 10h estudadas na semana (máx. {max} guardados).',
        {'max': '$maxSeals'},
      ),
      child: Column(
        key: const Key('dashboard_consistency_seals'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('SELOS'),
            style: GoogleFonts.manrope(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: mutedCol,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 118),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (int i = 0; i < maxSeals; i++)
                  ConsistencySlotRing(
                    filled: i < seals,
                    size: maxSeals > 5 ? 12 : 14,
                    strokeWidth: 1.8,
                    activeColor: activeCol,
                    emptyColor: mutedCol,
                  ),
                const SizedBox(width: 2),
                Text(
                  '$seals/$maxSeals',
                  key: const Key('dashboard_consistency_seals_value'),
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDot(int level, {bool isDark = false}) {
    return Container(
      width: 10,
      height: 10,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: ConsistencyHeatmap.colorForLevel(
          level,
          isDark: isDark,
          activeColor: AsterTheme.secondary(context),
          emptyColor: AsterTheme.surfaceInset(context),
        ),
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }

  // ─── Widget: Sessões Recentes Reais com Atalho para Diário de Estudos ───
  Widget _buildRecentSessionsCard(
    List<Map<String, dynamic>> realSessions,
    List<String> suggestedSubjects,
    bool isDark,
  ) {
    final palette = [
      AsterTheme.accent(context, 0),
      AsterTheme.accent(context, 1),
      AsterTheme.accent(context, 2),
      AsterTheme.accent(context, 3),
    ];

    return SoftClayCard.list(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr('Sessões recentes'),
                style: GoogleFonts.manrope(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => RootScreen.switchTab(7),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      context.tr('Abrir Diário'),
                      style: GoogleFonts.manrope(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                    onTap: () => _openAddSessionModal(suggestedSubjects: suggestedSubjects),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text(
                        context.tr('+ Nova Sessão'),
                        style: GoogleFonts.manrope(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AsterTheme.primary(context),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (realSessions.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                borderRadius: BorderRadius.circular(AsterConstants.radiusMedium),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.auto_stories_rounded,
                    size: 28,
                    color: AsterTheme.primary(context).withValues(alpha: 0.7),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr('Você ainda não registrou sessões de estudo.'),
                    style: GoogleFonts.manrope(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr('Use o cronômetro acima ou clique em + Nova Sessão para iniciar seu histórico.'),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.manrope(
                      fontSize: 11.5,
                      color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                    ),
                  ),
                ],
              ),
            )
          else
            ...realSessions.take(4).toList().asMap().entries.map((entry) {
              final idx = entry.key;
              final s = entry.value;
              final rawSub = (s['subject'] ?? '').toString().trim();
              final sub = rawSub.isEmpty ? context.tr('Estudo') : rawSub;
              final top = (s['topic'] ?? '').toString();
              final mins = (s['duration_minutes'] as num?)?.toInt() ?? 0;
              final notes = (s['notes'] ?? '').toString();
              final studyDate = (s['study_date'] ?? '').toString();
              final duration = DashboardAnalytics.formatCompactDuration(mins);
              final color = palette[idx % palette.length];

              return _buildSessionRow(
                title: top.isNotEmpty ? '$sub — $top' : sub,
                tag: sub,
                subtitle: notes.isNotEmpty ? notes : studyDate,
                duration: duration,
                color: color,
                onDelete: () async {
                  await SupabaseService.deleteStudySession(s['id'].toString());
                  await _refreshEcosystemAndSubject();
                },
                isDark: isDark,
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSessionRow({
    required String title,
    required String tag,
    required String subtitle,
    required String duration,
    required Color color,
    VoidCallback? onDelete,
    required bool isDark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AsterConstants.surfaceInsetDark : AsterConstants.surfaceInset,
            width: 1,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SoftClayTag(label: tag, color: color),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    fontSize: 11,
                    color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                duration,
                style: GoogleFonts.manrope(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                ),
              ),
              if (onDelete != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onDelete,
                  child: const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Icon(Icons.delete_outline_rounded, size: 16, color: AsterConstants.coral),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Widget: Sugestão do Agente (Totalmente Funcional & Conectado ao Ecossistema) ───
  Widget _buildAgentInsightCard({
    required DashboardInsight insight,
    required DashboardEcosystemSnapshot ecosystem,
    required DashboardConsistencyStats consistency,
    required int weeklyGoalMinutes,
    required int currentWeekMinutes,
    required bool isDark,
  }) {
    final spots = insight.accuracySpots;
    final hasChart = spots.length >= 2;
    final accuracyLabel = insight.latestAccuracyPct != null
        ? '${insight.latestAccuracyPct}%'
        : context.tr('Sem simulados');

    return SoftClayCard.list(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                context.tr('Sugestão do agente'),
                style: GoogleFonts.manrope(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
                  borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                ),
                child: Text(
                  'Noesis AI · ${insight.badgeLabel}',
                  style: GoogleFonts.manrope(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AsterTheme.primary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            insight.message,
            key: const Key('dashboard_insight_message'),
            style: GoogleFonts.manrope(
              fontSize: 12.5,
              height: 1.5,
              color: AsterTheme.text(context),
            ),
          ),
          const SizedBox(height: 16),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SoftClayPillButton(
                text: _scheduledReviewThisSession
                    ? context.tr('Revisão agendada ✓')
                    : context.tr('Agendar revisão'),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: _scheduledReviewThisSession ? AsterTheme.secondary(context) : null,
                onPressed: _scheduledReviewThisSession
                    ? null
                    : () => _scheduleRecommendedReview(insight),
              ),
              SoftClayPillButton(
                text: context.tr('Ver análise'),
                isSecondary: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                onPressed: () => _openFullAnalysisModal(
                  insight: insight,
                  ecosystem: ecosystem,
                  consistency: consistency,
                  weeklyGoalMinutes: weeklyGoalMinutes,
                  currentWeekMinutes: currentWeekMinutes,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('ACURÁCIA NOS SIMULADOS'),
                      style: GoogleFonts.manrope(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      accuracyLabel,
                      key: const Key('dashboard_accuracy_label'),
                      style: GoogleFonts.manrope(
                        fontSize: insight.latestAccuracyPct != null ? 20 : 14,
                        fontWeight: FontWeight.w900,
                        color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasChart)
                SizedBox(
                  width: 96,
                  height: 34,
                  child: RepaintBoundary(
                    child: LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        minX: 0,
                        maxX: (spots.length - 1).toDouble(),
                        minY: 0,
                        maxY: 100,
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            color: AsterTheme.secondary(context),
                            barWidth: 2.5,
                            isStrokeCapRound: true,
                            dotData: const FlDotData(show: false),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                TextButton(
                  onPressed: () => RootScreen.switchTab(1),
                  child: Text(
                    context.tr('Fazer simulado →'),
                    style: GoogleFonts.manrope(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AsterTheme.primary(context),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _scheduleRecommendedReview(DashboardInsight insight) async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 14, 0);
    final endTime = tomorrow.add(Duration(minutes: insight.recommendedDurationMinutes));

    await SupabaseService.addCalendarEvent(
      title: insight.recommendedReviewTitle,
      description: insight.recommendedReviewDescription,
      category: 'review',
      startTime: tomorrow,
      endTime: endTime,
    );

    if (!mounted) return;
    setState(() {
      _scheduledReviewThisSession = true;
    });
    await _refreshEcosystemAndSubject();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          backgroundColor: AsterConstants.menta,
          content: Text(
            NoesisL10n.tr(
              '"{title}" agendada para amanhã às 14:00!',
              {'title': insight.recommendedReviewTitle},
            ),
            style: const TextStyle(color: Colors.white),
          ),
          action: SnackBarAction(
            label: NoesisL10n.tr('Ver Agenda'),
            textColor: Colors.white,
            onPressed: () {
              messenger.hideCurrentSnackBar();
              RootScreen.switchTab(5);
            },
          ),
        ),
      );
  }

  Future<void> _openFullAnalysisModal({
    required DashboardInsight insight,
    required DashboardEcosystemSnapshot ecosystem,
    required DashboardConsistencyStats consistency,
    required int weeklyGoalMinutes,
    required int currentWeekMinutes,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CognitiveAnalysisDialog(
        insight: insight,
        ecosystem: ecosystem,
        consistency: consistency,
        weeklyGoalMinutes: weeklyGoalMinutes,
        currentWeekMinutes: currentWeekMinutes,
      ),
    );
  }
}

class _EcosystemTileData {
  const _EcosystemTileData({
    required this.key,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final Key key;
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _CognitiveAnalysisDialog extends StatefulWidget {
  const _CognitiveAnalysisDialog({
    required this.insight,
    required this.ecosystem,
    required this.consistency,
    required this.weeklyGoalMinutes,
    required this.currentWeekMinutes,
  });

  final DashboardInsight insight;
  final DashboardEcosystemSnapshot ecosystem;
  final DashboardConsistencyStats consistency;
  final int weeklyGoalMinutes;
  final int currentWeekMinutes;

  @override
  State<_CognitiveAnalysisDialog> createState() => _CognitiveAnalysisDialogState();
}

class _CognitiveAnalysisDialogState extends State<_CognitiveAnalysisDialog> {
  String? _aiPlan;
  bool _isGeneratingAi = false;

  Future<void> _generateAiRecommendations() async {
    setState(() => _isGeneratingAi = true);
    try {
      final aiLang = NoesisLocaleService.activeAiLanguageName;
      final prompt = NoesisL10n.tr(
        'Com base nos dados reais deste estudante no Noesis, gere um plano prático curto (3 tópicos objetivos obrigatoriamente no idioma {aiLang}):\n'
        '- Meta semanal: {week} / {goal}\n'
        '- Streak atual: {streak} dias | Melhor dia: {bestDay}\n'
        '- Simulados feitos: {exams} | Média: {avg}%\n'
        '- Flashcards pendentes: {pending} de {totalCards}\n'
        '- Trilhas ativas: {roadmaps} ({pct}% concluído)\n'
        '- Principal alerta atual: {insight}',
        {
          'aiLang': aiLang,
          'week': SupabaseService.formatGoalDuration(widget.currentWeekMinutes),
          'goal': SupabaseService.formatGoalDuration(widget.weeklyGoalMinutes),
          'streak': widget.consistency.currentStreakDays,
          'bestDay': DashboardAnalytics.formatReadableDuration(widget.consistency.bestDayMinutes),
          'exams': widget.ecosystem.examsCount,
          'avg': widget.ecosystem.averageExamScore?.round() ?? 0,
          'pending': widget.ecosystem.cardsNeedingReview,
          'totalCards': widget.ecosystem.totalCards,
          'roadmaps': widget.ecosystem.roadmapsCount,
          'pct': widget.ecosystem.overallRoadmapProgressPct,
          'insight': widget.insight.message,
        },
      );
      final response = await GeminiService.executeAgentChat(
        userMessage: prompt,
        history: [],
      );
      if (mounted) {
        setState(() {
          _aiPlan = response;
          _isGeneratingAi = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _aiPlan = NoesisL10n.tr(
            'Não foi possível gerar a análise com IA agora: {error}',
            {'error': '$e'},
          );
          _isGeneratingAi = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final avgExam = widget.ecosystem.averageExamScore;
    final nextStep = widget.ecosystem.nextRoadmapStep;

    return Dialog(
      backgroundColor: isDark ? AsterConstants.surfaceCardDark : AsterConstants.surfaceCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AsterConstants.radiusLarge)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AsterTheme.primary(context).withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.insights_rounded, size: 20, color: AsterTheme.primary(context)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Diagnóstico Completo de Estudos'),
                          style: GoogleFonts.manrope(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                          ),
                        ),
                        Text(
                          context.tr('Visão consolidada do seu desempenho no ecossistema Noesis'),
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              _buildMetricBlock(
                isDark: isDark,
                color: AsterConstants.menta,
                title: context.tr('Ritmo Semanal & Consistência'),
                body: context.tr(
                  'Semana atual: {current} / {goal} · Streak: {streak}d · Melhor dia: {best}',
                  {
                    'current': SupabaseService.formatGoalDuration(widget.currentWeekMinutes),
                    'goal': SupabaseService.formatGoalDuration(widget.weeklyGoalMinutes),
                    'streak': '${widget.consistency.currentStreakDays}',
                    'best': DashboardAnalytics.formatReadableDuration(widget.consistency.bestDayMinutes),
                  },
                ),
              ),
              const SizedBox(height: 10),
              _buildMetricBlock(
                isDark: isDark,
                color: AsterTheme.primary(context),
                title: context.tr('Simulados'),
                body: widget.ecosystem.examsCount == 0
                    ? context.tr('Nenhum simulado concluído ainda.')
                    : context.tr(
                        '{count} simulado(s) concluído(s) · Média geral de {avg}%',
                        {
                          'count': '${widget.ecosystem.examsCount}',
                          'avg': '${avgExam?.round() ?? 0}',
                        },
                      ),
              ),
              const SizedBox(height: 10),
              _buildMetricBlock(
                isDark: isDark,
                color: AsterConstants.ambar,
                title: context.tr('Flashcards & Cadernos'),
                body: context.tr(
                  '{pending} cards pendentes de {total} totais · {notebooks} cadernos com {notes} anotações.',
                  {
                    'pending': '${widget.ecosystem.cardsNeedingReview}',
                    'total': '${widget.ecosystem.totalCards}',
                    'notebooks': '${widget.ecosystem.notebooksCount}',
                    'notes': '${widget.ecosystem.notesCount}',
                  },
                ),
              ),
              const SizedBox(height: 10),
              _buildMetricBlock(
                isDark: isDark,
                color: AsterConstants.coral,
                title: context.tr('Trilhas (Roadmap)'),
                body: nextStep == null
                    ? context.tr(
                        '{count} trilha(s) · {pct}% concluído.',
                        {
                          'count': '${widget.ecosystem.roadmapsCount}',
                          'pct': '${widget.ecosystem.overallRoadmapProgressPct}',
                        },
                      )
                    : context.tr(
                        '{pct}% concluído · Próxima etapa: "{step}" ({roadmap}).',
                        {
                          'pct': '${widget.ecosystem.overallRoadmapProgressPct}',
                          'step': nextStep.step.title,
                          'roadmap': nextStep.roadmap.title,
                        },
                      ),
              ),

              if (_aiPlan != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AsterTheme.primary(context).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AsterConstants.radiusMedium),
                    border: Border.all(color: AsterTheme.primary(context).withValues(alpha: 0.25)),
                  ),
                  child: MarkdownBody(
                    data: _aiPlan!,
                    selectable: true,
                    styleSheet: MarkdownStyleSheet(
                      p: GoogleFonts.manrope(
                        fontSize: 12.5,
                        height: 1.55,
                        color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                      ),
                      strong: GoogleFonts.manrope(
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : AsterConstants.textDark,
                      ),
                      em: GoogleFonts.manrope(
                        fontStyle: FontStyle.italic,
                        color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                      ),
                      h1: GoogleFonts.manrope(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : AsterConstants.textDark,
                      ),
                      h2: GoogleFonts.manrope(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : AsterConstants.textDark,
                      ),
                      h3: GoogleFonts.manrope(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : AsterConstants.textDark,
                      ),
                      listBullet: GoogleFonts.manrope(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AsterTheme.primary(context),
                      ),
                      listIndent: 16,
                      blockSpacing: 8,
                      code: GoogleFonts.jetBrainsMono(
                        fontSize: 11.5,
                        backgroundColor: isDark
                            ? const Color(0xFF1E202E)
                            : AsterConstants.surfaceInset.withValues(alpha: 0.5),
                        color: AsterTheme.primary(context),
                      ),
                      blockquote: GoogleFonts.manrope(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Flexible(
                    child: OutlinedButton.icon(
                      onPressed: _isGeneratingAi ? null : _generateAiRecommendations,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AsterTheme.primary(context),
                        side: BorderSide(
                          color: AsterTheme.primary(context).withValues(alpha: 0.45),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AsterConstants.radiusPill),
                        ),
                      ),
                      icon: _isGeneratingAi
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 16),
                      label: Text(
                        _isGeneratingAi
                            ? context.tr('Analisando...')
                            : context.tr('Gerar plano com Noesis AI'),
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IntrinsicWidth(
                    child: SoftClayPillButton(
                      text: context.tr('Ir para módulo'),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                      onPressed: () {
                        Navigator.of(context).pop();
                        RootScreen.switchTab(widget.insight.targetTab);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricBlock({
    required bool isDark,
    required Color color,
    required String title,
    required String body,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AsterConstants.surfaceAltDark : AsterConstants.surfaceAlt,
        borderRadius: BorderRadius.circular(AsterConstants.radiusMedium),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.manrope(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AsterConstants.textLight : AsterConstants.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: GoogleFonts.manrope(
                    fontSize: 12,
                    color: isDark ? AsterConstants.textMutedDark : AsterConstants.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Widget de Heatmap de Consistência Otimizado com CustomPainter, células em blocos arredondados
/// inspirados na landing page, preenchimento responsivo em telas largas e inspeção por toque/hover.
class ConsistencyHeatmap extends StatefulWidget {
  final int columns;
  final int rows;
  final List<List<int>>? levels;
  final List<List<DateTime>>? datesGrid;
  final List<List<int>>? minutesGrid;
  final List<List<int>>? activitiesGrid;
  final List<List<bool>>? protectedGrid;
  final ValueChanged<String?>? onDayInspected;

  const ConsistencyHeatmap({
    super.key,
    this.columns = 26,
    this.rows = 7,
    this.levels,
    this.datesGrid,
    this.minutesGrid,
    this.activitiesGrid,
    this.protectedGrid,
    this.onDayInspected,
  });

  static Color colorForLevel(
    int level, {
    bool isDark = false,
    Color? activeColor,
    Color? emptyColor,
  }) {
    final base = activeColor ?? AsterConstants.menta;
    switch (level) {
      case 4:
        return base;
      case 3:
        return base.withValues(alpha: 0.7);
      case 2:
        return base.withValues(alpha: 0.45);
      case 1:
        return base.withValues(alpha: 0.22);
      default:
        return emptyColor ?? (isDark ? AsterConstants.surfaceInsetDark : AsterConstants.surfaceInset);
    }
  }

  @override
  State<ConsistencyHeatmap> createState() => _ConsistencyHeatmapState();
}

class _ConsistencyHeatmapState extends State<ConsistencyHeatmap> {
  ({int col, int row})? _selectedCell;

  void _inspectOffset(
    Offset localPos,
    Size size, {
    required double cellSize,
    required double gap,
  }) {
    if (localPos.dx < 0 ||
        localPos.dy < 0 ||
        localPos.dx > size.width ||
        localPos.dy > size.height) {
      return;
    }
    final double step = cellSize + gap;
    final col = (localPos.dx / step).floor().clamp(0, widget.columns - 1);
    final row = (localPos.dy / step).floor().clamp(0, widget.rows - 1);

    if (_selectedCell?.col != col || _selectedCell?.row != row) {
      setState(() {
        _selectedCell = (col: col, row: row);
      });
    }

    if (widget.onDayInspected == null ||
        widget.datesGrid == null ||
        widget.minutesGrid == null) {
      return;
    }

    final date = widget.datesGrid![col][row];
    final mins = widget.minutesGrid![col][row];
    final acts = widget.activitiesGrid != null &&
            col < widget.activitiesGrid!.length &&
            row < widget.activitiesGrid![col].length
        ? widget.activitiesGrid![col][row]
        : 0;
    final isProtected = widget.protectedGrid != null &&
        col < widget.protectedGrid!.length &&
        row < widget.protectedGrid![col].length &&
        widget.protectedGrid![col][row];
    final dateStr =
        '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
    final String durStr;
    if (mins > 0 && acts > 1) {
      durStr = NoesisL10n.tr(
        '{duration} · {count} atividades',
        {
          'duration': DashboardAnalytics.formatReadableDuration(mins),
          'count': '$acts',
        },
      );
    } else if (mins > 0) {
      durStr = NoesisL10n.tr(
        '{duration} estudados',
        {'duration': DashboardAnalytics.formatReadableDuration(mins)},
      );
    } else if (acts > 0) {
      durStr = acts == 1
          ? NoesisL10n.tr('{count} atividade registrada', {'count': '$acts'})
          : NoesisL10n.tr('{count} atividades registradas', {'count': '$acts'});
    } else if (isProtected) {
      durStr = NoesisL10n.tr('Dia protegido (Selo de Consistência)');
    } else {
      durStr = NoesisL10n.tr('Sem registro');
    }
    widget.onDayInspected!('$dateStr: $durStr');
  }

  void _clearInspection() {
    if (_selectedCell != null) {
      setState(() => _selectedCell = null);
    }
    widget.onDayInspected?.call(null);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeCol = AsterTheme.secondary(context);
    final emptyCol = AsterTheme.surfaceInset(context);
    final textCol = isDark ? AsterConstants.textLight : AsterConstants.textDark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = widget.columns.clamp(1, 53);
        final rows = widget.rows.clamp(1, 7);
        const double minCellSize = 11.5;
        const double maxCellSize = 26.0;
        const double minGap = 3.5;
        final double minGridWidth = cols * minCellSize + (cols - 1) * minGap;

        final bool hasBoundedWidth = constraints.hasBoundedWidth && constraints.maxWidth.isFinite;
        final bool needsScroll = !hasBoundedWidth || constraints.maxWidth < minGridWidth;

        double cellSize;
        double gap;

        if (!hasBoundedWidth) {
          cellSize = 13.0;
          gap = 4.0;
        } else if (needsScroll) {
          cellSize = 12.5;
          gap = 3.5;
        } else {
          final availW = constraints.maxWidth;
          final baseGap = (availW * 0.0075).clamp(4.0, 8.0);
          final rawCell = (availW - baseGap * (cols - 1)) / cols;
          if (rawCell <= maxCellSize) {
            cellSize = rawCell.clamp(minCellSize, maxCellSize);
            gap = baseGap;
          } else {
            cellSize = maxCellSize;
            gap = cols > 1
                ? ((availW - cols * cellSize) / (cols - 1)).clamp(4.0, 12.0)
                : 4.0;
          }
        }

        final double gridWidth = cols * cellSize + (cols - 1) * gap;
        final double gridHeight = rows * cellSize + (rows - 1) * gap;
        final size = Size(gridWidth, gridHeight);

        final painterWidget = RepaintBoundary(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onHover: (event) => _inspectOffset(
              event.localPosition,
              size,
              cellSize: cellSize,
              gap: gap,
            ),
            onExit: (_) => _clearInspection(),
            child: GestureDetector(
              onTapDown: (details) => _inspectOffset(
                details.localPosition,
                size,
                cellSize: cellSize,
                gap: gap,
              ),
              child: CustomPaint(
                size: size,
                painter: _HeatmapPainter(
                  columns: cols,
                  rows: rows,
                  cellSize: cellSize,
                  gap: gap,
                  levels: widget.levels,
                  protectedGrid: widget.protectedGrid,
                  selectedCol: _selectedCell?.col,
                  selectedRow: _selectedCell?.row,
                  isDark: isDark,
                  activeColor: activeCol,
                  emptyColor: emptyCol,
                  textColor: textCol,
                ),
              ),
            ),
          ),
        );

        if (needsScroll && hasBoundedWidth) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: painterWidget,
          );
        }
        if (hasBoundedWidth && constraints.maxWidth > gridWidth + 2) {
          return Align(
            alignment: Alignment.center,
            child: painterWidget,
          );
        }
        return painterWidget;
      },
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  final int columns;
  final int rows;
  final double cellSize;
  final double gap;
  final List<List<int>>? levels;
  final List<List<bool>>? protectedGrid;
  final int? selectedCol;
  final int? selectedRow;
  final bool isDark;
  final Color activeColor;
  final Color emptyColor;
  final Color textColor;

  _HeatmapPainter({
    required this.columns,
    required this.rows,
    required this.cellSize,
    required this.gap,
    this.levels,
    this.protectedGrid,
    this.selectedCol,
    this.selectedRow,
    this.isDark = false,
    required this.activeColor,
    required this.emptyColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double step = cellSize + gap;
    final double cornerRadius = (cellSize * 0.28).clamp(3.0, 6.0);
    final double ringStroke = (cellSize * 0.13).clamp(1.4, 2.2);

    final paint = Paint()..style = PaintingStyle.fill;
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringStroke
      ..color = activeColor;
    final selectionBorderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Color.lerp(activeColor, textColor, 0.28) ?? activeColor;

    for (int col = 0; col < columns; col++) {
      final double x = col * step;
      for (int row = 0; row < rows; row++) {
        final double y = row * step;
        final int level;
        if (levels != null && col < levels!.length && row < levels![col].length) {
          level = levels![col][row];
        } else {
          level = 0;
        }

        final isProtected = protectedGrid != null &&
            col < protectedGrid!.length &&
            row < protectedGrid![col].length &&
            protectedGrid![col][row];
        final isSelected = selectedCol == col && selectedRow == row;

        final rect = Rect.fromLTWH(x, y, cellSize, cellSize);
        final rrect = RRect.fromRectAndRadius(
          isSelected ? rect.inflate(1.0) : rect,
          Radius.circular(cornerRadius),
        );

        if (isProtected && level == 0) {
          paint.color = activeColor.withValues(alpha: 0.14);
          canvas.drawRRect(rrect, paint);
          canvas.drawRRect(rrect.deflate(ringStroke / 2), ringPaint);
        } else {
          paint.color = ConsistencyHeatmap.colorForLevel(
            level,
            isDark: isDark,
            activeColor: activeColor,
            emptyColor: emptyColor,
          );
          canvas.drawRRect(rrect, paint);
        }

        if (isSelected) {
          canvas.drawRRect(rrect, selectionBorderPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HeatmapPainter oldDelegate) {
    return oldDelegate.columns != columns ||
        oldDelegate.rows != rows ||
        oldDelegate.cellSize != cellSize ||
        oldDelegate.gap != gap ||
        oldDelegate.levels != levels ||
        oldDelegate.protectedGrid != protectedGrid ||
        oldDelegate.selectedCol != selectedCol ||
        oldDelegate.selectedRow != selectedRow ||
        oldDelegate.isDark != isDark ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.emptyColor != emptyColor ||
        oldDelegate.textColor != textColor;
  }
}
