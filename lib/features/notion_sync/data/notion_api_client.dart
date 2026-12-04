import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:equity_tracker/core/logging/data/api_call_recorder.dart';
import 'package:equity_tracker/core/logging/domain/api_log_category.dart';
import 'package:equity_tracker/features/category/data/category_model.dart';
import 'package:equity_tracker/features/notion_sync/data/notion_date_codec.dart';
import 'package:equity_tracker/features/notion_sync/domain/notion_models.dart';
import 'package:equity_tracker/features/transaction/data/transaction_model.dart';

class NotionApiClient {
  static const String _kApiUrl = 'https://api.notion.com/v1/pages';
  static const String _kNotionVersion = '2022-06-28';

  final ApiCallRecorder? callRecorder;

  NotionApiClient([this.callRecorder]);

  Map<String, dynamic> _buildProperties(
    TransactionModel transaction,
    String? categoryName,
  ) {
    final properties = <String, dynamic>{
      '名稱': {
        'title': [
          {
            'text': {'content': transaction.title ?? 'Transaction'},
          },
        ],
      },
      '交易類型': {
        'select': {'name': transaction.type.name},
      },
      '幣別': {
        'select': {'name': transaction.money.currencyCode},
      },
      '金額': {'number': transaction.money.majorUnits},
      '時間': {
        'date': {'start': NotionDateCodec.formatLocalDateTime(transaction.date)},
      },
    };

    if (transaction.isExchange) {
      final received = transaction.exchangeDetail!.received;
      properties['換入幣別'] = {
        'select': {'name': received.currencyCode},
      };
      properties['換入金額'] = {'number': received.majorUnits};
      properties['類別'] = {'select': null};
    } else if (categoryName != null && categoryName.isNotEmpty) {
      properties['類別'] = {
        'select': {'name': categoryName},
      };
      properties['換入幣別'] = {'select': null};
      properties['換入金額'] = {'number': null};
    }

    return properties;
  }

  Future<bool> testConnection(String token, String dbId) async {
    if (token.isEmpty || dbId.isEmpty) return false;
    final url = Uri.parse('https://api.notion.com/v1/databases/$dbId');
    final headers = {
      'Authorization': 'Bearer $token',
      'Notion-Version': _kNotionVersion,
    };

    try {
      final response = callRecorder != null
          ? await callRecorder!.recordHttpCall(
              category: ApiLogCategory.notionSync,
              sourceName: 'testConnection',
              method: 'GET',
              url: url,
              headers: headers,
              action: () => http.get(url, headers: headers),
            )
          : await http.get(url, headers: headers);
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<List<TransactionModel>> fetchTransactions(
    String token,
    String dbId,
    List<CategoryModel> categories, {
    DateTime? since,
    void Function(int fetchedCount)? onProgress,
  }) async {
    if (token.isEmpty || dbId.isEmpty) return [];

    try {
      final url = Uri.parse('https://api.notion.com/v1/databases/$dbId/query');
      final List<TransactionModel> allTransactions = [];

      var hasMore = true;
      String? nextCursor;

      while (hasMore) {
        final Map<String, dynamic> body = {};

        if (since != null) {
          body['filter'] = {
            'timestamp': 'created_time',
            'created_time': {'after': NotionDateCodec.formatUtcCursor(since)},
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
                action: () => http.post(
                  url,
                  headers: headers,
                  body: jsonEncode(body),
                ),
              )
            : await http.post(
                url,
                headers: headers,
                body: jsonEncode(body),
              );

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final results = data['results'] as List;

          hasMore = data['has_more'] as bool? ?? false;
          nextCursor = data['next_cursor'] as String?;

          for (final page in results) {
            try {
              final dto = NotionPageDto.fromJson(page);
              final transaction =
                  NotionTransactionMapper.toTransactionModel(dto, categories);
              allTransactions.add(transaction);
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

          onProgress?.call(allTransactions.length);
        } else {
          hasMore = false;
          debugPrint(
            'NotionAPI: fetchTransactions failed with status ${response.statusCode}, body: ${response.body}',
          );
        }
      }
      return allTransactions;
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
        'properties': _buildProperties(transaction, categoryName),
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
              action: () => http.post(
                url,
                headers: headers,
                body: jsonEncode(body),
              ),
            )
          : await http.post(
              url,
              headers: headers,
              body: jsonEncode(body),
            );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['id'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> updateTransaction(
    String token,
    String pageId,
    TransactionModel transaction,
    String? categoryName,
  ) async {
    try {
      final url = Uri.parse('$_kApiUrl/$pageId');
      final body = {
        'properties': _buildProperties(transaction, categoryName),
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
              action: () => http.patch(
                url,
                headers: headers,
                body: jsonEncode(body),
              ),
            )
          : await http.patch(
              url,
              headers: headers,
              body: jsonEncode(body),
            );

      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<bool> deleteTransaction(String token, String pageId) async {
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
              action: () => http.patch(
                url,
                headers: headers,
                body: jsonEncode(body),
              ),
            )
          : await http.patch(
              url,
              headers: headers,
              body: jsonEncode(body),
            );

      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
}
