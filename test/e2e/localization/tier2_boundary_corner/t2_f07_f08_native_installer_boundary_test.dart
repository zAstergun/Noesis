import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noesis/core/localization/noesis_locale_service.dart';

import '../helpers/localization_test_helpers.dart';

Map<String, String> _parseIslMessages(String content) {
  final lines = const LineSplitter().convert(content);
  var inMessages = false;
  final result = <String, String>{};
  for (final raw in lines) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith(';')) continue;
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
      inMessages = trimmed.toLowerCase() == '[messages]';
      continue;
    }
    if (!inMessages) continue;
    final eqIndex = raw.indexOf('=');
    if (eqIndex <= 0) continue;
    final key = raw.substring(0, eqIndex).trim();
    final value = raw.substring(eqIndex + 1).trim();
    result[key] = value;
  }
  return result;
}

List<String> _findDuplicateIslMessageKeys(String content) {
  final lines = const LineSplitter().convert(content);
  var inMessages = false;
  final seen = <String>{};
  final duplicates = <String>[];
  for (final raw in lines) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.startsWith(';')) continue;
    if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
      inMessages = trimmed.toLowerCase() == '[messages]';
      continue;
    }
    if (!inMessages) continue;
    final eqIndex = raw.indexOf('=');
    if (eqIndex <= 0) continue;
    final key = raw.substring(0, eqIndex).trim();
    if (!seen.add(key)) {
      duplicates.add(key);
    }
  }
  return duplicates;
}

