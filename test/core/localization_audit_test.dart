import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/localization/noesis_l10n.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const all15Codes = [
    'ar',
    'br',
    'cn',
    'de',
    'en',
    'es',
    'fr',
    'id',
    'it',
    'jp',
    'kr',
    'nl',
    'pt',
    'ru',
    'vn',
  ];

  tearDown(() async {
    await NoesisLocaleService.resetForTesting();
  });

  group('15-Language Static .tr(...) Completeness & Parity Audit', () {
    test('All 15 maps have 100% key parity, zero empty values, and identical placeholders', () {
      expect(NoesisL10n.translations.keys.toSet(), equals(all15Codes.toSet()));

      final brMap = NoesisL10n.translations['br']!;
      expect(brMap.length, greaterThanOrEqualTo(3550));
      final brKeys = brMap.keys.toSet();
      final tokenRegex = RegExp(r'\{[a-zA-Z0-9_]+\}');

      for (final code in all15Codes) {
        final langMap = NoesisL10n.translations[code]!;
        final missing = brKeys.difference(langMap.keys.toSet());
        final extra = langMap.keys.toSet().difference(brKeys);
        expect(missing, isEmpty, reason: '$code missing keys: ${missing.take(10)}');
        expect(extra, isEmpty, reason: '$code extra keys: ${extra.take(10)}');

        for (final entry in langMap.entries) {
          expect(
            entry.value.trim().isNotEmpty,
            isTrue,
            reason: '$code has empty translation for "${entry.key}"',
          );
          final expectedTokens =
              tokenRegex.allMatches(entry.key).map((m) => m.group(0)!).toSet();
          final actualTokens =
              tokenRegex.allMatches(entry.value).map((m) => m.group(0)!).toSet();
          expect(
            actualTokens,
            equals(expectedTokens),
            reason:
                '$code placeholder mismatch on "${entry.key}": expected $expectedTokens, got $actualTokens',
          );
        }
      }
    });

    test('Every static .tr(...) and trContext(...) literal in lib/ (including \${...}) exists in all 15 maps', () {
      final libDir = Directory('lib');
      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.replaceAll('\\', '/').contains('/localization/translations/'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      expect(dartFiles.length, greaterThanOrEqualTo(80));

      final brMap = NoesisL10n.translations['br']!;
      final missingCalls = <String>[];

      for (final file in dartFiles) {
        final rel = file.path.replaceAll('\\', '/');
        final extracted = _extractStaticTrKeys(file.readAsStringSync());
        for (final found in extracted) {
          if (!brMap.containsKey(found.key)) {
            missingCalls.add('$rel:${found.line} -> "${found.key}"');
          }
        }
      }

      expect(
        missingCalls,
        isEmpty,
        reason: 'Missing .tr(...) keys in lib/: ${missingCalls.take(15).join("\n")}',
      );
    });

    test('All 39 newly added and spotlight keys resolve cleanly across en, jp, ar, de, and pt', () {
      const requiredKeys = [
        'Menos',
        'Mais',
        'Protegido',
        'Streak',
        'Acertou! (+3 Insights)',
        'Acertou! (+3 Insights) ',
        'Livre',
        '{start} às {end}',
        'truncado',
        'arquivo',
        'Disciplina inferida: {subject}',
        'P: {front} | R: {back}',
        'P: {front}',
        'R: {back}',
        '\n...[conteúdo truncado pelo limite do prompt]',
        '1. Diagnóstico do Período',
        'Nenhuma sessão cronometrada ou registrada neste período ainda.',
        '2. Evolução ao Longo do Tempo',
        'Continue registrando sessões e simulados para formar sua série histórica de evolução.',
        '3. Pontos de Atenção & Lacunas',
        'O volume de horas caiu frente ao ciclo anterior; blocos menores de 25–45 min ajudam a retomar a constância.',
        'Inclua pelo menos 1 simulado diagnóstico para medir acurácia objetiva além do tempo de estudo.',
        '4. Plano Prático para os Próximos Dias',
        '**Prioridade 2:** Fazer um simulado de **15 a 30 questões** focado na disciplina de menor nota e ler o review questão a questão.',
        '**Prioridade 3:** Revisar **1 a 2 notas** sinalizadas nos Cadernos para fixar os conceitos-chave.',
        'Próxima',
        'Sem título',
        'Médio',
        'médio/avançado',
        'Médio / Prático',
        'CompTIA Security+ SY0-701 & OWASP Top 10',
        '90 Q / Dia · TRI',
        '1ª Fase · 90 Q',
        '1ª Fase · 72 Q',
        '1ª Fase · 48 Q',
        '120 Q · EM',
        '1–36 · 4 Alt',
        'DELE B1/B2/C1 · Comprensión de Lectura, Léxico/Subjuntivo e EIE',
        'N5 a N1',
        'Português · INEP',
        'Equipe Aster',
        'Retorne estritamente um array JSON válido (respeitando o idioma solicitado no prompt: {aiLang}).',
        'Retorne estritamente um array JSON válido contendo 1 objeto com title e steps (idioma de saída: {aiLang}).',
      ];

      for (final code in all15Codes) {
        final map = NoesisL10n.translations[code]!;
        for (final key in requiredKeys) {
          expect(map.containsKey(key), isTrue, reason: '$code missing "$key"');
          expect(map[key]!.trim(), isNotEmpty);
        }
      }

      // European Portuguese (pt) preserves pt-PT lexical distinctions over pt-BR
      expect(NoesisL10n.tr('arquivo', null, 'br'), equals('arquivo'));
      expect(NoesisL10n.tr('arquivo', null, 'pt'), equals('ficheiro'));
      expect(NoesisL10n.tr('USUÁRIO', null, 'pt'), equals('UTILIZADOR'));
      expect(NoesisL10n.tr('120 Q · EM', null, 'pt'), equals('120 Q · Sec.'));

      // Non-PT locales receive non-Portuguese translations
      expect(NoesisL10n.tr('Menos', null, 'en'), equals('Less'));
      expect(NoesisL10n.tr('Protegido', null, 'jp'), equals('保護済み'));
      expect(NoesisL10n.tr('Acertou! (+3 Insights) ', null, 'ar'), isNot(contains('Acertou')));
      expect(NoesisL10n.tr('Médio', null, 'de'), equals('Mittel'));

      // Residual regression checks from M_FIX_1 Iteration 2
      expect(
        NoesisL10n.translations['nl']!['{count} checkpoints'],
        equals('{count} controlepunten'),
      );
      expect(
        NoesisL10n.translations['nl']!['{streak}d streak'],
        equals('{streak}d reeks'),
      );
      expect(
        NoesisL10n.translations['es']!['Stopwatch'],
        equals('Cronómetro'),
      );
      expect(
        NoesisL10n.translations['jp']!['O sistema operacional cognitivo que '],
        equals('学習を最適化する認知OS、'),
      );
      expect(
        NoesisL10n.translations['jp']!['O sistema operacional cognitivo que '],
        isNot(equals('あなたと一緒に学ぶ')),
      );
    });
  });

  group('Zero Untranslated / Leaked Entries Audit Inside lang_*.dart', () {
    test('Cross-file and per-language leaks from audit are genuinely translated', () {
      final enMap = NoesisL10n.translations['en']!;
      final brMap = NoesisL10n.translations['br']!;

      // 1. 'United Kingdom / Global' translated in all 14 non-en maps
      for (final code in all15Codes.where((c) => c != 'en')) {
        expect(
          NoesisL10n.translations[code]!['United Kingdom / Global'],
          isNot(equals('United Kingdom / Global')),
          reason: '$code leaked "United Kingdom / Global"',
        );
      }

      // 2. Exam Blueprint template translated in all 14 non-en maps
      final blueprintKey = brMap.keys.firstWhere((k) => k.startsWith('# {name} ({badge})'));
      for (final code in all15Codes.where((c) => c != 'en')) {
        expect(
          NoesisL10n.translations[code]![blueprintKey],
          isNot(equals(enMap[blueprintKey])),
          reason: '$code leaked English Exam Blueprint template',
        );
      }

      // 3. '{curr}/{total} ({loaded} pr.)' does not leak 'pr.' outside br/pt
      for (final code in all15Codes.where((c) => c != 'br' && c != 'pt')) {
        expect(
          NoesisL10n.translations[code]!['{curr}/{total} ({loaded} pr.)'],
          isNot(contains('pr.')),
          reason: '$code leaked Portuguese "pr." abbreviation',
        );
      }

      // 4. Arabic & Japanese filename/email placeholders
      expect(NoesisL10n.translations['ar']!['exemplo@aster.app'], isNot(contains('exemplo')));
      expect(NoesisL10n.translations['cn']!['exemplo@aster.app'], isNot(contains('exemplo')));
      expect(
        NoesisL10n.translations['ar']!['caderno_biologia.pdf · p. 12'],
        isNot(contains('caderno_biologia')),
      );
      expect(
        NoesisL10n.translations['jp']!['caderno_biologia.pdf · p. 12'],
        isNot(contains('caderno_biologia')),
      );

      // 5. Fixed English/PT leaks across de, nl, id, it, fr, kr, vn, ru, jp
      final de = NoesisL10n.translations['de']!;
      expect(de['Baralho #{num}'], isNot(equals('Deck #{num}')));
      expect(de['COMUNIDADE'], isNot(equals('COMMUNITY')));
      expect(de['Conta Aster'], isNot(equals('Aster Account')));
      expect(de['Loja'], isNot(equals('Shop')));
      expect(de['Revisão Espaçada 3D'], isNot(equals('3D Spaced Repetition')));

      final nl = NoesisL10n.translations['nl']!;
      expect(nl['COMUNIDADE'], isNot(equals('COMMUNITY')));
      expect(nl['CONTA'], isNot(equals('ACCOUNT')));
      expect(nl['Iniciante'], isNot(equals('Beginner')));
      expect(nl['Resgate'], isNot(equals('Claim')));
      expect(nl['Pilha'], isNot(equals('Stack')));

      final id = NoesisL10n.translations['id']!;
      expect(id['Editar'], isNot(equals('Edit')));
      expect(id['Padrão'], isNot(equals('Default')));
      expect(id['Sequência'], isNot(equals('Streak')));
      expect(id['1 checkpoint'], isNot(equals('1 checkpoint')));

      final it = NoesisL10n.translations['it']!;
      expect(it['COMUNIDADE'], isNot(equals('COMMUNITY')));
      expect(it['Início'], isNot(equals('Home')));
      expect(it['Líder'], isNot(equals('Leader')));

      final fr = NoesisL10n.translations['fr']!;
      expect(fr['HSK (Mandarim)'], isNot(equals('HSK (Mandarin)')));
      expect(fr['Bug / Testes'], isNot(equals('Bug / Tests')));

      final kr = NoesisL10n.translations['kr']!;
      expect(kr['Discord do Aster'], isNot(equals('Aster Discord')));
      expect(kr['1.0 General Security Concepts'], isNot(equals('1.0 General Security Concepts')));
      expect(kr['Design Secure Architectures'], isNot(equals('Design Secure Architectures')));

      final vn = NoesisL10n.translations['vn']!;
      expect(vn['Conta Aster'], isNot(equals('Aster Account')));
      expect(vn['Ribossomo'], isNot(equals('Ribosome')));

      final ru = NoesisL10n.translations['ru']!;
      expect(ru['1.0 General Security Concepts'], isNot(equals('1.0 General Security Concepts')));
      expect(ru['Network Fundamentals'], isNot(equals('Network Fundamentals')));
    });

    test('Allowlist-bounded check prevents unapproved English copy-paste leaks across non-Latin and non-EN maps', () {
      final enMap = NoesisL10n.translations['en']!;

      // Strictly bounded brand/exam-code/acronym strings permitted to match English in non-Latin scripts
      const nonLatinAllowedSameAsEn = {
        '+24 INSIGHTS',
        '+24 Insights',
        '+{amount} Insights',
        '2× VIP · +{pct}% {elo} ({mult}×)',
        'AWS Solutions Architect Associate (SAA-C03)',
        'Aster Account SSO',
        'Aster Account SSO (OAuth + Email)',
        'CompTIA Security+ SY0-701 & OWASP Top 10',
        'Google Cloud Associate Cloud Engineer & Cloud Architect',
        'Microsoft Azure Administrator (AZ-104) & Fundamentals (AZ-900)',
        'Noesis',
        'Noesis AI',
        'S{index}',
        'Sophia',
        'Windows · Web · Android · iOS',
        '[{exam} · Q{num}] {question}',
        'exemplo@aster.app',
        'noesis://prévia',
        'seu-email@aster.app',
        '{kind} · {time}',
        '{price} Insights',
      };

      for (final code in ['ar', 'cn', 'jp', 'kr', 'ru']) {
        final langMap = NoesisL10n.translations[code]!;
        final unexpected = <String>[];
        for (final entry in langMap.entries) {
          final enVal = enMap[entry.key]!;
          if (entry.value == enVal &&
              RegExp(r'[A-Za-z]{4,}').hasMatch(entry.value) &&
              !nonLatinAllowedSameAsEn.contains(entry.key)) {
            unexpected.add('${entry.key} => ${entry.value}');
          }
        }
        expect(
          unexpected,
          isEmpty,
          reason: '$code has unapproved English copy-paste entries: $unexpected',
        );
      }

      // Shared brands, cosmetics, UI tech terms, and standard English IT cert domains
      // intentionally kept uniform across Latin-script localizations.
      const latinBrandAndTechSameAsEn = {
        ...nonLatinAllowedSameAsEn,
        '1.0 General Security Concepts',
        '2.0 Threats, Vulnerabilities & Mitigations',
        '3.0 Security Architecture',
        '4.0 Security Operations',
        '5.0 Security Program Management',
        'Design Secure Architectures',
        'Design Resilient Architectures',
        'Design High-Performing Architectures',
        'Design Cost-Optimized Architectures',
        'Access Control & Authentication (A01/A07)',
        'Injection, XSS & SSRF (A03/A10)',
        'Crypto, Config & Supply Chain',
        'Cluster Architecture & Workloads',
        'Services, Ingress & NetworkPolicies',
        'Storage & Configuration',
        'Troubleshooting & Observability',
        'Azure Identities & Governance',
        'Azure Storage',
        'Azure Compute Resources',
        'Virtual Networking',
        'Monitor & Backup',
        'Cloud Setup & Billing',
        'Planning & Architecture',
        'Deploying Solutions (GKE/Run/VMs)',
        'Operations & Monitoring',
        'IAM & Security',
        'Network Fundamentals',
        'Network Access (VLAN/STP)',
        'IP Connectivity (Routing/OSPF)',
        'IP Services',
        'Security Fundamentals',
        'Automation & Programmability',
        'AWS Cloud Practitioner & SAA-C03',
        'Google Cloud ACE & Architect',
        'Microsoft Azure AZ-900 / AZ-104',
        'Kubernetes CKA & App Security',
        'Kubernetes CKA & Cloud Native Security',
        'Kubernetes CKA, CKAD & CKS (Troubleshooting, RBAC, NetworkPolicy)',
        'Kubernetes · CKA',
        'Aurora',
        'Episteme',
        'Logos',
        'Sakura',
        'Pomodoro 25m',
        'Flashcard',
        'Flashcards',
        'Flashcards (3)',
        'Flashcards ({count})',
        'Flashcards · {subject}',
        '{count} Flashcards',
        'Dashboard',
        'Download',
        'Menu',
        'Status',
        'Status:',
        'Chat (3)',
        'Chat ({count})',
        'Cloud & DevOps',
        'Cloud Computing',
        'Cloud Computing · Azure',
        'Cloud Computing · GCP',
        'Checkpoint #1 · 00:14:20',
        'IAM Policies & VPC Security',
        '🔥 {days}d',
      };

      const latinCognatesByLocale = <String, Set<String>>{
        'de': {
          'Bloco',
          'Código',
          'Laranja',
          'Índigo',
          'China',
          'Japão',
          'Portugal',
          'Vietnã',
          'Opção {index}',
          'Opção B; Opção C; Opção D',
          'R: {back}',
          'Timer',
        },
        'nl': {
          'China',
          'Código',
          'Índigo',
          'Japão',
          'Portugal',
          'R: {back}',
          'Vietnã',
          'Stopwatch',
        },
        'id': {
          'E-MAIL',
          'Indonésia',
          'Portugal',
          'Vietnã',
          'Total: {duration}',
          'Stopwatch',
        },
        'it': {
          'E-MAIL',
          'Ideia',
          'área',
          'Indonésia',
          'Rússia',
          'Vietnã',
          'Timer',
        },
        'fr': {
          '3 opções (A–C)',
          '30 questões',
          '4 · Acento 1',
          '4 opções (1–4)',
          '4 opções (A–D)',
          '4 opções + CLI',
          '5 · Acento 2',
          '5 opções (A–E)',
          '6 · Acento 3',
          'Acento 1',
          'Acento 2',
          'Acento 3',
          'Arquitetura',
          'Certificação',
          'Colaborativa',
          'Conceito',
          'Configuração',
          'Código',
          'Desempenho',
          'França',
          'Grafite',
          'Imagem 🖼️',
          'Laranja',
          'Lisossomo',
          'Minutos',
          'MÓDULOS',
          'Módulo {part}',
          'Módulos',
          'Notificações',
          'Opção {index}',
          'PERGUNTA',
          'Participantes',
          'Pausar',
          'Pergunta',
          'Pergunta #{num}',
          'Portugal',
          'Questão (≥ 3s)',
          'Questão {curr} / {total}',
          'RAG · 15 questões',
          'Ribossomo',
          'Rosa',
          'Sessões',
          'Turquesa',
          '{count} Notas',
          '{count} Q',
          '{count} notas',
          '{points} pts',
          '{subject} · {count} anotações',
          '{subject} · {count} questões',
          '{subject} · {pct}% ({count} questões)',
          '{title} ({count} notas)',
          'Índigo',
        },
        'es': {
          'China',
          'Coral',
          'Erro',
          'GERAL',
          'Geral',
          'geral',
          'Ideia',
          'Indonésia',
          'Portugal',
          'Vietnã',
          'Total: {duration}',
          '{points} pts',
          '🔥 {days}d',
        },
        'vn': {},
      };

      for (final code in ['de', 'nl', 'id', 'it', 'fr', 'es', 'vn']) {
        final langMap = NoesisL10n.translations[code]!;
        final localeAllow = latinCognatesByLocale[code] ?? const {};
        final unexpected = <String>[];
        for (final entry in langMap.entries) {
          final enVal = enMap[entry.key]!;
          if (entry.value == enVal &&
              RegExp(r'[A-Za-z]{4,}').hasMatch(entry.value) &&
              !latinBrandAndTechSameAsEn.contains(entry.key) &&
              !localeAllow.contains(entry.key)) {
            unexpected.add('${entry.key} => ${entry.value}');
          }
        }
        expect(
          unexpected,
          isEmpty,
          reason: '$code has unapproved English copy-paste entries: $unexpected',
        );
      }
    });
  });
}

