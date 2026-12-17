import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:equity_tracker/core/logging/data/api_call_recorder.dart';
import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_page_dto.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_transaction_mapper.dart';
import 'package:equity_tracker/features/notion_sync/data/request_rate_limiter.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_remote_record.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_schema_validator.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_write_outcome.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class NotionApiClient {
  static const String _kApiUrl = 'https://api.notion.com/v1/pages';
  static const String _kNotionVersion = '2022-06-28';

  final ApiCallRecorder? callRecorder;
  final http.Client _httpClient;
  final RequestRateLimiter _rateLimiter;

  NotionApiClient([
    this.callRecorder,
    http.Client? httpClient,
    RequestRateLimiter? rateLimiter,
  ])  : _httpClient = httpClient ?? http.Client(),
        _rateLimiter = rateLimiter ?? RequestRateLimiter();

  void close() => _httpClient.close();

  Future<NotionVerificationResult> verifyDatabase(
    String token,
    String dbId,
  ) async {
    if (token.isEmpty || dbId.isEmpty) {
      return NotionVerificationResult.unreachable(
        'Integration Token and Database ID are required.',
      );
    }
    final url = Uri.parse('https://api.notion.com/v1/databases/$dbId');
    final headers = {
      'Authorization': 'Bearer $token',
      'Notion-Version': _kNotionVersion,
    };

    try {
      final response = callRecorder != null
          ? await callRecorder!.recordHttpCall(
              category: ApiLogCategory.notionSync,
              sourceName: 'verifyDatabase',
              method: 'GET',
              url: url,
              headers: headers,
              action: () => _httpClient.get(url, headers: headers),
            )
          : await _httpClient.get(url, headers: headers);

      if (response.statusCode != 200) {
        return NotionVerificationResult.unreachable();
      }

      final data = jsonDecode(response.body);
      final properties = data is Map<String, dynamic>
          ? data['properties'] as Map<String, dynamic>?
          : null;
      if (properties == null) {
        return NotionVerificationResult.unreachable(
          'Invalid Notion database metadata response.',
        );
      }

      final validation = NotionSchemaValidator.validate(properties);
      if (!validation.isValid) {
        return NotionVerificationResult.invalidSchema(validation);
      }
      return NotionVerificationResult.success();
    } catch (_) {
      return NotionVerificationResult.unreachable();
    }
  }

  Future<http.Response> _sendRateLimited(
    Future<http.Response> Function() send,
  ) async {
    const maxRetries = 2;
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      await _rateLimiter.acquire();
      final response = await send();
      if (response.statusCode != 429 || attempt == maxRetries) {
        return response;
      }
      final retryAfterSec =
          int.tryParse(response.headers['retry-after'] ?? '') ?? 1;
      _rateLimiter.penalize(Duration(seconds: retryAfterSec.clamp(1, 5)));
    }
    await _rateLimiter.acquire();
    return send();
  }

  Future<List<NotionRemoteRecord>> fetchRemoteRecords(
    String token,
    String dbId,
    List<CategoryModel> categories, {
    DateTime? since,
    void Function(int fetchedCount)? onProgress,
  }) async {
    if (token.isEmpty || dbId.isEmpty) return [];

    try {
      final url = Uri.parse('https://api.notion.com/v1/databases/$dbId/query');
      final List<NotionRemoteRecord> records = [];

      var hasMore = true;
      String? nextCursor;

      while (hasMore) {
        final Map<String, dynamic> body = {};

        if (since != null) {
          body['filter'] = {
            'timestamp': 'last_edited_time',
            'last_edited_time': {'after': NotionDateCodec.formatUtcCursor(since)},
          };
        }

        if (nextCursor != null) {
          body['start_cursor'] = nextCursor;
        }

        final headers = {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Notion-Version': _kNotionVersion,
        };

        final response = callRecorder != null
            ? await callRecorder!.recordHttpCall(
                category: ApiLogCategory.notionSync,
                sourceName: 'fetchTransactions',
                method: 'POST',
                url: url,
                headers: headers,
                body: body,
                action: () => _sendRateLimited(
                  () => _httpClient.post(
                    url,
                    headers: headers,
                    body: jsonEncode(body),
                  ),
                ),
              )
            : await _sendRateLimited(
                () => _httpClient.post(
                  url,
                  headers: headers,
                  body: jsonEncode(body),
                ),
              );

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final results = data['results'] as List;

          hasMore = data['has_more'] as bool? ?? false;
          nextCursor = data['next_cursor'] as String?;

          for (final page in results) {
            try {
              final dto = NotionPageDto.fromJson(page);
              records.add(
                NotionTransactionMapper.toRemoteRecord(dto, categories),
              );
            } on FormatException catch (e) {
              debugPrint(
                'NotionAPI: Skipped transaction ID ${page["id"]}. Reason: ${e.message}',
              );
              continue;
            } catch (e) {
              debugPrint(
                'NotionAPI: Unexpected error parsing transaction ${page["id"]}: $e',
              );
              continue;
            }
          }

          onProgress?.call(records.length);
        } else {
          hasMore = false;
          debugPrint(
            'NotionAPI: fetchRemoteRecords failed with status ${response.statusCode}, body: ${response.body}',
          );
        }
      }
      return records;
    } catch (e) {
      return [];
    }
  }

  Future<String?> createTransaction(
    String token,
    String dbId,
    TransactionModel transaction,
    String? categoryName,
  ) async {
    try {
      final url = Uri.parse(_kApiUrl);
      final body = {
        'parent': {'database_id': dbId},
        'properties': NotionTransactionMapper.toNotionProperties(
          transaction,
          categoryName,
        ),
      };

      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Notion-Version': _kNotionVersion,
      };

      final response = callRecorder != null
          ? await callRecorder!.recordHttpCall(
              category: ApiLogCategory.notionSync,
              sourceName: 'createTransaction',
              method: 'POST',
              url: url,
              headers: headers,
              body: body,
              action: () => _sendRateLimited(
                () => _httpClient.post(
                  url,
                  headers: headers,
                  body: jsonEncode(body),
                ),
              ),
            )
          : await _sendRateLimited(
              () => _httpClient.post(
                url,
                headers: headers,
                body: jsonEncode(body),
              ),
            );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['id'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Future<NotionWriteOutcome> updateTransaction(
    String token,
    String pageId,
    TransactionModel transaction,
    String? categoryName,
  ) async {
    try {
      final url = Uri.parse('$_kApiUrl/$pageId');
      final body = {
        'properties': NotionTransactionMapper.toNotionProperties(
          transaction,
          categoryName,
        ),
      };

      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Notion-Version': _kNotionVersion,
      };

      final response = callRecorder != null
          ? await callRecorder!.recordHttpCall(
              category: ApiLogCategory.notionSync,
              sourceName: 'updateTransaction',
              method: 'PATCH',
              url: url,
              headers: headers,
              body: body,
              action: () => _sendRateLimited(
                () => _httpClient.patch(
                  url,
                  headers: headers,
                  body: jsonEncode(body),
                ),
              ),
            )
          : await _sendRateLimited(
              () => _httpClient.patch(
                url,
                headers: headers,
                body: jsonEncode(body),
              ),
            );

      return classifyNotionWriteResponse(response.statusCode, response.body);
    } catch (e) {
      return NotionWriteOutcome.transientFailure;
    }
  }

  Future<NotionWriteOutcome> deleteTransaction(
    String token,
    String pageId,
  ) async {
    try {
      final url = Uri.parse('$_kApiUrl/$pageId');
      final body = {'archived': true};

      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Notion-Version': _kNotionVersion,
      };

      final response = callRecorder != null
          ? await callRecorder!.recordHttpCall(
              category: ApiLogCategory.notionSync,
              sourceName: 'deleteTransaction',
              method: 'PATCH',
              url: url,
              headers: headers,
              body: body,
              action: () => _sendRateLimited(
                () => _httpClient.patch(
                  url,
                  headers: headers,
                  body: jsonEncode(body),
                ),
              ),
            )
          : await _sendRateLimited(
              () => _httpClient.patch(
                url,
                headers: headers,
                body: jsonEncode(body),
              ),
            );

      return classifyNotionWriteResponse(response.statusCode, response.body);
    } catch (e) {
      return NotionWriteOutcome.transientFailure;
    }
  }
}