void main() {
  setUpAll(() => LocalizationTestHelpers.setUpSuite());
  setUp(() => LocalizationTestHelpers.resetState());
  tearDown(() => LocalizationTestHelpers.resetState());

  group('Feature 07: Multiplatform Native Configs — Boundary & Corner', () {
    test(
      'F07-B1: AndroidManifest.xml declares single supportsRtl=true, unique configChanges tokens, and no LTR lock',
      () {
        final manifest = LocalizationTestHelpers.readProjectFile(
          'android/app/src/main/AndroidManifest.xml',
        );

        expect(
          RegExp(r'<application\b').allMatches(manifest).length,
          equals(1),
        );
        expect(manifest, contains('android:supportsRtl="true"'));
        expect(manifest, isNot(contains('android:supportsRtl="false"')));
        expect(manifest, isNot(contains('android:layoutDirection="ltr"')));

        final configMatch = RegExp(
          r'android:configChanges="([^"]+)"',
        ).firstMatch(manifest);
        expect(configMatch, isNotNull);
        final tokens = configMatch!
            .group(1)!
            .split('|')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        expect(tokens, containsAll(const ['locale', 'layoutDirection']));
        expect(
          tokens.toSet().length,
          equals(tokens.length),
          reason: 'Duplicate tokens found in android:configChanges: $tokens',
        );
      },
    );

    test(
      'F07-B2: ios/Runner/Info.plist CFBundleLocalizations contains 15 unique valid BCP-47 tags with zero internal codes or underscores',
      () {
        final plist = LocalizationTestHelpers.readProjectFile(
          'ios/Runner/Info.plist',
        );

        expect(
          RegExp(r'<key>\s*CFBundleLocalizations\s*</key>').allMatches(plist).length,
          equals(1),
        );

        final blockMatch = RegExp(
          r'<key>\s*CFBundleLocalizations\s*</key>\s*<array>([\s\S]*?)</array>',
        ).firstMatch(plist);
        expect(blockMatch, isNotNull);

        final locales = RegExp(r'<string>\s*([^<]+?)\s*</string>')
            .allMatches(blockMatch!.group(1)!)
            .map((m) => m.group(1)!.trim())
            .toList();

        expect(locales, hasLength(15));
        expect(locales.toSet().length, equals(15));

        const forbiddenInternalCodes = {'br', 'jp', 'cn', 'kr', 'vn'};
        for (final tag in locales) {
          expect(
            tag,
            isNot(contains('_')),
            reason: 'BCP-47 tag "$tag" must use hyphen instead of underscore',
          );
          expect(
            forbiddenInternalCodes.contains(tag.toLowerCase()),
            isFalse,
            reason: 'Info.plist must use BCP-47 tag instead of internal code "$tag"',
          );
        }

        final devRegionMatch = RegExp(
          r'<key>\s*CFBundleDevelopmentRegion\s*</key>\s*<string>\s*([^<]+?)\s*</string>',
        ).firstMatch(plist);
        expect(devRegionMatch, isNotNull);
        expect(devRegionMatch!.group(1)!.trim(), isNot(equals('pt-BR')));
      },
    );

    test(
      'F07-B3: web/index.html auto-detect handles underscore normalization, pt-PT before generic pt, neutral lang, and no hardcoded dir=ltr',
      () {
        final indexHtml = LocalizationTestHelpers.readProjectFile(
          'web/index.html',
        );

        final htmlOpenTag = RegExp(r'<html\b[^>]*>').firstMatch(indexHtml)?.group(0) ?? '';
        expect(htmlOpenTag, contains('lang="en"'));
        expect(htmlOpenTag, isNot(contains('lang="pt-BR"')));
        expect(htmlOpenTag, isNot(contains('dir="ltr"')));

        expect(indexHtml, contains("replace(/_/g, '-')"));
        final ptPtIdx = indexHtml.indexOf("'pt-pt'");
        final genericPtIdx = indexHtml.indexOf("tag.indexOf('pt-') === 0");
        expect(ptPtIdx, greaterThanOrEqualTo(0));
        expect(genericPtIdx, greaterThanOrEqualTo(0));
        expect(
          ptPtIdx,
          lessThan(genericPtIdx),
          reason: 'pt-pt check must precede generic pt matching in web/index.html',
        );
        expect(indexHtml, contains("var resolved = 'en';"));

        final supportedMatch = RegExp(
          r'var\s+supported\s*=\s*\[([^\]]+)\]',
        ).firstMatch(indexHtml);
        expect(supportedMatch, isNotNull);
        final tags = RegExp(r"""['"]([^'"]+)['"]""")
            .allMatches(supportedMatch!.group(1)!)
            .map((m) => m.group(1)!)
            .toList();
        expect(tags, hasLength(15));
        expect(tags.toSet().length, equals(15));
      },
    );

    test(
      'F07-B4: web/manifest.json has valid schema, neutral lang, no Portuguese description leakage, and all icon files exist on disk',
      () {
        final rawManifest = LocalizationTestHelpers.readProjectFile(
          'web/manifest.json',
        );
        final decoded = jsonDecode(rawManifest) as Map<String, dynamic>;

        expect(decoded['lang'], equals('en'));
        final dir = decoded['dir'];
        expect(dir == null || dir == 'auto', isTrue);
        expect(
          LocalizationTestHelpers.containsPortugueseLeakage(
            (decoded['description'] ?? '').toString(),
          ),
          isFalse,
        );

        final icons = decoded['icons'] as List<dynamic>?;
        expect(icons, isNotNull);
        expect(icons, isNotEmpty);

        final rootPath = LocalizationTestHelpers.projectRoot().path;
        for (final icon in icons!) {
          final src = (icon as Map)['src'].toString().replaceAll('/', Platform.pathSeparator);
          final file = File('$rootPath${Platform.pathSeparator}web${Platform.pathSeparator}$src');
          expect(file.existsSync(), isTrue, reason: 'Missing web icon: ${file.path}');
          expect(file.lengthSync(), greaterThan(0));
        }
      },
    );

    test(
      'F07-B5: locale_dom conditional import and stub/web DOM sync handle null documentElement and non-web VM safely',
      () async {
        final serviceSource = LocalizationTestHelpers.readProjectFile(
          'lib/core/localization/noesis_locale_service.dart',
        );
        expect(
          serviceSource,
          contains(
            "import 'locale_dom_stub.dart'\n    if (dart.library.js_interop) 'locale_dom_web.dart' as locale_dom;",
          ),
        );

        final domWebSource = LocalizationTestHelpers.readProjectFile(
          'lib/core/localization/locale_dom_web.dart',
        );
        expect(domWebSource, contains('if (docEl != null)'));
        expect(domWebSource, contains('try {'));
        expect(domWebSource, contains("'lang'"));
        expect(domWebSource, contains("'dir'"));
        expect(domWebSource, contains("isRtl ? 'rtl' : 'ltr'"));

        await NoesisLocaleService.setLanguage('ar');
        await NoesisLocaleService.setLanguage('en');
        expect(NoesisLocaleService.currentCode, equals('en'));
      },
    );
  });

  group('Feature 08: 15-Language Desktop Installer — Boundary & Corner', () {
    test(
      'F08-B1: scripts/noesis_setup.iss [Languages] has 15 unique entries, no duplicates, and distinguishes brazilianportuguese vs portuguese',
      () {
        final iss = LocalizationTestHelpers.readProjectFile(
          'scripts/noesis_setup.iss',
        );

        expect(
          RegExp(r'^\[Languages\]', multiLine: true).allMatches(iss).length,
          equals(1),
        );

        final start = iss.indexOf('[Languages]');
        expect(start, greaterThanOrEqualTo(0));
        final afterLanguages = iss.substring(start + '[Languages]'.length);
        final nextSectionIdx = afterLanguages.indexOf(RegExp(r'\r?\n\['));
        final languagesBlock = nextSectionIdx >= 0
            ? afterLanguages.substring(0, nextSectionIdx)
            : afterLanguages;

        final entries = RegExp(
          r'Name:\s*"([^"]+)"\s*;\s*MessagesFile:\s*"([^"]+)"',
        ).allMatches(languagesBlock).toList();

        expect(entries, hasLength(15));
        final names = entries.map((m) => m.group(1)!).toList();
        final files = entries.map((m) => m.group(2)!).toList();
        expect(names.toSet().length, equals(15));
        expect(files.toSet().length, equals(15));

        final byName = <String, String>{
          for (final m in entries) m.group(1)!: m.group(2)!,
        };
        expect(
          byName['brazilianportuguese'],
          equals(r'compiler:Languages\BrazilianPortuguese.isl'),
        );
        expect(
          byName['portuguese'],
          equals(r'compiler:Languages\Portuguese.isl'),
        );
        expect(byName['english'], equals('compiler:Default.isl'));

        for (final fileRef in files) {
          expect(fileRef.toLowerCase().endsWith('.isl'), isTrue);
        }
      },
    );

    test(
      'F08-B2: custom .isl files are valid BOM-less UTF-8 with valid LangOptions metadata and zero duplicate message keys',
      () {
        final rootPath = LocalizationTestHelpers.projectRoot().path;
        final expectedIds = <String, String>{
          'ChineseSimplified.isl': '0804',
          'Vietnamese.isl': '042A',
          'Indonesian.isl': '0421',
        };

        for (final entry in expectedIds.entries) {
          final file = File(
            '$rootPath${Platform.pathSeparator}scripts${Platform.pathSeparator}isl${Platform.pathSeparator}${entry.key}',
          );
          expect(file.existsSync(), isTrue, reason: 'Missing ${file.path}');
          final bytes = file.readAsBytesSync();
          expect(bytes.length, greaterThan(100));

          final hasUtf8Bom =
              bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF;
          final hasUtf16Bom =
              bytes.length >= 2 &&
              ((bytes[0] == 0xFE && bytes[1] == 0xFF) ||
                  (bytes[0] == 0xFF && bytes[1] == 0xFE));
          expect(hasUtf8Bom, isFalse, reason: '${entry.key} must not have UTF-8 BOM');
          expect(hasUtf16Bom, isFalse, reason: '${entry.key} must not have UTF-16 BOM');

          final decoded = utf8.decode(bytes, allowMalformed: false);
          expect(
            decoded,
            contains('LanguageID=\$${entry.value}'),
          );
          expect(
            RegExp(r'^LanguageCodePage=\d+', multiLine: true).hasMatch(decoded),
            isTrue,
          );
          expect(
            _findDuplicateIslMessageKeys(decoded),
            isEmpty,
            reason: 'Duplicate keys found in ${entry.key}',
          );
        }
      },
    );

    test(
      'F08-B3: custom .isl files maintain 100% [Messages] key parity with non-empty critical UI strings and zero Portuguese leakage',
      () {
        final maps = <String, Map<String, String>>{
          for (final name in const [
            'ChineseSimplified.isl',
            'Vietnamese.isl',
            'Indonesian.isl',
          ])
            name: _parseIslMessages(
              LocalizationTestHelpers.readProjectFile('scripts/isl/$name'),
            ),
        };

        final keySets = maps.map((k, v) => MapEntry(k, v.keys.toSet()));
        for (final entry in keySets.entries) {
          expect(entry.value.length, greaterThanOrEqualTo(250));
          for (final other in keySets.entries) {
            expect(
              entry.value.difference(other.value),
              isEmpty,
              reason: '${entry.key} vs ${other.key} key mismatch',
            );
          }
        }

        const criticalKeys = <String>[
          'SetupAppTitle',
          'SetupWindowTitle',
          'UninstallAppTitle',
          'ButtonNext',
          'ButtonCancel',
          'ButtonInstall',
          'ButtonFinish',
        ];
        for (final entry in maps.entries) {
          for (final key in criticalKeys) {
            final value = (entry.value[key] ?? '').trim();
            expect(value, isNotEmpty, reason: '${entry.key} missing $key');
            expect(
              LocalizationTestHelpers.containsPortugueseLeakage(value),
              isFalse,
              reason: '${entry.key} $key leaked PT: $value',
            );
          }
        }
      },
    );

    test(
      'F08-B4: scripts/noesis_setup.iss [Setup] enforces ShowLanguageDialog=yes, uilanguage detection, and valid SetupIconFile',
      () {
        final iss = LocalizationTestHelpers.readProjectFile(
          'scripts/noesis_setup.iss',
        );

        expect(iss, contains('ShowLanguageDialog=yes'));
        expect(iss, contains('LanguageDetectionMethod=uilanguage'));
        expect(iss, contains('AppName=Noesis'));
        expect(iss, contains(r'{#ReleaseDir}\*'));

        final iconMatch = RegExp(
          r'SetupIconFile=([^\r\n]+)',
        ).firstMatch(iss);
        expect(iconMatch, isNotNull);
        final rawIconPath = iconMatch!.group(1)!.trim();
        final resolved = rawIconPath
            .replaceFirst(r'..\', '')
            .replaceAll('\\', '/');
        final rootPath = LocalizationTestHelpers.projectRoot().path;
        final iconFile = File(
          '$rootPath${Platform.pathSeparator}${resolved.replaceAll('/', Platform.pathSeparator)}',
        );
        expect(iconFile.existsSync(), isTrue);
      },
    );

    test(
      'F08-B5: installer remains strictly decoupled from app runtime locale auto-detection across scripts/ and lib/',
      () {
        final iss = LocalizationTestHelpers.readProjectFile(
          'scripts/noesis_setup.iss',
        );
        for (final forbidden in const [
          '[Registry]',
          '[INI]',
          '{language}',
          'Parameters:',
          'noesis_locale_preference_v1',
        ]) {
          expect(iss, isNot(contains(forbidden)));
        }

        final localeService = LocalizationTestHelpers.readProjectFile(
          'lib/core/localization/noesis_locale_service.dart',
        );
        final mainSource = LocalizationTestHelpers.readProjectFile('lib/main.dart');
        for (final source in [localeService, mainSource]) {
          for (final forbidden in const [
            'Inno Setup',
            'noesis_setup',
            'HKEY_',
            'LanguageDetectionMethod',
            'Platform.executableArguments',
          ]) {
            expect(source, isNot(contains(forbidden)));
          }
        }
      },
    );
  });
}
