import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/flashcards/models/flashcard_model.dart';
import 'supabase_service.dart';

class FlashcardShareResult {
  final String code;
  final int deckCount;
  final int totalCards;
  final int compressedBytes;
  final DateTime expiresAt;
  final bool deleteAfterDownload;

  const FlashcardShareResult({
    required this.code,
    required this.deckCount,
    required this.totalCards,
    required this.compressedBytes,
    required this.expiresAt,
    required this.deleteAfterDownload,
  });
}

class IncomingFlashcardShare {
  final String code;
  final int deckCount;
  final int totalCards;
  final String previewTitle;
  final String senderSessionId;

  const IncomingFlashcardShare({
    required this.code,
    required this.deckCount,
    required this.totalCards,
    required this.previewTitle,
    required this.senderSessionId,
  });
}

Uint8List _encodeGzipPayload(Map<String, dynamic> payload) {
  final jsonBytes = utf8.encode(jsonEncode(payload));
  final compressed = const GZipEncoder().encode(jsonBytes);
  return Uint8List.fromList(compressed);
}

Map<String, dynamic> _decodeGzipPayload(Uint8List gzBytes) {
  final rawBytes = const GZipDecoder().decodeBytes(gzBytes);
  final decoded = jsonDecode(utf8.decode(rawBytes));
  if (decoded is Map) {
    return Map<String, dynamic>.from(decoded);
  }
  throw const FormatException('Formato de compartilhamento inválido.');
}

class FlashcardTransferService {
  static const String _bucketName = 'flashcard-transfers';
  static const String _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const Duration _shareTtl = Duration(minutes: 15);
  static final String _localDeviceToken =
      'dev-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(999999)}';

  static RealtimeChannel? _incomingChannel;
  static String? _incomingUid;

  static String _generateCode({int length = 6}) {
    final rng = Random.secure();
    return List.generate(
      length,
      (_) => _codeAlphabet[rng.nextInt(_codeAlphabet.length)],
    ).join();
  }

  static String _storagePath(String code) => 'transfers/$code.json.gz';

  static Future<FlashcardShareResult> shareDecks(
    List<FlashcardDeck> decks, {
    bool deleteAfterDownload = true,
  }) async {
    if (decks.isEmpty) {
      throw ArgumentError('Selecione ao menos um baralho para compartilhar.');
    }
    final user = SupabaseService.currentUser;
    if (user == null) {
      throw StateError('Faça login para compartilhar baralhos entre dispositivos ou usuários.');
    }

    final code = _generateCode();
    final expiresAt = DateTime.now().toUtc().add(_shareTtl);
    final totalCards = decks.fold<int>(0, (sum, d) => sum + d.cards.length);
    final payload = <String, dynamic>{
      'noesis_share': true,
      'code': code,
      'delete_after_download': deleteAfterDownload,
      'expires_at': expiresAt.toIso8601String(),
      'decks': decks.map((d) => d.toMap()).toList(),
    };

    final gzBytes = await compute(_encodeGzipPayload, payload);
    final path = _storagePath(code);

    await SupabaseService.client.storage
        .from(_bucketName)
        .uploadBinary(
          path,
          gzBytes,
          fileOptions: const FileOptions(
            contentType: 'application/gzip',
            upsert: true,
          ),
        )
        .timeout(const Duration(seconds: 25));

    // Notifica outros aparelhos logados na mesma conta via Broadcast efêmero (sem Postgres/WAL)
    try {
      final previewTitle = decks.length == 1
          ? decks.first.title
          : '${decks.first.title} (+${decks.length - 1})';
      final channel = SupabaseService.client.channel('noesis-flashcard-share-${user.id}');
      await channel
          .sendBroadcastMessage(
            event: 'deck_shared',
            payload: {
              'code': code,
              'deck_count': decks.length,
              'total_cards': totalCards,
              'preview_title': previewTitle,
              'sender_session_id': _localDeviceToken,
            },
          )
          .timeout(const Duration(seconds: 4));
      await SupabaseService.client.removeChannel(channel);
    } catch (_) {
      // Broadcast é opcional; o código de 6 caracteres sempre funciona.
    }

    return FlashcardShareResult(
      code: code,
      deckCount: decks.length,
      totalCards: totalCards,
      compressedBytes: gzBytes.length,
      expiresAt: expiresAt.toLocal(),
      deleteAfterDownload: deleteAfterDownload,
    );
  }

  static Future<List<FlashcardDeck>> receiveByCode(String rawCode) async {
    final user = SupabaseService.currentUser;
    if (user == null) {
      throw StateError('Faça login para receber baralhos compartilhados.');
    }
    final code = rawCode.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (code.length < 4) {
      throw ArgumentError('Digite um código de compartilhamento válido.');
    }

    final path = _storagePath(code);
    final Uint8List gzBytes = await SupabaseService.client.storage
        .from(_bucketName)
        .download(path)
        .timeout(const Duration(seconds: 25));

    final payload = await compute(_decodeGzipPayload, gzBytes);
    final expiresAtRaw = payload['expires_at']?.toString();
    final expiresAt = expiresAtRaw != null ? DateTime.tryParse(expiresAtRaw) : null;
    if (expiresAt != null && DateTime.now().toUtc().isAfter(expiresAt.toUtc())) {
      unawaited(_safeRemove(path));
      throw StateError('Este código expirou. Peça um novo compartilhamento.');
    }

    final rawDecks = payload['decks'];
    if (rawDecks is! List || rawDecks.isEmpty) {
      throw const FormatException('Nenhum baralho encontrado neste código.');
    }

    final decks = rawDecks
        .whereType<Map>()
        .map((m) => FlashcardDeck.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    if (decks.isEmpty) {
      throw const FormatException('Nenhum baralho válido encontrado neste código.');
    }

    final deleteAfter = payload['delete_after_download'] != false;
    if (deleteAfter) {
      unawaited(_safeRemove(path));
    }

    await SupabaseService.saveFlashcardDecks(decks);
    return decks;
  }

  static Future<void> _safeRemove(String path) async {
    try {
      await SupabaseService.client.storage.from(_bucketName).remove([path]);
    } catch (e) {
      debugPrint('Erro ao limpar transferência temporária: $e');
    }
  }

  static void subscribeIncomingShares(
    void Function(IncomingFlashcardShare share) onIncoming,
  ) {
    final uid = SupabaseService.currentUser?.id;
    if (uid == null) return;
    if (_incomingChannel != null && _incomingUid == uid) return;
    unsubscribeIncomingShares();

    _incomingUid = uid;
    final channel = SupabaseService.client.channel('noesis-flashcard-share-$uid');
    channel.onBroadcast(
      event: 'deck_shared',
      callback: (payload) {
        final sender = payload['sender_session_id']?.toString() ?? '';
        if (sender == _localDeviceToken) return;
        final code = payload['code']?.toString() ?? '';
        if (code.isEmpty) return;
        onIncoming(
          IncomingFlashcardShare(
            code: code,
            deckCount: (payload['deck_count'] as num?)?.toInt() ?? 1,
            totalCards: (payload['total_cards'] as num?)?.toInt() ?? 0,
            previewTitle: payload['preview_title']?.toString() ?? 'Flashcards',
            senderSessionId: sender,
          ),
        );
      },
    );
    channel.subscribe();
    _incomingChannel = channel;
  }

  static void unsubscribeIncomingShares() {
    if (_incomingChannel != null) {
      try {
        SupabaseService.client.removeChannel(_incomingChannel!);
      } catch (_) {}
      _incomingChannel = null;
      _incomingUid = null;
    }
  }
}