class _FoundTrKey {
  _FoundTrKey(this.key, this.line);
  final String key;
  final int line;
}

List<_FoundTrKey> _extractStaticTrKeys(String src) {
  final out = <_FoundTrKey>[];
  final len = src.length;
  int i = 0;
  int line = 1;

  void skipLineComment() {
    while (i < len && src[i] != '\n') {
      i++;
    }
  }

  void skipBlockComment() {
    i += 2;
    int depth = 1;
    while (i < len && depth > 0) {
      if (src[i] == '\n') {
        line++;
        i++;
      } else if (src[i] == '/' && i + 1 < len && src[i + 1] == '*') {
        depth++;
        i += 2;
      } else if (src[i] == '*' && i + 1 < len && src[i + 1] == '/') {
        depth--;
        i += 2;
      } else {
        i++;
      }
    }
  }

  String? readStringSequence() {
    final sb = StringBuffer();
    bool readAny = false;
    while (i < len) {
      while (i < len) {
        final c = src[i];
        if (c == ' ' || c == '\t' || c == '\r') {
          i++;
        } else if (c == '\n') {
          line++;
          i++;
        } else if (c == '/' && i + 1 < len && src[i + 1] == '/') {
          skipLineComment();
        } else if (c == '/' && i + 1 < len && src[i + 1] == '*') {
          skipBlockComment();
        } else {
          break;
        }
      }
      if (i >= len) break;

      bool isRaw = false;
      int quoteOff = i;
      if (src[i] == 'r' && i + 1 < len && (src[i + 1] == "'" || src[i + 1] == '"')) {
        isRaw = true;
        quoteOff = i + 1;
      } else if (src[i] != "'" && src[i] != '"') {
        break;
      }

      final q = src[quoteOff];
      final isTriple = quoteOff + 2 < len && src[quoteOff + 1] == q && src[quoteOff + 2] == q;
      i = quoteOff + (isTriple ? 3 : 1);
      readAny = true;

      bool hasDynamicInterp = false;
      while (i < len) {
        final c = src[i];
        if (c == '\n') {
          line++;
          sb.write('\n');
          i++;
          continue;
        }
        if (!isRaw && c == r'\' && i + 1 < len) {
          final n = src[i + 1];
          i += 2;
          switch (n) {
            case 'n':
              sb.write('\n');
              break;
            case 'r':
              sb.write('\r');
              break;
            case 't':
              sb.write('\t');
              break;
            case r'$':
              sb.write(r'$');
              break;
            case r'\':
              sb.write(r'\');
              break;
            case "'":
              sb.write("'");
              break;
            case '"':
              sb.write('"');
              break;
            case 'u':
              if (i < len && src[i] == '{') {
                final end = src.indexOf('}', i + 1);
                if (end != -1) {
                  final cp = int.tryParse(src.substring(i + 1, end), radix: 16);
                  if (cp != null) sb.writeCharCode(cp);
                  i = end + 1;
                }
              } else if (i + 4 <= len) {
                final cp = int.tryParse(src.substring(i, i + 4), radix: 16);
                if (cp != null) sb.writeCharCode(cp);
                i += 4;
              }
              break;
            default:
              sb.write(n);
          }
          continue;
        }
        if (!isRaw && c == r'$') {
          hasDynamicInterp = true;
        }
        if (isTriple) {
          if (i + 2 < len && src[i] == q && src[i + 1] == q && src[i + 2] == q) {
            i += 3;
            break;
          }
        } else if (c == q) {
          i++;
          break;
        }
        sb.write(c);
        i++;
      }
      if (hasDynamicInterp) return null;
    }
    return readAny ? sb.toString() : null;
  }

  void scanBlock({bool stopOnBrace = false}) {
    int braceDepth = stopOnBrace ? 1 : 0;
    final buf = StringBuffer();
    while (i < len) {
      final c = src[i];
      if (c == '\n') {
        line++;
        buf.write('\n');
        i++;
        continue;
      }
      if (stopOnBrace) {
        if (c == '{') {
          braceDepth++;
        } else if (c == '}') {
          braceDepth--;
          if (braceDepth == 0) {
            i++;
            return;
          }
        }
      }
      if (c == '/' && i + 1 < len && src[i + 1] == '/') {
        skipLineComment();
        continue;
      }
      if (c == '/' && i + 1 < len && src[i + 1] == '*') {
        skipBlockComment();
        continue;
      }

      final isRaw = c == 'r' &&
          i + 1 < len &&
          (src[i + 1] == "'" || src[i + 1] == '"') &&
          (i == 0 || !RegExp(r'[A-Za-z0-9_$]').hasMatch(src[i - 1]));
      if (isRaw || c == "'" || c == '"') {
        final qOff = isRaw ? i + 1 : i;
        final q = src[qOff];
        final isTriple = qOff + 2 < len && src[qOff + 1] == q && src[qOff + 2] == q;
        i = qOff + (isTriple ? 3 : 1);
        while (i < len) {
          final sc = src[i];
          if (sc == '\n') {
            line++;
            i++;
          } else if (!isRaw && sc == r'\' && i + 1 < len) {
            if (src[i + 1] == '\n') line++;
            i += 2;
          } else if (!isRaw && sc == r'$' && i + 1 < len && src[i + 1] == '{') {
            i += 2;
            scanBlock(stopOnBrace: true);
          } else if (isTriple && i + 2 < len && src[i] == q && src[i + 1] == q && src[i + 2] == q) {
            i += 3;
            break;
          } else if (!isTriple && sc == q) {
            i++;
            break;
          } else {
            i++;
          }
        }
        buf.write(' "" ');
        continue;
      }

      if (c == '(') {
        final tail = buf.toString();
        final tailShort = tail.length > 80 ? tail.substring(tail.length - 80) : tail;
        final isTr = RegExp(r'(?:\.|^|[^\w$])tr\s*$').hasMatch(tailShort);
        final isTrContext = RegExp(r'(?:\.|^|[^\w$])trContext\s*$').hasMatch(tailShort);
        if (isTr || isTrContext) {
          final callLine = line;
          i++;
          if (isTrContext) {
            int pDepth = 0;
            while (i < len) {
              final ac = src[i];
              if (ac == '\n') line++;
              if (ac == '(' || ac == '[' || ac == '{') {
                pDepth++;
              } else if (ac == ')' || ac == ']' || ac == '}') {
                if (pDepth == 0) break;
                pDepth--;
              } else if (ac == ',' && pDepth == 0) {
                i++;
                break;
              }
              i++;
            }
          }
          final str = readStringSequence();
          if (str != null) {
            int j = i;
            while (j < len &&
                (src[j] == ' ' || src[j] == '\t' || src[j] == '\n' || src[j] == '\r')) {
              j++;
            }
            if (j < len && (src[j] == ')' || src[j] == ',')) {
              out.add(_FoundTrKey(str, callLine));
            }
          }
          buf.clear();
          continue;
        }
      }

      buf.write(c);
      if (buf.length > 256) {
        final s = buf.toString();
        buf
          ..clear()
          ..write(s.substring(s.length - 128));
      }
      i++;
    }
  }

  scanBlock();
  return out;
}
